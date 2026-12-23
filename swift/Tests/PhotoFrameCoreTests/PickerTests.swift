import XCTest
@testable import PhotoFrameCore

/// A generator with a fixed sequence, so the picks in a test are known.
struct CountingGenerator: RandomNumberGenerator {
    var state: UInt64 = 1
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

final class PickerTests: XCTestCase {
    private func library(_ n: Int) -> [String] { (0..<n).map { "/photos/\($0).jpg" } }

    func testEmptyLibraryReturnsNothing() {
        let picker = Picker(order: .trueRandom, noRepeatWindow: 10, generator: CountingGenerator())
        XCTAssertNil(picker.next())
        XCTAssertNil(picker.peek())
    }

    func testTrueRandomOnlyReturnsLibraryPhotos() {
        let photos = library(20)
        let picker = Picker(order: .trueRandom, noRepeatWindow: 0, generator: CountingGenerator())
        picker.setPaths(photos)
        for _ in 0..<200 {
            XCTAssertTrue(photos.contains(picker.next()!))
        }
    }

    func testNoRepeatWindowKeepsRecentPhotosOut() {
        let photos = library(40)
        let picker = Picker(order: .trueRandom, noRepeatWindow: 10, generator: CountingGenerator())
        picker.setPaths(photos)
        var lastTen: [String] = []
        for _ in 0..<300 {
            let next = picker.next()!
            XCTAssertFalse(lastTen.contains(next), "\(next) repeated inside the window")
            lastTen.append(next)
            if lastTen.count > 10 { lastTen.removeFirst() }
        }
    }

    func testWindowNeverStarvesALibraryOfTwo() {
        let picker = Picker(order: .trueRandom, noRepeatWindow: 500, generator: CountingGenerator())
        picker.setPaths(library(2))
        for _ in 0..<50 { XCTAssertNotNil(picker.next()) }
    }

    func testShuffleShowsEveryPhotoOncePerPass() {
        let photos = library(12)
        let picker = Picker(order: .shuffle, noRepeatWindow: 0, generator: CountingGenerator())
        picker.setPaths(photos)
        for _ in 0..<3 {
            var pass: [String] = []
            for _ in 0..<photos.count { pass.append(picker.next()!) }
            XCTAssertEqual(Set(pass), Set(photos))
        }
    }

    func testShuffleDoesNotOpenNewDeckWithThePhotoJustShown() {
        let photos = library(2)
        for seed in 1...50 {
            let picker = Picker(order: .shuffle, noRepeatWindow: 0, generator: CountingGenerator(state: UInt64(seed)))
            picker.setPaths(photos)
            var last: String? = nil
            for _ in 0..<40 {
                let next = picker.next()!
                XCTAssertNotEqual(next, last)
                last = next
            }
        }
    }

    func testPeekIsWhatNextReturns() {
        let picker = Picker(order: .trueRandom, noRepeatWindow: 5, generator: CountingGenerator())
        picker.setPaths(library(30))
        for _ in 0..<50 {
            let peeked = picker.peek()
            XCTAssertEqual(picker.next(), peeked)
        }
    }

    func testPreviousAndForwardReplayHistory() {
        let picker = Picker(order: .trueRandom, noRepeatWindow: 0, generator: CountingGenerator())
        picker.setPaths(library(30))
        let a = picker.next()!, b = picker.next()!, c = picker.next()!
        XCTAssertEqual(picker.previous(), b)
        XCTAssertEqual(picker.previous(), a)
        XCTAssertNil(picker.previous())               // nothing before the first photo
        XCTAssertEqual(picker.next(), b)              // forward replays what was shown
        XCTAssertEqual(picker.next(), c)
        XCTAssertTrue(picker.nextIsFresh)
    }

    func testDropRemovesAnUnreadablePhoto() {
        let picker = Picker(order: .shuffle, noRepeatWindow: 0, generator: CountingGenerator())
        picker.setPaths(library(3))
        picker.drop("/photos/1.jpg")
        XCTAssertEqual(picker.count, 2)
        for _ in 0..<20 { XCTAssertNotEqual(picker.next(), "/photos/1.jpg") }
    }

    func testSetPathsKeepsHistory() {
        let picker = Picker(order: .trueRandom, noRepeatWindow: 0, generator: CountingGenerator())
        picker.setPaths(library(5))
        _ = picker.next()
        picker.setPaths(library(8))
        XCTAssertEqual(picker.history.count, 1)
    }
}
