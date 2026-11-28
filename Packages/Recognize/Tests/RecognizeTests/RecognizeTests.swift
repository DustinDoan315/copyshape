import CoreGraphics
import CoreText
import Foundation
import Testing
@testable import Recognize

struct ReadingOrderTests {
    private func line(_ text: String, x: CGFloat, y: CGFloat, h: CGFloat = 0.05) -> RecognizedLine {
        RecognizedLine(text: text, confidence: 1, boundingBox: CGRect(x: x, y: y, width: 0.2, height: h))
    }

    @Test func ordersTopToBottomThenLeftToRight() {
        let text = RecognizedText(lines: [
            line("Paste", x: 0.1, y: 0.50),
            line("⌘V", x: 0.5, y: 0.51),
            line("Copy", x: 0.1, y: 0.80),
            line("⌘C", x: 0.5, y: 0.79),
        ])
        #expect(text.plainText == "Copy ⌘C\nPaste ⌘V")
    }

    @Test func emptyWhenOnlyWhitespace() {
        #expect(RecognizedText(lines: [line("  ", x: 0, y: 0)]).isEmpty)
        #expect(RecognizedText(lines: []).isEmpty)
    }
}

struct TextCleanupTests {
    private func lines(_ texts: String...) -> [RecognizedLine] {
        texts.map { RecognizedLine(text: $0, confidence: 1, boundingBox: .zero) }
    }

    @Test func cyrillicLookalikesBecomeLatinInLatinText() {
        let cleaned = TextCleanup.clean(lines("Сopy", "Мас", "Paste"))  // Cyrillic С, М, а, с
        #expect(cleaned.map(\.text) == ["Copy", "Mac", "Paste"])
    }

    @Test func realRussianIsLeftAlone() {
        let cleaned = TextCleanup.clean(lines("Привет мир", "Сок"))
        #expect(cleaned.map(\.text) == ["Привет мир", "Сок"])
    }

    @Test func iconNoiseIsDroppedButLowConfidenceWordsStay() {
        let input = [
            RecognizedLine(text: "• O Ar O Ц", confidence: 0.3, boundingBox: .zero),
            RecognizedLine(text: "Cmd+Z", confidence: 0.3, boundingBox: .zero),
            RecognizedLine(text: "Сopy", confidence: 1, boundingBox: .zero),
        ]
        // The noise line's genuine Cyrillic "Ц" must not block fixing "Сopy".
        #expect(TextCleanup.clean(input).map(\.text) == ["Cmd+Z", "Copy"])
    }

    @Test func lowConfidenceOutlierInCleanCaptureIsDropped() {
        let line = { (text: String, confidence: Float) in RecognizedLine(text: text, confidence: confidence, boundingBox: .zero) }
        let clean = [line("=OYOYAarD", 0.3), line("def total(items):", 1), line("result = 0", 1), line("return result", 1)]
        #expect(TextCleanup.clean(clean).map(\.text) == ["def total(items):", "result = 0", "return result"])
        // A blurry capture where Vision is unsure about most lines keeps everything.
        let blurry = [line("Invoice 4821", 0.3), line("Total 129.50", 0.5), line("Due Friday", 1)]
        #expect(TextCleanup.clean(blurry).count == 3)
    }

    @Test func capitalIAfterLowercaseBecomesL() {
        #expect(TextCleanup.fixCapitalIForL("CtrI+C") == "Ctrl+C")
        #expect(TextCleanup.fixCapitalIForL("I think AI is fine") == "I think AI is fine")
        #expect(TextCleanup.fixCapitalIForL("parseInt getID") == "parseInt getID")
    }
}

struct ImageHeuristicsTests {
    @Test func flatBlackIsUniformDark() throws {
        let image = try #require(TestImages.solid(gray: 0))
        #expect(ImageHeuristics.uniformity(of: image) == .uniformDark)
    }

    @Test func flatWhiteIsUniformOther() throws {
        let image = try #require(TestImages.solid(gray: 1))
        #expect(ImageHeuristics.uniformity(of: image) == .uniformOther)
    }

    @Test func textIsVaried() throws {
        let image = try #require(TestImages.text("Hello Copyshape"))
        #expect(ImageHeuristics.uniformity(of: image) == .varied)
    }
}

struct TextRecognizerTests {
    @Test func readsRenderedText() async throws {
        let image = try #require(TestImages.text("Hello Copyshape"))
        let result = try await TextRecognizer().recognize(image)
        #expect(!result.isEmpty)
        #expect(result.plainText.localizedCaseInsensitiveContains("Copyshape"))
    }

    @Test func warmUpRecognizesItsOwnImage() async {
        #expect(await TextRecognizer().warmUp())
    }
}

enum TestImages {
    static func context(width: Int = 800, height: Int = 160) -> CGContext? {
        CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    }

    static func solid(gray: CGFloat) -> CGImage? {
        guard let ctx = context() else { return nil }
        ctx.setFillColor(CGColor(gray: gray, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height))
        return ctx.makeImage()
    }

    static func text(_ string: String) -> CGImage? {
        guard let ctx = context() else { return nil }
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height))
        let font = CTFontCreateWithName("Helvetica" as CFString, 56, nil)
        let attributed = NSAttributedString(string: string, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1),
        ])
        let line = CTLineCreateWithAttributedString(attributed)
        ctx.textPosition = CGPoint(x: 40, y: 60)
        CTLineDraw(line, ctx)
        return ctx.makeImage()
    }
}
