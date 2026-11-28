import SwiftUI

/// Opens the app's few windows. A menu-bar app has no Dock icon, so each window
/// also brings the app to the front.
@MainActor
final class WindowRouter {
    static let shared = WindowRouter()

    private var windows: [String: NSWindow] = [:]
    private var closeObservers: [String: NSObjectProtocol] = [:]

    private init() {}

    func showSettings() {
        show(id: "settings", title: "Copyshape Community Settings", view: SettingsView())
    }

    /// The full Copyshape app adds table, list and code formatting.
    func showUpgrade() {
        NSWorkspace.shared.open(Brand.fullApp)
    }

    func showOnboarding(fromStart: Bool = false) {
        if fromStart { UserDefaults.standard.set(0, forKey: PreferenceKey.onboardingStep) }
        show(id: "onboarding", title: "Welcome to Copyshape Community", view: OnboardingView { [weak self] in
            UserDefaults.standard.set(true, forKey: PreferenceKey.onboardingCompleted)
            UserDefaults.standard.set(0, forKey: PreferenceKey.onboardingStep)
            self?.close(id: "onboarding")
        })
    }

    func close(id: String) {
        windows[id]?.close()
    }

    func window(id: String) -> NSWindow? {
        windows[id]
    }

    /// While one of our windows is open the app gets a Dock icon and a Command-Tab entry,
    /// so the window can't get lost.
    /// With every window closed it goes back to being a menu-bar-only app.
    private func updateActivationPolicy() {
        let policy: NSApplication.ActivationPolicy = windows.isEmpty ? .accessory : .regular
        if NSApp.activationPolicy() != policy { NSApp.setActivationPolicy(policy) }
    }

    private func show(id: String, title: String, view: some View) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        if let window = windows[id] {
            window.makeKeyAndOrderFront(nil)
            return
        }
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = title
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        windows[id] = window
        closeObservers[id] = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.windows[id] = nil
                if let observer = self?.closeObservers.removeValue(forKey: id) {
                    NotificationCenter.default.removeObserver(observer)
                }
                self?.updateActivationPolicy()
            }
        }
    }
}
