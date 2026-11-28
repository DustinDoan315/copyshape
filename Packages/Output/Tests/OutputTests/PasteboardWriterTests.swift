import AppKit
import Testing
@testable import Output

@MainActor
struct PasteboardWriterTests {
    /// A private pasteboard so tests never touch the user's clipboard.
    private func makePasteboard() -> NSPasteboard {
        NSPasteboard(name: NSPasteboard.Name("copyshape.tests.\(UUID().uuidString)"))
    }

    @Test func writesPlainTextAndReplacesOldContents() {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString("<b>old</b>", forType: .html)

        let writer = PasteboardWriter(pasteboard: pasteboard)
        #expect(writer.writePlainText("Copy ⌘C\nPaste ⌘V"))
        #expect(pasteboard.string(forType: .string) == "Copy ⌘C\nPaste ⌘V")
        #expect(pasteboard.data(forType: .html) == nil)
    }

    @Test func writesAllRepresentationsOnOneItem() {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }

        let content = ClipboardContent(
            text: "| A | B |\n| --- | --- |\n| 1 | 2 |",
            html: "<table><tr><td>1</td><td>2</td></tr></table>",
            tabular: "A\tB\n1\t2"
        )
        #expect(PasteboardWriter(pasteboard: pasteboard).write(content))

        #expect(pasteboard.pasteboardItems?.count == 1)
        #expect(pasteboard.string(forType: .string) == content.text)
        #expect(pasteboard.string(forType: .html) == content.html)
        #expect(pasteboard.string(forType: .tabularText) == content.tabular)
    }
}
