// Export representative frames for human/coach review, without re-encoding source video.
// swift scripts/assets_inspect.swift path/to/clip.mp4 output-directory
import Foundation
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 3 else {
    fputs("Usage: swift scripts/assets_inspect.swift input.mp4 output-directory\n", stderr)
    exit(1)
}
let url = URL(fileURLWithPath: CommandLine.arguments[1])
let output = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let asset = AVURLAsset(url: url)
let generator = AVAssetImageGenerator(asset: asset)
generator.appliesPreferredTrackTransform = true
generator.maximumSize = CGSize(width: 640, height: 640)
let duration = try await asset.load(.duration).seconds
for index in 0..<7 {
    let second = Double(index) / 6 * max(0, duration - 0.15)
    do {
        let (image, _) = try await generator.image(at: CMTime(seconds: second, preferredTimescale: 600))
        let path = output.appendingPathComponent(String(format: "%02d.png", index))
        guard let destination = CGImageDestinationCreateWithURL(path as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw NSError(domain: "ComboFlow.AssetReview", code: 1)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw NSError(domain: "ComboFlow.AssetReview", code: 2) }
        print(path.path)
    } catch {
        fputs("Frame extraction failed at \(second)s: \(error.localizedDescription)\n", stderr)
        exit(2)
    }
}
