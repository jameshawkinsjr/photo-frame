import XCTest
@testable import PhotoFrameCore

/// The checks that run for hours: the schedule across midnight and clock changes, the rescan, and
/// a folder that disappears or fills up again.
final class LongRunningTests: XCTestCase {
    private func settings(_ start: String, _ end: String) -> Settings {
        var s = Settings()
        s.scheduleEnabled = true
        s.startTime = start
        s.endTime = end
        return s
    }

    private func calendar(_ zone: String) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: zone)!
        return c
    }

    func testShowIsOnAcrossMidnightAndOffOutsideIt() {
        let s = settings("22:00", "06:00")
        XCTAssertTrue(Schedule.isOn(s, minuteOfDay: 23 * 60 + 59))
        XCTAssertTrue(Schedule.isOn(s, minuteOfDay: 0))
        XCTAssertTrue(Schedule.isOn(s, minuteOfDay: 5 * 60 + 59))
        XCTAssertFalse(Schedule.isOn(s, minuteOfDay: 6 * 60))
        XCTAssertFalse(Schedule.isOn(s, minuteOfDay: 12 * 60))
        XCTAssertTrue(Schedule.isOn(s, minuteOfDay: 22 * 60))
    }

    func testWallClockReadingAcrossSpringForwardAndFallBack() {
        // Los Angeles: clocks jump 02:00 -> 03:00 on 8 Mar 2026 and 02:00 -> 01:00 on 1 Nov 2026.
        let cal = calendar("America/Los_Angeles")
        let s = settings("08:00", "22:00")
        let before = cal.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 1, minute: 59, second: 59))!
        let after = before.addingTimeInterval(1)                      // 03:00:00 PDT
        XCTAssertEqual(Schedule.minuteOfDay(before, calendar: cal), 119)
        XCTAssertEqual(Schedule.minuteOfDay(after, calendar: cal), 180)
        XCTAssertFalse(Schedule.isOn(s, minuteOfDay: Schedule.minuteOfDay(before, calendar: cal)))

        // Fall back: the same wall time occurs twice; the schedule just reads the wall clock each tick.
        let first = cal.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 1, minute: 30))!
        XCTAssertEqual(Schedule.minuteOfDay(first, calendar: cal), 90)
        XCTAssertEqual(Schedule.minuteOfDay(first.addingTimeInterval(3600), calendar: cal), 90)
    }

    func testRescanIsDueOnlyAfterTheInterval() {
        let last = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertFalse(Rescan.isDue(last: last, now: last.addingTimeInterval(12 * 3600 - 1), rescanHours: 12))
        XCTAssertTrue(Rescan.isDue(last: last, now: last.addingTimeInterval(12 * 3600), rescanHours: 12))
        XCTAssertTrue(Rescan.isDue(last: last, now: last.addingTimeInterval(13 * 3600), rescanHours: 12))
    }

    func testRescanNeverRunsWithoutAScanOrWhenTurnedOff() {
        let last = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertFalse(Rescan.isDue(last: nil, now: last.addingTimeInterval(99 * 3600), rescanHours: 12))
        XCTAssertFalse(Rescan.isDue(last: last, now: last.addingTimeInterval(99 * 3600), rescanHours: 0))
    }

    func testClockSetBackDoesNotCountAsElapsedTime() {
        let last = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertFalse(Rescan.isDue(last: last, now: last.addingTimeInterval(-3600), rescanHours: 12))
    }

    func testFolderThatDisappearsGivesNothingAndComesBackWithItsPhotos() throws {
        let root = try Fixtures.makeFolder("drive")
        let drive = root.appendingPathComponent("drive", isDirectory: true)
        try Fixtures.writeJPEG(to: drive.appendingPathComponent("a.jpg"))
        XCTAssertEqual(PhotoScanner.scan(folder: drive).count, 1)

        try FileManager.default.removeItem(at: drive)               // unplugged
        XCTAssertEqual(PhotoScanner.scan(folder: drive), [])

        try Fixtures.writeJPEG(to: drive.appendingPathComponent("a.jpg"))   // plugged back in
        XCTAssertEqual(PhotoScanner.scan(folder: drive).count, 1)
    }

    func testFolderWithNoPhotosAndAFileThatIsNotAnImage() throws {
        let root = try Fixtures.makeFolder("nophotos")
        try Fixtures.writeFiller(to: root.appendingPathComponent("notes.txt"))
        XCTAssertEqual(PhotoScanner.scan(folder: root), [])

        let fake = root.appendingPathComponent("renamed.jpg")       // text with a photo's name
        try Fixtures.writeFiller(to: fake)
        XCTAssertEqual(PhotoScanner.scan(folder: root).count, 1)    // the scanner trusts the name...
        XCTAssertNil(PhotoLoader.load(url: fake, maxPixelSize: 100).image)  // ...the decoder does not
    }
}
