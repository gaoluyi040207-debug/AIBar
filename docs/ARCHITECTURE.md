# Architecture

AIBar is a small AppKit + SwiftUI app built with Swift Package Manager. It has no
dependencies beyond Apple frameworks (AppKit, SwiftUI, WebKit, Carbon, ServiceManagement).

## Overview

```
main.swift ──► AppDelegate
                 ├── NSStatusItem (menu bar menu)
                 ├── HotKey (⌥ Space, Carbon)
                 ├── FloatingPanelController ──► FloatingPanel (NSPanel)
                 │      └── FloatingRootView (SwiftUI): HeaderBar · WebCard · SwitcherBar
                 ├── BrowserWindowController (one per "Open in Window")
                 └── Settings window (SettingsView)

AccountStore (ObservableObject, UserDefaults)  ◄── shared state
WebViewPool ──► WebViewFactory ──► AIWebView + WebDelegate
                       └── WKWebsiteDataStore(forIdentifier: account.id)
```

## Source files

| File | Responsibility |
| --- | --- |
| `main.swift` | Starts `NSApplication` with `AppDelegate` |
| `AppDelegate.swift` | Menu bar item, main menu and shortcuts, dedicated windows, settings |
| `FloatingPanel.swift` | Floating `NSPanel`, header, web card, loading line, account switcher |
| `BrowserWindow.swift` | Resizable per-account windows with a navigation toolbar |
| `WebKitSupport.swift` | Web views, per-account data stores, link policy, popups, downloads |
| `Models.swift` | `AIService`, `Account`, and the persisted `AccountStore` |
| `SettingsView.swift` | Add / rename / reorder / remove accounts; launch at login |
| `HotKey.swift` | System-wide hotkey via `RegisterEventHotKey` |
| `Theme.swift` | Haptics, spacing metrics, glass icon button, injected page tweaks |

## Key design decisions

### One data store per account
Each `Account` has a UUID, and `WebViewFactory` creates a persistent
`WKWebsiteDataStore(forIdentifier:)` for it. Cookies, local storage and caches are fully
isolated, which is what allows several accounts on the same site to be signed in at once.
Removing an account calls `WKWebsiteDataStore.remove(forIdentifier:)`.

### Live web views are pooled
`WebViewPool` keeps one `AIWebView` per account alive for the floating window, so switching
accounts only swaps the view in `WebContainer` — no reload, and conversations keep their state.

### Link policy
`LinkPolicy` decides what stays in the app. Navigation to the service's own domain or to a
known sign-in domain (Google, Apple, Microsoft, Auth0, Okta, Cloudflare challenges, …) stays
inside; everything else opens in the default browser. Sign-in popups open in a
`PopupWindowController` that shares the opener's configuration and data store.

### Floating panel behaviour
`FloatingPanel` is a non-activating `NSPanel` that joins all Spaces and full-screen apps, so
it can appear over any app without taking focus from it. After showing, `AIWebView.focusPrompt()`
runs a small script that focuses the site's prompt box.

### Global hotkey without permissions
`HotKey` uses Carbon's `RegisterEventHotKey`, which works system-wide and does not need
Accessibility permission. If registration fails (another app owns ⌥ Space), the menu shows
a warning.

## Persistence

`AccountStore` stores the account list, active account and pin state in `UserDefaults`
(keys suffixed `.v1` so the format can be migrated later). Website data lives in WebKit's
own storage, keyed by account UUID.

## Building

`scripts/build.sh` runs `swift build -c release`, assembles `build/AIBar.app` from the
binary, `Resources/Info.plist` and `Resources/AppIcon.icns`, and signs it ad hoc.
`scripts/make_icon.swift` regenerates the icon if it is missing.
