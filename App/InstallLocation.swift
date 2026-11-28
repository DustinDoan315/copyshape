import AppKit

/// Opened straight from the downloaded disk image, or from the temporary copy macOS makes
/// of a downloaded app ("App Translocation"), the app runs from a different path each time,
/// and macOS can lose its Screen Recording permission. On launch, ask to move it first.
/// The app is sandboxed, so it can't move itself: it shows the user where to drag it.
@MainActor
enum InstallLocation {
    static var needsMove: Bool {
        let path = Bundle.main.bundlePath
        return path.contains("/AppTranslocation/") || path.hasPrefix("/Volumes/")
    }

    /// Returns true when the app is quitting so the user can move it.
    static func offerMoveIfNeeded() -> Bool {
        #if DEBUG
        return false // Debug builds run from DerivedData.
        #else
        guard needsMove else { return false }
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Move Copyshape Community to Applications"
        alert.informativeText = "It's running from the downloaded disk image, so macOS may forget its Screen Recording permission. Drag Copyshape Community into the Applications folder, then open it from there."
        alert.addButton(withTitle: "Show Applications Folder")
        alert.addButton(withTitle: "Open Anyway")
        guard alert.runModal() == .alertFirstButtonReturn else { return false }

        NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications"))
        // Opened from the mounted disk image: show the app there too, ready to drag.
        if Bundle.main.bundlePath.hasPrefix("/Volumes/") {
            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
        }
        NSApp.terminate(nil)
        return true
        #endif
    }
}
