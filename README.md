# Copyshape Community

**Copy text you can't select, from anywhere on your Mac.**

<p align="center">
  <img src="docs/demo.gif" width="800" alt="Copyshape Community: a box is drawn over a paragraph in a paused video, the text is copied and pasted into Notes, then a QR code on the next slide is copied as its link">
</p>

Copyshape is a macOS menu-bar app. Press a shortcut, draw a box over a video, image, PDF, slide or app, and the text inside it lands on your clipboard. QR codes and barcodes are read too. Everything runs on your Mac with Apple's Vision framework: no account, no network, nothing uploaded.

This repository is the open-source edition, under the MIT license.

## Features

- **Capture any zone.** Press ⌥⇧C, drag over the text, then paste. Press Space instead of dragging to capture the whole window under the pointer. ⌥⇧R captures the same zone again.
- **On-device OCR.** Text is read with Vision in reading order. Paragraphs are rebuilt, wrapped lines are joined, and words split by a hyphen are mended.
- **QR codes and barcodes.** The payload is copied first. A web link gets an Open Link button and is never opened without a click.
- **Plain text or Markdown.** Choose the default in Settings, or switch from the result popup.
- **Shortcuts you choose.** Change both shortcuts, the popup and Launch at Login in Settings (⌘,).

## Full Copyshape app

The full [Copyshape](https://dustindoan315.github.io/copyshape-support/) app adds a formatter that recognizes structure. Tables paste as real cells in Numbers, Excel and Sheets. Lists keep their bullets and checkboxes. Code keeps its indentation. That formatter isn't part of this repository.

Both editions share the same capture, OCR, renderers and clipboard code, so contributions here reach both.

## Install

Requirements: macOS 14 or later, Xcode 16 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
git clone https://github.com/DustinDoan315/copyshape.git
cd copyshape
make run
```

`make run` generates the Xcode project, builds the app and launches it. Look for the dashed-square icon in the menu bar.

The first launch opens a short welcome guide. macOS then asks for **Screen Recording**: grant it in System Settings › Privacy & Security, and relaunch.

`make build` signs with the first Apple Development certificate in your keychain, so the Screen Recording grant survives rebuilds. Without a certificate the build is signed ad hoc, and macOS forgets the grant after every rebuild.

## Develop

```bash
make test     # swift test for every package, including real-OCR tests
make build    # Debug build into build/DerivedData
make clean    # remove build output and the generated project
```

You can also run `xcodegen generate` and open `Copyshape.xcodeproj` in Xcode.

The demo GIF is drawn from [`docs/demo/demo.html`](docs/demo/demo.html). Its popups and pasted text are real output from `Recognize` and `FormatEngine` for those frames. Rebuild it with `docs/demo/render.sh` (needs Brave or Chrome, and ffmpeg).

### How it works

```
hotkey → zone overlay → ScreenCaptureKit → Vision OCR → FormatEngine → renderers → pasteboard → result popup
```

| Package | What it does |
| --- | --- |
| [`Capture`](Packages/Capture) | Global hotkeys, the zone overlay, and screen capture with ScreenCaptureKit |
| [`Recognize`](Packages/Recognize) | Vision text and barcode recognition, reading order, emoji and checkbox recovery, blank or DRM-protected capture checks |
| [`FormatEngine`](Packages/FormatEngine) | `CaptureDocument`, the model every renderer reads; a basic formatter (paragraphs and codes); Markdown, HTML, plain-text, TSV and CSV renderers |
| [`Output`](Packages/Output) | Writes several types to the pasteboard at once, so each app takes the richest format it understands |
| [`App`](App) | The SwiftUI and AppKit menu-bar app: capture controller, result popup, settings, welcome guide |

Each package is a plain Swift package with its own tests. You can use `Capture`, `Recognize` or `Output` in your own app.

## Contributing

Issues and pull requests are welcome. Run `make test` before you open a pull request. For a bigger change, open an issue first so we can agree on the approach.

Report OCR misses with a screenshot of what you captured and what you expected. Don't include anything private.

## Privacy

Captures are processed on your Mac and kept only on the clipboard. The app makes no network requests. Its privacy manifest is in [`App/PrivacyInfo.xcprivacy`](App/PrivacyInfo.xcprivacy).

## License

The code is MIT licensed; see [LICENSE](LICENSE). The Copyshape name and icon identify the official app. Please use a different name and icon if you ship your own build.
