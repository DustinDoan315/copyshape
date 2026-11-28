import Capture
import SwiftUI

enum HUDMessage: Equatable {
    case copied(CopiedResult)
    case noText
    case blocked
    case permissionNeeded
    case failed(String)
}

/// What the popup's buttons do.
struct HUDActions {
    var copyAs: (CopyFormat) -> Void = { _ in }
    var upgrade: () -> Void = {}
    var close: () -> Void = {}
    var hover: (Bool) -> Void = { _ in }
    var resize: (CGSize) -> Void = { _ in }
    var resizeEnded: () -> Void = {}
}

/// The result popup: a floating panel near the zone that never steals focus.
/// Drag it anywhere, resize it from the corner; it remembers both. It closes on its own
/// unless you hover, move, resize or use it, and always with Done.
@MainActor
final class ResultHUD {
    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    private var isPlacing = false
    private var stayOpen = false
    private var resizeStartFrame: CGRect?
    /// True only while the user drags the corner grip, so only real resizes are remembered.
    private var userResizing = false

    private enum Saved {
        static let origin = "popupOrigin"
        static let size = "popupSize"
    }

    /// - Parameter zone: the captured rect in global AppKit coordinates, or nil to center on the main screen.
    func show(_ message: HUDMessage, below zone: CGRect?, seconds: Double = 6,
              onCopyAs: ((CopyFormat) -> Void)? = nil, onUpgrade: (() -> Void)? = nil) {
        dismiss()
        stayOpen = false

        var actions = HUDActions()
        actions.copyAs = { [weak self] format in
            onCopyAs?(format)
            self?.keepOpen()
        }
        actions.upgrade = { [weak self] in
            onUpgrade?()
            self?.dismiss()
        }
        actions.close = { [weak self] in self?.dismiss() }
        actions.hover = { [weak self] inside in
            guard let self, !stayOpen else { return }
            if inside { dismissTask?.cancel() } else { scheduleDismiss(after: .seconds(2.5)) }
        }
        actions.resize = { [weak self] translation in self?.resize(by: translation) }
        actions.resizeEnded = { [weak self] in self?.resizeEnded() }

        let isResult: Bool
        if case .copied = message { isResult = true } else { isResult = false }

        // Measure a compact version of the content for the first size; a saved size wins.
        let measured = FirstClickHostingView(rootView: HUDView(message: message, actions: actions, measuring: true)).fittingSize
        var size = CGSize(width: min(max(measured.width, HUDLayout.minSize.width), HUDLayout.maxInitial.width),
                          height: min(max(measured.height, isResult ? HUDLayout.minSize.height : 0), HUDLayout.maxInitial.height))
        if isResult, let saved = savedSize() { size = saved }

        let host = FirstClickHostingView(rootView: HUDView(message: message, actions: actions, measuring: false))
        // The panel's size is ours (measured, saved, or dragged); don't let SwiftUI resize it to its content.
        host.sizingOptions = []
        let panel = NSPanel(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.nonactivatingPanel, .borderless, .resizable],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.minSize = isResult ? HUDLayout.minSize : CGSize(width: HUDLayout.minSize.width, height: 80)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = host

        isPlacing = true
        panel.setFrameOrigin(savedOrigin(for: size) ?? origin(for: size, below: zone))
        isPlacing = false
        panel.orderFrontRegardless()
        self.panel = panel

        // Moving or resizing means "I'm using this": remember it and stop the timer.
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: panel, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.userMovedOrResized(isResult: isResult) }
            })
        }

        scheduleDismiss(after: .seconds(seconds))
    }

    func dismiss() {
        dismissTask?.cancel()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        panel?.orderOut(nil)
        panel = nil
    }

    // MARK: Timer

    private func keepOpen() {
        stayOpen = true
        dismissTask?.cancel()
    }

    private func scheduleDismiss(after delay: Duration) {
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    // MARK: Move and resize

    private func userMovedOrResized(isResult: Bool) {
        guard !isPlacing, let panel else { return }
        keepOpen()
        UserDefaults.standard.set(NSStringFromPoint(panel.frame.origin), forKey: Saved.origin)
        if isResult, userResizing || panel.inLiveResize {
            UserDefaults.standard.set(NSStringFromSize(panel.frame.size), forKey: Saved.size)
        }
    }

    /// The corner grip: drag right/down to grow, keeping the top-left corner in place.
    private func resize(by translation: CGSize) {
        guard let panel else { return }
        userResizing = true
        let start = resizeStartFrame ?? panel.frame
        resizeStartFrame = start
        let width = max(panel.minSize.width, start.width + translation.width)
        let height = max(panel.minSize.height, start.height + translation.height)
        panel.setFrame(CGRect(x: start.minX, y: start.maxY - height, width: width, height: height), display: true)
    }

    private func resizeEnded() {
        resizeStartFrame = nil
        userResizing = false
    }

    static func resetSavedPlacement() {
        UserDefaults.standard.removeObject(forKey: Saved.origin)
        UserDefaults.standard.removeObject(forKey: Saved.size)
    }

    private func savedSize() -> CGSize? {
        guard let text = UserDefaults.standard.string(forKey: Saved.size) else { return nil }
        let size = NSSizeFromString(text)
        guard size.width >= HUDLayout.minSize.width, size.height >= HUDLayout.minSize.height else { return nil }
        // Never larger than the screen it will appear on.
        let visible = NSScreen.main?.visibleFrame.size ?? HUDLayout.maxInitial
        return CGSize(width: min(size.width, visible.width - 40), height: min(size.height, visible.height - 40))
    }

    /// The last place the user dragged the popup to, if it is still on a screen.
    private func savedOrigin(for size: CGSize) -> CGPoint? {
        guard let text = UserDefaults.standard.string(forKey: Saved.origin) else { return nil }
        let origin = NSPointFromString(text)
        let frame = CGRect(origin: origin, size: size)
        let onScreen = NSScreen.screens.contains { $0.visibleFrame.intersection(frame).width > size.width * 0.6 }
        return onScreen ? origin : nil
    }

    private func origin(for size: CGSize, below zone: CGRect?) -> CGPoint {
        let gap: CGFloat = 12
        guard let zone else {
            let frame = NSScreen.main?.visibleFrame ?? .zero
            return CGPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2)
        }
        let screen = NSScreen.screens.first { $0.frame.intersects(zone) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? zone
        var point = CGPoint(x: zone.midX - size.width / 2, y: zone.minY - gap - size.height)
        if point.y < visible.minY { point.y = zone.maxY + gap } // no room below: go above
        point.x = min(max(point.x, visible.minX + gap), visible.maxX - size.width - gap)
        point.y = min(max(point.y, visible.minY + gap), visible.maxY - size.height - gap)
        return point
    }
}

