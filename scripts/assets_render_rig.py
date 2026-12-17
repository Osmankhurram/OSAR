#!/usr/bin/env python3
"""Render exact app-rig posters, motion previews, and a movement app icon on macOS.

Uses the Swift rig as the single source of truth and updates the bundled Media posters.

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
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
source = (root / 'ios/ComboFlow/Views/TechniqueSimulationView.swift').read_text()
rig = source[source.index('final class ComboTechniqueRig {'):]
output = root / 'assets/rigged'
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
''' + rig + '''
let rig = ComboTechniqueRig()
guard let device = MTLCreateSystemDefaultDevice() else { fatalError("Metal is unavailable") }
let renderer = SCNRenderer(device: device, options: nil)
renderer.scene = rig.scene
renderer.pointOfView = rig.camera
let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let videoWidth = 1376
let videoHeight = 768
let frameRate = 60

func video(id: String) throws {
    let output = destination.appendingPathComponent(id + ".mp4")
    if FileManager.default.fileExists(atPath: output.path) { try FileManager.default.removeItem(at: output) }
    let writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
    writer.shouldOptimizeForNetworkUse = true
    let settings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: videoWidth,
        AVVideoHeightKey: videoHeight,
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 3_000_000,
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
    let duration = rig.cycleDuration(for: id)
    let gifFrames = Int(duration * 10)
    guard let gif = CGImageDestinationCreateWithURL(gifURL as CFURL, UTType.gif.identifier as CFString, gifFrames, nil) else { fatalError("GIF unavailable") }
    CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    let frames = Int(duration * Double(frameRate))
    for index in 0..<frames {
        while !input.isReadyForMoreMediaData && writer.status == .writing { Thread.sleep(forTimeInterval: 0.002) }
        guard writer.status == .writing else { throw writer.error ?? NSError(domain: "ComboFlow.Export", code: 1) }
        try autoreleasepool {
            let time = Double(index) / Double(frameRate)
            rig.pose(techniqueID: id, time: time, mirrored: false)
            SCNTransaction.flush()
            let image = renderer.snapshot(atTime: time, with: CGSize(width: videoWidth, height: videoHeight), antialiasingMode: .multisampling4X)
            guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { fatalError("Frame unavailable") }
            if index % (frameRate / 10) == 0 {
                guard let preview = CGContext(data: nil, width: 688, height: 384, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fatalError("GIF context unavailable") }
                preview.interpolationQuality = .high
                preview.draw(cgImage, in: CGRect(x: 0, y: 0, width: 688, height: 384))
                if let frame = preview.makeImage() {
                    CGImageDestinationAddImage(gif, frame, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.1]] as CFDictionary)
                }
            }
            var optionalBuffer: CVPixelBuffer?
            let result = CVPixelBufferCreate(kCFAllocatorDefault, videoWidth, videoHeight, kCVPixelFormatType_32BGRA, attributes as CFDictionary, &optionalBuffer)
            guard result == kCVReturnSuccess, let buffer = optionalBuffer else { fatalError("Pixel buffer unavailable") }
            CVPixelBufferLockBaseAddress(buffer, [])
            let bitmap = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
            guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: videoWidth, height: videoHeight,
                                          bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmap) else { fatalError("Context unavailable") }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: videoWidth, height: videoHeight))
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
    guard CGImageDestinationFinalize(gif) else { fatalError("GIF export failed") }
    print("Rendered video and GIF " + id)
}

for id in ["weight-shift", "side-step", "mini-squat", "heel-raise", "march", "arm-raise"] {
    rig.pose(techniqueID: id, time: rig.posterTime(for: id), mirrored: false)
    let image = renderer.snapshot(atTime: 0, with: CGSize(width: 1376, height: 768), antialiasingMode: .multisampling4X)
    guard let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let data = bitmap.representation(using: .png, properties: [:]) else { fatalError("Image export failed") }
    try data.write(to: destination.appendingPathComponent(id + ".png"))
    print("Rendered " + id)
    if CommandLine.arguments.contains("--videos") { try video(id: id) }
}

// Code-native movement mark: an approachable walking figure, with an opaque app-icon background.
let iconSize = 1024
let iconContext = CGContext(data: nil, width: iconSize, height: iconSize, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
iconContext.setFillColor(CGColor(red: 0.97, green: 0.97, blue: 0.94, alpha: 1))
iconContext.fill(CGRect(x: 0, y: 0, width: iconSize, height: iconSize))
iconContext.setStrokeColor(CGColor(red: 0.70, green: 0.78, blue: 0.69, alpha: 1))
iconContext.setLineWidth(8)
iconContext.strokeEllipse(in: CGRect(x: 145, y: 145, width: 734, height: 734))
iconContext.setFillColor(CGColor(red: 0.15, green: 0.36, blue: 0.30, alpha: 1))
iconContext.fillEllipse(in: CGRect(x: 444, y: 660, width: 122, height: 138))
iconContext.setStrokeColor(CGColor(red: 0.15, green: 0.36, blue: 0.30, alpha: 1))
iconContext.setLineCap(.round)
iconContext.setLineJoin(.round)
func limb(_ points: [CGPoint], width: CGFloat) {
    iconContext.setLineWidth(width)
    iconContext.beginPath()
    iconContext.move(to: points[0])
    for point in points.dropFirst() { iconContext.addLine(to: point) }
    iconContext.strokePath()
}
limb([CGPoint(x: 500, y: 590), CGPoint(x: 495, y: 435)], width: 90)
limb([CGPoint(x: 490, y: 570), CGPoint(x: 405, y: 485), CGPoint(x: 370, y: 405)], width: 48)
limb([CGPoint(x: 520, y: 570), CGPoint(x: 605, y: 520), CGPoint(x: 650, y: 585)], width: 48)
limb([CGPoint(x: 480, y: 430), CGPoint(x: 450, y: 310), CGPoint(x: 430, y: 240)], width: 64)
limb([CGPoint(x: 510, y: 435), CGPoint(x: 595, y: 395), CGPoint(x: 655, y: 315)], width: 64)
let iconURL = destination.deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("ios/ComboFlow/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
let iconDestination = CGImageDestinationCreateWithURL(iconURL as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(iconDestination, iconContext.makeImage()!, nil)
guard CGImageDestinationFinalize(iconDestination) else { fatalError("Icon export failed") }
print("Rendered movement app icon")
'''
with tempfile.TemporaryDirectory(prefix='comboflow-rig-') as directory:
    path = Path(directory)
    (path / 'render.swift').write_text(code)
    subprocess.run(['swiftc', str(path / 'render.swift'), '-o', str(path / 'render')], check=True)
    subprocess.run([str(path / 'render'), str(output)] + (['--videos'] if args.videos else []), check=True)

# AVAssetWriter may leave optimization staging files on macOS after successful export.
if args.videos:
    for staging in output.glob('*.mp4.sb-*'):
        staging.unlink()

# Use matching fallback posters without replacing accepted generated-video posters.
media = root / 'ios/ComboFlow/Resources/Media'
for exercise in ('weight-shift', 'side-step', 'mini-squat', 'heel-raise', 'march', 'arm-raise'):
    if not (media / f'{exercise}.mp4').exists():
        shutil.copyfile(output / f'{exercise}.png', media / f'{exercise}.png')
    else:
        print(f'Preserved generated-video poster for {exercise}')
# Retired promotional boxing artwork must not ship in the exercise app.
for exercise in ('jab', 'cross', 'hook', 'one-two', 'one-two-hook', 'slip-cross'):
    for suffix in ('.jpg', '.png', '.mp4', '.gif'):
        for directory in (media, output):
            retired = directory / f'{exercise}{suffix}'
            if retired.exists():
                retired.unlink()

manifest = {
    'generator': 'Native SceneKit + AVAssetWriter; no generative video service',
    'rigSource': 'ios/ComboFlow/Views/TechniqueSimulationView.swift',
    'rigSHA256': hashlib.sha256(rig.encode()).hexdigest(),
    'renderedAt': datetime.now(timezone.utc).isoformat(),
    'dimensions': [1376, 768],
    'framesPerSecond': 60,
    'gifFramesPerSecond': 10,
    'exerciseProfessionalReview': 'Required before public release',
    'assets': {p.name: {'sha256': hashlib.sha256(p.read_bytes()).hexdigest(), 'bytes': p.stat().st_size}
               for p in sorted(output.iterdir()) if p.suffix in ('.png', '.mp4', '.gif')}
}
(output / 'manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
