#!/usr/bin/env python3
"""Render exact app-rig poster frames on macOS, using the Swift source as the single source of truth.

Requires Xcode command-line tools and Metal. Does not call a paid API.
"""
from pathlib import Path
import argparse
import hashlib
import json
from datetime import datetime, timezone
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--videos', action='store_true', help='Also export 30fps H.264 motion previews from the exact native rig.')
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
    let duration: Double = id == "one-two-hook" ? 5.6 : (id == "one-two" || id == "slip-cross" ? 4.5 : 3.6)
    let frames = Int(duration * 30)
    for index in 0..<frames {
        while !input.isReadyForMoreMediaData && writer.status == .writing { Thread.sleep(forTimeInterval: 0.002) }
        guard writer.status == .writing else { throw writer.error ?? NSError(domain: "ComboFlow.Export", code: 1) }
        try autoreleasepool {
            let time = Double(index) / 30
            rig.pose(techniqueID: id, time: time, mirrored: false)
            SCNTransaction.flush()
            let image = renderer.snapshot(atTime: time, with: CGSize(width: videoWidth, height: videoHeight), antialiasingMode: .multisampling4X)
            guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { fatalError("Frame unavailable") }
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
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(index), timescale: 30)) else {
                throw writer.error ?? NSError(domain: "ComboFlow.Export", code: 2)
            }
        }
    }
    input.markAsFinished()
    let completed = DispatchSemaphore(value: 0)
    writer.finishWriting { completed.signal() }
    completed.wait()
    guard writer.status == .completed else { throw writer.error ?? NSError(domain: "ComboFlow.Export", code: 3) }
    print("Rendered video " + id)
}

for id in ["jab", "cross", "hook", "one-two", "one-two-hook", "slip-cross"] {
    rig.pose(techniqueID: id, time: rig.posterTime(for: id), mirrored: false)
    let image = renderer.snapshot(atTime: 0, with: CGSize(width: 1376, height: 768), antialiasingMode: .multisampling4X)
    guard let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let data = bitmap.representation(using: .png, properties: [:]) else { fatalError("Image export failed") }
    try data.write(to: destination.appendingPathComponent(id + ".png"))
    print("Rendered " + id)
    if CommandLine.arguments.contains("--videos") { try video(id: id) }
}
'''
with tempfile.TemporaryDirectory(prefix='comboflow-rig-') as directory:
    path = Path(directory)
    (path / 'render.swift').write_text(code)
    subprocess.run(['swiftc', str(path / 'render.swift'), '-o', str(path / 'render')], check=True)
    subprocess.run([str(path / 'render'), str(output)] + (['--videos'] if args.videos else []), check=True)

manifest = {
    'generator': 'Native SceneKit + AVAssetWriter; no generative video service',
    'rigSource': 'ios/ComboFlow/Views/TechniqueSimulationView.swift',
    'rigSHA256': hashlib.sha256(rig.encode()).hexdigest(),
    'renderedAt': datetime.now(timezone.utc).isoformat(),
    'dimensions': [1376, 768],
    'framesPerSecond': 30,
    'coachReview': 'Required before public release',
    'assets': {p.name: {'sha256': hashlib.sha256(p.read_bytes()).hexdigest(), 'bytes': p.stat().st_size}
               for p in sorted(output.iterdir()) if p.suffix in ('.png', '.mp4')}
}
(output / 'manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
