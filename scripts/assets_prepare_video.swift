// Strip generated audio and export a matching still only after motion review.
// swift scripts/assets_prepare_video.swift input.mp4 output-prefix
import Foundation
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

guard (3...4).contains(CommandLine.arguments.count) else {
    fputs("Usage: swift scripts/assets_prepare_video.swift input.mp4 output-prefix [poster-seconds]\n", stderr)
    exit(1)
}
let asset = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[1]))
let prefix = CommandLine.arguments[2]
let videoURL = URL(fileURLWithPath: prefix + ".mp4")
let temporaryURL = URL(fileURLWithPath: prefix + ".pending.mp4")
let posterURL = URL(fileURLWithPath: prefix + ".png")
let duration = try await asset.load(.duration)
let sourceTracks = try await asset.loadTracks(withMediaType: .video)
guard let source = sourceTracks.first, duration.seconds > 0 else {
    throw NSError(domain: "ComboFlow.Media", code: 1)
}
let composition = AVMutableComposition()
guard let track = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
    throw NSError(domain: "ComboFlow.Media", code: 2)
}
try track.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: source, at: .zero)
track.preferredTransform = try await source.load(.preferredTransform)
guard let export = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
    throw NSError(domain: "ComboFlow.Media", code: 3)
}
try FileManager.default.createDirectory(at: videoURL.deletingLastPathComponent(), withIntermediateDirectories: true)
if FileManager.default.fileExists(atPath: temporaryURL.path) { try FileManager.default.removeItem(at: temporaryURL) }
export.shouldOptimizeForNetworkUse = true
if #available(macOS 15.0, *) {
    try await export.export(to: temporaryURL, as: .mp4)
} else {
    export.outputURL = temporaryURL
    export.outputFileType = .mp4
    await export.export()
    guard export.status == .completed else { throw export.error ?? NSError(domain: "ComboFlow.Media", code: 4) }
}
if FileManager.default.fileExists(atPath: videoURL.path) {
    _ = try FileManager.default.replaceItemAt(videoURL, withItemAt: temporaryURL)
} else {
    try FileManager.default.moveItem(at: temporaryURL, to: videoURL)
}
let generator = AVAssetImageGenerator(asset: asset)
generator.appliesPreferredTrackTransform = true
generator.requestedTimeToleranceBefore = .zero
generator.requestedTimeToleranceAfter = .zero
// Prefer the early demonstration pose; generated clips may briefly adjust their
// framing at the first frame. Review the chosen still alongside the full clip.
let posterTime = CommandLine.arguments.count == 4 ? (Double(CommandLine.arguments[3]) ?? 2) : 2
guard posterTime.isFinite, posterTime >= 0, posterTime < duration.seconds else {
    throw NSError(domain: "ComboFlow.Media", code: 7)
}
let (image, _) = try await generator.image(at: CMTime(seconds: posterTime, preferredTimescale: 600))
guard let destination = CGImageDestinationCreateWithURL(posterURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    throw NSError(domain: "ComboFlow.Media", code: 5)
}
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else { throw NSError(domain: "ComboFlow.Media", code: 6) }
let dimensions = try await source.load(.naturalSize)
let frameRate = try await source.load(.nominalFrameRate)
print("Exported silent MP4: \(Int(dimensions.width))×\(Int(dimensions.height)), \(frameRate) fps, \(duration.seconds) seconds")
print(videoURL.path)
print(posterURL.path)
