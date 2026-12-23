import XCTest
@testable import PhotoFrameCore

final class PhotoScannerTests: XCTestCase {
    private func names(_ paths: [String], in root: URL) -> [String] {
        paths.map { String($0.dropFirst(root.path.count + 1)) }.sorted()
    }

    func testFindsPhotosInEverySubfolderAndSkipsTheRest() throws {
        let root = try Fixtures.makeFolder("scan")
        try Fixtures.writeJPEG(to: root.appendingPathComponent("summer/beach.jpg"))
        try Fixtures.writeJPEG(to: root.appendingPathComponent("summer/deep/er/lake.jpeg"))
        try Fixtures.writeFiller(to: root.appendingPathComponent("notes.txt"))            // wrong type
        try Fixtures.writeFiller(to: root.appendingPathComponent("tiny.png"), bytes: 10)  // under 1 KB
        try Fixtures.writeFiller(to: root.appendingPathComponent(".hidden/secret.jpg"))   // hidden folder
        try Fixtures.writeFiller(to: root.appendingPathComponent(".DS_Store.jpg"))        // hidden file

        let found = PhotoScanner.scan(folder: root)
        XCTAssertEqual(names(found, in: root), ["summer/beach.jpg", "summer/deep/er/lake.jpeg"])
    }

    func testPhotoLibrariesOnlyContributeTheirOriginals() throws {
        let root = try Fixtures.makeFolder("library")
        let library = root.appendingPathComponent("Pictures.photoslibrary")
        try Fixtures.writeFiller(to: library.appendingPathComponent("originals/2009/a.jpg"))
        try Fixtures.writeFiller(to: library.appendingPathComponent("masters/b.jpg"))
        try Fixtures.writeFiller(to: library.appendingPathComponent("resources/derivatives/c.jpg"))
        try Fixtures.writeFiller(to: library.appendingPathComponent("database/d.jpg"))

        let found = PhotoScanner.scan(folder: root)
        XCTAssertEqual(names(found, in: root), [
            "Pictures.photoslibrary/masters/b.jpg",
            "Pictures.photoslibrary/originals/2009/a.jpg",
        ])
    }

    func testChosenFolderInsideALibraryStillSkipsDerivatives() throws {
        let root = try Fixtures.makeFolder("inlib")
        let library = root.appendingPathComponent("Photos.photoslibrary")
        try Fixtures.writeFiller(to: library.appendingPathComponent("previews/x.jpg"))
        try Fixtures.writeFiller(to: library.appendingPathComponent("originals/y.jpg"))
        let found = PhotoScanner.scan(folder: library)
        XCTAssertEqual(names(found, in: library), ["originals/y.jpg"])
    }

    func testEmptyOrMissingFolderGivesNothing() throws {
        let root = try Fixtures.makeFolder("empty")
        XCTAssertEqual(PhotoScanner.scan(folder: root), [])
        XCTAssertEqual(PhotoScanner.scan(folder: root.appendingPathComponent("nope")), [])
    }

    func testResultIsSortedAndProgressIsReported() throws {
        let root = try Fixtures.makeFolder("sorted")
        for name in ["c.jpg", "a.jpg", "b.jpg"] {
            try Fixtures.writeFiller(to: root.appendingPathComponent(name))
        }
        var reports: [Int] = []
        let found = PhotoScanner.scan(folder: root) { reports.append($0) }
        XCTAssertEqual(found.map { ($0 as NSString).lastPathComponent }, ["a.jpg", "b.jpg", "c.jpg"])
        XCTAssertEqual(reports.last, 3)
    }

    func testIndexRoundTripsAndOnlyMatchesItsFolder() throws {
        let root = try Fixtures.makeFolder("index")
        let url = root.appendingPathComponent("index.json")
        let saved = PhotoIndex(folder: "/Volumes/Photos", scannedAt: Date(timeIntervalSince1970: 1_700_000_000), paths: ["/Volumes/Photos/a.jpg"])
        try saved.save(to: url)
        XCTAssertEqual(PhotoIndex.load(from: url, folder: "/Volumes/Photos"), saved)
        XCTAssertNil(PhotoIndex.load(from: url, folder: "/Volumes/Other"))
        XCTAssertNil(PhotoIndex.load(from: root.appendingPathComponent("absent.json"), folder: "/Volumes/Photos"))
    }
}
