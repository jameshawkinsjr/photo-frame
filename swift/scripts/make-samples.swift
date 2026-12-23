// Makes a folder of sample photos for trying Photo Frame without touching the Photos library.
//
//     swift scripts/make-samples.swift <folder> [count]
//
// Photos get EXIF capture dates across several years, sizes and orientations, and some sit in
// sub-folders. A few files are left without EXIF so the file's own date is used for them.

import Foundation
import ImageIO

guard CommandLine.arguments.count >= 2 else {
    FileHandle.standardError.write(Data("usage: make-samples.swift <folder> [count]\n".utf8))
    exit(64)
}
let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let count = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2]) ?? 60 : 60
let folders = ["", "Summer 2011", "Summer 2011/Lake", "Holidays/2019"]
let sizes = [(640, 480), (480, 640), (800, 600), (1200, 800)]
let hues: [(CGFloat, CGFloat, CGFloat)] = [(0.8, 0.4, 0.2), (0.2, 0.5, 0.8), (0.3, 0.7, 0.3), (0.7, 0.3, 0.6)]

for index in 0..<count {
    let folder = root.appendingPathComponent(folders[index % folders.count], isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let (width, height) = sizes[index % sizes.count]
    let hue = hues[index % hues.count]
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.setFillColor(CGColor(red: hue.0, green: hue.1, blue: hue.2, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.6))
    context.fillEllipse(in: CGRect(x: width / 4, y: height / 4, width: width / 2, height: height / 2))
    let image = context.makeImage()!

    let url = folder.appendingPathComponent(String(format: "sample-%03d.jpg", index))
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil) else { continue }
    var properties: [CFString: Any] = [:]
    if index % 7 != 6 {                                    // one in seven has no EXIF date
        let year = 2008 + index % 14
        let stamp = String(format: "%04d:%02d:%02d 1%d:%02d:00", year, 1 + index % 12, 1 + index % 27, index % 10, index % 60)
        properties[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifDateTimeOriginal: stamp]
    }
    CGImageDestinationAddImage(destination, image, properties as CFDictionary)
    CGImageDestinationFinalize(destination)
}
print("Wrote \(count) sample photos under \(root.path)")
