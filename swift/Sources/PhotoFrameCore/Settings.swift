import Foundation

/// What the frame shows and when. Saved as JSON under the same keys the Python app used.
public struct Settings: Codable, Equatable {
    public enum Order: String, Codable, CaseIterable {
        case trueRandom = "true_random"
        case shuffle
    }

    public enum DateStyle: String, Codable, CaseIterable {
        case long, medium, monthYear = "month_year", iso, year
    }

    public var folder: String = ""
    public var secondsPerPhoto: Double = 15
    public var fadeSeconds: Double = 1
    public var order: Order = .trueRandom
    public var noRepeatWindow: Int = 200
    public var showDate: Bool = true
    public var dateStyle: DateStyle = .long
    public var captionSize: Int = 22
    public var scheduleEnabled: Bool = false
    public var startTime: String = "08:00"
    public var endTime: String = "22:00"
    /// Outside the hours, let the display sleep (the frame's own black window stays up).
    public var displayOffOutsideHours: Bool = true
    public var rescanHours: Double = 12

    public init() {}

    enum CodingKeys: String, CodingKey {
        case folder
        case secondsPerPhoto = "seconds_per_photo"
        case fadeSeconds = "fade_seconds"
        case order = "random_mode"
        case noRepeatWindow = "no_repeat_window"
        case showDate = "show_date"
        case dateStyle = "date_format"
        case captionSize = "caption_size"
        case scheduleEnabled = "schedule_enabled"
        case startTime = "start_time"
        case endTime = "end_time"
        case displayOffOutsideHours = "sleep_when_off"
        case rescanHours = "rescan_hours"
    }

    /// Missing or badly typed keys fall back to the defaults, so a hand-edited file can't stop the app.
    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        folder = c.get(.folder) ?? folder
        secondsPerPhoto = c.get(.secondsPerPhoto) ?? secondsPerPhoto
        fadeSeconds = c.get(.fadeSeconds) ?? fadeSeconds
        order = c.get(.order) ?? order
        noRepeatWindow = c.get(.noRepeatWindow) ?? noRepeatWindow
        showDate = c.get(.showDate) ?? showDate
        dateStyle = c.get(.dateStyle) ?? dateStyle
        captionSize = c.get(.captionSize) ?? captionSize
        scheduleEnabled = c.get(.scheduleEnabled) ?? scheduleEnabled
        startTime = c.get(.startTime) ?? startTime
        endTime = c.get(.endTime) ?? endTime
        displayOffOutsideHours = c.get(.displayOffOutsideHours) ?? displayOffOutsideHours
        rescanHours = c.get(.rescanHours) ?? rescanHours
        self = sanitized
    }

    /// Every value forced into its sane range.
    public var sanitized: Settings {
        var s = self
        s.secondsPerPhoto = Settings.clamp(secondsPerPhoto, 1, 3600, fallback: 15)
        s.fadeSeconds = Settings.clamp(fadeSeconds, 0, 10, fallback: 1)
        s.captionSize = Int(Settings.clamp(Double(captionSize), 10, 96, fallback: 22))
        s.noRepeatWindow = Int(Settings.clamp(Double(noRepeatWindow), 0, 100_000, fallback: 200))
        s.rescanHours = Settings.clamp(rescanHours, 0, 720, fallback: 12)
        let start = Clock.parse(startTime, fallback: (8, 0))
        let end = Clock.parse(endTime, fallback: (22, 0))
        s.startTime = Clock.format(start)
        s.endTime = Clock.format(end)
        return s
    }

    static func clamp(_ value: Double, _ low: Double, _ high: Double, fallback: Double) -> Double {
        guard value.isFinite else { return fallback }
        return min(high, max(low, value))
    }
}

/// "08:30" to hours and minutes, and back.
public enum Clock {
    /// Tolerant of "0830", "830" and "8". Returns the fallback for anything it can't read.
    public static func parse(_ text: String, fallback: (hour: Int, minute: Int) = (0, 0)) -> (hour: Int, minute: Int) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let hhText: Substring, mmText: Substring
        if let colon = trimmed.firstIndex(of: ":") {
            hhText = trimmed[..<colon]
            mmText = trimmed[trimmed.index(after: colon)...]
        } else {
            let digits = trimmed.count > 2
                ? String(repeating: "0", count: max(0, 4 - trimmed.count)) + trimmed
                : trimmed + "00"
            hhText = digits.dropLast(2)
            mmText = digits.suffix(2)
        }
        guard let hh = Int(hhText), let mm = Int(mmText) else { return fallback }
        return (min(23, max(0, hh)), min(59, max(0, mm)))
    }

    public static func format(_ time: (hour: Int, minute: Int)) -> String {
        String(format: "%02d:%02d", time.hour, time.minute)
    }

    public static func minutes(_ text: String) -> Int {
        let time = parse(text)
        return time.hour * 60 + time.minute
    }
}

private extension KeyedDecodingContainer {
    func get<T: Decodable>(_ key: Key) -> T? {
        (try? decodeIfPresent(T.self, forKey: key)) ?? nil
    }
}

/// Reads and writes the settings file.
public enum SettingsStore {
    public static func load(from url: URL) -> Settings {
        guard let data = try? Data(contentsOf: url),
              let settings = try? JSONDecoder().decode(Settings.self, from: data) else {
            return Settings().sanitized
        }
        return settings.sanitized
    }

    public static func save(_ settings: Settings, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(settings.sanitized).write(to: url, options: .atomic)
    }
}

/// Is the frame meant to be showing photos at this time of day?
/// When the folder is scanned again while the show runs. A clock set back does not trigger it early.
public enum Rescan {
    public static func isDue(last: Date?, now: Date, rescanHours: Double) -> Bool {
        guard rescanHours > 0, let last = last else { return false }
        return now.timeIntervalSince(last) >= rescanHours * 3600
    }
}

public enum Schedule {
    public static func isOn(_ settings: Settings, minuteOfDay now: Int) -> Bool {
        guard settings.scheduleEnabled else { return true }
        let start = Clock.minutes(settings.startTime)
        let end = Clock.minutes(settings.endTime)
        if start == end { return true }
        if start < end { return start <= now && now < end }
        return now >= start || now < end          // spans midnight
    }

    public static func minuteOfDay(_ date: Date, calendar: Calendar = .current) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
}
