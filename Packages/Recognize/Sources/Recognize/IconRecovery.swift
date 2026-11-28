import CoreGraphics
import Foundation

/// Vision reads text only. An emoji or a checkbox comes back as a stray character it is
/// fully confident about ("✅ Ship" → "• Ship", "💡 Idea" → "0 Idea", "🐛" → "%"), or it
/// disappears. This looks at the pixels of each text row, finds those shapes, and puts
/// the right character back: the emoji itself, or ☐ / ☑ for checkboxes.
enum IconRecovery {
    /// One word of a Vision line and where it is, in pixels (top-left origin).
    struct Word: Equatable {
        var text: String
        var rect: PixelRect
    }

    /// A Vision line split into words, before cleanup.
    struct LineLayout {
        var line: RecognizedLine
        var words: [Word]
    }

    /// A pixel is "ink" when it differs from the background by more than this (0...255).
    static let inkThreshold = 48
    /// Emoji are saturated; text and UI chrome are mostly gray.
    static let colorfulChroma = 64
    /// Mean color difference below which a shape is taken as that emoji.
    static let emojiMatchLimit: Float = 0.11

    struct Icon: Equatable {
        var text: String
        var rect: PixelRect

        var isCheckbox: Bool { text == "☐" || text == "☑" }

        /// Same position and size as another checkbox: the next item of the same list.
        func matches(_ other: Icon) -> Bool {
            let size = Double(max(rect.height, other.rect.height))
            return abs(Double(rect.minX - other.rect.minX)) <= size / 2
                && abs(Double(rect.height - other.rect.height)) <= 0.25 * size
        }
    }

    static func apply(_ layouts: [LineLayout], to image: CGImage) -> [RecognizedLine] {
        guard !layouts.isEmpty, let buffer = PixelBuffer(image) else { return layouts.map(\.line) }
        var layouts = layouts
        let groups = rows(layouts)
        let found = groups.map { findIcons(in: $0.map { layouts[$0] }, buffer: buffer) }
        let boxes = found.flatMap { $0.filter(\.isCheckbox) }
        for (row, icons) in zip(groups, found) {
            // A capital "O" starting a line looks just like a round checkbox. Checkboxes come in
            // lists, so one only counts when another line starts with a matching shape.
            let kept = icons.filter { icon in !icon.isCheckbox || boxes.contains { $0 != icon && icon.matches($0) } }
            guard !kept.isEmpty else { continue }
            insert(kept, into: &layouts, row: row, imageWidth: buffer.width)
        }
        return layouts.map(\.line)
    }

    // MARK: Finding icons

    /// Indexes of lines that share a visual row, top to bottom.
    static func rows(_ layouts: [LineLayout]) -> [[Int]] {
        let order = layouts.indices.sorted { layouts[$0].line.boundingBox.midY > layouts[$1].line.boundingBox.midY }
        var rows: [[Int]] = []
        for index in order {
            if let anchor = rows.last?.first,
               ReadingOrder.sameRow(layouts[anchor].line.boundingBox, layouts[index].line.boundingBox) {
                rows[rows.count - 1].append(index)
            } else {
                rows.append([index])
            }
        }
        return rows
    }

    static func findIcons(in row: [LineLayout], buffer: PixelBuffer) -> [Icon] {
        let rects = row.map { pixelRect($0.line.boundingBox, buffer) }
        let heights = rects.map(\.height).sorted()
        let h = heights[heights.count / 2]
        guard h >= 8 else { return [] }
        let top = rects.map(\.minY).min()!, bottom = rects.map(\.maxY).max()!
        let left = rects.map(\.minX).min()!, right = rects.map(\.maxX).max()!
        let pad = h / 8
        let band = PixelRect(minX: left - 3 * h, minY: top - pad, maxX: right + 2 * h, maxY: bottom + pad)
            .clamped(width: buffer.width, height: buffer.height)
        guard !band.isEmpty else { return [] }
        let bg = buffer.background(in: band)

        var icons = emoji(in: band, lineHeight: h, background: bg, buffer: buffer)
        if let box = checkbox(in: band, row: row, lineHeight: h, background: bg, buffer: buffer),
           !icons.contains(where: { overlapWidth($0.rect, box.rect) > 0 }) {
            icons.append(box)
        }
        return icons.sorted { $0.rect.minX < $1.rect.minX }
    }

