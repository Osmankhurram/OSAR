#!/usr/bin/env python3
"""Render exact app-rig posters, motion previews, and optional video loops on macOS.

Refreshes each 4:3 exercise poster and its silent one-cycle movie from the Swift rig.

Requires Xcode command-line tools and Metal. Does not call a paid API.
"""
from pathlib import Path
import argparse
import hashlib
import json
from datetime import datetime, timezone
import subprocess
import tempfile
import shutil

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--videos', action='store_true', help='Also export 60fps H.264 videos and 10fps GIF loops from the exact native rig.')
parser.add_argument('--overview', action='store_true', help='Export a labeled 2×2 motion reel for reviewing all exercises.')
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
source = (root / 'ios/ComboFlow/Views/TechniqueSimulationView.swift').read_text()
rig = source[source.index('final class ComboTechniqueRig {'):]
core = root / "ios/ComboFlow/Core"
models = (core / "Models.swift").read_text().split("struct MovementMetric")[0]
output = root / 'assets/flo'
output.mkdir(parents=True, exist_ok=True)
code = '''import Foundation
import AppKit
import SceneKit
import Metal
import AVFoundation
import CoreVideo
import ImageIO
import UniformTypeIdentifiers
import simd
typealias UIColor = NSColor
''' + models + rig + '''
let rig = ComboTechniqueRig()
guard let device = MTLCreateSystemDefaultDevice() else { fatalError("Metal is unavailable") }
let renderer = SCNRenderer(device: device, options: nil)
rig.scene.background.contents = NSColor(red: 0.90, green: 0.956, blue: 0.93, alpha: 1)
renderer.scene = rig.scene
renderer.pointOfView = rig.camera
let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)


// Each exercise repeats at its own 1× pace for the full ten-second page.
let pageLength = 10.0
func overviewFrame(time: Double, context: CGContext) {
    let start = Int(time / pageLength) * 4
    let pageTime = time.truncatingRemainder(dividingBy: pageLength)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSColor.white.setFill()
    context.fill(CGRect(x: 0, y: 0, width: 1200, height: 1200))
    for (i, technique) in Technique.catalog.dropFirst(start).prefix(4).enumerated() {
        let x = CGFloat(i % 2) * 600, y = CGFloat(1 - i / 2) * 600
        rig.pose(techniqueID: technique.id, time: pageTime, preview: true, aspect: 578.0 / 518.0)
        SCNTransaction.flush()
        let image = renderer.snapshot(atTime: time, with: CGSize(width: 578, height: 518), antialiasingMode: .multisampling4X)
        image.draw(in: CGRect(x: x + 11, y: y + 70, width: 578, height: 518))
        let label = NSAttributedString(string: technique.title,
            attributes: [.font: NSFont.systemFont(ofSize: 31, weight: .semibold),
                         .foregroundColor: NSColor(red: 0.12, green: 0.32, blue: 0.26, alpha: 1)])
        label.draw(at: CGPoint(x: x + (600 - label.size().width) / 2, y: y + 17))
    }
}

enum Movie { case overview, card, full }

func video(id: String, kind: Movie) throws {
    let (videoWidth, videoHeight, frameRate, bitRate): (Int, Int, Int, Int)
    switch kind {
    case .card: (videoWidth, videoHeight, frameRate, bitRate) = (720, 540, 30, 1_150_000)
    case .overview: (videoWidth, videoHeight, frameRate, bitRate) = (1200, 1200, 30, 3_000_000)
    case .full: (videoWidth, videoHeight, frameRate, bitRate) = (1376, 768, 60, 3_000_000)
    }
    let overview = kind == .overview
    let output = destination.appendingPathComponent(id + (kind == .card ? "-preview.mp4" : ".mp4"))
    if FileManager.default.fileExists(atPath: output.path) { try FileManager.default.removeItem(at: output) }
    let writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
    // The review reel stays local. Avoid a second pass over the finished movie.
    writer.shouldOptimizeForNetworkUse = !overview
    let settings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: videoWidth,
        AVVideoHeightKey: videoHeight,
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: bitRate,
                                         AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel]
    ]
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
    input.expectsMediaDataInRealTime = false
    let attributes: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: videoWidth,
        kCVPixelBufferHeightKey as String: videoHeight,
        kCVPixelBufferCGImageCompatibilityKey as String: true,
        kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
    ]
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: attributes)
    guard writer.canAdd(input) else { fatalError("Video input unavailable") }
    writer.add(input)
    guard writer.startWriting() else { throw writer.error! }
    writer.startSession(atSourceTime: .zero)
    let gifURL = destination.appendingPathComponent(id + ".gif")
    let duration = overview ? Double((Technique.catalog.count + 3) / 4) * pageLength : rig.cycleDuration(for: id)
    let gifFrames = Int(duration * 10)
    let gif = kind == .full ? CGImageDestinationCreateWithURL(gifURL as CFURL, UTType.gif.identifier as CFString, gifFrames, nil) : nil
    if let gif {
        CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    } else if kind == .full { fatalError("GIF unavailable") }
    let frames = Int(duration * Double(frameRate))
    for index in 0..<frames {
        while !input.isReadyForMoreMediaData && writer.status == .writing { Thread.sleep(forTimeInterval: 0.002) }
        guard writer.status == .writing else { throw writer.error ?? NSError(domain: "ComboFlow.Export", code: 1) }
        try autoreleasepool {
            let time = Double(index) / Double(frameRate)
            var optionalBuffer: CVPixelBuffer?
            let result = CVPixelBufferCreate(kCFAllocatorDefault, videoWidth, videoHeight, kCVPixelFormatType_32BGRA, attributes as CFDictionary, &optionalBuffer)
            guard result == kCVReturnSuccess, let buffer = optionalBuffer else { fatalError("Pixel buffer unavailable") }
            CVPixelBufferLockBaseAddress(buffer, [])
            let bitmap = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
            guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: videoWidth, height: videoHeight,
                                          bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmap) else { fatalError("Context unavailable") }
            if overview {
                overviewFrame(time: time, context: context)
            } else {
                // Match the first frame to the still for a seamless handoff.
                let start = kind == .card ? rig.posterTime(for: id) : 0
                rig.pose(techniqueID: id, time: start + time, preview: kind == .card,
                         aspect: Float(videoWidth) / Float(videoHeight))
                SCNTransaction.flush()
                let image = renderer.snapshot(atTime: time, with: CGSize(width: videoWidth, height: videoHeight), antialiasingMode: .multisampling4X)
                guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { fatalError("Frame unavailable") }
                context.draw(cgImage, in: CGRect(x: 0, y: 0, width: videoWidth, height: videoHeight))
                if let gif, index % (frameRate / 10) == 0 {
                    guard let preview = CGContext(data: nil, width: 688, height: 384, bitsPerComponent: 8, bytesPerRow: 0,
                                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fatalError("GIF context unavailable") }
                    preview.interpolationQuality = .high
                    preview.draw(cgImage, in: CGRect(x: 0, y: 0, width: 688, height: 384))
                    if let frame = preview.makeImage() {
                        CGImageDestinationAddImage(gif, frame, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.1]] as CFDictionary)
                    }
                }
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(index), timescale: Int32(frameRate))) else {
                throw writer.error ?? NSError(domain: "ComboFlow.Export", code: 2)
            }
        }
    }
    input.markAsFinished()
    let completed = DispatchSemaphore(value: 0)
    writer.finishWriting { completed.signal() }
    completed.wait()
    guard writer.status == .completed else { throw writer.error ?? NSError(domain: "ComboFlow.Export", code: 3) }
    if let gif, !CGImageDestinationFinalize(gif) { fatalError("GIF export failed") }
    print("Rendered " + output.lastPathComponent)
}

if CommandLine.arguments.contains("--overview") { try video(id: "overview", kind: .overview) }

for id in Technique.catalog.map({ $0.id }) + ["welcome"] {
    rig.pose(techniqueID: id, time: rig.posterTime(for: id), preview: id != "welcome", aspect: 4.0 / 3.0)
    SCNTransaction.flush()
    let image = renderer.snapshot(atTime: 0, with: CGSize(width: id == "welcome" ? 768 : 1024, height: 768), antialiasingMode: .multisampling4X)
    guard let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let data = bitmap.representation(using: .png, properties: [:]) else { fatalError("Image export failed") }
    try data.write(to: destination.appendingPathComponent(id + ".png"))
    print("Rendered " + id)
    if id != "welcome" { try video(id: id, kind: .card) }
    if CommandLine.arguments.contains("--videos") { try video(id: id, kind: .full) }
}

'''
with tempfile.TemporaryDirectory(prefix='comboflow-rig-') as directory:
    path = Path(directory)
    (path / 'render.swift').write_text(code)
    subprocess.run(['swiftc', str(path / 'render.swift'), '-o', str(path / 'render')], check=True)
    # Keep the last good reel and posters intact if the renderer or writer fails.
    subprocess.run([str(path / 'render'), str(path)] + (['--videos'] if args.videos else []) + (['--overview'] if args.overview else []), check=True)
    media = root / 'ios/ComboFlow/Resources/Media'
    for asset in path.iterdir():
        if asset.name.endswith('-preview.mp4'):
            shutil.copyfile(asset, media / asset.name)
        elif asset.suffix in ('.png', '.mp4', '.gif'):
            shutil.copyfile(asset, output / asset.name)
        # Only current exercise renders become cards. Legacy video posters use bare IDs.
        if asset.suffix == '.png' and asset.stem != 'welcome':
            shutil.copyfile(asset, media / f'{asset.stem}-preview.png')

manifest = {
    'generator': 'Native SceneKit + AVAssetWriter; no generative video service',
    'rigSource': 'ios/ComboFlow/Views/TechniqueSimulationView.swift',
    'rigSHA256': hashlib.sha256(rig.encode()).hexdigest(),
    'renderedAt': datetime.now(timezone.utc).isoformat(),
    'videoDimensions': [1376, 768], 'posterDimensions': [1024, 768], 'welcomeDimensions': [768, 768],
    'framesPerSecond': 60,
    'cardLoops': {'dimensions': [720, 540], 'framesPerSecond': 30,
                  'assets': {p.name: {'sha256': hashlib.sha256(p.read_bytes()).hexdigest(), 'bytes': p.stat().st_size}
                             for p in sorted(media.glob('*-preview.mp4'))}},
    'overview': {'dimensions': [1200, 1200], 'framesPerSecond': 30},
    'gifFramesPerSecond': 10,
    'exerciseProfessionalReview': 'Required before public release',
    'assets': {p.name: {'sha256': hashlib.sha256(p.read_bytes()).hexdigest(), 'bytes': p.stat().st_size}
               for p in sorted(output.iterdir()) if p.suffix in ('.png', '.mp4', '.gif')}
}
(output / 'manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
