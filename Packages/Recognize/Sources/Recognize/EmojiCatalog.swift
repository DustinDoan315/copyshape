import CoreGraphics
import CoreText
import Foundation

/// Recognizes emoji that Vision can't read. On a Mac, emoji on screen are drawn with
/// Apple Color Emoji, so the catalog draws the common ones with the same font and a
/// capture's colorful shapes are compared against them, entirely on device.
struct EmojiCatalog: Sendable {
    struct Template: Sendable {
        let emoji: String
        /// Premultiplied RGBA, `canvas`×`canvas`, top-left origin.
        let pixels: [UInt8]
    }

    /// Emoji people put in notes, docs, chats and READMEs. Only colorful ones are kept:
    /// black-and-white emoji (✔️ ➕) look like text and are left to Vision.
    static let common = """
    ✅ ❌ ⚠️ 🚀 🔥 👉 💡 📌 ⭐ 🎉 🐛 ✨ 👍 👎 🙏 😀 😃 😄 😁 😆 😅 😂 🤣 😊 😇 🙂 😉 😍 🥰 😘 😎 🤔 😐 😴 😢 😭 😡 🤯 \
    🥳 😱 🤝 👏 🙌 💪 👀 👋 ✋ 👌 ✌️ 🤞 ☝️ 👇 👆 👈 ❤️ 🧡 💛 💚 💙 💜 🤎 💔 💯 💥 💫 ⚡ 🌟 🔴 🟠 🟡 🟢 🔵 🟣 🟤 \
    🟥 🟧 🟨 🟩 🟦 🟪 🔶 🔷 🔸 🔹 🔺 🔻 ▶️ ⏩ ⏸️ ⏹️ 🔁 🔄 ➡️ ⬅️ ⬆️ ⬇️ ☑️ ❓ ❗ ‼️ ⁉️ ❔ ❕ ⭕ 🚫 ⛔ 🔒 🔓 🔑 🔔 \
    🔕 📣 📢 💬 💭 📝 📄 📑 📊 📈 📉 📋 📁 📂 🗂️ 📅 📆 🗓️ ⏰ ⏱️ ⌛ ⏳ 📍 📎 ✏️ 🖊️ 🖌️ 🔍 🔎 💻 🖥️ 📱 ☎️ 📞 📧 ✉️ \
    📨 📩 📦 🏷️ 💰 💵 💳 🧾 🛒 🎁 🏆 🥇 🥈 🥉 🎯 🎨 🎵 🎶 🎬 📷 📸 🎥 🔧 🔨 🛠️ ⚙️ 🧪 🧩 🔗 🧠 👤 👥 🏠 🏢 🌍 🌎 🌏 ☀️ \
    🌙 ☁️ 🌧️ ❄️ ☕ 🍕 🍔 🎂 🍎 🐞 🐱 🐶 🦄 🌈 🌱 🌸 🍀 🚗 ✈️ 🚢 🆕 🆓 🆗 🆙 🔝 🔜 🛑 🚧 ♻️ ✳️ ❇️ ℹ️ 🔰 💎 🪄 \
    🫡 🫶 🤖 👾 💀 👻 🤡 🎈 🎊 🏁 🚩 ⛳ 💸 📮 🗑️ 🧹 🧰 🔋 🔌 💾 💿 📀 🖨️ 🧭 🗺️ 🏖️ 🎓 📚 📖 🔖 🧵 💊 🩺 🏃 🧘 🐍 🦀 🐳 🐘
    """.split(separator: " ").map(String.init)

    static let canvas = 48
    static let fontSize: CGFloat = 40
    /// Side of the grid both shapes are averaged down to before comparing.
    static let side = 16

    let templates: [Template]

    /// Drawn once, the first time a capture has a colorful shape.
    static let shared = EmojiCatalog(emoji: common)

    init(emoji: [String]) {
        let font = CTFontCreateWithName("AppleColorEmoji" as CFString, Self.fontSize, nil)
        templates = emoji.compactMap { Self.render($0, font: font) }
    }

