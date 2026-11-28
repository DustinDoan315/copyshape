import CoreGraphics

/// Coordinate conversions between AppKit (y up, origin at the bottom-left of the
/// primary display) and Quartz / ScreenCaptureKit (y down, origin at the top-left
/// of the primary display). Pure functions so they can be tested without a screen.
public enum ZoneGeometry {
    public static func quartzRect(fromAppKit rect: CGRect, primaryDisplayHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryDisplayHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// The inverse of `quartzRect(fromAppKit:)` (the flip is its own inverse).
    public static func appKitRect(fromQuartz rect: CGRect, primaryDisplayHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryDisplayHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Front-most window frame (Quartz coordinates, front to back order) that contains `point`.
    public static func frontWindow(containing point: CGPoint, windowFrames: [CGRect]) -> CGRect? {
        windowFrames.first { $0.contains(point) }
    }

    /// The display that holds the largest part of `quartzRect`, and the rect clipped
    /// to that display in display-local points (what `SCStreamConfiguration.sourceRect` wants).
    public static func bestDisplay(for quartzRect: CGRect, displayFrames: [CGRect]) -> (index: Int, localRect: CGRect)? {
        var best: (index: Int, localRect: CGRect, area: CGFloat)?
        for (index, frame) in displayFrames.enumerated() {
            let overlap = frame.intersection(quartzRect)
            guard !overlap.isNull, overlap.width > 0, overlap.height > 0 else { continue }
            let area = overlap.width * overlap.height
            if best == nil || area > best!.area {
                best = (index, overlap.offsetBy(dx: -frame.minX, dy: -frame.minY), area)
            }
        }
        return best.map { ($0.index, $0.localRect) }
    }
}
