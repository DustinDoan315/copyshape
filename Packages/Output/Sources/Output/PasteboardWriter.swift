import AppKit

/// What goes on the clipboard for one capture. Each destination app takes the
/// richest type it reads: Sheets and Notes take HTML (real table cells, bullets),
/// Numbers and Excel take tab-separated values, editors and terminals take `text`.
public struct ClipboardContent: Equatable, Sendable {
    /// `public.utf8-plain-text`. Markdown in Auto mode, so editors keep the structure.
    public var text: String
    public var html: String?
    /// Tab-separated values (`public.utf8-tab-separated-values-text`), for tables.
    public var tabular: String?

    public init(text: String, html: String? = nil, tabular: String? = nil) {
        self.text = text
        self.html = html
        self.tabular = tabular
    }
}

@MainActor
public struct PasteboardWriter {
    public let pasteboard: NSPasteboard

    public init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
    }

    /// Replaces the clipboard with one item carrying every representation.
    @discardableResult
    public func write(_ content: ClipboardContent) -> Bool {
        let item = NSPasteboardItem()
        item.setString(content.text, forType: .string)
        if let html = content.html { item.setString(html, forType: .html) }
        if let tabular = content.tabular { item.setString(tabular, forType: .tabularText) }
        pasteboard.clearContents()
        return pasteboard.writeObjects([item])
    }

    @discardableResult
    public func writePlainText(_ text: String) -> Bool {
        write(ClipboardContent(text: text))
    }
}
