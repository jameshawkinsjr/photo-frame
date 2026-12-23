import AppKit
import PhotoFrameCore

/// The Settings window. Every control applies at once; the controller saves and reacts.
final class SettingsWindow: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private let folderLabel = NSTextField(labelWithString: "")
    private let countLabel = NSTextField(labelWithString: "")
    private let secondsField = NSTextField()
    private let fadeField = NSTextField()
    private let orderPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let windowField = NSTextField()
    private let showDateCheck = NSButton(checkboxWithTitle: "Show each photo's date in the bottom-right corner", target: nil, action: nil)
    private let stylePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let sizeField = NSTextField()
    private let scheduleCheck = NSButton(checkboxWithTitle: "Run only between the times below", target: nil, action: nil)
    private let startField = NSTextField()
    private let endField = NSTextField()
    private let displayOffCheck = NSButton(checkboxWithTitle: "Let the display turn off while the frame is off", target: nil, action: nil)
    private let loginCheck = NSButton(checkboxWithTitle: "Open Photo Frame when this Mac starts up", target: nil, action: nil)

    /// The settings as last applied. The folder is not edited here, so it is kept from here.
    private(set) var settings: Settings

    var onChange: ((Settings) -> Void)?
    var onChooseFolder: (() -> Void)?
    var onRescan: (() -> Void)?
    var onLoginToggle: ((Bool) -> Void)?
    var onClose: (() -> Void)?

    private static let orderTitles: [(String, Settings.Order)] = [
        ("True random (every photo equally likely, every time)", .trueRandom),
        ("Shuffle (show every photo once, then reshuffle)", .shuffle),
    ]
    private static let styleTitles: [(String, Settings.DateStyle)] = [
        ("12 August 2009", .long), ("12 Aug 2009", .medium), ("August 2009", .monthYear),
        ("2009-08-12", .iso), ("2009", .year),
    ]

    init(settings: Settings) {
        self.settings = settings
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 600),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init()
        window.title = "Photo Frame Settings"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        buildControls()
        apply(settings)
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    var isVisible: Bool { window.isVisible }

    func setLibraryStatus(folder: String, count: String) {
        folderLabel.stringValue = folder.isEmpty ? "No folder chosen yet" : folder
        countLabel.stringValue = count
    }

    // MARK: - Layout

    private func buildControls() {
        orderPopup.addItems(withTitles: Self.orderTitles.map { $0.0 })
        stylePopup.addItems(withTitles: Self.styleTitles.map { $0.0 })
        let loginAvailable = LoginItem.isAvailable
        loginCheck.isHidden = !loginAvailable

        let chooseButton = NSButton(title: "Choose Folder…", target: self, action: #selector(chooseFolder))
        let rescanButton = NSButton(title: "Rescan Now", target: self, action: #selector(rescan))
        let doneButton = NSButton(title: "Done", target: self, action: #selector(done))
        doneButton.keyEquivalent = "\r"

        for field in [secondsField, fadeField, windowField, sizeField, startField, endField] {
            field.target = self
            field.action = #selector(controlChanged)
            field.widthAnchor.constraint(equalToConstant: 70).isActive = true
        }
        for control in [showDateCheck, scheduleCheck, displayOffCheck, loginCheck] {
            control.target = self
            control.action = #selector(controlChanged)
        }
        for popup in [orderPopup, stylePopup] {
            popup.target = self
            popup.action = #selector(controlChanged)
        }
        loginCheck.action = #selector(loginChanged)

        let photos = section("Photos", [
            row(folderLabel), row(countLabel),
            row(chooseButton, rescanButton),
            note("Every sub-folder is searched. JPEG, PNG, HEIC, TIFF, GIF and common raw files are included."),
        ])
        let playback = section("Playback", [
            row(label("Seconds per photo"), secondsField),
            row(label("Cross-fade (seconds)"), fadeField),
            row(label("Order"), orderPopup),
            row(label("Avoid repeats within"), windowField, label("photos")),
            note("True random can show a photo again sooner than you expect. The repeat window takes the edge off that."),
        ])
        let caption = section("Date caption", [
            row(showDateCheck),
            row(label("Style"), stylePopup),
            row(label("Size"), sizeField),
            note("The date comes from the photo's EXIF data, or from the file's date when there is none."),
        ])
        let schedule = section("Daily schedule", [
            row(scheduleCheck),
            row(label("On at"), startField, label("Off at"), endField),
            row(displayOffCheck),
            note("The show holds the display awake while it runs. Outside the hours the window stays black and the "
                 + "display sleeps on the Mac's own Energy setting. The Mac itself is not put to sleep: a sandboxed app "
                 + "can't do that, so set a wake time under System Settings › Energy if you want one."),
        ])
        let startup = section("Startup", [row(loginCheck)])

        let stack = NSStackView(views: [photos, playback, caption, schedule, startup, row(doneButton)])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 18
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 20, right: 24)
        stack.translatesAutoresizingMaskIntoConstraints = false
        window.contentView?.addSubview(stack)
        if let content = window.contentView {
            NSLayoutConstraint.activate([
                stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
                stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
                stack.topAnchor.constraint(equalTo: content.topAnchor),
                stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor),
            ])
        }
    }

    private func section(_ title: String, _ rows: [NSView]) -> NSStackView {
        let header = NSTextField(labelWithString: title.uppercased())
        header.font = .boldSystemFont(ofSize: 11)
        header.textColor = .secondaryLabelColor
        let stack = NSStackView(views: [header] + rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        return stack
    }

    private func row(_ views: NSView...) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .horizontal
        stack.alignment = .firstBaseline
        stack.spacing = 8
        return stack
    }

    private func label(_ text: String) -> NSTextField { NSTextField(labelWithString: text) }

    private func note(_ text: String) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: text)
        field.font = .systemFont(ofSize: 11)
        field.textColor = .secondaryLabelColor
        field.preferredMaxLayoutWidth = 480
        return field
    }

    // MARK: - Values

    private func apply(_ s: Settings) {
        secondsField.stringValue = String(Int(s.secondsPerPhoto))
        fadeField.stringValue = String(format: "%g", s.fadeSeconds)
        orderPopup.selectItem(at: Self.orderTitles.firstIndex { $0.1 == s.order } ?? 0)
        windowField.stringValue = String(s.noRepeatWindow)
        showDateCheck.state = s.showDate ? .on : .off
        stylePopup.selectItem(at: Self.styleTitles.firstIndex { $0.1 == s.dateStyle } ?? 0)
        sizeField.stringValue = String(s.captionSize)
        scheduleCheck.state = s.scheduleEnabled ? .on : .off
        startField.stringValue = s.startTime
        endField.stringValue = s.endTime
        displayOffCheck.state = s.displayOffOutsideHours ? .on : .off
        loginCheck.state = LoginItem.isEnabled ? .on : .off
    }

    /// Reads every control into a new settings value, then saves and reports it.
    @objc private func controlChanged() {
        var s = settings
        s.secondsPerPhoto = Double(secondsField.stringValue) ?? s.secondsPerPhoto
        s.fadeSeconds = Double(fadeField.stringValue) ?? s.fadeSeconds
        s.order = Self.orderTitles[max(0, orderPopup.indexOfSelectedItem)].1
        s.noRepeatWindow = Int(windowField.stringValue) ?? s.noRepeatWindow
        s.showDate = showDateCheck.state == .on
        s.dateStyle = Self.styleTitles[max(0, stylePopup.indexOfSelectedItem)].1
        s.captionSize = Int(sizeField.stringValue) ?? s.captionSize
        s.scheduleEnabled = scheduleCheck.state == .on
        s.startTime = startField.stringValue
        s.endTime = endField.stringValue
        s.displayOffOutsideHours = displayOffCheck.state == .on
        s = s.sanitized
        settings = s
        apply(s)                    // show the clamped values back in the fields
        onChange?(s)
    }

    @objc private func loginChanged() {
        onLoginToggle?(loginCheck.state == .on)
    }

    @objc private func chooseFolder() { onChooseFolder?() }
    @objc private func rescan() { onRescan?() }
    @objc private func done() { window.performClose(nil) }

    /// Called by the controller when it changes the folder (the settings value keeps the new path).
    func updateFolder(_ folder: String) {
        settings.folder = folder
    }

    func windowWillClose(_ notification: Notification) {
        onChange?(settings)
        onClose?()
    }
}
