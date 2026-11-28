import CoreGraphics
import Testing
@testable import FormatEngine
@testable import Recognize

struct FormatEngineTests {
    /// A line at row `row` (0 = top), each row 0.05 tall with `spacing` between row tops.
    static func line(_ text: String, row: Double, x: Double = 0.05, spacing: Double = 0.07) -> RecognizedLine {
        let top = 0.95 - row * spacing
        return RecognizedLine(text: text, confidence: 1, boundingBox: CGRect(x: x, y: top - 0.05, width: 0.5, height: 0.05))
    }

    static let size = CGSize(width: 1000, height: 1000)

    @Test func wrappedLinesJoinIntoOneParagraph() {
        let text = RecognizedText(lines: [Self.line("Copy what you see,", row: 0), Self.line("formatted as you see it.", row: 1)])
        let document = FormatEngine().document(from: text, imageSize: Self.size)
        #expect(document.blocks == [.paragraph("Copy what you see, formatted as you see it.")])
    }

    @Test func keepLineBreaksKeepsEveryRow() {
        let text = RecognizedText(lines: [Self.line("Jane Appleseed", row: 0), Self.line("1 Apple Park Way", row: 1)])
        let document = FormatEngine(options: .init(keepLineBreaks: true)).document(from: text, imageSize: Self.size)
        #expect(document.blocks == [.paragraph("Jane Appleseed\n1 Apple Park Way")])
    }

    @Test func blankSpaceSplitsParagraphs() {
        let text = RecognizedText(lines: [Self.line("First paragraph.", row: 0), Self.line("Second paragraph.", row: 3)])
        let document = FormatEngine().document(from: text, imageSize: Self.size)
        #expect(document.blocks == [.paragraph("First paragraph."), .paragraph("Second paragraph.")])
    }

    @Test func hyphenatedWordIsMended() {
        #expect(FormatEngine.join(["a format-", "ted capture"], keepLineBreaks: false) == "a formatted capture")
        #expect(FormatEngine.join(["Wi-", "Fi"], keepLineBreaks: false) == "Wi- Fi")
    }

    @Test func linesOnOneRowReadLeftToRight() {
        let text = RecognizedText(lines: [Self.line("world", row: 0, x: 0.6), Self.line("Hello", row: 0, x: 0.05)])
        #expect(FormatEngine().document(from: text, imageSize: Self.size).blocks == [.paragraph("Hello world")])
    }

    @Test func codesComeFirst() {
        let text = RecognizedText(lines: [Self.line("Scan me", row: 0)],
                                  barcodes: [Barcode(payload: "https://example.com", kind: "QR code", boundingBox: .zero)])
        let document = FormatEngine().document(from: text, imageSize: Self.size)
        let expected: [Block] = [.barcode(kind: "QR code", payload: "https://example.com"), .paragraph("Scan me")]
        #expect(document.blocks == expected)
        #expect(document.link?.host == "example.com")
    }

    @Test func emptyCaptureHasNoBlocks() {
        let document = FormatEngine().document(from: RecognizedText(lines: []), imageSize: Self.size)
        #expect(document.kind == .empty)
    }

    @Test func renderersHandleEveryBlock() {
        let document = CaptureDocument(blocks: [
            .heading(level: 1, text: "Plan"),
            .list(ordered: false, items: ["[x] Ship", "[ ] Tell people"]),
            .table(rows: [["Name", "Price"], ["Pro, yearly", "7.99"]], hasHeader: true),
            .code(language: "swift", text: "let x = 1"),
        ], confidence: 1)
        let rendered = document.rendered()
        #expect(rendered.markdown.contains("# Plan"))
        #expect(rendered.markdown.contains("| Name | Price |"))
        #expect(rendered.markdown.contains("```swift\nlet x = 1\n```"))
        #expect(rendered.html.contains("<th>Name</th>"))
        #expect(rendered.plainText.contains("☑ Ship"))
        #expect(rendered.csv == "Name,Price\n\"Pro, yearly\",7.99")
        #expect(rendered.tsv == "Name\tPrice\nPro, yearly\t7.99")
    }
}
