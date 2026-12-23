import AppKit
import PhotoFrameCore

/// Runs the show: the schedule, the folder and its scans, decoding photos in the background, the
/// timers, the keys and the menus. The logic underneath is in PhotoFrameCore and is tested there.
final class AppController: NSObject, NSApplicationDelegate, SlideshowInput {
    private static let slideshowLevel = NSWindow.Level(rawValue: 25)   // NSStatusWindowLevel: over the menu bar
    private static let folderBookmarkKey = "folderBookmark"
    private static let hintText = "Esc = settings    Space = pause    ← → = back / forward    D = hide the date    Cmd-Q = quit"

    private struct Shown {
        let path: String
        let date: Date?
    }

    private struct Preloaded {
        let path: String
        let image: CGImage
        let date: Date?
    }

    private enum Purpose {
        case display(token: Int)
        case preload
    }

    private let supportURL: URL
    private let settingsURL: URL
    private let indexURL: URL
    private let logURL: URL

    private(set) var settings: Settings
    private let picker = Picker(order: .trueRandom, noRepeatWindow: 200, generator: SystemRandomNumberGenerator())

    private var window: SlideshowWindow!
    private var view: SlideshowView!
    private var settingsWindow: SettingsWindow!

    /// The folder the user chose, while its security-scoped access is open.
    private var folderURL: URL?

    private var showing = false          // inside the hours: the show is on
    private var paused = false
    private var shown: Shown?
    private var preloaded: Preloaded?
    private var displayToken = 0
    private var failStreak = 0

    private var scanning = false
    private var scanCount = 0
    private var lastScan: Date?

    private var advanceTimer: Timer?
    private var scheduleTimer: Timer?
    private var hintTimer: Timer?

    private let decodeQueue = DispatchQueue(label: "io.devonshirelabs.photo-frame.decode", qos: .userInitiated)
    private let scanQueue = DispatchQueue(label: "io.devonshirelabs.photo-frame.scan", qos: .utility)

    override init() {
        let support = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                    appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        supportURL = support.appendingPathComponent("PhotoFrame", isDirectory: true)
        try? FileManager.default.createDirectory(at: supportURL, withIntermediateDirectories: true)
        settingsURL = supportURL.appendingPathComponent("config.json")
        indexURL = supportURL.appendingPathComponent("index.json")
        logURL = supportURL.appendingPathComponent("photoframe.log")
        settings = SettingsStore.load(from: settingsURL)
        super.init()
    }

