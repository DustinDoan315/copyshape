import Capture
import SwiftUI

struct SettingsView: View {
    @Bindable private var state = AppState.shared
    @AppStorage(PreferenceKey.defaultFormat) private var defaultFormat = CopyFormat.auto.rawValue
    @AppStorage(PreferenceKey.keepLineBreaks) private var keepLineBreaks = false
    @AppStorage(PreferenceKey.showPopup) private var showPopup = true
    @AppStorage(PreferenceKey.popupSeconds) private var popupSeconds = 6.0

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    Link("Learn More", destination: Brand.fullApp)
                } label: {
                    Text("Copyshape Community")
                    Text("Open source: text and QR codes. Tables, lists and code formatting are in the full Copyshape app.")
                }
                LabeledContent("Source code") {
                    Link("GitHub", destination: Brand.source)
                }
            } header: {
                Text("About")
            }

            Section {
                ShortcutRecorder(
                    title: "Capture zone",
                    combo: state.captureShortcut,
                    isAvailable: state.captureShortcutAvailable,
                    onChange: state.setCaptureShortcut
                )
                ShortcutRecorder(
                    title: "Capture the same zone again",
                    combo: state.sameZoneShortcut,
                    isAvailable: state.sameZoneShortcutAvailable,
                    onChange: state.setSameZoneShortcut
                )
                HStack {
                    Text("Click a shortcut, then press the new keys. Esc cancels.")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Reset") { state.resetShortcuts() }
                        .controlSize(.small)
                        .disabled(state.captureShortcut == .communityCaptureZone && state.sameZoneShortcut == .communityCaptureSameZone)
                }
            } header: {
                Text("Shortcuts")
            }

            Section {
                Picker("Copy as", selection: $defaultFormat) {
                    Text("Auto: best format for each app").tag(CopyFormat.auto.rawValue)
                    Text("Markdown").tag(CopyFormat.markdown.rawValue)
                    Text("Plain text").tag(CopyFormat.plain.rawValue)
                }
                Toggle(isOn: $keepLineBreaks) {
                    Text("Keep line breaks")
                    Text("Off joins lines that wrap on screen into one paragraph.")
                }
            } header: {
                Text("Copying")
            }

            Section {
                Toggle("Show the result popup", isOn: $showPopup)
                LabeledContent("Stays on screen") {
                    HStack(spacing: 8) {
                        Slider(value: $popupSeconds, in: 3 ... 15, step: 1)
                            .frame(width: 160)
                        Text("\(Int(popupSeconds)) s").monospacedDigit().frame(width: 32, alignment: .trailing)
                    }
                }
                .disabled(!showPopup)
                LabeledContent("Position and size") {
                    Button("Reset") { ResultHUD.resetSavedPlacement() }
                }
            } header: {
                Text("Result popup")
            } footer: {
                Text("Drag the popup to move it, or its corner to resize it; Copyshape remembers both. It stays open while the pointer is over it, and after you move it, until you click Done.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                Toggle("Launch at login", isOn: Binding(get: { state.launchAtLogin }, set: { state.setLaunchAtLogin($0) }))
                LabeledContent("Screen Recording") {
                    if state.screenRecordingGranted {
                        Label("On", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Button("Turn On…") {
                            ScreenRecordingPermission.request()
                            NSWorkspace.shared.open(ScreenRecordingPermission.settingsURL)
                        }
                    }
                }
                LabeledContent("Welcome guide") {
                    Button("Show Again") { WindowRouter.shared.showOnboarding(fromStart: true) }
                }
                LabeledContent("Help") {
                    HStack(spacing: 12) {
                        Link("Support", destination: Brand.support)
                        Link("Privacy", destination: Brand.privacy)
                        Link("Terms", destination: Brand.terms)
                    }
                }
            } header: {
                Text("General")
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .task {
            // Keep the permission status current while the window is open.
            while !Task.isCancelled {
                await state.refreshPermission()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }
}

/// Click, then press a key combination. Esc cancels.
struct ShortcutRecorder: View {
    let title: String
    let combo: KeyCombo
    let isAvailable: Bool
    let onChange: (KeyCombo) -> Void

    @State private var isRecording = false
    @State private var monitor: Any?
    @State private var rejected = false

    var body: some View {
        LabeledContent {
            VStack(alignment: .trailing, spacing: 2) {
                Button {
                    isRecording ? stop() : start()
                } label: {
                    Text(isRecording ? "Press keys…" : combo.displayString)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .frame(minWidth: 90)
                }
                .buttonStyle(.bordered)
                .tint(isRecording ? .accentColor : nil)
                if rejected {
                    Text("Use ⌘, ⌥ or ⌃ with a key").font(.caption).foregroundStyle(.orange)
                } else if !isAvailable {
                    Text("Another app uses this shortcut").font(.caption).foregroundStyle(.red)
                }
            }
        } label: {
            Text(title)
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        AppState.shared.pauseHotKeys()
        rejected = false
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated {
                if event.keyCode == 53 { // Esc
                    stop()
                } else if let combo = KeyCombo(keyCode: event.keyCode, modifierFlags: event.modifierFlags) {
                    onChange(combo)
                    stop()
                } else {
                    rejected = true
                    NSSound.beep()
                }
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if isRecording {
            isRecording = false
            AppState.shared.registerHotKeys()
        }
    }
}