    /// Colorful, roughly square shapes about as tall as the text that look like an emoji.
    static func emoji(in band: PixelRect, lineHeight h: Int, background bg: PixelBuffer.RGB, buffer: PixelBuffer) -> [Icon] {
        var colorful = [Int](repeating: 0, count: band.width)
        for x in band.minX ..< band.maxX {
            var count = 0
            for y in band.minY ..< band.maxY {
                let p = buffer.pixel(x, y)
                if p.chroma > colorfulChroma, p.distance(to: bg) > inkThreshold { count += 1 }
            }
            colorful[x - band.minX] = count
        }

        // Runs of colorful columns, allowing small gaps inside one emoji (🎉's confetti).
        let minCount = max(2, h / 16), maxGap = max(2, h / 6)
        var runs: [(Int, Int)] = []
        var x = 0
        while x < colorful.count {
            guard colorful[x] >= minCount else { x += 1; continue }
            var end = x + 1, gap = 0
            while end < colorful.count, gap <= maxGap {
                if colorful[end] >= minCount { gap = 0 } else { gap += 1 }
                end += 1
            }
            runs.append((band.minX + x, band.minX + end - gap))
            x = end
        }

        var icons: [Icon] = []
        for (start, end) in runs {
            // Grow over the emoji's non-colorful edges (outlines, white highlights), but not into a word.
            var minX = start, maxX = end
            while minX > band.minX, start - minX < h / 4, columnHasInk(minX - 1, band, bg, buffer) { minX -= 1 }
            while maxX < band.maxX, maxX - end < h / 4, columnHasInk(maxX, band, bg, buffer) { maxX += 1 }
            guard let box = inkBox(PixelRect(minX: minX, minY: band.minY, maxX: maxX, maxY: band.maxY), bg, buffer) else { continue }
            let aspect = Double(box.width) / Double(box.height)
            guard Double(box.height) >= 0.45 * Double(h), Double(box.height) <= 1.5 * Double(h),
                  aspect >= 0.55, aspect <= 1.7 else { continue }
            guard let match = EmojiCatalog.shared.bestMatch(for: box, in: buffer, background: bg),
                  match.distance <= emojiMatchLimit else { continue }
            icons.append(Icon(text: match.emoji, rect: box))
        }
        return icons
    }

