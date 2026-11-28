import AppKit

/// Full-screen dimmed overlay on every display. The user drags a rect; Esc cancels.
@MainActor
public final class ZoneOverlay {
    private var windows: [NSWindow] = []
    private var completion: ((CGRect?) -> Void)?

    public init() {}

    /// Returns the drawn rect in global AppKit coordinates, or nil if the user cancelled.
    public func selectZone() async -> CGRect? {
        await withCheckedContinuation { continuation in
            start { continuation.resume(returning: $0) }
        }
    }

    private func start(completion: @escaping (CGRect?) -> Void) {
        if self.completion != nil { finish(nil) }
        self.completion = completion

        for screen in NSScreen.screens {
            let screenFrame = screen.frame
            let window = OverlayWindow(frame: screenFrame)
            let view = ZoneSelectionView(frame: CGRect(origin: .zero, size: screenFrame.size))
            view.onFinish = { [weak self] localRect in
                self?.finish(localRect?.offsetBy(dx: screenFrame.minX, dy: screenFrame.minY))
            }
            view.onSnap = { [weak self] in self?.snapToWindowUnderPointer() }
            window.contentView = view
            window.orderFrontRegardless()
            windows.append(window)
        }

        NSApp.activate(ignoringOtherApps: true)
        // Key window = the screen under the mouse, so Esc works there.
        let mouse = NSEvent.mouseLocation
        let keyWindow = windows.first { $0.frame.contains(mouse) } ?? windows.first
        if let keyWindow {
            keyWindow.makeKey()
            keyWindow.makeFirstResponder(keyWindow.contentView)
        }
        NSCursor.crosshair.push()
    }

    /// Space: capture the whole window under the pointer (other apps' normal windows only).
    private func snapToWindowUnderPointer() {
        let primaryHeight = CGDisplayBounds(CGMainDisplayID()).height
        let pointer = ZoneGeometry.quartzRect(
            fromAppKit: CGRect(origin: NSEvent.mouseLocation, size: .zero),
            primaryDisplayHeight: primaryHeight
        ).origin
        let ownPID = Int(ProcessInfo.processInfo.processIdentifier)
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let frames: [CGRect] = info.compactMap { window in
            guard (window[kCGWindowLayer as String] as? Int) == 0,
                  (window[kCGWindowOwnerPID as String] as? Int) != ownPID,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds),
                  frame.width > 40, frame.height > 40 else { return nil }
            return frame
        }
        guard let window = ZoneGeometry.frontWindow(containing: pointer, windowFrames: frames) else {
            NSSound.beep()
            return
        }
        finish(ZoneGeometry.appKitRect(fromQuartz: window, primaryDisplayHeight: primaryHeight))
    }

    private func finish(_ rect: CGRect?) {
        NSCursor.pop()
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        let completion = self.completion
        self.completion = nil
        completion?(rect)
    }
}

private final class OverlayWindow: NSWindow {
    init(frame: CGRect) {
        super.init(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        level = .screenSaver
        hasShadow = false
        ignoresMouseEvents = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    }

    override var canBecomeKey: Bool { true }
}

private final class ZoneSelectionView: NSView {
    var onFinish: ((CGRect?) -> Void)?
    var onSnap: (() -> Void)?

    private var dragStart: CGPoint?
    private var dragCurrent: CGPoint?

    private static let accent = NSColor(red: 0x1F / 255, green: 0x5F / 255, blue: 0xD1 / 255, alpha: 1)
    private static let minimumSide: CGFloat = 4

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var selection: CGRect? {
        guard let a = dragStart, let b = dragCurrent else { return nil }
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y)).integral
    }

    override func mouseDown(with event: NSEvent) {
        dragStart = convert(event.locationInWindow, from: nil)
        dragCurrent = dragStart
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        dragCurrent = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        dragCurrent = convert(event.locationInWindow, from: nil)
        guard let rect = selection, rect.width >= Self.minimumSide, rect.height >= Self.minimumSide else {
            dragStart = nil
            dragCurrent = nil
            needsDisplay = true
            return
        }
        onFinish?(rect)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc
            onFinish?(nil)
        } else if event.keyCode == 49, dragStart == nil { // Space, before dragging
            onSnap?()
        } else {
            super.keyDown(with: event)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.35).setFill()
        bounds.fill()

        if let rect = selection {
            NSColor.clear.setFill()
            rect.fill(using: .copy)

            Self.accent.setStroke()
            let border = NSBezierPath(rect: rect.insetBy(dx: -1, dy: -1))
            border.lineWidth = 2
            border.stroke()

            drawLabel("\(Int(rect.width)) × \(Int(rect.height))", centeredAt: CGPoint(x: rect.midX, y: rect.maxY + 16))
        }

        drawLabel(
            "Drag over the text you want · Release to capture · Space whole window · Esc cancel",
            centeredAt: CGPoint(x: bounds.midX, y: 48)
        )
    }

    private func drawLabel(_ text: String, centeredAt center: CGPoint) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        let string = NSAttributedString(string: text, attributes: attributes)
        let size = string.size()
        let pill = CGRect(
            x: center.x - size.width / 2 - 8,
            y: center.y - size.height / 2 - 4,
            width: size.width + 16,
            height: size.height + 8
        )
        NSColor.black.withAlphaComponent(0.7).setFill()
        NSBezierPath(roundedRect: pill, xRadius: 6, yRadius: 6).fill()
        string.draw(at: CGPoint(x: pill.minX + 8, y: pill.minY + 4))
    }
}
