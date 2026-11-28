import Foundation

/// One structural block of a capture. Inline styling (bold, links) comes later;
/// for now text is plain `String`.
public enum Block: Equatable, Sendable {
    case heading(level: Int, text: String)
    /// May contain "\n" for hard line breaks the layout clearly asked for.
    case paragraph(String)
    case list(ordered: Bool, items: [String])
    case table(rows: [[String]], hasHeader: Bool)
    case code(language: String?, text: String)
    /// What a QR code or barcode says. `kind` is "QR code", "EAN-13"…
    case barcode(kind: String, payload: String)

    var kind: CaptureDocument.Kind {
        switch self {
        case .heading, .paragraph: .text
        case .list: .list
        case .table: .table
        case .code: .code
        case .barcode: .barcode
        }
    }
}

/// The shared intermediate model: every renderer works from this.
public struct CaptureDocument: Equatable, Sendable {
    public var blocks: [Block]
    /// Average OCR confidence (0...1); later drives the local-vs-cloud decision.
    public var confidence: Double

    public init(blocks: [Block], confidence: Double) {
        self.blocks = blocks
        self.confidence = confidence
    }

    public enum Kind: String, Sendable {
        case empty, text, list, table, code, barcode, mixed
    }

    public var kind: Kind {
        let kinds = Set(blocks.map(\.kind))
        if kinds.isEmpty { return .empty }
        return kinds.count == 1 ? kinds.first! : .mixed
    }

    /// Short human summary for the result popup, e.g. "3 columns × 4 rows".
    public var summary: String {
        switch kind {
        case .empty:
            return "Nothing recognized"
        case .table:
            let tables = blocks.compactMap { if case let .table(rows, _) = $0 { rows } else { nil } }
            if tables.count == 1, let rows = tables.first {
                return "\(rows.first?.count ?? 0) columns × \(rows.count) rows"
            }
            return "\(tables.count) tables"
        case .list:
            let count = blocks.reduce(0) { if case let .list(_, items) = $1 { $0 + items.count } else { $0 } }
            return "\(count) item\(count == 1 ? "" : "s")"
        case .code:
            let lines = blocks.reduce(0) { if case let .code(_, text) = $1 { $0 + text.split(separator: "\n", omittingEmptySubsequences: false).count } else { $0 } }
            let language = blocks.lazy.compactMap { if case let .code(lang, _) = $0 { lang } else { nil } }.first
            return [language?.capitalized, "\(lines) line\(lines == 1 ? "" : "s")"].compactMap { $0 }.joined(separator: " · ")
        case .text:
            let paragraphs = blocks.filter { if case .paragraph = $0 { true } else { false } }.count
            return paragraphs <= 1 ? "1 paragraph" : "\(paragraphs) paragraphs"
        case .barcode:
            let codes = barcodes
            guard codes.count == 1, let code = codes.first else { return "\(codes.count) codes" }
            return Self.describe(code.payload, kind: code.kind)
        case .mixed:
            // A code with text around it: lead with the code, it's why the box was drawn.
            if !barcodes.isEmpty, Set(blocks.map(\.kind)).isSubset(of: [.barcode, .text]) {
                let codes = barcodes
                let lead = codes.count == 1 ? Self.describe(codes[0].payload, kind: codes[0].kind) : "\(codes.count) codes"
                return lead + " · with text"
            }
            return "\(blocks.count) blocks"
        }
    }

    /// True when the capture has structure beyond text and codes (a table, list or code block):
    /// what the free plan counts as a formatted capture.
    public var hasStructure: Bool {
        !Set(blocks.map(\.kind)).subtracting([.text, .barcode]).isEmpty
    }

    private static func barcodeTitle(_ codes: [(kind: String, payload: String)]) -> String {
        codes.count > 1 ? "Copied \(codes.count) codes" : (codes.first?.kind == "QR code" ? "Copied QR code" : "Copied barcode")
    }

    /// Every QR code and barcode in the capture.
    public var barcodes: [(kind: String, payload: String)] {
        blocks.compactMap { if case let .barcode(kind, payload) = $0 { (kind, payload) } else { nil } }
    }

    /// The web link in the capture's only QR code or barcode, if that's what it holds.
    public var link: URL? {
        guard barcodes.count == 1, let payload = barcodes.first?.payload,
              let url = URL(string: payload.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http", url.host != nil else { return nil }
        return url
    }

    /// "Link · example.com", "Wi-Fi · Home", "EAN-13 · 8934588012345".
    static func describe(_ payload: String, kind: String) -> String {
        if let url = URL(string: payload), let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http", let host = url.host {
            return "Link · " + (host.hasPrefix("www.") ? String(host.dropFirst(4)) : host)
        }
        if payload.hasPrefix("WIFI:"), let name = payload.split(separator: ";").first(where: { $0.hasPrefix("WIFI:S:") || $0.hasPrefix("S:") }) {
            return "Wi-Fi · " + name.replacingOccurrences(of: "WIFI:", with: "").dropFirst(2)
        }
        if payload.lowercased().hasPrefix("mailto:") { return "Email · " + payload.dropFirst(7).prefix(40) }
        if payload.uppercased().hasPrefix("BEGIN:VCARD") { return "\(kind) · Contact card" }
        let oneLine = payload.replacingOccurrences(of: "\n", with: " ")
        return "\(kind) · " + (oneLine.count > 40 ? oneLine.prefix(39) + "…" : oneLine)
    }

    /// Title for the result popup, e.g. "Copied as a table".
    public var title: String {
        switch kind {
        case .empty: "Nothing copied"
        case .text: "Copied as text"
        case .list: "Copied as a list"
        case .table: "Copied as a table"
        case .code: "Copied as code"
        case .barcode: Self.barcodeTitle(barcodes)
        case .mixed:
            !barcodes.isEmpty && !hasStructure ? Self.barcodeTitle(barcodes) : "Copied with formatting"
        }
    }
}