    // MARK: - Launch

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        let frame = NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        window = SlideshowWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.level = Self.slideshowLevel
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]
        window.backgroundColor = .black
        window.isOpaque = true
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.acceptsMouseMovedEvents = true
        view = SlideshowView(frame: NSRect(origin: .zero, size: frame.size))
        view.input = self
        window.contentView = view
        window.makeFirstResponder(view)

        settingsWindow = SettingsWindow(settings: settings)
        settingsWindow.onChange = { [weak self] in self?.settingsChanged($0) }
        settingsWindow.onChooseFolder = { [weak self] in self?.chooseFolder() }
        settingsWindow.onClose = { [weak self] in self?.window.level = Self.slideshowLevel }
        settingsWindow.onRescan = { [weak self] in self?.startScan(force: true) }
        settingsWindow.onLoginToggle = { enabled in
            do { try LoginItem.setEnabled(enabled) } catch { self.log("Could not change the login item: \(error)") }
        }
        applyLookSettings()

        resumeFolder()
        picker.setOrder(settings.order, noRepeatWindow: settings.noRepeatWindow)

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        let center = NotificationCenter.default
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(systemDidWake),
                                                          name: NSWorkspace.didWakeNotification, object: nil)
        center.addObserver(self, selector: #selector(screensChanged),
                           name: NSApplication.didChangeScreenParametersNotification, object: nil)

        scheduleTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            self?.evaluateSchedule()
        }

        if folderURL == nil {
            view.setStatus("Welcome to Photo Frame\n\nChoose the folder that holds your photos.")
            openSettings()
        } else {
            evaluateSchedule()
            startScan(force: false)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        DisplayHold.release()
    }

    /// The folder the user chose last time, if its bookmark still works.
    private func resumeFolder() {
        guard let data = UserDefaults.standard.data(forKey: Self.folderBookmarkKey) else { return }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope,
                                 relativeTo: nil, bookmarkDataIsStale: &stale) else {
            log("The saved folder could not be opened again. Choose it in Settings.")
            return
        }
        useFolder(url)
        if stale, let fresh = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(fresh, forKey: Self.folderBookmarkKey)
        }
    }

    /// Makes `url` the photo folder: keeps its access open and loads its cached list.
    private func useFolder(_ url: URL) {
        folderURL?.stopAccessingSecurityScopedResource()
        folderURL = url
        _ = url.startAccessingSecurityScopedResource()
        settings.folder = url.path
        settingsWindow?.updateFolder(url.path)
        picker.setPaths([])
        preloaded = nil
        shown = nil
        if let cached = PhotoIndex.load(from: indexURL, folder: url.path) {
            picker.setPaths(cached.paths)
            lastScan = cached.scannedAt
            log("Loaded \(cached.paths.count) photos from the cached index.")
        } else {
            lastScan = nil
        }
        updateLibraryStatus()
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Use This Folder"
        panel.message = "Choose the folder that holds your photos. Sub-folders are included."
        // The slideshow sits above everything; drop it so the panel can be seen.
        window.level = .normal
        let response = panel.runModal()
        window.level = Self.slideshowLevel
        guard response == .OK, let url = panel.url else { return }
        guard let bookmark = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) else {
            log("Could not remember the folder \(url.path)")
            return
        }
        UserDefaults.standard.set(bookmark, forKey: Self.folderBookmarkKey)
        useFolder(url)
        saveSettings()
        startScan(force: true)
        evaluateSchedule()
    }

    // MARK: - Settings

    func openSettings() {
        window.level = .normal          // so the Settings window is in front of the slideshow
        settingsWindow.show()
    }

    private func settingsChanged(_ new: Settings) {
        var next = new.sanitized
        next.folder = settings.folder
        let old = settings
        settings = next
        saveSettings()
        picker.setOrder(next.order, noRepeatWindow: next.noRepeatWindow)
        applyLookSettings()
        if abs(next.secondsPerPhoto - old.secondsPerPhoto) > 0.001 && showing {
            restartAdvanceTimer()
        }
        evaluateSchedule()
    }

    private func saveSettings() {
        do {
            try SettingsStore.save(settings, to: settingsURL)
        } catch {
            log("Could not save settings: \(error)")
        }
    }

    private func applyLookSettings() {
        view.setFadeSeconds(settings.fadeSeconds)
        view.setCaptionSize(settings.captionSize)
        view.setCaption(captionText())
    }

    private func captionText() -> String {
        guard settings.showDate else { return "" }
        return PhotoDate.caption(for: shown?.date, style: settings.dateStyle)
    }

    private func updateLibraryStatus() {
        let count = picker.count
        let text: String
        if scanning {
            text = "Scanning… \(thousands(scanCount)) photos found so far"
        } else if count > 0 {
            var line = "\(thousands(count)) photos"
            if let lastScan = lastScan {
                let formatter = DateFormatter()
                formatter.dateFormat = "d MMM yyyy 'at' HH:mm"
                line += " · last scanned \(formatter.string(from: lastScan))"
            }
            text = line
        } else if !settings.folder.isEmpty {
            text = "No photos found in that folder."
        } else {
            text = "No folder chosen yet."
        }
        settingsWindow?.setLibraryStatus(folder: settings.folder, count: text)
    }

    // MARK: - Scanning

    /// Scans the folder in the background. A recent cached scan is used unless `force` is set.
    private func startScan(force: Bool) {
        guard let folder = folderURL, !scanning else { return }
        if !force, picker.count > 0, settings.rescanHours > 0, let last = lastScan,
           Date().timeIntervalSince(last) < settings.rescanHours * 3600 {
            updateLibraryStatus()
            return
        }
        scanning = true
        scanCount = 0
        updateLibraryStatus()
        scanQueue.async { [weak self] in
            let paths = PhotoScanner.scan(folder: folder) { count in
                DispatchQueue.main.async { self?.scanProgress(count) }
            }
            DispatchQueue.main.async { self?.scanFinished(paths, folder: folder) }
        }
    }

    private func scanProgress(_ count: Int) {
        scanCount = count
        updateLibraryStatus()
        if showing && shown == nil {
            view.setStatus("Looking for photos…\n\(thousands(count)) found so far")
        }
    }

    private func scanFinished(_ paths: [String], folder: URL) {
        scanning = false
        guard folder == folderURL else { return }          // the folder changed while scanning
        if !paths.isEmpty {
            picker.setPaths(paths)
            lastScan = Date()
            do {
                try PhotoIndex(folder: settings.folder, scannedAt: Date(), paths: paths).save(to: indexURL)
            } catch {
                log("Could not save the photo index: \(error)")
            }
            log("Scan complete: \(paths.count) photos.")
        } else {
            log("Scan found no photos in \(folder.path)")
        }
        updateLibraryStatus()
        guard showing else { return }
        if picker.count == 0 {
            view.setStatus("No photos found in\n\(settings.folder)\n\nChoose a different folder in Settings.")
        } else if shown == nil {
            view.setStatus("")
            advance(1)
        }
    }

    // MARK: - The show

    /// Turns the show on or off for the hours, and holds or releases the display to match.
    private func evaluateSchedule() {
        let on = Schedule.isOn(settings, minuteOfDay: Schedule.minuteOfDay(Date()))
        if on, !showing {
            showing = true
            DisplayHold.hold()
            DisplayHold.wakeDisplay()
            startShow()
            log("Slideshow on.")
        } else if !on, showing {
            showing = false
            stopAdvanceTimer()
            DisplayHold.release()
            view.blank()
            log("Slideshow off.")
        } else if on, picker.count > 0, shown == nil, !scanning {
            advance(1)
        }
        if showing, Rescan.isDue(last: lastScan, now: Date(), rescanHours: settings.rescanHours) {
            startScan(force: true)
        }
    }

    private func startShow() {
        paused = false
        view.setHint(Self.hintText)
        hintTimer?.invalidate()
        hintTimer = Timer.scheduledTimer(withTimeInterval: 9, repeats: false) { [weak self] _ in
            self?.view.fadeHintOut()
        }
        if picker.count > 0 {
            view.setStatus("")
            advance(1)
        } else if folderURL != nil {
            view.setStatus("Looking for photos…")
            startScan(force: false)
        }
        restartAdvanceTimer()
    }

    private func restartAdvanceTimer() {
        stopAdvanceTimer()
        guard showing, !paused else { return }
        advanceTimer = Timer.scheduledTimer(withTimeInterval: settings.secondsPerPhoto, repeats: true) { [weak self] _ in
            self?.advance(1)
        }
    }

    private func stopAdvanceTimer() {
        advanceTimer?.invalidate()
        advanceTimer = nil
    }

    /// direction: 1 forwards, -1 backwards.
    private func advance(_ direction: Int) {
        guard picker.count > 0 else { return }
        guard let path = direction < 0 ? picker.previous() : picker.next() else { return }
        if let ready = preloaded, ready.path == path {
            preloaded = nil
            display(path: path, image: ready.image, date: ready.date)
            return
        }
        preloaded = nil
        displayToken += 1
        decode(path, purpose: .display(token: displayToken))
    }

    private func display(path: String, image: CGImage, date: Date?) {
        failStreak = 0
        shown = Shown(path: path, date: date)
        view.setStatus("")
        view.show(image: image, caption: captionText())
        NSCursor.setHiddenUntilMouseMoves(true)
        preloadNext()
    }

    /// Decodes the next photo while the current one is on screen.
    private func preloadNext() {
        guard picker.count > 0, picker.nextIsFresh, let path = picker.peek() else { return }
        if preloaded?.path == path { return }
        decode(path, purpose: .preload)
    }

    private func decode(_ path: String, purpose: Purpose) {
        let pixels = maxPixelSize()
        decodeQueue.async { [weak self] in
            let result = PhotoLoader.load(url: URL(fileURLWithPath: path), maxPixelSize: pixels)
            DispatchQueue.main.async {
                self?.decoded(path: path, purpose: purpose, image: result.image, date: result.date)
            }
        }
    }

    private func decoded(path: String, purpose: Purpose, image: CGImage?, date: Date?) {
        guard let image = image else {
            let folderThere = folderURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
            if folderThere {
                // A genuinely broken file: forget it and move on.
                log("Skipping unreadable file: \(path)")
                picker.drop(path)
            } else {
                // The folder has gone, most likely an unplugged drive. Keep the index and wait for it.
                log("Photo folder unavailable while loading \(path)")
            }
            if case .display(let token) = purpose, token == displayToken {
                failStreak += 1
                if folderThere && failStreak < 12 && picker.count > 0 {
                    advance(1)
                } else if !folderThere {
                    view.setStatus("Waiting for the photo folder…\n\n\(settings.folder)\n\nThe frame carries on by itself once it is back.")
                } else {
                    view.setStatus("These photos could not be opened.\nPress Esc to check the folder.")
                }
            }
            return
        }
        switch purpose {
        case .preload:
            preloaded = Preloaded(path: path, image: image, date: date)
        case .display(let token):
            if token == displayToken {
                display(path: path, image: image, date: date)
            }
        }
    }

    private func maxPixelSize() -> Int {
        let frame = window.frame
        return Int(max(frame.width, frame.height) * window.backingScaleFactor)
    }

    // MARK: - Keys, clicks and menus

    /// Keys in the slideshow. Returns true when the key was used.
    func handleKey(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 53:                         // Escape
            openSettings()
            return true
        case 124:                        // right arrow
            step(1)
            return true
        case 123:                        // left arrow
            step(-1)
            return true
        case 49:                         // space
            togglePause()
            return true
        default:
            break
        }
        switch (event.charactersIgnoringModifiers ?? "").lowercased() {
        case ",":
            openSettings()
        case "n":
            step(1)
        case "p":
            step(-1)
        case "d":
            settings.showDate.toggle()
            saveSettings()
            view.setCaption(captionText())
        case "h", "?":
            view.setHint(Self.hintText)
            hintTimer?.invalidate()
            hintTimer = Timer.scheduledTimer(withTimeInterval: 9, repeats: false) { [weak self] _ in
                self?.view.fadeHintOut()
            }
        default:
            return false
        }
        return true
    }

    func slideshowClicked() {}

    private func step(_ direction: Int) {
        advance(direction)
        restartAdvanceTimer()
    }

    private func togglePause() {
        paused.toggle()
        if paused {
            stopAdvanceTimer()
            view.setHint("Paused - press Space to carry on")
        } else {
            view.setHint("")
            restartAdvanceTimer()
        }
    }

    private func buildMenu() {
        let menubar = NSMenu()
        let appItem = NSMenuItem()
        menubar.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(menuItem("Settings…", #selector(menuSettings), ","))
        appMenu.addItem(.separator())
        appMenu.addItem(menuItem("Hide Photo Frame", #selector(NSApplication.hide(_:)), "h"))
        appMenu.addItem(.separator())
        appMenu.addItem(menuItem("Quit Photo Frame", #selector(NSApplication.terminate(_:)), "q"))
        appItem.submenu = appMenu

        let showItem = NSMenuItem()
        menubar.addItem(showItem)
        let showMenu = NSMenu(title: "Slideshow")
        showMenu.addItem(menuItem("Next Photo", #selector(menuNext), "]"))
        showMenu.addItem(menuItem("Previous Photo", #selector(menuPrevious), "["))
        showMenu.addItem(menuItem("Pause / Resume", #selector(menuPause), ""))
        showMenu.addItem(menuItem("Rescan Folder", #selector(menuRescan), ""))
        showItem.submenu = showMenu
        NSApp.mainMenu = menubar
    }

    private func menuItem(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func menuSettings() { openSettings() }
    @objc private func menuNext() { step(1) }
    @objc private func menuPrevious() { step(-1) }
    @objc private func menuPause() { togglePause() }
    @objc private func menuRescan() { startScan(force: true) }

    // MARK: - System events

    @objc private func systemDidWake() {
        log("The Mac woke up.")
        syncToScreen()
        evaluateSchedule()
    }

    @objc private func screensChanged() {
        syncToScreen()
    }

    private func syncToScreen() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first, window != nil else { return }
        window.setFrame(screen.frame, display: true)
    }

    // MARK: - Helpers

    private func thousands(_ number: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: number)) ?? String(number)
    }

    /// Appends a line to the log file in Application Support.
    private func log(_ message: String) {
        let stamp = ISO8601DateFormatter().string(from: Date())
        let line = "\(stamp)  \(message)\n"
        guard let data = line.data(using: .utf8) else { return }
        if !FileManager.default.fileExists(atPath: logURL.path) {
            FileManager.default.createFile(atPath: logURL.path, contents: nil)
        }
        if let handle = try? FileHandle(forWritingTo: logURL) {
            handle.seekToEndOfFile()
            handle.write(data)
            handle.closeFile()
        }
    }
}
