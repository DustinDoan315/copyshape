import AppKit
import ScreenCaptureKit

public enum CaptureError: Error, Equatable {
    case permissionDenied
    case zoneOffScreen
}

public enum ScreenRecordingPermission {
    /// Fast, but it keeps saying "not granted" until the app restarts, even after the
    /// switch is turned on in System Settings. Use `currentStatus()` where that matters.
    public static var isGranted: Bool { CGPreflightScreenCaptureAccess() }

    private static let requestedKey = "screenRecordingRequested"

    /// Shows the system prompt the first time; afterwards it only returns the current state.
    @discardableResult
    public static func request() -> Bool {
        UserDefaults.standard.set(true, forKey: requestedKey)
        return CGRequestScreenCaptureAccess()
    }

    /// The real state, without waiting for a restart: asks ScreenCaptureKit, which follows the
    /// switch right away. Only once Copyshape has asked, because on a Mac that was never asked
    /// ScreenCaptureKit shows the system prompt itself.
    /// - Parameter askedBefore: the app knows macOS already asked (for example, the welcome guide
    ///   got past the permission step in a build from before this was tracked).
    public static func currentStatus(askedBefore: Bool = false) async -> Bool {
        if isGranted { return true }
        guard askedBefore || UserDefaults.standard.bool(forKey: requestedKey) else { return false }
        do {
            _ = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            return true
        } catch {
            return false
        }
    }

    public static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!
}

/// Grabs one still image of a screen rect with ScreenCaptureKit.
/// Only the drawn rect is captured, and this app's own windows (overlay, HUD) are excluded.
public struct ScreenGrabber: Sendable {
    public init() {}

    /// - Parameter zone: rect in global AppKit coordinates, as returned by `ZoneOverlay`.
    public func capture(zone: CGRect) async throws -> CGImage {
        // Ask ScreenCaptureKit directly instead of trusting CGPreflightScreenCaptureAccess,
        // which can report a stale "not granted" after the user flips the switch.
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        } catch let error as SCStreamError where error.code == .userDeclined {
            throw CaptureError.permissionDenied
        }
        let primaryHeight = CGDisplayBounds(CGMainDisplayID()).height
        let quartzZone = ZoneGeometry.quartzRect(fromAppKit: zone, primaryDisplayHeight: primaryHeight)

        guard let (index, localRect) = ZoneGeometry.bestDisplay(
            for: quartzZone,
            displayFrames: content.displays.map(\.frame)
        ) else { throw CaptureError.zoneOffScreen }

        let display = content.displays[index]
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let ownApps = content.applications.filter { $0.processID == ownPID }
        let filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])

        let scale = CGFloat(filter.pointPixelScale)
        let config = SCStreamConfiguration()
        config.sourceRect = localRect
        config.width = max(1, Int((localRect.width * scale).rounded()))
        config.height = max(1, Int((localRect.height * scale).rounded()))
        config.showsCursor = false
        config.captureResolution = .best

        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }
}
