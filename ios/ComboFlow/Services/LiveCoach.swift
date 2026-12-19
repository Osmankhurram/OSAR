import AVFoundation
import Combine
import UIKit
import WebRTC

/// One opt-in WebRTC call per recorded set. Nothing here writes to the history or movie.
@MainActor final class LiveCoach: ObservableObject {
    enum State: Equatable { case idle, connecting, live, failed(String) }
    @Published private(set) var state: State = .idle
    @Published private(set) var caption = ""

    private var peer: LiveCoachPeer?
    private var call: Task<Void, Never>?
    private var timeout: Task<Void, Never>?
    private var observers = Set<AnyCancellable>()
    private static let unavailable = "Live coaching is unavailable. Your iPhone will review this set."

    deinit {
        timeout?.cancel()
        call?.cancel()
        if let peer { Task { @MainActor in peer.close() } }
    }

    func start(technique: Technique, camera: CameraService, accountID: UUID) {
        stop()
        guard camera.isRecording, UIApplication.shared.applicationState == .active,
              AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
              AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
            state = .failed(Self.unavailable)
            return
        }
        state = .connecting

        // Fail closed on interruptions, even if the recorder hasn't finished writing its file.
        let notifications = NotificationCenter.default
        let interruptions = [
            notifications.publisher(for: UIApplication.willResignActiveNotification),
            notifications.publisher(for: AVCaptureSession.wasInterruptedNotification, object: camera.session),
            notifications.publisher(for: AVCaptureSession.runtimeErrorNotification, object: camera.session),
            notifications.publisher(for: AVAudioSession.interruptionNotification)
        ]
        Publishers.MergeMany(interruptions).receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.fail() }.store(in: &observers)
        camera.$isRecording.filter { !$0 }
            .sink { [weak self] _ in self?.stop() }.store(in: &observers)
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            if !Task.isCancelled { self?.fail() }
        }
        camera.$movieStarted.filter { $0 }.prefix(1).receive(on: DispatchQueue.main)
            .sink { [weak self, weak camera] _ in
                guard let self, self.state == .connecting else { return }
                guard let output = camera?.recordingVideoOutput else { self.fail(); return }
                self.connect(techniqueID: technique.id, output: output, accountID: accountID)
            }.store(in: &observers)
    }

    private func connect(techniqueID: String, output: AVCaptureVideoDataOutput, accountID: UUID) {
        guard let peer = try? LiveCoachPeer(maxVideoFPS: 12) else { fail(); return }
        self.peer = peer
        peer.onEvent = { [weak self, weak peer] event in
            guard let self, let peer, self.peer === peer else { return }
            switch event {
            case .started: peer.enableMedia(from: output)
            case .caption(let text):
                // Keep only a short rolling caption of the assistant, never the caller's words.
                self.caption = String((self.caption + text).suffix(150))
            case .ended: self.fail()
            }
        }
        call = Task { [weak self] in
            do {
                guard let proof = await SubscriptionStore.currentSubscriptionProof(),
                      proof.entitlement.allowsCoaching(for: accountID) else {
                    throw CloudService.CloudError.subscriptionRequired
                }
                try Task.checkCancellation()
                let offer = try await peer.makeOffer()
                try Task.checkCancellation()
                let answer = try await CloudService.shared.liveCoachAnswer(techniqueID: techniqueID, offer: offer,
                                                                          storeTransaction: proof.jws, accountID: accountID)
                try Task.checkCancellation()
                try await peer.accept(answer)
                var lastBytes: UInt64 = 0
                var stalled = 0
                while !Task.isCancelled {
                    try await Task.sleep(for: .seconds(1))
                    let bytes = try await peer.videoBytesSent()
                    try Task.checkCancellation()
                    guard let self, self.peer === peer else { return }
                    // A connected audio channel alone doesn't mean the coach can see movement.
                    if bytes > lastBytes {
                        lastBytes = bytes
                        stalled = 0
                        if self.state == .connecting {
                            self.timeout?.cancel()
                            self.state = .live
                        }
                    } else if self.state == .live {
                        stalled += 1
                        if stalled >= 3 { self.fail(); return }
                    }
                }
            } catch CloudService.CloudError.subscriptionRequired {
                if !Task.isCancelled, self?.peer === peer {
                    self?.fail(CloudService.CloudError.subscriptionRequired.localizedDescription)
                }
            } catch {
                if !Task.isCancelled, self?.peer === peer { self?.fail() }
            }
        }
    }

    func stop() {
        observers.removeAll()
        timeout?.cancel()
        call?.cancel()
        peer?.close()
        peer = nil
        caption = ""
        state = .idle
    }

    private func fail(_ message: String? = nil) {
        stop()
        state = .failed(message ?? Self.unavailable)
    }
}

