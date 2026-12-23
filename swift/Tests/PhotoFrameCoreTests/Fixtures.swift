import Foundation
import ImageIO
import XCTest

/// Makes real image files in a temporary folder, so the tests read real metadata.
enum Fixtures {
    static func makeFolder(_ name: String = UUID().uuidString) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("photoframe-tests-\(name)", isDirectory: true)
        try? FileManager.default.removeItem(at: url)          // start empty: a previous run may have left files
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Writes a JPEG of the given size. `exifDate` is stored as DateTimeOriginal when given.
    @discardableResult
    static func writeJPEG(to url: URL, width: Int = 160, height: Int = 120, exifDate: String? = nil) throws -> URL {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        // Texture, so the file is over the scanner's 1 KB minimum (a flat fill compresses too well).
        for y in stride(from: 0, to: height, by: 4) {
            for x in stride(from: 0, to: width, by: 4) {
                context.setFillColor(CGColor(red: CGFloat((x * 37 + y * 91) % 256) / 255,
                                             green: CGFloat((x * 13 + y * 57) % 256) / 255,
                                             blue: CGFloat((x * 71 + y * 29) % 256) / 255, alpha: 1))
                context.fill(CGRect(x: x, y: y, width: 4, height: 4))
            }
        }
        let image = context.makeImage()!

        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        var properties: [CFString: Any] = [:]
        if let exifDate = exifDate {
            properties[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifDateTimeOriginal: exifDate]
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        return url
    }

    /// Pads a file past the scanner's minimum size, so it counts as a photo.
    static func writeFiller(to url: URL, bytes: Int = 4096) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0x41, count: bytes).write(to: url)
    }
}