    /// A checkbox at the start of the row: a closed square or circle about as tall as the
    /// text, set apart from it. Empty inside → ☐. A check mark inside, or filled with a mark
    /// cut out → ☑. Solid shapes are bullets and stay as they are.
    static func checkbox(in band: PixelRect, row: [LineLayout], lineHeight h: Int, background bg: PixelBuffer.RGB, buffer: PixelBuffer) -> Icon? {
        guard let rowMinX = row.map({ pixelRect($0.line.boundingBox, buffer).minX }).min() else { return nil }

        // First shape at the row's start, allowing hairline gaps inside it.
        // Vision may have left the checkbox out of the line, so look up to two line heights before it,
        // and never start halfway through a shape.
        var x = max(band.minX, rowMinX - 2 * h)
        while x > band.minX, columnHasInk(x, band, bg, buffer) { x -= 1 }
        while x < band.maxX, !columnHasInk(x, band, bg, buffer) { x += 1 }
        guard x < band.maxX, x <= rowMinX + h / 2 else { return nil }
        let minX = x
        var gap = 0
        while x < band.maxX, gap <= max(1, h / 12) {
            gap = columnHasInk(x, band, bg, buffer) ? 0 : gap + 1
            x += 1
        }
        let maxX = x - gap
        // Text follows after a space, not straight away like the next letter of a word
        // (which is what keeps the "O" of "Open" from passing for a checkbox).
        guard gap > max(1, h / 12) else { return nil }
        var next = maxX
        while next < band.maxX, next - maxX < h, !columnHasInk(next, band, bg, buffer) { next += 1 }
        guard Double(next - maxX) >= 0.2 * Double(h) else { return nil }

        guard let box = inkBox(PixelRect(minX: minX, minY: band.minY, maxX: maxX, maxY: band.maxY), bg, buffer) else { return nil }
        // A checkbox is about as tall as the text beside it, ascenders to descenders. Lowercase
        // letters ("a few things", "o", "e") and small second-level bullets ("○") are much shorter.
        guard let text = inkBox(PixelRect(minX: next, minY: band.minY, maxX: band.maxX, maxY: band.maxY), bg, buffer),
              Double(box.height) >= 0.8 * Double(text.height) else { return nil }
        let aspect = Double(box.width) / Double(box.height)
        guard Double(box.height) >= 0.45 * Double(h), Double(box.height) <= 1.3 * Double(h),
              aspect >= 0.75, aspect <= 1.33 else { return nil }
        // Vision reads checkboxes as "•", "v", "く" or drops them. When it reads a round letter or
        // symbol right there ("O Canada", "@ mention", "○" sub-bullets), that's what it is.
        let roundCharacters: Set<Character> = ["O", "o", "0", "Q", "D", "@", "©", "®", "○", "◯", "◦", "●", "⚪"]
        if row.flatMap(\.words).contains(where: { word in
            word.text.count == 1 && roundCharacters.contains(word.text.first!) && overlapWidth(word.rect, box) * 2 >= word.rect.width
        }) {
            return nil
        }
        // A closed outline has ink along all four sides.
        let edge = max(1, box.width / 6)
        func inkFraction(_ rect: PixelRect) -> Double {
            var ink = 0
            for y in rect.minY ..< rect.maxY {
                for x in rect.minX ..< rect.maxX where buffer.pixel(x, y).distance(to: bg) > inkThreshold { ink += 1 }
            }
            return Double(ink) / Double(max(1, rect.width * rect.height))
        }
        let sides = [
            PixelRect(minX: box.minX, minY: box.minY, maxX: box.maxX, maxY: box.minY + edge),
            PixelRect(minX: box.minX, minY: box.maxY - edge, maxX: box.maxX, maxY: box.maxY),
            PixelRect(minX: box.minX, minY: box.minY, maxX: box.minX + edge, maxY: box.maxY),
            PixelRect(minX: box.maxX - edge, minY: box.minY, maxX: box.maxX, maxY: box.maxY),
        ]
        guard sides.allSatisfy({ inkFraction($0) >= 0.25 }) else { return nil }

        // The outline's own color, then what the middle is made of.
        var outline: [PixelBuffer.RGB] = []
        for y in box.minY ..< box.maxY {
            for x in [box.minX + edge / 2, box.maxX - 1 - edge / 2] {
                let p = buffer.pixel(x, y)
                if p.distance(to: bg) > inkThreshold { outline.append(p) }
            }
        }
        var counts: [Int: Int] = [:]
        for p in outline { counts[(p.r >> 4) << 8 | (p.g >> 4) << 4 | p.b >> 4, default: 0] += 1 }
        guard let key = counts.max(by: { $0.value < $1.value })?.key else { return nil }
        let fill = PixelBuffer.RGB(r: (key >> 8 & 15) << 4 | 8, g: (key >> 4 & 15) << 4 | 8, b: (key & 15) << 4 | 8)
        let inner = PixelRect(minX: box.minX + box.width / 4, minY: box.minY + box.height / 4,
                              maxX: box.maxX - box.width / 4, maxY: box.maxY - box.height / 4)
        var background = 0, filled = 0, total = 0
        for y in inner.minY ..< inner.maxY {
            for x in inner.minX ..< inner.maxX {
                let p = buffer.pixel(x, y)
                total += 1
                if p.distance(to: bg) <= inkThreshold { background += 1 } else if p.distance(to: fill) <= inkThreshold { filled += 1 }
            }
        }
        guard total > 0 else { return nil }
        let fillFraction = Double(filled) / Double(total)
        let markFraction = 1 - Double(background) / Double(total)
        if fillFraction > 0.5 { return 1 - fillFraction >= 0.06 ? Icon(text: "☑", rect: box) : nil }
        if markFraction < 0.06 { return Icon(text: "☐", rect: box) }
        return markFraction <= 0.6 ? Icon(text: "☑", rect: box) : nil
    }

