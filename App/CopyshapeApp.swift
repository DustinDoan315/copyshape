import Capture
import SwiftUI

@main
struct CopyshapeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Bindable private var state = AppState.shared

    var body: some Scene {
        MenuBarExtra("Copyshape Community", systemImage: "rectangle.dashed") {
            Button("Capture Zone") { appDelegate.controller.captureNewZone() }
                .menuShortcut(state.captureShortcut)
            Button("Capture the Same Zone Again") { appDelegate.controller.captureSameZone() }
                .menuShortcut(state.sameZoneShortcut)
            Divider()
            Button("Get Tables, Lists & Code…") { NSWorkspace.shared.open(Brand.fullApp) }
            Button("Settings…") { WindowRouter.shared.showSettings() }
                .keyboardShortcut(",")
            Button("Welcome Guide") { WindowRouter.shared.showOnboarding(fromStart: true) }
            Button("Help & Support…") { NSWorkspace.shared.open(Brand.support) }
            Divider()
            Button("Quit Copyshape Community") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}

private extension View {
    /// Shows the global shortcut next to the menu item (letters and digits only).
    func menuShortcut(_ combo: KeyCombo) -> some View {
        var modifiers: EventModifiers = []
        if combo.usesCommand { modifiers.insert(.command) }
        if combo.usesOption { modifiers.insert(.option) }
        if combo.usesControl { modifiers.insert(.control) }
        if combo.usesShift { modifiers.insert(.shift) }
        return keyboardShortcut(combo.menuCharacter.map { KeyEquivalent($0) } ?? KeyEquivalent("\u{0}"), modifiers: combo.menuCharacter == nil ? [] : modifiers)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = CaptureController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if InstallLocation.offerMoveIfNeeded() { return }
        controller.warmUp()

        let state = AppState.shared
        let controller = controller
        state.onCapture = { controller.captureNewZone() }
        state.onCaptureSameZone = { controller.captureSameZone() }
        state.registerHotKeys()

        // First run (or a relaunch mid-guide after granting Screen Recording): show the guide,
        // which explains the permission before macOS asks for it.
        if !UserDefaults.standard.bool(forKey: PreferenceKey.onboardingCompleted) {
            WindowRouter.shared.showOnboarding()
        }
    }

    #if DEBUG
    /// Debug hooks for automated checks, e.g. `open "copyshape-community-debug://capture?x=..&y=..&w=..&h=.."`.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme == "copyshape-community-debug" {
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
            switch url.host {
            case "capture":
                // Runs the capture pipeline on a rect (global AppKit coordinates) without the overlay.
                guard let x = value("x").flatMap(Double.init), let y = value("y").flatMap(Double.init),
                      let w = value("w").flatMap(Double.init), let h = value("h").flatMap(Double.init) else { continue }
                controller.capture(zone: CGRect(x: x, y: y, width: w, height: h))
            case "copyas":
                // Same path as the HUD's "Copy as" buttons.
                guard let format = value("format").flatMap(CopyFormat.init(rawValue:)) else { continue }
                controller.copyAs(format)
            case "lastimage":
                controller.copyLastImageForDebugging()
            case "open":
                // copyshape-community-debug://open?window=settings|onboarding&step=0..2
                if value("window") == "settings" { WindowRouter.shared.showSettings() }
                if value("window") == "onboarding" {
                    if let step = value("step").flatMap(Int.init) { UserDefaults.standard.set(step, forKey: PreferenceKey.onboardingStep) }
                    WindowRouter.shared.showOnboarding()
                }
            case "snapshot":
                // copyshape-community-debug://snapshot?window=popup|<title>&scale=2 — renders one of our windows
                // at the given scale and puts the PNG on the clipboard (used for App Store screenshots).
                let scale = value("scale").flatMap(Double.init) ?? 2
                let name = value("window") ?? "popup"
                let window = NSApp.windows.first { window in
                    guard window.isVisible else { return false }
                    return name == "popup" ? window is NSPanel && window.title.isEmpty
                                           : window.title.localizedCaseInsensitiveContains(name)
                }
                if let window, let png = Self.snapshot(window, scale: scale) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setData(png, forType: .png)
                }
            case "resetpopup":
                ResultHUD.resetSavedPlacement()
            case "set":
                // copyshape-community-debug://set?key=defaultFormat&value=plain — writes one preference.
                guard let key = value("key"), let raw = value("value") else { continue }
                if let number = Double(raw) { UserDefaults.standard.set(number, forKey: key) }
                else if raw == "true" || raw == "false" { UserDefaults.standard.set(raw == "true", forKey: key) }
                else { UserDefaults.standard.set(raw, forKey: key) }
            default:
                continue
            }
        }
    }

    /// Draws the window's whole frame (title bar included) into a bitmap at `scale`.
    private static func snapshot(_ window: NSWindow, scale: Double) -> Data? {
        guard let view = window.contentView?.superview ?? window.contentView else { return nil }
        let size = view.bounds.size
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        rep.size = size
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep.representation(using: .png, properties: [:])
    }
    #endif
}
