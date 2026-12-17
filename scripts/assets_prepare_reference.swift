// Fit the complete generated reference into the video's exact aspect ratio.
// Native deterministic padding only: no new generative request or model spend.
// swift scripts/assets_prepare_reference.swift input.png output.png
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 3 else {
    fputs("Usage: swift scripts/assets_prepare_reference.swift input.png output.png\n", stderr)
    exit(1)
}
let input = URL(fileURLWithPath: CommandLine.arguments[1])
let output = URL(fileURLWithPath: CommandLine.arguments[2])
guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
      let context = CGContext(data: nil, width: 1600, height: 900, bitsPerComponent: 8,
                              bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
    throw NSError(domain: "ComboFlow.Reference", code: 1)
}
context.interpolationQuality = .high
// Keep extra vertical room in addition to the original frame's safety margins.
let height: CGFloat = 810
let width = height * CGFloat(image.width) / CGFloat(image.height)
let x = (1600 - width) / 2
let y: CGFloat = 45
// Extend only the empty studio edges. The character itself is never stretched.
guard let left = image.cropping(to: CGRect(x: 0, y: 0, width: 1, height: image.height)),
      let right = image.cropping(to: CGRect(x: image.width - 1, y: 0, width: 1, height: image.height)),
      let top = image.cropping(to: CGRect(x: 0, y: 0, width: image.width, height: 1)),
      let bottom = image.cropping(to: CGRect(x: 0, y: image.height - 1, width: image.width, height: 1)) else {
    throw NSError(domain: "ComboFlow.Reference", code: 2)
}
context.draw(left, in: CGRect(x: 0, y: 0, width: 800, height: 900))
context.draw(right, in: CGRect(x: 800, y: 0, width: 800, height: 900))
context.draw(top, in: CGRect(x: x, y: y + height, width: width, height: 45))
context.draw(bottom, in: CGRect(x: x, y: 0, width: width, height: y))
context.draw(image, in: CGRect(x: x, y: y, width: width, height: height))
guard let prepared = context.makeImage(),
      let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    throw NSError(domain: "ComboFlow.Reference", code: 3)
}
CGImageDestinationAddImage(destination, prepared, nil)
guard CGImageDestinationFinalize(destination) else { throw NSError(domain: "ComboFlow.Reference", code: 4) }
print("Prepared 1600×900 reference with full-body safety margins: " + output.path)
