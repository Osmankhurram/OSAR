// Deterministic pose conditioning for a KIE video request, not a rendered exercise.
// Translate the upper body a small amount, taper through the legs, and leave the
// entire shoe/ground region unchanged. No generative API calls or new anatomy.
// swift scripts/assets_condition_weight_shift.swift input.png output-directory
import Foundation
import CoreGraphics
import CryptoKit
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 3 else {
    fputs("Usage: swift scripts/assets_condition_weight_shift.swift input.png output-directory\n", stderr)
    exit(1)
}
let sourceURL = URL(fileURLWithPath: CommandLine.arguments[1])
let directory = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil), image.width == 1600, image.height == 900 else {
    fatalError("The reviewed input must be 1600x900")
}
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
let width = image.width, height = image.height, stride = image.width * 4
let colorSpace = image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
var pixels = [UInt8](repeating: 0, count: stride * height)
pixels.withUnsafeMutableBytes { bytes in
    guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                                  bitsPerComponent: 8, bytesPerRow: stride, space: colorSpace,
                                  bitmapInfo: bitmapInfo) else { fatalError("Cannot decode reference") }
    context.setBlendMode(.copy)
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
}
func smooth(_ value: Double) -> Double {
    let t = max(0, min(1, value))
    return t * t * t * (t * (6 * t - 15) + 10)
}
func verticalWeight(_ y: Int) -> Double {
    // All coordinates are measured from the image's top edge.
    // Rigid torso/pelvis translation above y430; zero before shoes begin at y748.
    1 - smooth((Double(y) - 430) / (735 - 430))
}
func horizontalWeight(_ x: Int) -> Double {
    // Leave distant studio/background pixels alone; blend within empty margins.
    if x < 650 { return smooth(Double(x - 600) / 50) }
    if x > 950 { return 1 - smooth(Double(x - 950) / 50) }
    return 1
}
func writePNG(_ bytes: [UInt8], to url: URL) throws {
    let data = Data(bytes)
    guard let provider = CGDataProvider(data: data as CFData),
          let output = CGImage(width: width, height: height, bitsPerComponent: 8,
                               bitsPerPixel: 32, bytesPerRow: stride, space: colorSpace,
                               bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo), provider: provider,
                               decode: nil, shouldInterpolate: true, intent: .defaultIntent),
          let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "ComboFlow.Conditioning", code: 1)
    }
    CGImageDestinationAddImage(destination, output, nil)
    guard CGImageDestinationFinalize(destination) else { throw NSError(domain: "ComboFlow.Conditioning", code: 2) }
}
var variants: [[String: Any]] = []
for (name, displacement) in [("left", -24.0), ("right", 24.0)] {
    var output = pixels
    for y in 0..<735 {
        let rowWeight = verticalWeight(y)
        for x in 600...1000 {
            let shift = displacement * rowWeight * horizontalWeight(x)
            if abs(shift) < 0.000001 { continue }
            let sourceX = max(0, min(Double(width - 1), Double(x) - shift))
            let left = Int(floor(sourceX)), right = min(width - 1, left + 1)
            let blend = sourceX - Double(left)
            for channel in 0..<4 {
                let a = Double(pixels[y * stride + left * 4 + channel])
                let b = Double(pixels[y * stride + right * 4 + channel])
                output[y * stride + x * 4 + channel] = UInt8((a * (1 - blend) + b * blend).rounded())
            }
        }
    }
    let plantedRange = (735 * stride)..<(height * stride)
    guard output[plantedRange].elementsEqual(pixels[plantedRange]) else { fatalError("Shoe pixels changed") }
    let path = directory.appendingPathComponent("weight-shift-" + name + "-keyframe.png")
    try writePNG(output, to: path)
    variants.append(["file": path.lastPathComponent, "screenDirection": name,
                     "upperBodyTranslationPixels": displacement,
                     "shoeRegionUnchanged": true])
    print(path.path)
}
let recipe: [String: Any] = [
    "source": sourceURL.lastPathComponent,
    "sourceSHA256": SHA256.hash(data: try Data(contentsOf: sourceURL)).map { String(format: "%02x", $0) }.joined(),
    "purpose": "Conditioning pose for subsequent KIE motion generation; not a validated biomechanical model",
    "method": "CoreGraphics decode; same-row inverse sampling with linear horizontal interpolation",
    "width": width, "height": height,
    "coordinates": "Pixels from top-left of source image",
    "rigidUpperBodyThroughY": 430,
    "quinticTaperEndsAtY": 735,
    "fixedShoeAndGroundRegion": "Every pixel at y >= 735 is identical in the decoded RGBA working buffer",
    "fixedOuterBackground": "x <= 600 or x >= 1000; transition occurs in empty side margins",
    "geometry": "No vertical displacement or scaling. Small horizontal leg shear connects the translated pelvis to fixed ankles; this is 2D pose conditioning, not an anatomical reconstruction.",
    "variants": variants
]
let recipeURL = directory.appendingPathComponent("weight-shift-keyframes-recipe.json")
try JSONSerialization.data(withJSONObject: recipe, options: [.prettyPrinted, .sortedKeys]).write(to: recipeURL)
print(recipeURL.path)
