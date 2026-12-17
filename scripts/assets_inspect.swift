// Export representative frames for human/coach review, without re-encoding source video.
// swift scripts/assets_inspect.swift path/to/clip.mp4 output-directory
import Foundation
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

guard (3...4).contains(CommandLine.arguments.count) else {
    fputs("Usage: swift scripts/assets_inspect.swift input.mp4 output-directory [comma-separated-seconds]\n", stderr)
    exit(1)
}
let url = URL(fileURLWithPath: CommandLine.arguments[1])
let output = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let asset = AVURLAsset(url: url)
let generator = AVAssetImageGenerator(asset: asset)
generator.appliesPreferredTrackTransform = true
generator.maximumSize = CGSize(width: 640, height: 640)
// The default infinite tolerance can repeatedly return the same keyframe and
// falsely make a moving clip appear static. Review the exact requested frames.
generator.requestedTimeToleranceBefore = .zero
generator.requestedTimeToleranceAfter = .zero
let duration = try await asset.load(.duration).seconds
var frameTimes: [[String: Any]] = []
let requestedTimes = CommandLine.arguments.count == 4
    ? CommandLine.arguments[3].split(separator: ",").compactMap { Double($0) }
    : (0..<7).map { Double($0) / 6 * max(0, duration - 0.15) }
for (index, second) in requestedTimes.enumerated() {
    do {
        let (image, actualTime) = try await generator.image(at: CMTime(seconds: second, preferredTimescale: 600))
        let path = output.appendingPathComponent(String(format: "%02d.png", index))
        guard let destination = CGImageDestinationCreateWithURL(path as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw NSError(domain: "ComboFlow.AssetReview", code: 1)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw NSError(domain: "ComboFlow.AssetReview", code: 2) }
        frameTimes.append(["file": path.lastPathComponent, "requestedSeconds": second, "actualSeconds": actualTime.seconds])
        print(path.path)
    } catch {
        fputs("Frame extraction failed at \(second)s: \(error.localizedDescription)\n", stderr)
        exit(2)
    }
}
let metadata: [String: Any] = ["source": url.lastPathComponent, "durationSeconds": duration, "frames": frameTimes]
try JSONSerialization.data(withJSONObject: metadata, options: [.prettyPrinted, .sortedKeys])
    .write(to: output.appendingPathComponent("frames.json"))
