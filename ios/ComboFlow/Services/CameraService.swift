import AVFoundation
import Combine
import UIKit
import Vision

/// Capture configuration, movie state and continuations are serialized on sessionQueue.
/// AVFoundation callbacks hop to that queue or the main actor before mutating state.
final class CameraService: NSObject, ObservableObject, AVCaptureFileOutputRecordingDelegate, @unchecked Sendable {
    enum Permission { case unknown, authorized, denied, unavailable }
    let session = AVCaptureSession()
    @MainActor @Published private(set) var permission: Permission = .unknown
    @MainActor @Published private(set) var isReady = false
    @MainActor @Published private(set) var isRecording = false
    // startRecording() requests capture. Only AVFoundation can confirm it has begun.
    @MainActor @Published private(set) var movieStarted = false
    @MainActor @Published private(set) var isAnalyzing = false
    @MainActor @Published private(set) var statusText = "Allow camera access to begin."
    @MainActor @Published var errorMessage: String?
    private let sessionQueue = DispatchQueue(label: "com.comboflow.camera")
    private let movieOutput = AVCaptureMovieFileOutput()
    private var coachOutput: AVCaptureVideoDataOutput? {
        session.outputs.first { $0 is AVCaptureVideoDataOutput } as? AVCaptureVideoDataOutput
    }
    private var configured = false
    private var shouldDiscard = false
    private var pendingTechnique: Technique?
    private var keepPendingVideo = false
    private var pendingStance = "Orthodox"
    private var completion: CheckedContinuation<TrainingResult?, Never>?
    private var backgroundObserver: NSObjectProtocol?
    private var analysisTask: Task<Void, Never>?

    override init() {
        super.init()
        backgroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in self?.stop() }
    }
    deinit { if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver) } }

    @MainActor func requestAccess() async {
        let granted: Bool
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: granted = true
        case .notDetermined: granted = await AVCaptureDevice.requestAccess(for: .video)
        default: granted = false
        }
        permission = granted ? .authorized : .denied
        statusText = granted ? "Keep your whole body in view." : "Camera access is off. Enable it in Settings."
    }
    func start() {
        sessionQueue.async { [weak self] in
            guard let self, AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return }
            do {
                if !self.configured { try self.configure() }
                if !self.session.isRunning { self.session.startRunning() }
                DispatchQueue.main.async { self.isReady = self.session.isRunning; self.permission = .authorized }
            } catch {
                DispatchQueue.main.async { self.permission = .unavailable; self.errorMessage = error.localizedDescription; self.statusText = error.localizedDescription }
            }
        }
    }
    private func configure() throws {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) else { throw CameraError.noCamera }
        let input = try AVCaptureDeviceInput(device: device)
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .high
        guard session.canAddInput(input) else { throw CameraError.configuration }
        session.addInput(input)
        guard session.canAddOutput(movieOutput) else {
            session.removeInput(input)
            throw CameraError.configuration
        }
        session.addOutput(movieOutput)
        movieOutput.maxRecordedDuration = CMTime(seconds: 60, preferredTimescale: 600)
        if let connection = movieOutput.connection(with: .video) {
            if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = false
            }
        }
        configured = true
    }
    // Keep the movie silent. WebRTC owns the microphone only during a live set.
    // Reuse the front camera, preserving local recording if a second output isn't supported.
    private func configureCoachOutput() {
        let output = AVCaptureVideoDataOutput()
        guard session.canAddOutput(output) else { return }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.automaticallyConfiguresApplicationAudioSession = false
        output.alwaysDiscardsLateVideoFrames = true
        session.addOutput(output)
        let formats = [kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                       kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, kCVPixelFormatType_32BGRA]
        guard let video = output.connection(with: .video), video.isVideoRotationAngleSupported(90),
              let format = formats.first(where: output.availableVideoPixelFormatTypes.contains) else {
            session.removeOutput(output)
            return
        }
        video.videoRotationAngle = 90
        if video.isVideoMirroringSupported {
            video.automaticallyAdjustsVideoMirroring = false
            video.isVideoMirrored = false
        }
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: format]
        if session.hardwareCost > 1 { session.removeOutput(output) }
    }
    @MainActor var recordingVideoOutput: AVCaptureVideoDataOutput? {
        guard isRecording, movieStarted, let coachOutput,
              coachOutput.connection(with: .video)?.isEnabled == true else { return nil }
        return coachOutput
    }
    @MainActor func startRecording(liveCoaching: Bool) {
        guard isReady, !isRecording, !isAnalyzing else { return }
        movieStarted = false
        isRecording = true
        statusText = "Recording · move slowly and stay in frame."
        errorMessage = nil
        sessionQueue.async { [weak self] in
            guard let self else { return }
            do {
                let directory = try HistoryStore.recordingsDirectory()
                let url = directory.appendingPathComponent(UUID().uuidString + ".mov")
                // Consent may change in the preview or between retries. Attach this output only for a live set.
                if liveCoaching { self.configureCoachOutput() }
                self.shouldDiscard = false
                self.movieOutput.startRecording(to: url, recordingDelegate: self)
            } catch {
                DispatchQueue.main.async { self.isRecording = false; self.errorMessage = error.localizedDescription }
            }
        }
    }
    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isRecording else { return }
            self.movieStarted = true
        }
    }
    @MainActor func finishRecording(technique: Technique, keepVideo: Bool, stance: String = "Orthodox") async -> TrainingResult? {
        guard isRecording, !isAnalyzing else { return nil }
        isRecording = false
        isAnalyzing = true
        statusText = "Reviewing movement on your iPhone…"
        return await withCheckedContinuation { continuation in
            sessionQueue.async { [weak self] in
                guard let self else { continuation.resume(returning: nil); return }
                guard self.movieOutput.isRecording, self.completion == nil else {
                    DispatchQueue.main.async { self.isAnalyzing = false }
                    continuation.resume(returning: nil); return
                }
                self.pendingTechnique = technique
                self.keepPendingVideo = keepVideo
                self.pendingStance = stance
                self.completion = continuation
                self.movieOutput.stopRecording()
            }
        }
    }
    func stop() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.analysisTask?.cancel()
            if self.movieOutput.isRecording {
                self.shouldDiscard = true
                self.movieOutput.stopRecording()
            }
            if self.session.isRunning { self.session.stopRunning() }
            DispatchQueue.main.async { self.isReady = false; self.isRecording = false }
        }
    }
    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if let coachOutput = self.coachOutput { self.session.removeOutput(coachOutput) }
            let continuation = self.completion
            self.completion = nil
            let technique = self.pendingTechnique
            self.pendingTechnique = nil
            let keepVideo = self.keepPendingVideo
            let stance = self.pendingStance
            let success = error == nil || (error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool == true
            guard !self.shouldDiscard, success, let technique else {
                try? FileManager.default.removeItem(at: outputFileURL)
                DispatchQueue.main.async {
                    self.isRecording = false
                    self.isAnalyzing = false
                    self.statusText = "Recording stopped. Start again when ready."
                    if let error, !success { self.errorMessage = error.localizedDescription }
                }
                continuation?.resume(returning: nil)
                return
            }
            try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: outputFileURL.path)
            DispatchQueue.main.async { self.isRecording = false; self.isAnalyzing = true; self.statusText = "Reviewing movement on your iPhone…" }
            self.analysisTask = Task.detached(priority: .userInitiated) {
                var result = await VideoAnalyzer.analyze(url: outputFileURL, techniqueID: technique.id, stance: stance)
                guard !Task.isCancelled else {
                    try? FileManager.default.removeItem(at: outputFileURL)
                    await MainActor.run { self.isAnalyzing = false }
                    continuation?.resume(returning: nil)
                    return
                }
                if keepVideo { result.recordingFilename = outputFileURL.lastPathComponent }
                else { try? FileManager.default.removeItem(at: outputFileURL) }
                await MainActor.run { self.isAnalyzing = false; self.statusText = "Review ready." }
                continuation?.resume(returning: result)
            }
        }
    }
    enum CameraError: LocalizedError {
        case noCamera, configuration
        var errorDescription: String? {
            switch self {
            case .noCamera: return "A front camera is required. Use a physical iPhone for training."
            case .configuration: return "The camera could not start. Close other camera apps and try again."
            }
        }
    }
}

