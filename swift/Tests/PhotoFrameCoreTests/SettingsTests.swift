import XCTest
@testable import PhotoFrameCore

final class SettingsTests: XCTestCase {
    func testClockParsesColonAndCompactForms() {
        XCTAssertEqual(Clock.parse("08:30").hour, 8)
        XCTAssertEqual(Clock.parse("08:30").minute, 30)
        XCTAssertEqual(Clock.parse("0830").hour, 8)
        XCTAssertEqual(Clock.parse("830").minute, 30)
        XCTAssertEqual(Clock.parse("8").hour, 8)
        XCTAssertEqual(Clock.parse("8").minute, 0)
    }

    func testClockClampsAndFallsBack() {
        XCTAssertEqual(Clock.format(Clock.parse("25:99")), "23:59")
        XCTAssertEqual(Clock.format(Clock.parse("nonsense", fallback: (7, 15))), "07:15")
        XCTAssertEqual(Clock.format(Clock.parse("")), "00:00")
    }

    func testSanitizeForcesValuesIntoRange() {
        var s = Settings()
        s.secondsPerPhoto = 0
        s.fadeSeconds = 99
        s.captionSize = 1000
        s.noRepeatWindow = -5
        s.rescanHours = .nan
        s.startTime = "junk"
        let clean = s.sanitized
        XCTAssertEqual(clean.secondsPerPhoto, 1)
        XCTAssertEqual(clean.fadeSeconds, 10)
        XCTAssertEqual(clean.captionSize, 96)
        XCTAssertEqual(clean.noRepeatWindow, 0)
        XCTAssertEqual(clean.rescanHours, 12)
        XCTAssertEqual(clean.startTime, "08:00")
    }

    func testJSONUsesThePythonKeysAndRoundTrips() throws {
        var s = Settings()
        s.folder = "/Users/example/Pictures"
        s.order = .shuffle
        s.dateStyle = .monthYear
        s.scheduleEnabled = true
        let data = try JSONEncoder().encode(s)
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains("\"random_mode\""))
        XCTAssertTrue(text.contains("\"date_format\""))
        XCTAssertTrue(text.contains("\"seconds_per_photo\""))
        XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: data), s)
    }

    func testBadlyTypedKeysFallBackToDefaults() throws {
        let json = #"{"folder":"/x","seconds_per_photo":"fast","random_mode":"bogus","unknown":true}"#
        let s = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
        XCTAssertEqual(s.folder, "/x")
        XCTAssertEqual(s.secondsPerPhoto, 15)
        XCTAssertEqual(s.order, .trueRandom)
    }

    func testStoreReturnsDefaultsForMissingOrBrokenFiles() throws {
        let folder = try Fixtures.makeFolder()
        let missing = folder.appendingPathComponent("missing.json")
        XCTAssertEqual(SettingsStore.load(from: missing), Settings().sanitized)

        let broken = folder.appendingPathComponent("broken.json")
        try Data("not json".utf8).write(to: broken)
        XCTAssertEqual(SettingsStore.load(from: broken), Settings().sanitized)
    }

    func testStoreSavesAndLoads() throws {
        let folder = try Fixtures.makeFolder()
        let url = folder.appendingPathComponent("config.json")
        var s = Settings()
        s.folder = "/photos"
        s.captionSize = 30
        try SettingsStore.save(s, to: url)
        XCTAssertEqual(SettingsStore.load(from: url), s)
    }

    func testScheduleWithinSameDay() {
        var s = Settings()
        s.scheduleEnabled = true
        s.startTime = "08:00"
        s.endTime = "22:00"
        XCTAssertFalse(Schedule.isOn(s, minuteOfDay: 7 * 60 + 59))
        XCTAssertTrue(Schedule.isOn(s, minuteOfDay: 8 * 60))
        XCTAssertTrue(Schedule.isOn(s, minuteOfDay: 21 * 60 + 59))
        XCTAssertFalse(Schedule.isOn(s, minuteOfDay: 22 * 60))
    }

    func testScheduleSpanningMidnight() {
        var s = Settings()
        s.scheduleEnabled = true
        s.startTime = "20:00"
        s.endTime = "06:00"
        XCTAssertTrue(Schedule.isOn(s, minuteOfDay: 23 * 60))
        XCTAssertTrue(Schedule.isOn(s, minuteOfDay: 60))
        XCTAssertFalse(Schedule.isOn(s, minuteOfDay: 12 * 60))
    }

    func testScheduleOffMeansAlwaysOn() {
        var s = Settings()
        s.scheduleEnabled = false
        s.startTime = "08:00"
        s.endTime = "09:00"
        XCTAssertTrue(Schedule.isOn(s, minuteOfDay: 3 * 60))
        s.scheduleEnabled = true
        s.endTime = "08:00"                       // same start and end: never off
        XCTAssertTrue(Schedule.isOn(s, minuteOfDay: 3 * 60))
    }
}
