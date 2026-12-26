import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Two made-up screenshots, laid out like Strava's, stamped like an iPhone's.
let scale = 1206.0 / 920
func draw(_ name: String, _ labels: [(String, Double, Double, Double, Bool)]) {
    let context = CGContext(data: nil, width: 1206, height: 2622, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 1206, height: 2622))
    for (text, x, y, size, bold) in labels {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateUIFontForLanguage(bold ? .emphasizedSystem : .system, size * scale, nil)!,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: bold ? 0 : 0.35, alpha: 1),
        ]))
        context.textPosition = CGPoint(x: x * scale, y: 2622 - y * scale)
        CTLineDraw(line, context)
    }
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.dateFormat = "yyyy:MM:dd HH:mm:ss"
    let url = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent(name)
    let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(file, context.makeImage()!, [kCGImagePropertyExifDictionary: [
        kCGImagePropertyExifDateTimeOriginal: format.string(from: Date()), kCGImagePropertyExifUserComment: "Screenshot",
    ]] as CFDictionary)
    print(name, CGImageDestinationFinalize(file))
}
draw("run.png", [
    ("12:54", 98, 88, 38, true), ("Run", 427, 206, 38, true), ("Dana Example", 174, 332, 28, true),
    ("Today at 6:07 AM · Springfield, North District", 220, 379, 25, false), ("Morning Run", 38, 519, 50, true),
    ("Distance", 199, 773, 25, false), ("Avg Pace", 620, 773, 25, false), ("10.01 km", 166, 824, 38, true), ("5:53 /km", 593, 824, 38, true),
])
draw("gym.png", [
    ("12:55", 98, 88, 38, true), ("Weight Training", 319, 206, 38, true), ("Dana Example", 174, 332, 28, true),
    ("Today at 7:10 AM", 220, 379, 25, false), ("Morning Weight Training", 38, 519, 50, true),
    ("Elapsed Time", 174, 773, 25, false), ("Volume", 631, 773, 25, false), ("42:39", 197, 824, 38, true), ("3,161 kg", 596, 824, 38, true),
])