    /// One-character words Vision makes out of icons: "•", "*", "!", "&", "%", "0", "v", "く".
    /// Real one-letter words ("a", "I") and digits stay.
    static func isStrayMarker(_ text: String) -> Bool {
        guard text.count == 1, let c = text.first else { return false }
        if "aAI".contains(c) { return false }
        if c.isNumber { return c == "0" }
        return true
    }

    /// A word with no letters or digits ("%", ",", "•") is a misread icon or junk.
    static func hasNoText(_ text: String) -> Bool {
        !text.contains { $0.isLetter || $0.isNumber }
    }

    private static func columnHasInk(_ x: Int, _ band: PixelRect, _ bg: PixelBuffer.RGB, _ buffer: PixelBuffer) -> Bool {
        for y in band.minY ..< band.maxY where buffer.pixel(x, y).distance(to: bg) > inkThreshold { return true }
        return false
    }

    private static func inkBox(_ rect: PixelRect, _ bg: PixelBuffer.RGB, _ buffer: PixelBuffer) -> PixelRect? {
        var box = PixelRect(minX: rect.maxX, minY: rect.maxY, maxX: rect.minX, maxY: rect.minY)
        for y in rect.minY ..< rect.maxY {
            for x in rect.minX ..< rect.maxX where buffer.pixel(x, y).distance(to: bg) > inkThreshold {
                box.minX = min(box.minX, x); box.maxX = max(box.maxX, x + 1)
                box.minY = min(box.minY, y); box.maxY = max(box.maxY, y + 1)
            }
        }
        guard !box.isEmpty else { return nil }
        // A shape cut off by the edge of the search area (Vision's line box can be shorter than
        // an icon it left out) continues while the next pixel row still has ink, up to half its height.
        func rowHasInk(_ y: Int) -> Bool {
            (box.minX ..< box.maxX).contains { buffer.pixel($0, y).distance(to: bg) > inkThreshold }
        }
        let limit = max(2, box.height / 2)
        if box.minY == rect.minY {
            var grown = 0
            while box.minY > 0, grown < limit, rowHasInk(box.minY - 1) { box.minY -= 1; grown += 1 }
        }
        if box.maxY == rect.maxY {
            var grown = 0
            while box.maxY < buffer.height, grown < limit, rowHasInk(box.maxY) { box.maxY += 1; grown += 1 }
        }
        return box
    }

    // MARK: Fixing the text

