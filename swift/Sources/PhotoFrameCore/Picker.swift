import Foundation

/// Chooses the next photo.
///
/// True random: every photo is equally likely each time, with an optional window that keeps a photo
/// from coming back within N photos. Shuffle: a deck, so every photo shows once per pass.
/// Steps back and forward through what was actually shown.
public final class Picker<Generator: RandomNumberGenerator> {
    private var generator: Generator
    public private(set) var paths: [String] = []
    public private(set) var order: Settings.Order
    public private(set) var noRepeatWindow: Int

    private var recent: [String] = []
    private var recentSet: Set<String> = []
    private var deck: [String] = []
    private var peeked: String?
    public private(set) var history: [String] = []
    private var historyPosition = -1

    public init(order: Settings.Order, noRepeatWindow: Int, generator: Generator) {
        self.order = order
        self.noRepeatWindow = noRepeatWindow
        self.generator = generator
    }

    public var count: Int { paths.count }

    /// Replaces the library. History is kept, so a rescan doesn't restart the show.
    public func setPaths(_ new: [String]) {
        paths = new
        deck = []
        peeked = nil
        let known = Set(new)
        recent = recent.filter { known.contains($0) }
        recentSet = Set(recent)
        trimRecent()
    }

    public func setOrder(_ order: Settings.Order, noRepeatWindow: Int) {
        if order != self.order {
            self.order = order
            deck = []
            peeked = nil
        }
        self.noRepeatWindow = noRepeatWindow
        trimRecent()
    }

    /// Forget a photo that turned out to be unreadable.
    public func drop(_ path: String) {
        paths.removeAll { $0 == path }
        deck.removeAll { $0 == path }
        if peeked == path { peeked = nil }
    }

    /// The photo `next()` will return, chosen now so it can be decoded ahead of time.
    public func peek() -> String? {
        if peeked == nil { peeked = draw() }
        return peeked
    }

    /// Advances forwards. Stepping forward after going back replays the recorded history first.
    public func next() -> String? {
        if historyPosition >= 0 && historyPosition < history.count - 1 {
            historyPosition += 1
            return history[historyPosition]
        }
        guard !paths.isEmpty else { return nil }
        let path = peeked ?? draw()
        peeked = nil
        guard let chosen = path else { return nil }
        history.append(chosen)
        if history.count > 500 { history.removeFirst(100) }
        historyPosition = history.count - 1
        return chosen
    }

    /// Steps back through what was shown. Nil when there is nothing earlier.
    public func previous() -> String? {
        guard historyPosition > 0 else { return nil }
        historyPosition -= 1
        return history[historyPosition]
    }

    /// True when `next()` will draw a fresh photo rather than replay history.
    public var nextIsFresh: Bool {
        !(historyPosition >= 0 && historyPosition < history.count - 1)
    }

    // MARK: - Drawing

    private var window: Int {
        guard noRepeatWindow > 0, paths.count >= 2 else { return 0 }
        return min(noRepeatWindow, paths.count / 2)   // never starve the library
    }

    private func trimRecent() {
        let limit = window
        while recent.count > limit {
            recentSet.remove(recent.removeFirst())
        }
    }

    private func remember(_ path: String) {
        recent.append(path)
        recentSet.insert(path)
        trimRecent()
    }

    private func draw() -> String? {
        guard !paths.isEmpty else { return nil }
        let path = order == .shuffle ? pickFromDeck() : pickTrueRandom()
        remember(path)
        return path
    }

    private func pickTrueRandom() -> String {
        if window > 0 {
            // Rejection sampling: the window is at most half the library, so retries are rare.
            for _ in 0..<40 {
                let candidate = paths[Int.random(in: 0..<paths.count, using: &generator)]
                if !recentSet.contains(candidate) { return candidate }
            }
        }
        return paths[Int.random(in: 0..<paths.count, using: &generator)]
    }

    private func pickFromDeck() -> String {
        if deck.isEmpty {
            deck = paths
            deck.shuffle(using: &generator)
            // Don't let a new deck open with the photo that was just shown.
            if deck.count > 1, let last = history.last, deck[deck.count - 1] == last {
                deck.swapAt(0, deck.count - 1)
            }
        }
        return deck.removeLast()
    }
}