enum VideoAnalyzer {
    static func analyze(url: URL, techniqueID: String, stance: String) async -> TrainingResult {
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration), duration.seconds.isFinite, duration.seconds > 0 else {
            return PoseFeedback.evaluate(frames: [], sampledFrames: 0, techniqueID: techniqueID, stance: stance)
        }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 720, height: 1280)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.08, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.08, preferredTimescale: 600)
        let count = max(1, min(160, Int(duration.seconds * 6)))
        let request = VNDetectHumanBodyPoseRequest()
        let names: [(String, VNHumanBodyPoseObservation.JointName)] = [
            ("nose", .nose),
            ("leftShoulder", .leftShoulder), ("rightShoulder", .rightShoulder),
            ("leftElbow", .leftElbow), ("rightElbow", .rightElbow),
            ("leftWrist", .leftWrist), ("rightWrist", .rightWrist),
            ("leftHip", .leftHip), ("rightHip", .rightHip),
            ("leftKnee", .leftKnee), ("rightKnee", .rightKnee),
            ("leftAnkle", .leftAnkle), ("rightAnkle", .rightAnkle)
        ]
        var frames: [PoseFrame] = []
        for index in 0..<count {
            if Task.isCancelled { break }
            let seconds = min(duration.seconds - 0.05, (Double(index) + 0.5) * duration.seconds / Double(count))
            autoreleasepool {
                guard let image = try? generator.copyCGImage(at: CMTime(seconds: max(0,seconds), preferredTimescale: 600), actualTime: nil) else { return }
                do {
                    try VNImageRequestHandler(cgImage: image, orientation: .up).perform([request])
                    guard let observations = request.results, observations.count == 1, let person = observations.first else { return }
                    var joints: [String: PosePoint] = [:]
                    for (name, key) in names {
                        if let point = try? person.recognizedPoint(key) {
                            // Vision normalizes x and y independently. Restore equal spatial units
                            // before computing angles/distances in portrait camera images.
                            let aspect = Double(image.width) / Double(image.height)
                            joints[name] = .init(x: point.location.x * aspect, y: point.location.y, confidence: Double(point.confidence))
                        }
                    }
                    frames.append(.init(time: seconds, joints: joints))
                } catch { /* A missed frame lowers coverage; it never generates a fabricated score. */ }
            }
        }
        return PoseFeedback.evaluate(frames: frames, sampledFrames: count, techniqueID: techniqueID, stance: stance)
    }
}