    /// Puts each icon into the text at its position: replacing the stray character Vision
    /// read for it, trimming junk glued to a neighboring word (",in" → "in"), or inserting it
    /// where Vision dropped it.
    static func insert(_ icons: [Icon], into layouts: inout [LineLayout], row: [Int], imageWidth: Int) {
        var changed = Set<Int>()
        // Words that already hold an icon: a second icon touching them must not overwrite it.
        var holdsIcon = Set<[Int]>()
        for icon in icons {
            // Every word the icon touches, with how much of the word it covers.
            var touched: [(line: Int, word: Int, cover: Double)] = []
            for line in row {
                for (w, word) in layouts[line].words.enumerated() where !holdsIcon.contains([line, w]) {
                    let overlap = overlapWidth(word.rect, icon.rect)
                    if overlap > 0 { touched.append((line, w, Double(overlap) / Double(max(1, word.rect.width)))) }
                }
            }
            var placed = false
            var iconLines = Set<Int>()
            // The misread icon first: a stray character, or any single character sitting on the icon
            // ("1" or "A" for ⚠️). Real words only lose junk glued to them.
            func misread(_ t: (line: Int, word: Int, cover: Double)) -> Bool {
                let text = layouts[t.line].words[t.word].text
                return isStray(text) || text.count == 1 && t.cover >= 0.5
            }
            let ordered = touched.sorted { a, b in
                misread(a) != misread(b) ? misread(a) : a.cover > b.cover
            }
            for target in ordered {
                let (line, w) = (target.line, target.word)
                var word = layouts[line].words[w]
                let iconIsLeft = icon.rect.midX < word.rect.midX
                if misread(target) {
                    word.text = placed ? "" : icon.text
                } else {
                    word.text = iconIsLeft ? trimLeadingJunk(word.text) : trimTrailingJunk(word.text)
                    if !placed { word.text = iconIsLeft ? icon.text + " " + word.text : word.text + " " + icon.text }
                }
                if !placed { holdsIcon.insert([line, w]) }
                placed = true
                layouts[line].words[w] = word
                iconLines.insert(line)
            }
            if !placed {
                // Vision dropped it: add it to the nearest line in the row, in x order.
                let line = row.min { distance(icon.rect, layouts[$0]) < distance(icon.rect, layouts[$1]) }!
                let position = layouts[line].words.firstIndex { $0.rect.midX > icon.rect.midX } ?? layouts[line].words.count
                layouts[line].words.insert(Word(text: icon.text, rect: icon.rect), at: position)
                // Indexes after the insert moved up by one.
                holdsIcon = Set(holdsIcon.map { $0[0] == line && $0[1] >= position ? [$0[0], $0[1] + 1] : $0 })
                holdsIcon.insert([line, position])
                iconLines.insert(line)
            }
            // The line's box now covers the icon, as it does for a "•" Vision did read.
            for line in iconLines {
                let box = layouts[line].line.boundingBox
                layouts[line].line.boundingBox = box.union(CGRect(
                    x: Double(icon.rect.minX) / Double(imageWidth), y: box.minY,
                    width: Double(icon.rect.width) / Double(imageWidth), height: box.height))
            }
            changed.formUnion(iconLines)
        }
        let iconTexts = Set(icons.map(\.text))
        for line in changed {
            let words = layouts[line].words.map(\.text).filter { !$0.isEmpty }
            layouts[line].line.text = words.joined(separator: " ")
            // Vision often returns a checkbox or emoji as its own low-confidence "line" ("く").
            // The pixels confirmed it, so cleanup must not drop it as noise.
            if !words.isEmpty, words.allSatisfy(iconTexts.contains) { layouts[line].line.confidence = 1 }
        }
    }

    private static func isStray(_ text: String) -> Bool {
        isStrayMarker(text) || hasNoText(text)
    }

    /// Characters Vision glues onto a word next to an icon (",in", "1.%"). Symbols that belong to
    /// words ("C++", "#tag", "$5", "@name") are not on these lists.
    private static let leadingJunk = Set(",.;:'`~^*%•·¿¡&|")
    private static let trailingJunk = Set("`~^*%•·¿¡&|")

    private static func trimLeadingJunk(_ text: String) -> String {
        String(text.drop { leadingJunk.contains($0) })
    }

    private static func trimTrailingJunk(_ text: String) -> String {
        var text = text
        while let last = text.last, trailingJunk.contains(last) { text.removeLast() }
        return text
    }

    private static func overlapWidth(_ a: PixelRect, _ b: PixelRect) -> Int {
        max(0, min(a.maxX, b.maxX) - max(a.minX, b.minX))
    }

    private static func distance(_ rect: PixelRect, _ layout: LineLayout) -> Int {
        let spans = layout.words.map(\.rect)
        guard let minX = spans.map(\.minX).min(), let maxX = spans.map(\.maxX).max() else { return .max }
        if rect.maxX < minX { return minX - rect.maxX }
        if rect.minX > maxX { return rect.minX - maxX }
        return 0
    }

    static func pixelRect(_ box: CGRect, _ buffer: PixelBuffer) -> PixelRect {
        pixelRect(box, buffer.width, buffer.height)
    }

    static func pixelRect(_ box: CGRect, _ width: Int, _ height: Int) -> PixelRect {
        PixelRect(minX: Int((box.minX * Double(width)).rounded(.down)),
                  minY: Int(((1 - box.maxY) * Double(height)).rounded(.down)),
                  maxX: Int((box.maxX * Double(width)).rounded(.up)),
                  maxY: Int(((1 - box.minY) * Double(height)).rounded(.up)))
            .clamped(width: width, height: height)
    }
}
