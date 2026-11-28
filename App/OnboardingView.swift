import Capture
import SwiftUI

/// First run, three steps: what it does, Screen Recording, the shortcut.
/// The step is saved, so after macOS's "Quit & Reopen" the guide continues where it was.
struct OnboardingView: View {
    @Bindable private var state = AppState.shared
    @AppStorage(PreferenceKey.onboardingStep) private var step = 0
    @State private var askedForPermission = false
    let onFinish: () -> Void

    private let steps = 3

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case 0: welcome
                case 1: permission
                default: shortcut
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 40)
            .padding(.top, 32)

            footer
        }
        .frame(width: 560, height: 470)
        .task {
            while !Task.isCancelled {
                await state.refreshPermission()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    // MARK: Step 1 — what it does

    private var welcome: some View {
        VStack(spacing: 18) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 72, height: 72)
            VStack(spacing: 6) {
                Text("Copy text you can't select").font(.title2.weight(.semibold))
                Text("Draw a box over a video, image, PDF or app. Copyshape copies the text, on your Mac.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
            CaptureDemo()
            HStack(spacing: 22) {
                feature("text.viewfinder", "Text from any\nvideo or image")
                feature("qrcode", "QR codes and\nbarcodes")
                feature("lock.shield", "On device,\nnothing uploaded")
            }
        }
    }

    private func feature(_ symbol: String, _ text: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 18)).foregroundStyle(Brand.accent)
            Text(text).font(.caption).multilineTextAlignment(.center).foregroundStyle(.secondary)
        }
        .frame(width: 120)
    }

    // MARK: Step 2 — Screen Recording

    private var permission: some View {
        VStack(spacing: 18) {
            Image(systemName: state.screenRecordingGranted ? "checkmark.shield.fill" : "rectangle.dashed.badge.record")
                .font(.system(size: 46))
                .foregroundStyle(state.screenRecordingGranted ? .green : Brand.accent)
                .contentTransition(.symbolEffect(.replace))
            VStack(spacing: 6) {
                Text("Allow Screen Recording").font(.title2.weight(.semibold))
                Text("macOS calls reading pixels on screen \"Screen Recording\". Copyshape only reads the box you draw, only when you press the shortcut, and nothing leaves your Mac.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }

            if state.screenRecordingGranted {
                Label("Screen Recording is on", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.headline)
            } else {
                Button {
                    askedForPermission = true
                    ScreenRecordingPermission.request()
                    NSWorkspace.shared.open(ScreenRecordingPermission.settingsURL)
                } label: {
                    Text("Open System Settings").frame(minWidth: 180)
                }
                .buttonStyle(.borderedProminent)
                .tint(Brand.accent)
                .controlSize(.large)

                VStack(alignment: .leading, spacing: 6) {
                    instruction(1, "Turn on Copyshape Community in Screen & System Audio Recording.")
                    instruction(2, "If it isn't listed, click + and choose Copyshape Community.")
                    instruction(3, "Come back here. If macOS offers Quit & Reopen, either choice works.")
                }
                .font(.callout)
                .padding(12)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
                .opacity(askedForPermission ? 1 : 0.6)
            }
        }
    }

    private func instruction(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(number)").font(.caption.weight(.bold)).frame(width: 18, height: 18)
                .background(Brand.accent.opacity(0.15), in: Circle())
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Step 3 — the shortcut

    private var shortcut: some View {
        VStack(spacing: 18) {
            Image(systemName: "keyboard").font(.system(size: 42)).foregroundStyle(Brand.accent)
            VStack(spacing: 6) {
                Text("Your capture shortcut").font(.title2.weight(.semibold))
                Text("Press it anywhere, drag over the text, then paste with ⌘V.")
                    .foregroundStyle(.secondary)
            }
            Text(state.captureShortcut.displayString)
                .font(.system(size: 34, weight: .semibold, design: .rounded))
                .padding(.horizontal, 22)
                .padding(.vertical, 10)
                .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
            Form {
                ShortcutRecorder(
                    title: "Change shortcut",
                    combo: state.captureShortcut,
                    isAvailable: state.captureShortcutAvailable,
                    onChange: state.setCaptureShortcut
                )
            }
            .formStyle(.grouped)
            .frame(width: 380, height: 80)
            .scrollDisabled(true)
            Text("Tip: press Space instead of dragging to capture a whole window. Copyshape lives in the menu bar (\(Image(systemName: "rectangle.dashed"))).")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(0 ..< steps, id: \.self) { index in
                    Circle()
                        .fill(index == step ? Brand.accent : Color.secondary.opacity(0.3))
                        .frame(width: 7, height: 7)
                }
            }
            Spacer()
            if step > 0 {
                Button("Back") { withAnimation { step -= 1 } }
            }
            if step == 1 && !state.screenRecordingGranted {
                Button("Skip for Now") { withAnimation { step += 1 } }
            }
            Button(step == steps - 1 ? "Start Copying" : "Continue") {
                if step == steps - 1 {
                    onFinish()
                } else {
                    withAnimation { step += 1 }
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(Brand.accent)
            .keyboardShortcut(.defaultAction)
            .disabled(step == 1 && !state.screenRecordingGranted)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(.bar)
    }
}

enum Brand {
    static let accent = Color(red: 0x1F / 255, green: 0x5F / 255, blue: 0xD1 / 255)

    /// Public website (privacy, terms, support), hosted from the copyshape-support repo.
    static let website = URL(string: "https://dustindoan315.github.io/copyshape-support/")!
    static let support = website.appendingPathComponent("support")
    static let privacy = website.appendingPathComponent("privacy")
    static let terms = website.appendingPathComponent("terms")
    /// The full app, with table, list and code formatting.
    static let fullApp = website
    /// This open-source edition.
    static let source = URL(string: "https://github.com/DustinDoan315/copyshape")!
}

/// A looping sketch of the product: a box is drawn over a small table, then "Copied as text".
private struct CaptureDemo: View {
    var body: some View {
        PhaseAnimator([0, 1, 2, 3]) { phase in
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 5) {
                    row(["Action", "Mac", "Windows"], bold: true)
                    row(["Copy", "⌘C", "Ctrl+C"])
                    row(["Paste", "⌘V", "Ctrl+V"])
                }
                .padding(10)

                RoundedRectangle(cornerRadius: 4)
                    .stroke(Brand.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .background(Brand.accent.opacity(0.06))
                    .frame(width: phase == 0 ? 0 : 236, height: phase == 0 ? 0 : 76)
                    .opacity(phase == 0 ? 0 : 1)

                Label("Copied as text", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.regularMaterial, in: Capsule())
                    .offset(x: 60, y: 84)
                    .opacity(phase >= 2 ? 1 : 0)
            }
            .frame(width: 236, height: 108, alignment: .topLeading)
        } animation: { phase in
            switch phase {
            case 1: .easeOut(duration: 0.9)
            case 3: .easeIn(duration: 0.3).delay(1.4)
            default: .easeInOut(duration: 0.3)
            }
        }
        .padding(8)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
        .accessibilityLabel("Animation: a box is drawn over some text and it is copied")
    }

    private func row(_ cells: [String], bold: Bool = false) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(cells.enumerated()), id: \.offset) { index, cell in
                Text(cell)
                    .font(.system(size: 12, weight: bold ? .semibold : .regular))
                    .frame(width: [80, 60, 76][index], alignment: .leading)
            }
        }
    }
}