/// The Live endpoint negotiates microphone audio, generated speech, send-only H.264
/// video and an ordered event channel on the same peer connection.
@MainActor final class LiveCoachPeer: NSObject, RTCDataChannelDelegate {
    nonisolated static let requiredModel = "gpt-live-1.2"

    enum Event: Equatable {
        case started, caption(String), ended

        init?(data: Data) {
            struct Envelope: Decodable {
                struct Session: Decodable { let model: String? }
                let type: String
                let delta: String?
                let session: Session?
            }
            guard let value = try? JSONDecoder().decode(Envelope.self, from: data) else { return nil }
            switch value.type {
            case "session.started":
                // The SDP answer only negotiates transport. Verify the resolved model
                // before the peer can attach camera frames or open the microphone.
                self = value.session?.model == LiveCoachPeer.requiredModel ? .started : .ended
            case "session.output_transcript.delta":
                guard let text = value.delta, !text.isEmpty else { return nil }
                self = .caption(text)
            case "session.closed", "session.error", "error": self = .ended
            default: return nil
            }
        }
    }
    private enum Failure: Error { case unavailable }

    // This app has one live call at a time. Prevent WebRTC from opening the microphone
    // automatically when the SDP answer arrives or while a call is being torn down.
    private static let factory: RTCPeerConnectionFactory = {
        RTCSetMinDebugLogLevel(.none)
        RTCInitializeSSL()
        let audio = RTCAudioSession.sharedInstance()
        audio.useManualAudio = true
        audio.isAudioEnabled = false
        let config = RTCAudioSessionConfiguration.webRTC()
        config.categoryOptions.insert(.defaultToSpeaker)
        RTCAudioSessionConfiguration.setWebRTC(config)
        return RTCPeerConnectionFactory(encoderFactory: RTCDefaultVideoEncoderFactory(),
                                        decoderFactory: RTCDefaultVideoDecoderFactory())
    }()

    var onEvent: ((Event) -> Void)?
    private let connection: RTCPeerConnection
    private let events: RTCDataChannel
    private let microphone: RTCAudioTrack
    private let video: RTCRtpTransceiver
    private let frames: CoachFrames
    private weak var output: AVCaptureVideoDataOutput?
    private var started = false
    private var closing = false

    init(maxVideoFPS: Int32) throws {
        let factory = Self.factory
        let configuration = RTCConfiguration()
        configuration.sdpSemantics = .unifiedPlan
        let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        let microphone = factory.audioTrack(withTrackId: "mic")
        microphone.isEnabled = false
        let source = factory.videoSource()
        source.adaptOutputFormat(toWidth: 540, height: 960, fps: maxVideoFPS)
        let track = factory.videoTrack(with: source, trackId: "exercise")
        let settings = RTCRtpTransceiverInit()
        settings.direction = .sendOnly
        settings.streamIds = ["set"]
        guard let connection = factory.peerConnection(with: configuration, constraints: constraints, delegate: nil),
              connection.add(microphone, streamIds: ["set"]) != nil,
              let video = connection.addTransceiver(with: track, init: settings),
              let events = connection.dataChannel(forLabel: "oai-events", configuration: RTCDataChannelConfiguration())
        else { throw Failure.unavailable }
        self.connection = connection
        self.microphone = microphone
        self.video = video
        self.events = events
        self.frames = CoachFrames(source: source)
        super.init()
        events.delegate = self
    }

