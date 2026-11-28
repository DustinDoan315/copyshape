# Contributing to Copyshape Community

Thanks for helping. Bug reports, OCR misses, docs fixes and pull requests are all welcome.

## Set up

You need macOS 14 or later, Xcode 16 or later, and XcodeGen (`brew install xcodegen`).

```bash
git clone https://github.com/DustinDoan315/copyshape.git
cd copyshape
make run     # build and launch Copyshape Community.app
make test    # run every package's tests
```

More detail, including build troubleshooting and releases, is in [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## Where things live

| You want to change | Look in |
| --- | --- |
| The hotkey, the zone overlay or screen capture | `Packages/Capture` |
| What text is recognized, or reading order | `Packages/Recognize` |
| How text becomes paragraphs, or the Markdown, HTML and CSV output | `Packages/FormatEngine` |
| What lands on the clipboard | `Packages/Output` |
| Menus, the result popup, Settings or the welcome guide | `App` |

Each package is a plain Swift package. Run one package's tests with `swift test --package-path Packages/Recognize`.

## Pull requests

1. For anything bigger than a small fix, open an issue first so we can agree on the approach.
2. Keep each pull request to one change, with a test when the change touches a package.
3. Run `make test` before you push. CI builds and tests on Xcode 16 and the latest Xcode.
4. Describe what changed and how you checked it. For UI changes, add a screenshot.

## Reporting an OCR miss

Use the **OCR miss** issue template. Attach an image of what you captured, and paste what Copyshape copied and what you expected. Crop out anything private before you upload it.

## Scope

This repository is the open-source edition. The table, list and code formatter in the paid Copyshape app isn't part of it, so pull requests that add that kind of detection here won't be merged. Everything else, including capture, OCR quality, QR codes, accessibility and the app itself, is in scope.

By contributing, you agree that your contribution is licensed under the [MIT License](LICENSE).
