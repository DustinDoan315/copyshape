# Copyshape Community

[![Download](https://img.shields.io/github/v/release/DustinDoan315/copyshape?label=download&color=1F5FD1)](https://github.com/DustinDoan315/copyshape/releases/latest/download/Copyshape-Community.dmg) [![CI](https://github.com/DustinDoan315/copyshape/actions/workflows/ci.yml/badge.svg)](https://github.com/DustinDoan315/copyshape/actions/workflows/ci.yml)

**Copy text you can't select, from anywhere on your Mac.** Free and open source.

<p align="center">
  <img src="docs/demo.gif" width="800" alt="Copyshape Community: a box is drawn over a paragraph in a paused video, the text is copied and pasted into Notes, then a QR code on the next slide is copied as its link">
</p>

Press a shortcut, draw a box over a video, image, PDF, slide or app, and the text inside it lands on your clipboard. QR codes and barcodes work too. Everything runs on your Mac: no account, no network, nothing uploaded.

## Install

**[⬇ Download Copyshape Community](https://github.com/DustinDoan315/copyshape/releases/latest/download/Copyshape-Community.dmg)** (free, macOS 14 or later, Apple silicon and Intel)

1. Open the downloaded file and drag **Copyshape Community** into **Applications**.
2. Open it from Applications.
3. When the welcome guide asks, turn on **Screen Recording**. That's how macOS lets an app read the box you draw.

No Xcode, no Apple ID, no setup. The app is signed and notarized by Apple, so it opens like any other app.

Prefer [Homebrew](https://brew.sh)?

```bash
brew install --cask dustindoan315/tap/copyshape-community
```

## Use it

- Press **⌃⇧C**, drag over any text, then paste with **⌘V**.
- Press **Space** instead of dragging to capture the whole window under the pointer.
- Press **⌃⇧R** to capture the same zone again, for example the next slide in a video.
- A QR code or barcode copies what it says, and a web link gets an **Open Link** button.
- Click the dashed-square icon in the menu bar for Settings: change the shortcuts, copy as plain text or Markdown, and turn on Launch at Login.

## If something doesn't work

**It asks to move to Applications.** You opened it from the downloaded file. Drag it into Applications, then open it from there; otherwise macOS can forget its permission.

**Captures are blocked or come out empty.** Open System Settings › Privacy & Security › Screen & System Audio Recording, make sure **Copyshape Community** is on, then quit the app from its menu bar icon and open it again.

**The shortcut does nothing.** Another app may use it. Pick a different one in Settings.

**Text came out wrong.** Please [report an OCR miss](https://github.com/DustinDoan315/copyshape/issues/new?template=ocr-miss.yml) with a screenshot. Crop out anything private.

## The full Copyshape app

The paid [Copyshape](https://dustindoan315.github.io/copyshape-support/) app also recognizes structure. Tables paste as real cells in Numbers, Excel and Sheets, lists keep their bullets and checkboxes, and code keeps its indentation. Both apps can be installed side by side.

## Privacy

Captures are processed on your Mac and kept only on the clipboard. The app makes no network requests. Its privacy manifest is in [`App/PrivacyInfo.xcprivacy`](App/PrivacyInfo.xcprivacy).

## Contributing

Want to build it yourself or improve it? See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) to build from source, and [CONTRIBUTING.md](CONTRIBUTING.md) for how to help. Issues labeled [good first issue](https://github.com/DustinDoan315/copyshape/labels/good%20first%20issue) are a good place to start.

## License

The code is MIT licensed; see [LICENSE](LICENSE). The Copyshape name and icon identify the official app. Please use a different name and icon if you ship your own build.