    private static func render(_ emoji: String, font: CTFont) -> Template? {
        let side = canvas
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: emoji, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
            ]))
            let bounds = CTLineGetImageBounds(line, context)
            guard bounds.width > 0 else { return false }
            context.textPosition = CGPoint(x: (CGFloat(side) - bounds.width) / 2 - bounds.minX,
                                           y: (CGFloat(side) - bounds.height) / 2 - bounds.minY)
            CTLineDraw(line, context)
            return true
        }
        guard drawn else { return nil }
        // CGContext memory is bottom-up only in coordinates; rows are stored top row first already.
        var colorful = 0, opaque = 0
        for i in stride(from: 0, to: pixels.count, by: 4) where pixels[i + 3] > 128 {
            opaque += 1
            let a = Int(pixels[i + 3])
            let r = Int(pixels[i]) * 255 / a, g = Int(pixels[i + 1]) * 255 / a, b = Int(pixels[i + 2]) * 255 / a
            if max(r, g, b) - min(r, g, b) > 64 { colorful += 1 }
        }
        guard opaque > 0, Double(colorful) / Double(opaque) >= 0.1 else { return nil }
        return Template(emoji: emoji, pixels: pixels)
    }

    struct Match: Equatable {
        var emoji: String
        /// Mean per-channel difference, 0 (identical) ... 1.
        var distance: Float
    }

    /// The closest emoji to `rect` in `buffer`, drawn over the same background.
    func bestMatch(for rect: PixelRect, in buffer: PixelBuffer, background bg: PixelBuffer.RGB) -> Match? {
        let side = Self.side
        let candidate = buffer.resampled(rect, side: side)
        let candidateAspect = Double(rect.width) / Double(rect.height)
        var best: Match?
        for template in templates {
            let composite = Self.composite(template, over: bg)
            guard let box = Self.inkBox(composite, background: bg) else { continue }
            let aspect = Double(box.width) / Double(box.height)
            guard abs(log(aspect / candidateAspect)) < 0.35 else { continue }
            let reference = Self.resample(composite, box, side: side)
            var total: Float = 0
            for i in 0 ..< reference.count { total += abs(reference[i] - candidate[i]) }
            let distance = total / Float(reference.count)
            if distance < best?.distance ?? .infinity { best = Match(emoji: template.emoji, distance: distance) }
        }
        return best
    }

    /// The template over a solid background, as RGB.
    private static func composite(_ template: Template, over bg: PixelBuffer.RGB) -> [PixelBuffer.RGB] {
        var out: [PixelBuffer.RGB] = []
        out.reserveCapacity(canvas * canvas)
        let p = template.pixels
        for i in stride(from: 0, to: p.count, by: 4) {
            let a = Int(p[i + 3])
            out.append(PixelBuffer.RGB(r: Int(p[i]) + bg.r * (255 - a) / 255,
                                       g: Int(p[i + 1]) + bg.g * (255 - a) / 255,
                                       b: Int(p[i + 2]) + bg.b * (255 - a) / 255))
        }
        return out
    }

    /// Same rule as the capture side: pixels that stand out from the background.
    private static func inkBox(_ pixels: [PixelBuffer.RGB], background bg: PixelBuffer.RGB) -> PixelRect? {
        var box = PixelRect(minX: canvas, minY: canvas, maxX: 0, maxY: 0)
        for y in 0 ..< canvas {
            for x in 0 ..< canvas where pixels[y * canvas + x].distance(to: bg) > IconRecovery.inkThreshold {
                box.minX = min(box.minX, x); box.maxX = max(box.maxX, x + 1)
                box.minY = min(box.minY, y); box.maxY = max(box.maxY, y + 1)
            }
        }
        return box.isEmpty ? nil : box
    }

    private static func resample(_ pixels: [PixelBuffer.RGB], _ rect: PixelRect, side: Int) -> [Float] {
        var out = [Float](repeating: 0, count: side * side * 3)
        for cy in 0 ..< side {
            let y0 = rect.minY + cy * rect.height / side
            let y1 = max(y0 + 1, rect.minY + (cy + 1) * rect.height / side)
            for cx in 0 ..< side {
                let x0 = rect.minX + cx * rect.width / side
                let x1 = max(x0 + 1, rect.minX + (cx + 1) * rect.width / side)
                var r = 0, g = 0, b = 0
                for y in y0 ..< y1 {
                    for x in x0 ..< x1 {
                        let p = pixels[y * canvas + x]
                        r += p.r; g += p.g; b += p.b
                    }
                }
                let n = Float((y1 - y0) * (x1 - x0) * 255)
                let o = (cy * side + cx) * 3
                out[o] = Float(r) / n; out[o + 1] = Float(g) / n; out[o + 2] = Float(b) / n
            }
        }
        return out
    }
}
