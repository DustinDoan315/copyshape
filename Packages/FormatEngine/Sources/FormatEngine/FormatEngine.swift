import CoreGraphics
import Foundation
import Recognize

/// Turns recognized lines into a `CaptureDocument`.
///
/// This is the open-source formatter: it keeps reading order, splits paragraphs at
/// blank space, and puts QR codes and barcodes first. It returns only `.paragraph`
/// and `.barcode` blocks. The renderers in this package already handle tables, lists,
/// headings and code, so a formatter that detects them can plug in behind the same API.
public struct FormatEngine: Sendable {
    public struct Options: Sendable, Equatable {
        /// Keep every line break as seen on screen instead of joining wrapped lines into paragraphs.
        public var keepLineBreaks: Bool

        public init(keepLineBreaks: Bool = false) {
            self.keepLineBreaks = keepLineBreaks
        }
    }

    public var options: Options

    public init(options: Options = Options()) {
        self.options = options
    }

    /// - Parameter imageSize: the captured image size in pixels. Unused here (boxes from
    ///   Vision are normalized), kept so formatters that measure layout share this signature.
    public func document(from recognized: RecognizedText, imageSize: CGSize) -> CaptureDocument {
        // What the codes say comes first: it's usually why the box was drawn around them.
        let codes = recognized.barcodes.map { Block.barcode(kind: $0.kind, payload: $0.payload) }
        let rows = ReadingOrder.rows(recognized.lines.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty })
        guard !rows.isEmpty else { return CaptureDocument(blocks: codes, confidence: codes.isEmpty ? 0 : 1) }

        let paragraphs = Self.paragraphs(rows).map { group in
            Block.paragraph(Self.join(group.map(Self.text(of:)), keepLineBreaks: options.keepLineBreaks))
        }
        return CaptureDocument(blocks: codes + paragraphs, confidence: recognized.averageConfidence)
    }

    /// The row's text, left to right.
    static func text(of row: [RecognizedLine]) -> String {
        row.map { $0.text.trimmingCharacters(in: .whitespaces) }.joined(separator: " ")
    }

    /// Splits rows (top to bottom) into paragraphs wherever the space between two rows
    /// is clearly bigger than a line.
    static func paragraphs(_ rows: [[RecognizedLine]]) -> [[[RecognizedLine]]] {
        let heights = rows.compactMap { $0.map(\.boundingBox.height).max() }.sorted()
        let lineHeight = heights.isEmpty ? 0 : heights[heights.count / 2]

        var groups: [[[RecognizedLine]]] = [[rows[0]]]
        for (upper, lower) in zip(rows, rows.dropFirst()) {
            // Vision boxes: origin bottom-left, y up. The gap is the upper row's bottom minus the lower row's top.
            let gap = (upper.map(\.boundingBox.minY).min() ?? 0) - (lower.map(\.boundingBox.maxY).max() ?? 0)
            if gap > 0.8 * lineHeight {
                groups.append([lower])
            } else {
                groups[groups.count - 1].append(lower)
            }
        }
        return groups
    }

    /// Joins the rows of one paragraph. A word broken with a hyphen at the end of a row is mended.
    static func join(_ rows: [String], keepLineBreaks: Bool) -> String {
        guard var text = rows.first else { return "" }
        for row in rows.dropFirst() {
            if keepLineBreaks {
                text += "\n" + row
            } else if text.hasSuffix("-"), let first = row.first, first.isLowercase {
                text = String(text.dropLast()) + row
            } else {
                text += " " + row
            }
        }
        return text
    }
}

/// A to-do item is a list item whose text starts with "[ ] " or "[x] ", as in Markdown.
enum TaskItem {
    static func parse(_ item: String) -> (checked: Bool, text: String)? {
        if item.hasPrefix("[ ] ") { return (false, String(item.dropFirst(4))) }
        if item.hasPrefix("[x] ") { return (true, String(item.dropFirst(4))) }
        return nil
    }

    /// ☐ / ☑ for apps that don't read Markdown.
    static func display(_ item: String) -> String {
        guard let task = parse(item) else { return item }
        return (task.checked ? "☑ " : "☐ ") + task.text
    }
}
