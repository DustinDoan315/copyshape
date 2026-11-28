# Developing Copyshape Community

This guide is for building the app yourself, changing it, and making releases. To just use the app, [download it](https://github.com/DustinDoan315/copyshape/releases/latest/download/Copyshape-Community.dmg) instead; you don't need Xcode or an Apple ID.

## Build from source

Requirements: macOS 14 or later, Xcode 16 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
git clone https://github.com/DustinDoan315/copyshape.git
cd copyshape
make run
```

`make run` generates the Xcode project, builds **Copyshape Community.app** and launches it. Look for the dashed-square icon in the menu bar.

The first launch opens a short welcome guide. macOS then asks for **Screen Recording**: turn on Copyshape Community in System Settings › Privacy & Security › Screen & System Audio Recording, then quit and reopen the app.

To keep it, drag `build/DerivedData/Build/Products/Debug/Copyshape Community.app` to your Applications folder.

### Build troubleshooting

**Captures fail or ask for Screen Recording again after a rebuild.** `make build` signs with the first Apple Development certificate in your keychain, which keeps the grant across rebuilds. Without one, the app is signed ad hoc, and macOS treats every rebuild as a new app. Clear the old entry and grant it again:

```bash
tccutil reset ScreenCapture com.dustindoan.copyshape.community
```

Then reopen the app and turn it on when macOS asks. A free Apple Developer account in Xcode › Settings › Accounts gives you an Apple Development certificate.

**Copyshape Community is on, but captures are still blocked.** Quit it from the menu bar icon and open it again. Some macOS versions apply the permission only after a restart.

**`xcodebuild` says it requires Xcode.** You have only the Command Line Tools. Install Xcode, then run `sudo xcode-select -s /Applications/Xcode.app`.

**`xcodegen: command not found`.** Run `brew install xcodegen`, or install it from [its releases](https://github.com/yonaskolb/XcodeGen/releases).

## Day to day

```bash
make test     # swift test for every package, including real-OCR tests
make build    # Debug build into build/DerivedData
make clean    # remove build output and the generated project
```

You can also run `xcodegen generate` and open `Copyshape.xcodeproj` in Xcode.

The demo GIF is drawn from [`docs/demo/demo.html`](demo/demo.html). Its popups and pasted text are real output from `Recognize` and `FormatEngine` for those frames. Rebuild it with `docs/demo/render.sh` (needs Brave or Chrome, and ffmpeg).

## How it works

```
hotkey → zone overlay → ScreenCaptureKit → Vision OCR → FormatEngine → renderers → pasteboard → result popup
```

| Package | What it does |
| --- | --- |
| [`Capture`](../Packages/Capture) | Global hotkeys, the zone overlay, and screen capture with ScreenCaptureKit |
| [`Recognize`](../Packages/Recognize) | Vision text and barcode recognition, reading order, emoji and checkbox recovery, blank or DRM-protected capture checks |
| [`FormatEngine`](../Packages/FormatEngine) | `CaptureDocument`, the model every renderer reads; a basic formatter (paragraphs and codes); Markdown, HTML, plain-text, TSV and CSV renderers |
| [`Output`](../Packages/Output) | Writes several types to the pasteboard at once, so each app takes the richest format it understands |
| [`App`](../App) | The SwiftUI and AppKit menu-bar app: capture controller, result popup, settings, welcome guide |

Each package is a plain Swift package with its own tests. You can use `Capture`, `Recognize` or `Output` in your own app.

## Releasing

Maintainers build the download with `make release`: a universal build signed with a Developer ID, packed in a DMG, then notarized and stapled. One-time setup stores an App Store Connect API key (Users and Access › Integrations › Team Keys, Developer role) in the keychain:

```bash
xcrun notarytool store-credentials copyshape-notary --key AuthKey_<KEYID>.p8 --key-id <KEYID> --issuer <ISSUER-ID>
```

For a new version:

1. Bump `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `project.yml`, and commit.
2. Run `make release`. With [homebrew-tap](https://github.com/DustinDoan315/homebrew-tap) checked out next to this repo, it also updates the cask's version and checksum.
3. Publish the DMG and its `.sha256` as a GitHub release tagged `v<version>`, then push the tap.