/// Lets the first click reach a button on a non-activating panel, and lets the
/// background drag the panel.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }
}

enum HUDLayout {
    static let minSize = CGSize(width: 420, height: 260)
    static let maxInitial = CGSize(width: 640, height: 520)
    static let measuringRows = 8
    static let measuringColumns = 6
    static let measuringLines = 10
    static let maxCellCharacters = 36
}

private struct HUDView: View {
    let message: HUDMessage
    let actions: HUDActions
    /// True only to measure the first size: content is capped instead of scrolling.
    let measuring: Bool

    @State private var selected: CopyFormat
    @State private var confirmation: String?

    init(message: HUDMessage, actions: HUDActions, measuring: Bool) {
        self.message = message
        self.actions = actions
        self.measuring = measuring
        if case let .copied(result) = message { _selected = State(initialValue: result.selected) } else { _selected = State(initialValue: .auto) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Capsule()
                .fill(.secondary.opacity(0.35))
                .frame(width: 36, height: 4)
                .frame(maxWidth: .infinity)
                .help("Drag to move")
            header
            if case let .copied(result) = message {
                if let notice = result.notice { noticeBanner(notice) }
                preview(result.preview)
                Divider().opacity(0.5)
                copyAsRow(result)
            }
            footer
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 16)
        .frame(maxWidth: measuring ? nil : .infinity, maxHeight: measuring ? nil : .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.regularMaterial)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.08)))
        }
        .overlay(alignment: .bottomTrailing) { if !measuring { resizeGrip } }
        .onHover(perform: actions.hover)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(LinearGradient(colors: [tint.opacity(0.85), tint], startPoint: .top, endPoint: .bottom))
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 16, weight: .semibold))
                Text(subtitle).font(.system(size: 12.5)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button(action: actions.close) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(.quaternary.opacity(0.6), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Close")
        }
    }

    private func noticeBanner(_ notice: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles").foregroundStyle(Brand.accent)
            Text(notice)
                .font(.system(size: 12.5))
                .frame(maxWidth: measuring ? 400 : .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button("Learn More") { actions.upgrade() }
                .buttonStyle(AccentButtonStyle(compact: true))
        }
        .padding(10)
        .background(Brand.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: Preview

    @ViewBuilder
    private func preview(_ preview: CopiedResult.Preview) -> some View {
        let content = Group {
            switch preview {
            case let .table(rows): tablePreview(rows)
            case let .text(text): textPreview(text)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .topLeading)

        Group {
            if measuring {
                content
            } else {
                ScrollView([.vertical, .horizontal]) { content }
                    .frame(maxHeight: .infinity)
            }
        }
        .background(Color(nsColor: .textBackgroundColor).opacity(0.55), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.secondary.opacity(0.15)))
    }

    private func tablePreview(_ allRows: [[String]]) -> some View {
        let rows = measuring ? Array(allRows.prefix(HUDLayout.measuringRows)) : allRows
        let columnCount = measuring ? min(allRows.first?.count ?? 0, HUDLayout.measuringColumns) : (allRows.first?.count ?? 0)
        return Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                GridRow {
                    ForEach(0 ..< columnCount, id: \.self) { column in
                        // Natural width (no "…" on normal cells); very long cells are shortened.
                        Text(Self.cellText(column < row.count ? row[column] : ""))
                            .font(.system(size: 13, weight: index == 0 ? .semibold : .regular))
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .background(index == 0 ? Brand.accent.opacity(0.12) : (index.isMultiple(of: 2) ? Color.secondary.opacity(0.06) : .clear))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    static func cellText(_ text: String) -> String {
        text.count > HUDLayout.maxCellCharacters ? String(text.prefix(HUDLayout.maxCellCharacters - 1)) + "…" : text
    }

    private func textPreview(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, design: .monospaced))
            .lineSpacing(3)
            .lineLimit(measuring ? HUDLayout.measuringLines : nil)
            .textSelection(.enabled)
            .frame(maxWidth: measuring ? 560 : .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Copy as + footer

    private func copyAsRow(_ result: CopiedResult) -> some View {
        HStack(spacing: 8) {
            Text("Copy as").font(.system(size: 12.5)).foregroundStyle(.secondary)
            ForEach(result.formats) { format in
                let locked = result.lockedFormats.contains(format)
                Button {
                    if locked {
                        actions.upgrade()
                        return
                    }
                    selected = format
                    actions.copyAs(format)
                    withAnimation(.easeOut(duration: 0.2)) { confirmation = "Copied as \(format.label)" }
                } label: {
                    HStack(spacing: 4) {
                        if locked { Image(systemName: "lock.fill").font(.system(size: 9)) }
                        Text(format.label)
                    }
                    .font(.system(size: 12.5, weight: selected == format ? .semibold : .regular))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .foregroundStyle(selected == format ? Color.white : Color.primary)
                    .background(selected == format ? Brand.accent : Color.secondary.opacity(0.14), in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(locked ? "In the full Copyshape app" : "Put \(format.label) on the clipboard")
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if case .copied = message {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text(confirmation ?? "Ready to paste")
                        .font(.system(size: 12.5, weight: .medium))
                        .contentTransition(.opacity)
                    Keycap("⌘V")
                }
            } else if message == .permissionNeeded {
                Button("Open Privacy & Security") {
                    NSWorkspace.shared.open(ScreenRecordingPermission.settingsURL)
                    actions.close()
                }
            }
            Spacer(minLength: 8)
            if case let .copied(result) = message, let link = result.link {
                Button("Open Link") {
                    NSWorkspace.shared.open(link)
                    actions.close()
                }
                .help(link.absoluteString)
            }
            Button("Done") { actions.close() }
                .buttonStyle(AccentButtonStyle())
        }
    }

    private var resizeGrip: some View {
        Image(systemName: "arrow.down.right.and.arrow.up.left")
            .rotationEffect(.degrees(90))
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(.secondary.opacity(0.7))
            .frame(width: 18, height: 18)
            .contentShape(Rectangle())
            .padding(4)
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { actions.resize($0.translation) }
                    .onEnded { _ in actions.resizeEnded() }
            )
            .help("Drag to resize")
    }

    // MARK: Text

    private var title: String {
        switch message {
        case let .copied(result): result.title
        case .noText: "No text found"
        case .blocked: "This app blocks screen capture"
        case .permissionNeeded: "Screen Recording is off"
        case .failed: "Capture failed"
        }
    }

    private var subtitle: String {
        switch message {
        case let .copied(result): result.detail
        case .noText: "Try a larger zone or higher contrast."
        case .blocked: "Protected content captures as black."
        case .permissionNeeded: "Copyshape needs it to read the zone you draw."
        case let .failed(reason): reason
        }
    }

    private var symbol: String {
        switch message {
        case let .copied(result): result.symbol
        case .noText: "text.magnifyingglass"
        case .blocked: "lock.fill"
        case .permissionNeeded: "exclamationmark.shield.fill"
        case .failed: "xmark.octagon.fill"
        }
    }

    private var tint: Color {
        switch message {
        case .copied: Brand.accent
        case .failed, .blocked: .red
        default: .orange
        }
    }
}

/// A filled accent button that stays blue in the popup, which never becomes the focused
/// window (system prominent buttons turn grey there).
struct AccentButtonStyle: ButtonStyle {
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 12 : 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 12 : 18)
            .padding(.vertical, compact ? 4 : 6)
            .frame(minWidth: compact ? nil : 80)
            .background(Brand.accent.opacity(configuration.isPressed ? 0.75 : 1), in: Capsule())
            .contentShape(Capsule())
    }
}

/// A small keyboard key, e.g. ⌘V.
struct Keycap: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5).fill(.quaternary))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.secondary.opacity(0.3)))
    }
}
