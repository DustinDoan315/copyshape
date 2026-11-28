import CoreGraphics

/// One line of text found by Vision.
public struct RecognizedLine: Sendable, Equatable {
    public var text: String
    public var confidence: Float
    /// Normalized (0...1) box in Vision coordinates: origin bottom-left, y up.
    public var boundingBox: CGRect

    public init(text: String, confidence: Float, boundingBox: CGRect) {
        self.text = text
        self.confidence = confidence
        self.boundingBox = boundingBox
    }
}

/// Everything recognized in one capture, in reading order.
/// The format engine (Phase 2) will turn this into a `CaptureDocument`.
public struct RecognizedText: Sendable, Equatable {
    public var lines: [RecognizedLine]
    /// QR codes and barcodes, top to bottom.
    public var barcodes: [Barcode]

    public init(lines: [RecognizedLine], barcodes: [Barcode] = []) {
        self.lines = lines
        self.barcodes = barcodes
    }

    public var isEmpty: Bool {
        barcodes.isEmpty && lines.allSatisfy { $0.text.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    public var averageConfidence: Double {
        guard !lines.isEmpty else { return 0 }
        return lines.map { Double($0.confidence) }.reduce(0, +) / Double(lines.count)
    }

    /// Spike output: rows joined by newlines, items on the same row joined by a space.
    public var plainText: String {
        ReadingOrder.rows(lines).map { $0.map(\.text).joined(separator: " ") }.joined(separator: "\n")
    }
}

/// Groups lines into visual rows (top to bottom), each row sorted left to right.
public enum ReadingOrder {
    public static func rows(_ lines: [RecognizedLine]) -> [[RecognizedLine]] {
        let sorted = lines.sorted { $0.boundingBox.midY > $1.boundingBox.midY }
        var rows: [[RecognizedLine]] = []
        for line in sorted {
            if let lastRow = rows.last, let anchor = lastRow.first, sameRow(anchor.boundingBox, line.boundingBox) {
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
            }
        }
        return rows.map { $0.sorted { $0.boundingBox.minX < $1.boundingBox.minX } }
    }

    /// Two boxes share a row when their vertical overlap is at least half the shorter box.
    static func sameRow(_ a: CGRect, _ b: CGRect) -> Bool {
        let overlap = min(a.maxY, b.maxY) - max(a.minY, b.minY)
        return overlap >= 0.5 * min(a.height, b.height)
    }
}
