import Capture
import Carbon.HIToolbox
import Foundation
import Observation
import OSLog
import ServiceManagement

/// User preferences, stored in UserDefaults.
enum PreferenceKey {
    static let captureShortcut = "captureShortcut"
    static let sameZoneShortcut = "sameZoneShortcut"
    static let defaultFormat = "defaultFormat"
    static let keepLineBreaks = "keepLineBreaks"
    static let showPopup = "showPopup"
    static let popupSeconds = "popupSeconds"
    static let onboardingCompleted = "onboardingCompleted"
    static let onboardingStep = "onboardingStep"
}

enum Preferences {
    static var defaults: UserDefaults { .standard }

    static var defaultFormat: CopyFormat {
        defaults.string(forKey: PreferenceKey.defaultFormat).flatMap(CopyFormat.init(rawValue:)) ?? .auto
    }

    static var keepLineBreaks: Bool { defaults.bool(forKey: PreferenceKey.keepLineBreaks) }
    static var showPopup: Bool { defaults.object(forKey: PreferenceKey.showPopup) as? Bool ?? true }

    static var popupSeconds: Double {
        let value = defaults.double(forKey: PreferenceKey.popupSeconds)
        return value == 0 ? 6 : value
    }

    static func shortcut(forKey key: String, fallback: KeyCombo) -> KeyCombo {
        guard let data = defaults.data(forKey: key),
              let combo = try? JSONDecoder().decode(KeyCombo.self, from: data) else { return fallback }
        return combo
    }

    static func setShortcut(_ combo: KeyCombo, forKey key: String) {
        defaults.set(try? JSONEncoder().encode(combo), forKey: key)
    }
}

/// App-wide state the menu, Settings and onboarding observe.
@MainActor
@Observable
final class AppState {
    static let shared = AppState()

    private(set) var captureShortcut = Preferences.shortcut(forKey: PreferenceKey.captureShortcut, fallback: .communityCaptureZone)
    private(set) var sameZoneShortcut = Preferences.shortcut(forKey: PreferenceKey.sameZoneShortcut, fallback: .communityCaptureSameZone)
    /// False when another app already owns the shortcut.
    private(set) var captureShortcutAvailable = true
    private(set) var sameZoneShortcutAvailable = true
    private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled
    private(set) var screenRecordingGranted = ScreenRecordingPermission.isGranted

    /// Set by AppDelegate: what the two hotkeys do.
    var onCapture: () -> Void = {}
    var onCaptureSameZone: () -> Void = {}

    private init() {}

    func registerHotKeys() {
        let center = HotKeyCenter.shared
        center.unregisterAll()
        captureShortcutAvailable = center.register(captureShortcut) { [weak self] in self?.onCapture() }
        sameZoneShortcutAvailable = center.register(sameZoneShortcut) { [weak self] in self?.onCaptureSameZone() }
    }

    /// While recording a new shortcut, the old ones must not fire.
    func pauseHotKeys() { HotKeyCenter.shared.unregisterAll() }

    func setCaptureShortcut(_ combo: KeyCombo) {
        captureShortcut = combo
        Preferences.setShortcut(combo, forKey: PreferenceKey.captureShortcut)
        registerHotKeys()
    }

    func setSameZoneShortcut(_ combo: KeyCombo) {
        sameZoneShortcut = combo
        Preferences.setShortcut(combo, forKey: PreferenceKey.sameZoneShortcut)
        registerHotKeys()
    }

    func resetShortcuts() {
        setCaptureShortcut(.communityCaptureZone)
        setSameZoneShortcut(.communityCaptureSameZone)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            Logger(subsystem: "Copyshape", category: "app").error("login_item_failed \(error.localizedDescription, privacy: .public)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Picks up the Screen Recording switch as soon as it's turned on, without "Quit & Reopen".
    func refreshPermission() async {
        // People who went through the welcome guide in an earlier build were asked already.
        let askedBefore = UserDefaults.standard.bool(forKey: PreferenceKey.onboardingCompleted)
        let granted = await ScreenRecordingPermission.currentStatus(askedBefore: askedBefore)
        if granted != screenRecordingGranted { screenRecordingGranted = granted }
    }
}

extension KeyCombo {
    /// ⌃⇧C: the Community edition's capture shortcut. It differs from the paid app's ⌥⇧C,
    /// so both apps can be installed side by side.
    static let communityCaptureZone = KeyCombo(keyCode: UInt32(kVK_ANSI_C), modifiers: UInt32(controlKey | shiftKey))
    /// ⌃⇧R: capture the same zone again.
    static let communityCaptureSameZone = KeyCombo(keyCode: UInt32(kVK_ANSI_R), modifiers: UInt32(controlKey | shiftKey))
}
