import CoreGraphics
import CoreText
import Foundation
import Vision

/// On-device OCR with Vision. Runs off the main actor.
public struct TextRecognizer: Sendable {
    public var usesLanguageCorrection: Bool
    /// Puts back emoji and checkboxes Vision misreads (see `IconRecovery`).
    public var recoversIcons: Bool
    /// Also reads QR codes and barcodes.
    public var readsBarcodes: Bool

    /// Language correction is off by default: on real screen captures it dropped short
    /// words ("Copy" in a table), lowered confidence, and split code ("item.price" → "item. price").
    public init(usesLanguageCorrection: Bool = false, recoversIcons: Bool = true, readsBarcodes: Bool = true) {
        self.usesLanguageCorrection = usesLanguageCorrection
        self.recoversIcons = recoversIcons
        self.readsBarcodes = readsBarcodes
    }

    @concurrent
    public func recognize(_ image: CGImage) async throws -> RecognizedText {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = usesLanguageCorrection
        request.automaticallyDetectsLanguage = true

        // QR codes and barcodes in the same pass: Vision shares the work, so it costs little.
        let barcodeRequest = VNDetectBarcodesRequest()

        let handler = VNImageRequestHandler(cgImage: image)
        try handler.perform(readsBarcodes ? [request, barcodeRequest] : [request])
        let barcodes = (barcodeRequest.results ?? []).compactMap { observation -> Barcode? in
            guard let payload = observation.payloadStringValue, !payload.isEmpty else { return nil }
            return Barcode(payload: payload, kind: Barcode.kind(of: observation.symbology), boundingBox: observation.boundingBox)
        }
        .sorted { $0.boundingBox.midY > $1.boundingBox.midY }

        let layouts = (request.results ?? []).compactMap { observation -> IconRecovery.LineLayout? in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let line = RecognizedLine(text: candidate.string, confidence: candidate.confidence, boundingBox: observation.boundingBox)
            return IconRecovery.LineLayout(line: line, words: Self.words(of: candidate, width: image.width, height: image.height))
        }
        var lines = recoversIcons ? IconRecovery.apply(layouts, to: image) : layouts.map(\.line)
        lines.removeAll { line in barcodes.contains { $0.covers(line) } }
        return RecognizedText(lines: TextCleanup.clean(lines), barcodes: barcodes)
    }

    /// Each word of a Vision line with its box. Vision gives boxes per word, not per letter.
    static func words(of candidate: VNRecognizedText, width: Int, height: Int) -> [IconRecovery.Word] {
        let text = candidate.string
        var words: [IconRecovery.Word] = []
        var start = text.startIndex
        while start < text.endIndex {
            guard let wordStart = text[start...].firstIndex(where: { !$0.isWhitespace }) else { break }
            let wordEnd = text[wordStart...].firstIndex(where: \.isWhitespace) ?? text.endIndex
            if let box = try? candidate.boundingBox(for: wordStart ..< wordEnd)?.boundingBox {
                words.append(IconRecovery.Word(text: String(text[wordStart ..< wordEnd]), rect: IconRecovery.pixelRect(box, width, height)))
            } else {
                words.append(IconRecovery.Word(text: String(text[wordStart ..< wordEnd]), rect: PixelRect(minX: 0, minY: 0, maxX: 0, maxY: 0)))
            }
            start = wordEnd
        }
        return words
    }

    /// Runs one recognition on a tiny rendered image so Vision loads its models
    /// before the user's first capture. The first run after launch costs seconds
    /// (tens of seconds the very first time on a machine); later runs take ~150 ms.
    /// Uses a real word, not a blank image, so the recognition model loads too.
    /// Returns false if the warm-up image could not be made or Vision failed.
    @concurrent
    @discardableResult
    public func warmUp() async -> Bool {
        guard let image = Self.warmUpImage() else { return false }
        do {
            return try await recognize(image).isEmpty == false
        } catch {
            return false
        }
    }

    static func warmUpImage() -> CGImage? {
        guard let context = CGContext(
            data: nil, width: 240, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 240, height: 64))
        let font = CTFontCreateWithName("Helvetica" as CFString, 32, nil)
        let text = NSAttributedString(string: "Copyshape", attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1),
        ])
        context.textPosition = CGPoint(x: 16, y: 20)
        CTLineDraw(CTLineCreateWithAttributedString(text), context)
        return context.makeImage()
    }
}
