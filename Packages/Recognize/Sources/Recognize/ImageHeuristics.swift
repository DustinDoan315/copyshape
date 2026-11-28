import CoreGraphics

public enum ImageHeuristics {
    public enum Uniformity: Equatable, Sendable {
        /// Varied content; worth running OCR on.
        case varied
        /// One flat dark color. Usually a DRM-protected window, which ScreenCaptureKit returns black.
        case uniformDark
        /// One flat light or mid color: nothing to read.
        case uniformOther
    }

    /// Downsamples to a 32×32 grayscale thumbnail and checks the luminance spread.
    public static func uniformity(of image: CGImage, tolerance: UInt8 = 6) -> Uniformity {
        let side = 32
        var pixels = [UInt8](repeating: 0, count: side * side)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: side,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn, let low = pixels.min(), let high = pixels.max() else { return .varied }

        guard high - low <= tolerance else { return .varied }
        return high < 24 ? .uniformDark : .uniformOther
    }
}
