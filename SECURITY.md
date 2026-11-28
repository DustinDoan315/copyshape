# Security policy

## Supported versions

Security fixes go into the latest release of Copyshape Community. Download it from [Releases](https://github.com/DustinDoan315/copyshape/releases/latest).

## Reporting a vulnerability

Please don't open a public issue. Report it privately through GitHub: **Security › Report a vulnerability** on this repository ([direct link](https://github.com/DustinDoan315/copyshape/security/advisories/new)).

Include what you found, how to reproduce it, and which version you tested. You'll get a reply within 7 days.

## What the app can access

- **Screen Recording:** only the area you draw, only when you press the capture shortcut.
- **Network:** none. The app makes no network requests.
- **Storage:** your settings, in the app's sandbox container. Captured text stays on the clipboard and is never written to disk.

Releases are built with `make release` from this repository, signed with the developer's Developer ID, notarized by Apple, and sandboxed with the hardened runtime.
