import CoreGraphics

/// A capture's pixels as 8-bit sRGB, top-left origin, for the icon checks.
struct PixelBuffer {
    let width: Int
    let height: Int
    private let data: [UInt8]

    struct RGB: Equatable {
        var r: Int, g: Int, b: Int

        /// How far apart two colors are: the largest channel difference (0...255).
        func distance(to other: RGB) -> Int {
            max(abs(r - other.r), abs(g - other.g), abs(b - other.b))
        }

        /// Saturation in channel units: 0 for grays, high for emoji colors.
        var chroma: Int { max(r, g, b) - min(r, g, b) }
    }

    init?(_ image: CGImage) {
        let width = image.width, height = image.height
        self.width = width
        self.height = height
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        data = pixels
    }

    @inline(__always)
    func pixel(_ x: Int, _ y: Int) -> RGB {
        let i = (y * width + x) * 4
        return RGB(r: Int(data[i]), g: Int(data[i + 1]), b: Int(data[i + 2]))
    }

    /// The most common color in a rectangle (quantized), which is the background behind text.
    func background(in rect: PixelRect) -> RGB {
        var counts: [Int: Int] = [:]
        let step = max(1, (rect.width * rect.height) / 4000)
        var index = 0
        for y in rect.minY ..< rect.maxY {
            for x in rect.minX ..< rect.maxX {
                index += 1
                guard index % step == 0 else { continue }
                let p = pixel(x, y)
                counts[(p.r >> 3) << 10 | (p.g >> 3) << 5 | p.b >> 3, default: 0] += 1
            }
        }
        guard let key = counts.max(by: { $0.value < $1.value })?.key else { return RGB(r: 255, g: 255, b: 255) }
        return RGB(r: (key >> 10 & 31) << 3 | 4, g: (key >> 5 & 31) << 3 | 4, b: (key & 31) << 3 | 4)
    }

    /// Averages a rectangle down to `side`×`side` RGB values (0...1), row by row.
    func resampled(_ rect: PixelRect, side: Int) -> [Float] {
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
                        let p = pixel(x, y)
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

/// Integer pixel rectangle, top-left origin, max edges exclusive.
struct PixelRect: Equatable {
    var minX: Int, minY: Int, maxX: Int, maxY: Int

    var width: Int { maxX - minX }
    var height: Int { maxY - minY }
    var isEmpty: Bool { width <= 0 || height <= 0 }
    var midX: Double { Double(minX + maxX) / 2 }

    func clamped(width w: Int, height h: Int) -> PixelRect {
        PixelRect(minX: max(0, minX), minY: max(0, minY), maxX: min(w, maxX), maxY: min(h, maxY))
    }
}
