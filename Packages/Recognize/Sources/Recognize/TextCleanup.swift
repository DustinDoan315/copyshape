import Foundation

/// Fixes systematic OCR mistakes seen on real screen captures.
public enum TextCleanup {
    /// Cyrillic and Greek letters that render identically to Latin ones.
    static let lookalikes: [Character: Character] = [
        // Cyrillic
        "А": "A", "В": "B", "С": "C", "Е": "E", "Н": "H", "І": "I", "Ј": "J", "К": "K", "М": "M",
        "О": "O", "Р": "P", "Ѕ": "S", "Т": "T", "Х": "X", "У": "Y",
        "а": "a", "с": "c", "е": "e", "і": "i", "ј": "j", "о": "o", "р": "p", "ѕ": "s", "х": "x", "у": "y",
        // Greek
        "Α": "A", "Β": "B", "Ε": "E", "Ζ": "Z", "Η": "H", "Ι": "I", "Κ": "K", "Μ": "M", "Ν": "N",
        "Ο": "O", "Ρ": "P", "Τ": "T", "Υ": "Y", "Χ": "X", "ο": "o",
    ]

    private static func isCyrillicOrGreek(_ c: Character) -> Bool {
        c.unicodeScalars.contains { (0x0370 ... 0x03FF).contains($0.value) || (0x0400 ... 0x04FF).contains($0.value) }
    }

    private static func isLatinLetter(_ c: Character) -> Bool {
        c.isLetter && c.unicodeScalars.allSatisfy { $0.value < 0x0250 }
    }

    /// Cleans every line of one capture. Look-alike letters are only rewritten when the
    /// capture has no genuine Cyrillic or Greek text, so Russian or Greek captures stay intact.
    public static func clean(_ lines: [RecognizedLine]) -> [RecognizedLine] {
        let lines = dropLowConfidenceOutliers(lines.filter { !isIconNoise($0) })
        let allText = lines.map(\.text).joined()
        let hasGenuineCyrillicOrGreek = allText.contains { isCyrillicOrGreek($0) && lookalikes[$0] == nil }
        let hasLatin = allText.contains(where: isLatinLetter)
        let fixScript = hasLatin && !hasGenuineCyrillicOrGreek

        return lines.map { line in
            var line = line
            if fixScript { line.text = String(line.text.map { lookalikes[$0] ?? $0 }) }
            line.text = fixCapitalIForL(line.text)
            return line
        }
    }

    /// Toolbar icons read as text ("• O Ar O Ц"): low confidence and made of 1–2 character fragments.
    /// Real low-confidence text ("Cmd+Z" at 0.3) has longer tokens and is kept.
    static func isIconNoise(_ line: RecognizedLine) -> Bool {
        guard line.confidence < 0.5 else { return false }
        let tokens = line.text.split(separator: " ")
        guard !tokens.isEmpty else { return true }
        let averageLength = Double(tokens.map(\.count).reduce(0, +)) / Double(tokens.count)
        return averageLength < 2.5
    }

    /// In a clean capture (nearly every line read with high confidence), a line Vision
    /// was unsure about is almost always an icon or UI chrome caught by the box ("=OYOYAarD").
    static func dropLowConfidenceOutliers(_ lines: [RecognizedLine]) -> [RecognizedLine] {
        guard lines.count >= 3 else { return lines }
        let confident = lines.filter { $0.confidence >= 0.9 }.count
        guard Double(confident) / Double(lines.count) >= 0.75 else { return lines }
        return lines.filter { $0.confidence >= 0.5 }
    }

    private static let capitalIAfterLowercase = try! NSRegularExpression(pattern: #"(?<=[a-z])I(?![A-Za-z])"#)

    /// "CtrI+C" → "Ctrl+C": a capital I right after a lowercase letter and before a
    /// non-letter is almost always a lowercase l.
    static func fixCapitalIForL(_ text: String) -> String {
        capitalIAfterLowercase.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "l")
    }
}
