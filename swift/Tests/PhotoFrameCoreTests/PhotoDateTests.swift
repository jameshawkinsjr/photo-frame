import XCTest
@testable import PhotoFrameCore

final class PhotoDateTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone.current
        return c
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    func testParsesExifStamps() {
        XCTAssertEqual(PhotoDate.parseExif("2009:08:12 14:23:01").map { calendar.component(.hour, from: $0) }, 14)
        XCTAssertEqual(PhotoDate.parseExif("2009:08:12"), calendar.date(from: DateComponents(year: 2009, month: 8, day: 12)))
        XCTAssertNotNil(PhotoDate.parseExif("2009:08:12 14:23"))
        XCTAssertNotNil(PhotoDate.parseExif("2009:08:12 14:23:01.250"))
        XCTAssertNotNil(PhotoDate.parseExif("2009-08-12 14:23:01"))
    }

    func testRejectsJunkAndImpossibleYears() {
        XCTAssertNil(PhotoDate.parseExif(nil))
        XCTAssertNil(PhotoDate.parseExif(""))
        XCTAssertNil(PhotoDate.parseExif("not a date"))
        XCTAssertNil(PhotoDate.parseExif("0000:00:00 00:00:00"))
        XCTAssertNil(PhotoDate.parseExif("1700:01:01 00:00:00"))
        XCTAssertNil(PhotoDate.parseExif("2009:13:40 00:00:00"))
    }

    func testCaptionStyles() {
        let d = date(2009, 8, 12)
        XCTAssertEqual(PhotoDate.caption(for: d, style: .long), "12 August 2009")
        XCTAssertEqual(PhotoDate.caption(for: d, style: .medium), "12 Aug 2009")
        XCTAssertEqual(PhotoDate.caption(for: d, style: .monthYear), "August 2009")
        XCTAssertEqual(PhotoDate.caption(for: d, style: .iso), "2009-08-12")
        XCTAssertEqual(PhotoDate.caption(for: d, style: .year), "2009")
        XCTAssertEqual(PhotoDate.caption(for: nil, style: .long), "")
    }

    func testReadsTheCaptureDateFromAPhotosEXIF() throws {
        let folder = try Fixtures.makeFolder("exif")
        let url = try Fixtures.writeJPEG(to: folder.appendingPathComponent("trip.jpg"), exifDate: "2011:07:04 09:15:00")
        XCTAssertEqual(PhotoDate.captureDate(of: url), calendar.date(from: DateComponents(year: 2011, month: 7, day: 4, hour: 9, minute: 15)))
    }

    func testFallsBackToTheFileDateWithoutEXIF() throws {
        let folder = try Fixtures.makeFolder("nodate")
        let url = try Fixtures.writeJPEG(to: folder.appendingPathComponent("plain.jpg"))
        let stamp = Date().addingTimeInterval(-3600 * 24 * 30)
        try FileManager.default.setAttributes([.modificationDate: stamp], ofItemAtPath: url.path)
        let found = try XCTUnwrap(PhotoDate.captureDate(of: url))
        XCTAssertLessThanOrEqual(abs(found.timeIntervalSince(stamp)), 2)
    }

    func testLoaderDecodesToTheRequestedSize() throws {
        let folder = try Fixtures.makeFolder("load")
        let url = try Fixtures.writeJPEG(to: folder.appendingPathComponent("big.jpg"), width: 640, height: 480, exifDate: "2001:02:03 04:05:06")
        let (image, when) = PhotoLoader.load(url: url, maxPixelSize: 100)
        let decoded = try XCTUnwrap(image)
        XCTAssertLessThanOrEqual(max(decoded.width, decoded.height), 100)
        XCTAssertNotNil(when)
    }

    func testLoaderReturnsNothingForAnUnreadableFile() throws {
        let folder = try Fixtures.makeFolder("bad")
        let url = folder.appendingPathComponent("broken.jpg")
        try Fixtures.writeFiller(to: url)
        let (image, _) = PhotoLoader.load(url: url, maxPixelSize: 100)
        XCTAssertNil(image)
    }
}
