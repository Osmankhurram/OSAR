// Make a silent, eased loop using only a reviewed interval of an existing video.
// No video generation API is called; original frames are preserved/interpolated.
// swift scripts/assets_make_gentle_loop.swift input.mp4 output-prefix [start-seconds end-seconds]
import Foundation
import AVFoundation
import CoreGraphics
import CoreText
import CryptoKit
import ImageIO
import UniformTypeIdentifiers

func fail(_ message: String) -> Never { fputs(message + "\n", stderr); exit(1) }
guard CommandLine.arguments.count == 3 || CommandLine.arguments.count == 5 else {
    fail("Usage: swift scripts/assets_make_gentle_loop.swift input.mp4 output-prefix [start-seconds end-seconds]")
}
let sourceURL = URL(fileURLWithPath: CommandLine.arguments[1])
let prefix = CommandLine.arguments[2]
let startSeconds = CommandLine.arguments.count == 5 ? Double(CommandLine.arguments[3]) ?? -1 : 1.3
let endSeconds = CommandLine.arguments.count == 5 ? Double(CommandLine.arguments[4]) ?? -1 : 2.5
guard startSeconds >= 0, endSeconds > startSeconds else { fail("Invalid reviewed source interval") }
let outputURL = URL(fileURLWithPath: prefix + ".mp4")
let pendingURL = URL(fileURLWithPath: prefix + ".pending.mp4")
let contactURL = URL(fileURLWithPath: prefix + "-contact.png")
let recipeURL = URL(fileURLWithPath: prefix + "-recipe.json")
try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
if FileManager.default.fileExists(atPath: pendingURL.path) { try FileManager.default.removeItem(at: pendingURL) }

let asset = AVURLAsset(url: sourceURL)
guard let track = try await asset.loadTracks(withMediaType: .video).first else { fail("No video track") }
let sourceFPS = Double(try await track.load(.nominalFrameRate))
let sourceDuration = try await asset.load(.duration).seconds
guard sourceFPS > 0, endSeconds < sourceDuration else { fail("Source interval outside the video") }
// Round inward: the export must never include even one frame after the approved end.
let startFrame = Int(ceil(startSeconds * sourceFPS - 0.000001))
let endFrame = Int(floor(endSeconds * sourceFPS + 0.000001))
guard endFrame > startFrame else { fail("Reviewed source interval is too short") }
let generator = AVAssetImageGenerator(asset: asset)
generator.appliesPreferredTrackTransform = true
generator.requestedTimeToleranceBefore = .zero
generator.requestedTimeToleranceAfter = .zero
var sourceFrames: [CGImage] = []
var actualSourceTimes: [Double] = []
for index in startFrame...endFrame {
    let request = CMTime(seconds: Double(index) / sourceFPS, preferredTimescale: 60000)
    let (frame, actual) = try await generator.image(at: request)
    guard actual.seconds <= endSeconds + 0.000001,
          actual.seconds >= startSeconds - 0.000001 else {
        fail("Decoder returned an unreviewed frame at \(actual.seconds)s")
    }
    sourceFrames.append(frame)
    actualSourceTimes.append(actual.seconds)
}
let width = sourceFrames[0].width
let height = sourceFrames[0].height
guard sourceFrames.allSatisfy({ $0.width == width && $0.height == height }) else { fail("Source dimensions changed") }
let fps: Int32 = 24
let travelFrames = 48           // 2 seconds in each direction
let holdFrames = 10             // 0.4167 seconds at each end
let frameCount = 2 * (travelFrames + holdFrames)
let duration = Double(frameCount) / Double(fps)
func smootherStep(_ value: Double) -> Double {
    let t = min(1, max(0, value))
    // Quintic: both first and second derivatives vanish at the holds/reversals.
    return t * t * t * (t * (t * 6 - 15) + 10)
}
func sourcePosition(at index: Int) -> Double {
    let progress: Double
    if index < travelFrames {
        progress = smootherStep(Double(index) / Double(travelFrames))
    } else if index < travelFrames + holdFrames {
        progress = 1
    } else if index < 2 * travelFrames + holdFrames {
        progress = 1 - smootherStep(Double(index - travelFrames - holdFrames) / Double(travelFrames))
    } else {
        progress = 0
    }
    return progress * Double(sourceFrames.count - 1)
}

let writer = try AVAssetWriter(outputURL: pendingURL, fileType: .mp4)
writer.shouldOptimizeForNetworkUse = true
let settings: [String: Any] = [
    AVVideoCodecKey: AVVideoCodecType.h264,
    AVVideoWidthKey: width, AVVideoHeightKey: height,
    AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: 5_000_000,
        AVVideoExpectedSourceFrameRateKey: fps,
        AVVideoMaxKeyFrameIntervalKey: fps,
        AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
    ]
]
let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
input.expectsMediaDataInRealTime = false
let attributes: [String: Any] = [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
    kCVPixelBufferWidthKey as String: width,
    kCVPixelBufferHeightKey as String: height,
    kCVPixelBufferCGImageCompatibilityKey as String: true,
    kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
]
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: attributes)
guard writer.canAdd(input) else { fail("Cannot create video input") }
writer.add(input)
guard writer.startWriting() else { throw writer.error! }
writer.startSession(atSourceTime: .zero)

let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
let bitmap = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
let tileWidth = 320, tileHeight = 210, columns = 4, rows = 3
guard let sheet = CGContext(data: nil, width: tileWidth * columns, height: tileHeight * rows,
                            bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fail("Cannot create contact sheet") }