    func makeOffer() async throws -> String {
        try Task.checkCancellation()
        try await connection.setLocalDescription()
        let deadline = ContinuousClock.now + .seconds(5)
        while connection.iceGatheringState != .complete {
            guard !closing, ContinuousClock.now < deadline else { throw Failure.unavailable }
            try await Task.sleep(for: .milliseconds(50))
        }
        guard let sdp = connection.localDescription?.sdp,
              sdp.localizedCaseInsensitiveContains("H264/90000") else { throw Failure.unavailable }
        return sdp
    }

    func accept(_ sdp: String) async throws {
        try await connection.setRemoteDescription(RTCSessionDescription(type: .answer, sdp: sdp))
        var direction = RTCRtpTransceiverDirection.inactive
        guard video.currentDirection(&direction), direction == .sendOnly else { throw Failure.unavailable }
    }

    fileprivate func enableMedia(from output: AVCaptureVideoDataOutput) {
        guard !closing, started, self.output == nil else { return }
        self.output = output
        output.setSampleBufferDelegate(frames, queue: frames.queue)
        microphone.isEnabled = true
        RTCAudioSession.sharedInstance().isAudioEnabled = true
    }

    func videoBytesSent() async throws -> UInt64 {
        switch connection.connectionState {
        case .failed, .disconnected, .closed: throw Failure.unavailable
        default: break
        }
        guard started else { return 0 }
        let report = await connection.statistics(for: video.sender)
        return report.statistics.values.filter { $0.type == "outbound-rtp" }
            .compactMap { ($0.values["bytesSent"] as? NSNumber)?.uint64Value }.max() ?? 0
    }

    func close() {
        guard !closing else { return }
        closing = true
        onEvent = nil
        output?.setSampleBufferDelegate(nil, queue: nil)
        output = nil
        video.sender.track = nil
        microphone.isEnabled = false
        RTCAudioSession.sharedInstance().isAudioEnabled = false
        // Stop all media first. Leave only signaling open briefly to receive session.closed.
        let close = RTCDataBuffer(data: Data(#"{"type":"session.close"}"#.utf8), isBinary: false)
        if started, events.readyState == .open, events.sendData(close) {
            Task { [self] in
                try? await Task.sleep(for: .seconds(2))
                disconnect()
            }
        } else {
            disconnect()
        }
    }

    private func disconnect() {
        events.delegate = nil
        events.close()
        connection.close()
    }

    nonisolated func dataChannelDidChangeState(_ dataChannel: RTCDataChannel) {
        if dataChannel.readyState == .closed {
            Task { @MainActor [weak self] in self?.onEvent?(.ended) }
        }
    }

    nonisolated func dataChannel(_ dataChannel: RTCDataChannel, didReceiveMessageWith buffer: RTCDataBuffer) {
        guard let event = Event(data: buffer.data) else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            if self.closing {
                if event == .ended { self.disconnect() }
                return
            }
            if event == .started { self.started = true }
            if event == .ended { self.started = false }
            self.onEvent?(event)
        }
    }
}

/// AVCaptureSession delivers upright, unmirrored portrait buffers. Wrapping the
/// buffer avoids saving a second movie or holding a queue of stale frames.
private final class CoachFrames: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let queue = DispatchQueue(label: "com.comboflow.coach-video")
    let source: RTCVideoSource
    let capturer: RTCVideoCapturer
    private let supportedFormats = Set(RTCCVPixelBuffer.supportedPixelFormats().map(\.uint32Value))

    init(source: RTCVideoSource) {
        self.source = source
        capturer = RTCVideoCapturer(delegate: source)
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixels = CMSampleBufferGetImageBuffer(sampleBuffer),
              supportedFormats.contains(CVPixelBufferGetPixelFormatType(pixels)) else { return }
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        guard time.isNumeric else { return }
        let nanos = CMTimeConvertScale(time, timescale: 1_000_000_000, method: .default).value
        let frame = RTCVideoFrame(buffer: RTCCVPixelBuffer(pixelBuffer: pixels), rotation: ._0, timeStampNs: nanos)
        source.capturer(capturer, didCapture: frame)
    }
}
