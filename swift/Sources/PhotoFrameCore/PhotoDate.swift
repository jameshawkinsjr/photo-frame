import Foundation
import ImageIO

/// The date a photo was taken, and how it is written in the caption.
public enum PhotoDate {
    static let earliestYear = 1826        // the oldest surviving photograph
    static let monthNames = ["January", "February", "March", "April", "May", "June", "July",
                             "August", "September", "October", "November", "December"]
    static let shortMonthNames = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    static func plausible(_ date: Date, calendar: Calendar = .current) -> Bool {
        let year = calendar.component(.year, from: date)
        return year >= earliestYear && year <= calendar.component(.year, from: Date()) + 1
    }

    /// EXIF stamps look like "2009:08:12 14:23:01". Only those exact shapes are accepted.
    public static func parseExif(_ raw: String?) -> Date? {
        guard var text = raw?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }
        text = text.replacingOccurrences(of: "/", with: ":").replacingOccurrences(of: "-", with: ":")
        if let dot = text.firstIndex(of: ".") { text = String(text[..<dot]) }
        if let plus = text.firstIndex(of: "+") { text = String(text[..<plus]).trimmingCharacters(in: .whitespaces) }
        for format in ["yyyy:MM:dd HH:mm:ss", "yyyy:MM:dd HH:mm", "yyyy:MM:dd"] {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = .current
            formatter.dateFormat = format
            formatter.isLenient = false
            // Round-trip so a longer or shorter string than the format doesn't slip through.
            if let date = formatter.date(from: text), formatter.string(from: date) == text, plausible(date) {
                return date
            }
        }
        return nil
    }

    /// The earlier of the file's created and modified dates, for photos with no metadata.
    public static func fileDate(of url: URL) -> Date? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) else { return nil }
        let stamps = [attributes[.modificationDate], attributes[.creationDate]].compactMap { $0 as? Date }
        guard let earliest = stamps.min(), plausible(earliest) else { return nil }
        return earliest
    }

    /// EXIF capture date if present, then the TIFF and IPTC dates, then the file's own date.
    public static func captureDate(of url: URL) -> Date? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return captureDate(source: source, url: url)
    }

    static func captureDate(source: CGImageSource, url: URL) -> Date? {
        if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] {
            if let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any] {
                for key in [kCGImagePropertyExifDateTimeOriginal, kCGImagePropertyExifDateTimeDigitized] {
                    if let date = parseExif(exif[key as String] as? String) { return date }
                }
            }
            if let tiff = props[kCGImagePropertyTIFFDictionary as String] as? [String: Any],
               let date = parseExif(tiff[kCGImagePropertyTIFFDateTime as String] as? String) {
                return date
            }
            if let iptc = props[kCGImagePropertyIPTCDictionary as String] as? [String: Any],
               let date = parseExif(iptc[kCGImagePropertyIPTCDateCreated as String] as? String) {
                return date
            }
        }
        return fileDate(of: url)
    }

    /// The caption: "12 August 2009", "12 Aug 2009", "August 2009", "2009-08-12", or "2009".
    public static func caption(for date: Date?, style: Settings.DateStyle, calendar: Calendar = .current) -> String {
        guard let date = date else { return "" }
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 0, month = parts.month ?? 1, day = parts.day ?? 1
        switch style {
        case .long: return "\(day) \(monthNames[month - 1]) \(year)"
        case .medium: return "\(day) \(shortMonthNames[month - 1]) \(year)"
        case .monthYear: return "\(monthNames[month - 1]) \(year)"
        case .iso: return String(format: "%04d-%02d-%02d", year, month, day)
        case .year: return "\(year)"
        }
    }
}

/// Decodes a photo straight to screen size, so a 20 megapixel JPEG becomes a few megapixels.
public enum PhotoLoader {
    public static func load(url: URL, maxPixelSize: Int) -> (image: CGImage?, date: Date?) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return (nil, nil) }
        let date = PhotoDate.captureDate(source: source, url: url)

        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,    // honour the EXIF orientation
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: false,
        ]
        var image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary)
        if image == nil {
            // Some formats refuse the thumbnail path; fall back to a full decode.
            image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCache: false] as CFDictionary)
        }
        return (image, date)
    }
}
