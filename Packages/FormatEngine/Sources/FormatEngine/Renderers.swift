import Foundation

/// Every clipboard representation of one capture, rendered at once.
public struct RenderedDocument: Equatable, Sendable {
    public var markdown: String
    public var html: String
    public var plainText: String
    /// Tab-separated values; only when the capture has a table.
    public var tsv: String?
    /// Comma-separated values; only when the capture has a table.
    public var csv: String?
}

extension CaptureDocument {
    public func rendered() -> RenderedDocument {
        let tables = blocks.compactMap { if case let .table(rows, _) = $0 { rows } else { nil } }
        return RenderedDocument(
            markdown: MarkdownRenderer.render(self),
            html: HTMLRenderer.render(self),
            plainText: PlainTextRenderer.render(self),
            tsv: tables.isEmpty ? nil : tables.map(DelimitedRenderer.tsv).joined(separator: "\n\n"),
            csv: tables.isEmpty ? nil : tables.map(DelimitedRenderer.csv).joined(separator: "\n\n")
        )
    }
}

enum MarkdownRenderer {
    static func render(_ document: CaptureDocument) -> String {
        document.blocks.map(block).joined(separator: "\n\n")
    }

    static func block(_ block: Block) -> String {
        switch block {
        case let .heading(level, text):
            return String(repeating: "#", count: min(max(level, 1), 6)) + " " + text
        case let .paragraph(text):
            return text.replacingOccurrences(of: "\n", with: "  \n")
        case let .list(ordered, items):
            return items.enumerated().map { index, item in
                (ordered ? "\(index + 1). " : "- ") + item
            }.joined(separator: "\n")
        case let .table(rows, _):
            // Markdown tables need a header row; the first row serves either way.
            guard let header = rows.first else { return "" }
            let escape = { (cell: String) in cell.replacingOccurrences(of: "|", with: "\\|") }
            let line = { (cells: [String]) in "| " + cells.map(escape).joined(separator: " | ") + " |" }
            let separator = "| " + header.map { _ in "---" }.joined(separator: " | ") + " |"
            return ([line(header), separator] + rows.dropFirst().map(line)).joined(separator: "\n")
        case let .code(language, text):
            return "```\(language ?? "")\n\(text)\n```"
        case let .barcode(_, payload):
            return payload
        }
    }
}

enum HTMLRenderer {
    /// Without a font, apps that read HTML (Numbers, Pages, Mail) fall back to Times.
    static let bodyStyle = "font-family: 'Helvetica Neue', Helvetica, Arial, sans-serif"

    static func render(_ document: CaptureDocument) -> String {
        "<meta charset=\"utf-8\"><body style=\"\(bodyStyle)\">"
            + document.blocks.map(block).joined(separator: "\n")
            + "</body>"
    }

    static func block(_ block: Block) -> String {
        switch block {
        case let .heading(level, text):
            let tag = "h\(min(max(level, 1), 6))"
            return "<\(tag)>\(escape(text))</\(tag)>"
        case let .paragraph(text):
            return "<p>" + escape(text).replacingOccurrences(of: "\n", with: "<br>") + "</p>"
        case let .list(ordered, items):
            let tag = ordered ? "ol" : "ul"
            // A checklist shows its boxes instead of bullets.
            let style = !ordered && items.allSatisfy({ TaskItem.parse($0) != nil }) ? " style=\"list-style: none; padding-left: 0\"" : ""
            return "<\(tag)\(style)>" + items.map { "<li>\(escape(TaskItem.display($0)))</li>" }.joined() + "</\(tag)>"
        case let .table(rows, hasHeader):
            let headRows = hasHeader ? Array(rows.prefix(1)) : []
            let bodyRows = hasHeader ? Array(rows.dropFirst()) : rows
            let head = headRows.isEmpty ? "" : "<thead>" + headRows.map { "<tr>" + $0.map { "<th>\(escape($0))</th>" }.joined() + "</tr>" }.joined() + "</thead>"
            let body = "<tbody>" + bodyRows.map { "<tr>" + $0.map { "<td>\(escape($0))</td>" }.joined() + "</tr>" }.joined() + "</tbody>"
            return "<table>" + head + body + "</table>"
        case let .code(language, text):
            let attribute = language.map { " class=\"language-\(escape($0))\"" } ?? ""
            return "<pre><code\(attribute)>\(escape(text))</code></pre>"
        case let .barcode(_, payload):
            if CaptureDocument(blocks: [block], confidence: 1).link != nil {
                return "<p><a href=\"\(escape(payload))\">\(escape(payload))</a></p>"
            }
            return "<p>" + escape(payload).replacingOccurrences(of: "\n", with: "<br>") + "</p>"
        }
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

enum PlainTextRenderer {
    static func render(_ document: CaptureDocument) -> String {
        document.blocks.map { block -> String in
            switch block {
            case let .heading(_, text), let .paragraph(text):
                return text
            case let .list(ordered, items):
                return items.enumerated().map { index, item in
                    if !ordered, TaskItem.parse(item) != nil { return TaskItem.display(item) }
                    return (ordered ? "\(index + 1). " : "• ") + item
                }.joined(separator: "\n")
            case let .table(rows, _):
                return DelimitedRenderer.tsv(rows)
            case let .code(_, text), let .barcode(_, text):
                return text
            }
        }.joined(separator: "\n\n")
    }
}

enum DelimitedRenderer {
    static func tsv(_ rows: [[String]]) -> String {
        rows.map { $0.map { $0.replacingOccurrences(of: #"[\t\n]"#, with: " ", options: .regularExpression) }.joined(separator: "\t") }
            .joined(separator: "\n")
    }

    static func csv(_ rows: [[String]]) -> String {
        rows.map { row in
            row.map { cell in
                guard cell.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) else { return cell }
                return "\"" + cell.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            }.joined(separator: ",")
        }.joined(separator: "\n")
    }
}
