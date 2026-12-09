<div align="center">

<img src="docs/images/icon.png" width="128" alt="AIBar icon">

# AIBar

**A floating, native macOS window for ChatGPT, Claude, Gemini and Perplexity — using your own accounts.**

[![Build](https://github.com/gaoluyi040207-debug/AIBar/actions/workflows/build.yml/badge.svg)](https://github.com/gaoluyi040207-debug/AIBar/actions/workflows/build.yml)
![macOS 26+](https://img.shields.io/badge/macOS-26%2B-black?logo=apple)
![Swift 6.2](https://img.shields.io/badge/Swift-6.2-F05138?logo=swift&logoColor=white)
![License: MIT](https://img.shields.io/badge/License-MIT-blue)

</div>

AIBar lives in the menu bar. Press <kbd>⌥ Space</kbd> from any app and a Liquid Glass
chat window floats above everything, with the cursor already in the prompt box. It loads
the assistants' own websites, so you sign in with your existing accounts — no API keys,
no subscriptions to anything new, and no data passes through a third-party server.

## Features

- **Floating chat (<kbd>⌥ Space</kbd>).** Opens from any app without stealing focus, stays
  above other windows, follows you across Spaces and full-screen apps. Press
  <kbd>⌥ Space</kbd> again, <kbd>Esc</kbd>, or × to hide it. Drag the header to move it;
  double-click it to zoom.
- **Quick account switcher.** Click an account in the bottom bar, press
  <kbd>⌘1</kbd>–<kbd>⌘9</kbd>, or cycle with <kbd>⌃Tab</kbd> / <kbd>⌃⇧Tab</kbd>. Each
  account keeps its page loaded, so switching is instant.
- **Multiple accounts per service.** Every account has its own isolated cookies and
  storage, so a personal and a work account can be signed in at the same time.
- **Dedicated windows.** *Open in Window* gives an account a normal resizable window with
  back / forward / home / reload. These windows can be merged into tabs.
- **Everything a browser does.** Sign-in popups (Google, Apple, Microsoft), file uploads,
  downloads to `~/Downloads`, and voice mode via the microphone. External links open in
  your default browser.
- **Small comforts.** Launch at login, a pin to toggle always-on-top, <kbd>⌘R</kbd> reload,
  <kbd>⌘+</kbd> / <kbd>⌘−</kbd> / <kbd>⌘0</kbd> zoom, and Force Touch haptics on every press.

## Requirements

- macOS 26 (Tahoe) or later — the UI uses Liquid Glass (`NSGlassEffectView`)
- Xcode 26 or the Swift 6.2+ toolchain (to build from source)

## Installation

AIBar is distributed as source. Clone and build it:

```bash
git clone https://github.com/gaoluyi040207-debug/AIBar.git
cd AIBar
scripts/build.sh --install --run
```

| Command | What it does |
| --- | --- |
| `scripts/build.sh` | Builds `build/AIBar.app` |
| `scripts/build.sh --run` | Builds and opens the app |
| `scripts/build.sh --install --run` | Builds, copies to `/Applications`, and opens it |

The script builds with SwiftPM, wraps the binary in an app bundle, and signs it ad hoc.
Because it is not notarised, macOS may ask you to confirm the first launch
(right-click the app → **Open**).

## Usage

| Shortcut | Action |
| --- | --- |
| <kbd>⌥ Space</kbd> | Show / hide the floating window |
| <kbd>Esc</kbd> | Hide the floating window |
| <kbd>⌘1</kbd> … <kbd>⌘9</kbd> | Switch to account 1–9 |
| <kbd>⌃Tab</kbd> / <kbd>⌃⇧Tab</kbd> | Next / previous account |
| <kbd>⌘R</kbd> | Reload the page |
| <kbd>⌘+</kbd> / <kbd>⌘−</kbd> / <kbd>⌘0</kbd> | Zoom in / out / reset |

Add, rename, reorder and remove accounts from **Settings** in the menu bar item.

## Troubleshooting

- **<kbd>⌥ Space</kbd> does nothing.** Another app has claimed the shortcut (the ChatGPT
  desktop app does by default) and the menu bar item shows a warning. Turn the shortcut
  off in that app, then relaunch AIBar.
- **A site shows a blank page.** Use <kbd>⌘R</kbd>. If the web process crashed, AIBar
  reloads it automatically.

## Privacy

AIBar has no servers, analytics or telemetry. Cookies and site data are stored locally in
a separate WebKit data store per account; removing an account deletes its data from your
Mac. See [docs/PRIVACY.md](docs/PRIVACY.md).

## Documentation

- [Architecture](docs/ARCHITECTURE.md) — how the app is put together
- [Privacy](docs/PRIVACY.md) — what is stored and where
- [Contributing](CONTRIBUTING.md) — building, code style, pull requests
- [Changelog](CHANGELOG.md)

## Project structure

```
.
├── Package.swift            # SwiftPM manifest
├── Sources/AIBar/           # App source code
├── Resources/               # Info.plist and app icon
├── scripts/
│   ├── build.sh             # Build, bundle, sign, install
│   └── make_icon.swift      # Renders AppIcon.icns
└── docs/                    # Architecture and privacy notes
```

## Disclaimer

AIBar is an independent project. It is not affiliated with or endorsed by OpenAI,
Anthropic, Google or Perplexity. It displays their public websites; use of each service
is subject to that service's terms.

## License

[MIT](LICENSE)
