import AppKit
import Foundation
// Render the same vector used by Flutter at each target's physical pixel size.
let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let root = repository.appendingPathComponent("mobile")
let mark = NSImage(contentsOf: root.appendingPathComponent("assets/brand/mark.svg"))!
func render(_ size: Int, _ path: String, transparent: Bool = false) throws {
    let alpha: CGImageAlphaInfo = transparent ? .premultipliedLast : .noneSkipLast
    let canvas = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                           bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                           bitmapInfo: alpha.rawValue)!
    let bounds = CGRect(x: 0, y: 0, width: size, height: size)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: canvas, flipped: false)
    if !transparent {
        canvas.setFillColor(CGColor(srgbRed: 9/255, green: 7/255, blue: 18/255, alpha: 1))
        canvas.fill(bounds)
    }
    mark.draw(in: bounds)
    NSGraphicsContext.restoreGraphicsState()
    let bitmap = NSBitmapImageRep(cgImage: canvas.makeImage()!)
    try bitmap.representation(using: .png, properties: [:])!.write(to: root.appendingPathComponent(path))
}
let manifestURL = root.appendingPathComponent("ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json")
let json = try JSONSerialization.jsonObject(with: Data(contentsOf: manifestURL)) as! [String: Any]
for entry in json["images"] as! [[String: String]] {
    if let file = entry["filename"], let size = entry["size"], let scale = entry["scale"] {
        try render(Int(Double(size.components(separatedBy: "x")[0])! * Double(scale.dropLast())!), "ios/Runner/Assets.xcassets/AppIcon.appiconset/" + file)
    }
}
for (density, size) in [("mdpi",48), ("hdpi",72), ("xhdpi",96), ("xxhdpi",144), ("xxxhdpi",192)] {
    try render(size, "android/app/src/main/res/mipmap-\(density)/ic_launcher.png")
}
for size in [192, 512] {
    try render(size, "web/icons/Icon-\(size).png")
    try render(size, "web/icons/Icon-maskable-\(size).png")
}
try render(32, "web/favicon.png")
try FileManager.default.createDirectory(at: repository.appendingPathComponent("artifacts"), withIntermediateDirectories: true)
try render(512, "../artifacts/riffrush-mark.png")
for scale in [1, 2, 3] {
    try render(200 * scale, "ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage\(scale == 1 ? "" : "@\(scale)x").png", transparent: true)
}
