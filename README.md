<div align="center">

<img src="docs/images/icon.png" width="128" alt="AIBar icon">

# AIBar

**Your AI assistants, one keystroke away.**<br>
A floating Liquid Glass window for ChatGPT, Claude, Gemini and Perplexity on macOS — signed in with your own accounts.

[![Build](https://github.com/gaoluyi040207-debug/AIBar/actions/workflows/build.yml/badge.svg)](https://github.com/gaoluyi040207-debug/AIBar/actions/workflows/build.yml)
![macOS 26+](https://img.shields.io/badge/macOS-26%2B-black?logo=apple)
![Swift 6.2](https://img.shields.io/badge/Swift-6.2-F05138?logo=swift&logoColor=white)
![No dependencies](https://img.shields.io/badge/dependencies-none-brightgreen)
![License: MIT](https://img.shields.io/badge/License-MIT-blue)

[Features](#features) · [Install](#install) · [Usage](#usage) · [How it works](#how-it-works) · [FAQ](#faq) · [Contributing](#contributing)

<!-- SCREENSHOT: hero — floating window over a desktop app.
<img src="docs/images/hero.png" width="720" alt="AIBar floating over a code editor">
-->

</div>

---

AIBar lives in your menu bar. Press <kbd>⌥ Space</kbd> from any app and a chat window
floats above everything, with the cursor already in the prompt box. Ask, copy, press
<kbd>Esc</kbd>, and you're back where you were.

It loads each assistant's own website, so you use the plans you already pay for:
**no API keys, no middleman server, no telemetry.**

## Features

<table>
<tr>
<td width="50%" valign="top">

### ⌥ Space, from anywhere
Opens over any app — including full-screen ones and every Space — without stealing
focus. The prompt box is focused and ready to type.

<!-- <img src="docs/images/floating.png" alt="Floating window"> -->

</td>
<td width="50%" valign="top">

### Instant account switching
Click a pill in the bottom bar, press <kbd>⌘1</kbd>–<kbd>⌘9</kbd>, or cycle with
<kbd>⌃Tab</kbd>. Each account stays loaded, so switching takes no time.

<!-- <img src="docs/images/switcher.png" alt="Account switcher"> -->

</td>
</tr>
<tr>
<td width="50%" valign="top">

### Multiple accounts per service
Personal and work accounts signed in side by side. Every account gets its own isolated
cookies and storage.

<!-- <img src="docs/images/settings.png" alt="Settings"> -->

</td>
<td width="50%" valign="top">

### Dedicated windows when you need room
*Open in Window* gives an account a full resizable window with back, forward, home and
reload — and windows can be merged into tabs.

<!-- <img src="docs/images/window.png" alt="Dedicated window"> -->

</td>
</tr>
</table>

**Also:** Google / Apple / Microsoft sign-in popups · file uploads · downloads to
`~/Downloads` · voice mode · external links open in your browser · launch at login ·
always-on-top pin · page zoom · Force Touch haptics · Reduce Transparency support.

### Supported services

| Service | Opens at |
| --- | --- |
| ChatGPT | `chatgpt.com` |
| Claude | `claude.ai` |
| Gemini | `gemini.google.com` |
| Perplexity | `perplexity.ai` |

## Install

> **Requires** macOS 26 (Tahoe) or later and Xcode 26 / Swift 6.2+ to build.

```bash
git clone https://github.com/gaoluyi040207-debug/AIBar.git
cd AIBar
scripts/build.sh --install --run
```

This builds the app, copies it to `/Applications`, and opens it. Look for the
speech-bubble icon in your menu bar.

<details>
<summary><b>Other build options</b></summary>

| Command | What it does |
| --- | --- |
| `scripts/build.sh` | Builds `build/AIBar.app` |
| `scripts/build.sh --run` | Builds and opens it from `build/` |
| `scripts/build.sh --install --run` | Builds, installs to `/Applications`, opens it |

You can also open `Package.swift` in Xcode. The app is signed ad hoc and not notarised,
so on first launch macOS may ask you to confirm — right-click the app and choose **Open**.

</details>

## Usage

| Shortcut | Action |
| --- | --- |
| <kbd>⌥ Space</kbd> | Show / hide the floating window |
| <kbd>Esc</kbd> | Hide the floating window |
| <kbd>⌘1</kbd> … <kbd>⌘9</kbd> | Switch to account 1–9 |
| <kbd>⌃Tab</kbd> / <kbd>⌃⇧Tab</kbd> | Next / previous account |
| <kbd>⌘R</kbd> | Reload |
| <kbd>⌘+</kbd> / <kbd>⌘−</kbd> / <kbd>⌘0</kbd> | Zoom in / out / reset |

- **Move** the window by dragging its header; **double-click** the header to zoom.
- **Add, rename, reorder or remove accounts** from **Settings** in the menu bar menu.
- **Pin** keeps the window above others; unpin it to let it fall behind.

## How it works

```
 ⌥ Space ──► HotKey ──► FloatingPanel (non-activating NSPanel, Liquid Glass)
                           │
                           ├─ SwitcherBar ──► AccountStore (UserDefaults)
                           │
                           └─ WebViewPool ──► one WKWebView per account
                                                 └─ WKWebsiteDataStore(forIdentifier: account.id)
```

- **Isolation:** each account has its own persistent WebKit data store, keyed by UUID.
- **Speed:** web views are pooled, so switching swaps a view instead of reloading a page.
- **Link policy:** service and sign-in domains stay in the app; everything else opens
  in your default browser.
- **No permissions needed** for the global shortcut — it uses Carbon's `RegisterEventHotKey`.

Built with AppKit, SwiftUI and WebKit only — no third-party dependencies. Read the full
[architecture notes](docs/ARCHITECTURE.md).

<details>
<summary><b>Project structure</b></summary>

```
.
├── Package.swift              SwiftPM manifest
├── Sources/AIBar/
│   ├── main.swift             Entry point
│   ├── AppDelegate.swift      Menu bar item, shortcuts, windows
│   ├── FloatingPanel.swift    Floating window and account switcher
│   ├── BrowserWindow.swift    Dedicated per-account windows
│   ├── WebKitSupport.swift    Web views, data stores, popups, downloads
│   ├── Models.swift           Services, accounts, persistence
│   ├── SettingsView.swift     Account management, launch at login
│   ├── HotKey.swift           Global ⌥ Space hotkey
│   └── Theme.swift            Haptics, metrics, glass buttons
├── Resources/                 Info.plist, app icon
├── scripts/                   build.sh, make_icon.swift
└── docs/                      Architecture, privacy, images
```

</details>

## FAQ

<details>
<summary><b>⌥ Space doesn't open the window.</b></summary>

Another app already owns the shortcut — the ChatGPT desktop app does by default. The
AIBar menu shows a warning when this happens. Turn the shortcut off in the other app,
then relaunch AIBar.
</details>

<details>
<summary><b>Is my data sent anywhere?</b></summary>

Only to the AI services you open, directly from WebKit — the same as using Safari.
AIBar has no server, analytics or telemetry. See [docs/PRIVACY.md](docs/PRIVACY.md).
</details>

<details>
<summary><b>Can I add another chat website?</b></summary>

Not from the UI yet. Services are defined in
[`Models.swift`](Sources/AIBar/Models.swift) — add an `AIService` and list it in
`builtIns`. Pull requests that make this user-configurable are welcome.
</details>

<details>
<summary><b>A page is blank or stuck.</b></summary>

Press <kbd>⌘R</kbd>. If a page's web process crashes, AIBar reloads it automatically.
</details>

<details>
<summary><b>How do I sign out or remove an account?</b></summary>

Remove it in **Settings**. This deletes that account's cookies and site data from your Mac.
</details>

## Contributing

Issues and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) for setup,
code style and commit conventions, and [CHANGELOG.md](CHANGELOG.md) for release history.

## Disclaimer

AIBar is an independent project and is not affiliated with or endorsed by OpenAI,
Anthropic, Google or Perplexity. It displays their public websites; your use of each
service is subject to its own terms.

## License

[MIT](LICENSE)
