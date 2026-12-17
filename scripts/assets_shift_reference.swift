// Translate a neutral figure's whole empty studio plate for a side-step keyframe.
// The original character is neither reshaped nor regenerated.
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
guard CommandLine.arguments.count == 4, let offset = Double(CommandLine.arguments[3]) else {
    fputs("Usage: swift scripts/assets_shift_reference.swift input.png output.png horizontal-offset-pixels\n", stderr)
    exit(1)
}
let input = URL(fileURLWithPath: CommandLine.arguments[1])
let output = URL(fileURLWithPath: CommandLine.arguments[2])
guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
      let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                              bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
      let edge = image.cropping(to: CGRect(x: offset < 0 ? image.width - 1 : 0, y: 0, width: 1, height: image.height)) else {
    throw NSError(domain: "ComboFlow.Reference", code: 1)
}
context.draw(edge, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
context.draw(image, in: CGRect(x: offset, y: 0, width: Double(image.width), height: Double(image.height)))
guard let shifted = context.makeImage(),
      let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    throw NSError(domain: "ComboFlow.Reference", code: 2)
}
CGImageDestinationAddImage(destination, shifted, nil)
guard CGImageDestinationFinalize(destination) else { throw NSError(domain: "ComboFlow.Reference", code: 3) }
print(output.path)
