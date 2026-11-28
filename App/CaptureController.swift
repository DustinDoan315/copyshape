import Capture
import FormatEngine
import OSLog
import Output
import Recognize
import SwiftUI

/// The capture pipeline: zone → ScreenCaptureKit → Vision → format engine → clipboard → HUD.
@MainActor
final class CaptureController {
    private let overlay = ZoneOverlay()
    private let grabber = ScreenGrabber()
    private let recognizer = TextRecognizer()
    private let writer = PasteboardWriter()
    private let hud = ResultHUD()
    private let log = Logger(subsystem: "Copyshape", category: "capture")

    private(set) var lastZone: CGRect?
    private var lastRendered: RenderedDocument?
    private var isBusy = false

    /// Loads Vision's models in the background at launch, so the first capture is fast.
    func warmUp() {
        Task { [recognizer, log] in
            let clock = ContinuousClock()
            let start = clock.now
            let ok = await recognizer.warmUp()
            log.notice("warmup_finished ok=\(ok) ms=\(Self.milliseconds(clock.now - start))")
        }
    }

    func captureNewZone() {
        run { [overlay] in await overlay.selectZone() }
    }

    func captureSameZone() {
        guard let zone = lastZone else { return captureNewZone() }
        run { zone }
    }

    /// Captures a known rect without the overlay (used by the debug URL hook).
    func capture(zone: CGRect) {
        log.notice("capture_requested zone=\(zone.debugDescription, privacy: .public)")
        run { zone }
    }

    /// Rewrites the clipboard with a single format ("Copy as" in the HUD).
    func copyAs(_ format: CopyFormat) {
        guard let rendered = lastRendered else { return }
        writer.write(Self.content(for: format, from: rendered))
        log.notice("copy_as format=\(format.rawValue, privacy: .public)")
    }

    static func content(for format: CopyFormat, from rendered: RenderedDocument) -> ClipboardContent {
        switch format {
        case .auto: ClipboardContent(text: rendered.markdown, html: rendered.html, tabular: rendered.tsv)
        case .markdown: ClipboardContent(text: rendered.markdown)
        case .csv: ClipboardContent(text: rendered.csv ?? rendered.plainText)
        case .plain: ClipboardContent(text: rendered.plainText)
        }
    }

    private func run(zone provideZone: @escaping @MainActor () async -> CGRect?) {
        guard !isBusy else { return }
        isBusy = true
        Task {
            defer { isBusy = false }
            log.notice("permission_preflight granted=\(ScreenRecordingPermission.isGranted)")
            guard let zone = await provideZone() else { return } // cancelled
            lastZone = zone
            await process(zone)
        }
    }

    private func process(_ zone: CGRect) async {
        let clock = ContinuousClock()
        let start = clock.now
        do {
            let image = try await grabber.capture(zone: zone)
            #if DEBUG
            Self.saveForDebugging(image)
            #endif

            switch ImageHeuristics.uniformity(of: image) {
            case .uniformDark:
                log.notice("capture_uniform dark")
                hud.show(.blocked, below: zone)
                return
            case .uniformOther:
                log.notice("capture_uniform light")
                hud.show(.noText, below: zone)
                return
            case .varied:
                break
            }

            let text = try await recognizer.recognize(image)
            guard !text.isEmpty else {
                log.notice("capture_no_text")
                hud.show(.noText, below: zone)
                return
            }

            let engine = FormatEngine(options: .init(keepLineBreaks: Preferences.keepLineBreaks))
            let document = engine.document(from: text, imageSize: CGSize(width: image.width, height: image.height))
            let rendered = document.rendered()
            lastRendered = rendered

            // Clipboard first, so a fast ⌘V never waits on the HUD.
            let format = Preferences.defaultFormat
            writer.write(Self.content(for: format, from: rendered))

            let ms = Self.milliseconds(clock.now - start)
            log.notice("capture_completed kind=\(document.kind.rawValue, privacy: .public) blocks=\(document.blocks.count) lines=\(text.lines.count) ms=\(ms) confidence=\(text.averageConfidence)")
            guard Preferences.showPopup else { return }
            let result = CopiedResult(document: document, rendered: rendered, milliseconds: ms, selected: format)
            hud.show(.copied(result), below: zone, seconds: Preferences.popupSeconds,
                     onCopyAs: { [weak self] format in self?.copyAs(format) })
        } catch CaptureError.permissionDenied {
            log.notice("capture_blocked screen_recording_not_granted")
            ScreenRecordingPermission.request()
            hud.show(.permissionNeeded, below: zone)
        } catch {
            log.error("capture_failed \(error.localizedDescription, privacy: .public)")
            hud.show(.failed(error.localizedDescription), below: zone)
        }
    }

    #if DEBUG
    /// Debug builds keep the last captured image to diagnose OCR misses.
    private static var lastImage: CGImage?
    private static func saveForDebugging(_ image: CGImage) { lastImage = image }

    /// Puts the last captured image on the clipboard as PNG (debug hook: copyshape-community-debug://lastimage).
    func copyLastImageForDebugging() {
        guard let image = Self.lastImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(png, forType: .png)
    }
    #endif

    private static func milliseconds(_ duration: Duration) -> Int {
        Int(duration.components.seconds * 1000 + duration.components.attoseconds / 1_000_000_000_000_000)
    }
}

enum CopyFormat: String, CaseIterable, Identifiable, Sendable {
    case auto, markdown, csv, plain

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: "Auto"
        case .markdown: "Markdown"
        case .csv: "CSV"
        case .plain: "Plain text"
        }
    }
}

/// What the HUD shows after a successful capture.
struct CopiedResult: Equatable {
    enum Preview: Equatable {
        case table([[String]])
        case text(String)
    }

    var title: String
    var detail: String
    var preview: Preview
    var formats: [CopyFormat]
    /// The format already on the clipboard (the user's default).
    var selected: CopyFormat
    /// Shown above the preview.
    var notice: String?
    /// Formats shown with a lock (none in this build).
    var lockedFormats: Set<CopyFormat> = []
    var symbol: String
    /// A web link from a QR code, offered as "Open Link". Never opened without a click.
    var link: URL?

    init(document: CaptureDocument, rendered: RenderedDocument, milliseconds: Int,
         selected: CopyFormat = .auto) {
        symbol = switch document.kind {
        case .table: "tablecells"
        case .list: "list.bullet"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .mixed where !document.barcodes.isEmpty && !document.hasStructure,
             .barcode: document.barcodes.allSatisfy { $0.kind == "QR code" } ? "qrcode" : "barcode"
        case .mixed: "doc.richtext"
        case .text, .empty: "text.alignleft"
        }
        link = document.link
        title = document.title
        detail = "\(document.summary) · on device · \(milliseconds) ms"
        if document.kind == .table, case let .table(rows, _) = document.blocks.first {
            preview = .table(rows)
        } else {
            // Show what the text looks like, not its markup (no ``` fences or "- " markers).
            preview = .text(rendered.plainText)
        }
        // Markdown and Plain only differ when there is structure to mark up.
        var formats: [CopyFormat] = [.auto]
        if document.kind != .text && document.kind != .barcode { formats.append(.markdown) }
        if rendered.csv != nil { formats.append(.csv) }
        formats.append(.plain)
        if !formats.contains(selected) { formats.insert(selected, at: 1) }
        self.formats = formats
        self.selected = selected
    }
}