sheet.setFillColor(CGColor(gray: 1, alpha: 1))
sheet.fill(CGRect(x: 0, y: 0, width: tileWidth * columns, height: tileHeight * rows))
let sampleIndices = (0..<12).map { Int((Double($0) / 11 * Double(frameCount - 1)).rounded()) }
var mapping: [[String: Any]] = []

for index in 0..<frameCount {
    while !input.isReadyForMoreMediaData && writer.status == .writing {
        try await Task.sleep(nanoseconds: 2_000_000)
    }
    guard writer.status == .writing else { throw writer.error ?? NSError(domain: "GentleLoop", code: 1) }
    try autoreleasepool {
        var optionalBuffer: CVPixelBuffer?
        guard let pool = adaptor.pixelBufferPool,
              CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &optionalBuffer) == kCVReturnSuccess,
              let buffer = optionalBuffer else { fail("Cannot allocate video frame") }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                      space: colorSpace, bitmapInfo: bitmap) else { fail("Cannot render video frame") }
        let position = sourcePosition(at: index)
        let lower = min(sourceFrames.count - 1, Int(floor(position)))
        let upper = min(sourceFrames.count - 1, lower + 1)
        let blend = position - Double(lower)
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        context.interpolationQuality = .high
        context.draw(sourceFrames[lower], in: rect)
        if upper != lower && blend > 0.000001 {
            // Sub-frame temporal blending prevents repeated-frame judder when slowed.
            // Only the two adjacent reviewed frames contribute; no new poses are invented.
            context.setAlpha(blend)
            context.draw(sourceFrames[upper], in: rect)
            context.setAlpha(1)
        }
        let sourceTime = actualSourceTimes[lower] * (1 - blend) + actualSourceTimes[upper] * blend
        mapping.append(["outputFrame": index, "outputSeconds": Double(index) / Double(fps),
                        "sourceSeconds": sourceTime, "sourceFrameA": startFrame + lower,
                        "sourceFrameB": startFrame + upper, "blend": blend])
        if let sample = sampleIndices.firstIndex(of: index), let image = context.makeImage() {
            let x = (sample % columns) * tileWidth
            let y = (rows - 1 - sample / columns) * tileHeight
            sheet.interpolationQuality = .high
            sheet.draw(image, in: CGRect(x: x, y: y + 30, width: tileWidth, height: 180))
            let caption = String(format: "Out %.2fs / source %.3fs", Double(index) / Double(fps), sourceTime)
            let text = NSAttributedString(string: caption, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, 12, nil),
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0.15, alpha: 1)
            ])
            sheet.textPosition = CGPoint(x: x + 10, y: y + 10)
            CTLineDraw(CTLineCreateWithAttributedString(text), sheet)
        }
        guard adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(index), timescale: fps)) else {
            throw writer.error ?? NSError(domain: "GentleLoop", code: 2)
        }
    }
}
writer.endSession(atSourceTime: CMTime(value: Int64(frameCount), timescale: fps))
input.markAsFinished()
await writer.finishWriting()
guard writer.status == .completed else { throw writer.error ?? NSError(domain: "GentleLoop", code: 3) }
if FileManager.default.fileExists(atPath: outputURL.path) { try FileManager.default.removeItem(at: outputURL) }
try FileManager.default.moveItem(at: pendingURL, to: outputURL)
guard let contactImage = sheet.makeImage(),
      let destination = CGImageDestinationCreateWithURL(contactURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    fail("Cannot write contact sheet")
}
CGImageDestinationAddImage(destination, contactImage, nil)
guard CGImageDestinationFinalize(destination) else { fail("Contact sheet export failed") }
let exported = AVURLAsset(url: outputURL)
let audioCount = try await exported.loadTracks(withMediaType: .audio).count
guard audioCount == 0 else { fail("Unexpected audio track") }
let recipe: [String: Any] = [
    "source": sourceURL.lastPathComponent,
    "sourceSHA256": SHA256.hash(data: try Data(contentsOf: sourceURL)).map { String(format: "%02x", $0) }.joined(),
    "sourceProvider": "KIE; original generated clip retained unchanged",
    "sourceFramesPerSecond": sourceFPS,
    "requestedStartSeconds": startSeconds, "requestedEndSeconds": endSeconds,
    "actualStartSeconds": actualSourceTimes.first!, "actualEndSeconds": actualSourceTimes.last!,
    "sourceStartFrame": startFrame, "sourceEndFrame": endFrame,
    "recipe": "Quintic eased shallow descent, hold, reversed eased ascent, neutral hold; adjacent original frames blended in sRGB",
    "output": outputURL.lastPathComponent,
    "width": width, "height": height, "framesPerSecond": fps,
    "frameCount": frameCount, "durationSeconds": duration,
    "travelSecondsEachDirection": Double(travelFrames) / Double(fps),
    "holdSecondsAtEachEnd": Double(holdFrames) / Double(fps),
    "audioTracks": audioCount,
    "loopSeam": "Last and first frames use the same neutral source image; time-map velocity and acceleration are zero at each hold",
    "frames": mapping
]
try JSONSerialization.data(withJSONObject: recipe, options: [.prettyPrinted, .sortedKeys]).write(to: recipeURL)
print("Exported \(width)x\(height), \(fps)fps, \(frameCount) frames, \(duration)s, no audio")
print("Reviewed source interval: \(actualSourceTimes.first!)–\(actualSourceTimes.last!)s")
print(outputURL.path)
print(contactURL.path)
print(recipeURL.path)
