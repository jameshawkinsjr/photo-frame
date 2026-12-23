import AppKit
import QuartzCore

/// Receives the keys and clicks the slideshow view passes on.
protocol SlideshowInput: AnyObject {
    /// Returns true when the key was used.
    func handleKey(_ event: NSEvent) -> Bool
    func slideshowClicked()
}

/// Borderless, black, above the menu bar, and able to take the keyboard.
final class SlideshowWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Everything on screen is a Core Animation layer, so the cross-fade is done by the GPU.
final class SlideshowView: NSView {
    weak var input: SlideshowInput?

    private let imageLayer = CALayer()
    private let scrimLayer = CAGradientLayer()
    private let captionLayer = CATextLayer()
    private let statusLayer = CATextLayer()
    private let hintLayer = CATextLayer()

    private var captionSize: CGFloat = 22
    private var fadeSeconds: Double = 1
    private var captionText = ""
    private var hintText = ""

    private static let margin: CGFloat = 28

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor

        imageLayer.contentsGravity = .resizeAspect
        imageLayer.minificationFilter = .trilinear
        imageLayer.magnificationFilter = .linear
        imageLayer.backgroundColor = NSColor.black.cgColor
        layer?.addSublayer(imageLayer)

        // A soft dark fade along the bottom edge, so a date on sky or snow stays readable.
        scrimLayer.colors = [NSColor.black.withAlphaComponent(0).cgColor, NSColor.black.withAlphaComponent(0.62).cgColor]
        scrimLayer.locations = [0, 1]
        scrimLayer.startPoint = CGPoint(x: 0.5, y: 1)
        scrimLayer.endPoint = CGPoint(x: 0.5, y: 0)
        scrimLayer.opacity = 0
        scrimLayer.zPosition = 5
        layer?.addSublayer(scrimLayer)

        for (text, alignment, zPosition) in [(captionLayer, CATextLayerAlignmentMode.right, CGFloat(10)),
                                             (statusLayer, .center, 20),
                                             (hintLayer, .left, 20)] {
            style(text, alignment: alignment)
            text.zPosition = zPosition
            layer?.addSublayer(text)
        }
        statusLayer.opacity = 0
        hintLayer.opacity = 0
        layoutLayers()
    }

    required init?(coder: NSCoder) {
        fatalError("SlideshowView is built in code")
    }

    private func style(_ text: CATextLayer, alignment: CATextLayerAlignmentMode) {
        text.alignmentMode = alignment
        text.foregroundColor = NSColor(white: 1, alpha: 0.92).cgColor
        text.font = Self.fontName as CFTypeRef
        text.fontSize = captionSize
        text.shadowColor = NSColor.black.cgColor
        text.shadowOpacity = 0.85
        text.shadowRadius = 5
        text.shadowOffset = CGSize(width: 0, height: -1)
        text.truncationMode = .end
        text.string = ""
    }

    private static var fontName: String {
        ["HelveticaNeue-Medium", "HelveticaNeue", "Helvetica-Bold", "Helvetica"].first { NSFont(name: $0, size: 12) != nil } ?? "Helvetica"
    }

    override var isOpaque: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        layoutLayers()
    }

    /// Places every layer for the current size. Called on resize and when the caption size changes.
    func layoutLayers() {
        let width = bounds.width, height = bounds.height
        let scale = window?.backingScaleFactor ?? 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        imageLayer.frame = bounds
        imageLayer.contentsScale = scale
        scrimLayer.frame = CGRect(x: 0, y: 0, width: width, height: max(110, captionSize * 3.4))

        let captionHeight = captionSize * 1.7
        captionLayer.contentsScale = scale
        captionLayer.fontSize = captionSize
        captionLayer.frame = CGRect(x: Self.margin, y: Self.margin, width: max(10, width - 2 * Self.margin), height: captionHeight)

        let statusSize = max(18, min(40, height * 0.030))
        statusLayer.contentsScale = scale
        statusLayer.fontSize = statusSize
        statusLayer.frame = CGRect(x: width * 0.1, y: (height - statusSize * 4) / 2, width: width * 0.8, height: statusSize * 4)

        let hintSize = max(13, min(20, height * 0.016))
        hintLayer.contentsScale = scale
        hintLayer.fontSize = hintSize
        hintLayer.frame = CGRect(x: Self.margin, y: Self.margin, width: max(10, width - 2 * Self.margin), height: hintSize * 1.8)

        CATransaction.commit()
    }

    func setCaptionSize(_ size: Int) {
        captionSize = CGFloat(size)
        layoutLayers()
    }

    func setFadeSeconds(_ seconds: Double) {
        fadeSeconds = max(0, seconds)
    }

    /// Cross-fades a new photo in, with its caption.
    func show(image: CGImage?, caption: String) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade(imageLayer)
        imageLayer.contents = image
        fade(captionLayer)
        captionLayer.string = caption
        CATransaction.commit()
        captionText = caption
        refreshScrim()
    }

    func setCaption(_ caption: String) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        captionLayer.string = caption
        CATransaction.commit()
        captionText = caption
        refreshScrim()
    }

    /// The big centred message. An empty string clears it.
    func setStatus(_ text: String) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        statusLayer.string = text
        statusLayer.opacity = text.isEmpty ? 0 : 1
        CATransaction.commit()
    }

    func setHint(_ text: String) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        hintLayer.string = text
        CATransaction.commit()
        hintText = text
        hintLayer.opacity = text.isEmpty ? 0 : 0.8
        refreshScrim()
    }

    func fadeHintOut() {
        hintText = ""
        CATransaction.begin()
        CATransaction.setAnimationDuration(1.2)
        hintLayer.opacity = 0
        if captionText.isEmpty { scrimLayer.opacity = 0 }
        CATransaction.commit()
    }

    /// Black, with nothing on it (outside the hours).
    func blank() {
        setStatus("")
        setHint("")
        show(image: nil, caption: "")
    }

    private func fade(_ layer: CALayer) {
        guard fadeSeconds > 0.01 else { return }
        let transition = CATransition()
        transition.type = .fade
        transition.duration = fadeSeconds
        layer.add(transition, forKey: "contents")
    }

    private func refreshScrim() {
        let wanted: Float = (captionText.isEmpty && hintText.isEmpty) ? 0 : 1
        CATransaction.begin()
        CATransaction.setAnimationDuration(max(0.35, fadeSeconds))
        scrimLayer.opacity = wanted
        CATransaction.commit()
    }

    override func keyDown(with event: NSEvent) {
        if input?.handleKey(event) == true { return }
        super.keyDown(with: event)
    }

    override func mouseDown(with event: NSEvent) {
        NSCursor.unhide()
        input?.slideshowClicked()
    }
}
