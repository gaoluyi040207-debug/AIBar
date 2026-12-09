import AppKit
import WebKit

/// A dedicated, regular window for one account (opened from the menu bar).
@MainActor
final class BrowserWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate {
    let account: Account
    let webView: AIWebView
    var onClose: ((UUID) -> Void)?

    private var observations: [NSKeyValueObservation] = []
    private var backItem: NSToolbarItem?
    private var forwardItem: NSToolbarItem?

    private enum Item {
        static let back = NSToolbarItem.Identifier("back")
        static let forward = NSToolbarItem.Identifier("forward")
        static let reload = NSToolbarItem.Identifier("reload")
        static let home = NSToolbarItem.Identifier("home")
        static let safari = NSToolbarItem.Identifier("openInBrowser")
    }

    init(account: Account) {
        self.account = account
        webView = WebViewFactory.make(account: account)

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1080, height: 780),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = account.service.name
        window.subtitle = account.label
        window.contentView = webView
        window.minSize = NSSize(width: 480, height: 400)
        window.tabbingMode = .preferred
        window.tabbingIdentifier = "AIBar.browser"
        window.isReleasedWhenClosed = false
        window.toolbarStyle = .unified

        super.init(window: window)
        window.delegate = self

        let name = "Browser-\(account.id.uuidString)"
        if !window.setFrameUsingName(name) { window.center() }
        window.setFrameAutosaveName(name)

        let toolbar = NSToolbar(identifier: "AIBar.browserToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar

        observations = [
            webView.observe(\.title) { [weak self] webView, _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let title = webView.title ?? ""
                    self.window?.subtitle = title.isEmpty ? self.account.label : "\(self.account.label) — \(title)"
                }
            },
            webView.observe(\.canGoBack) { [weak self] webView, _ in
                MainActor.assumeIsolated { self?.backItem?.isEnabled = webView.canGoBack }
            },
            webView.observe(\.canGoForward) { [weak self] webView, _ in
                MainActor.assumeIsolated { self?.forwardItem?.isEnabled = webView.canGoForward }
            },
        ]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func windowWillClose(_ notification: Notification) {
        observations.removeAll()
        webView.stopLoading()
        onClose?(account.id)
    }

    // MARK: Toolbar

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [Item.back, Item.forward, .flexibleSpace, Item.home, Item.reload, Item.safari]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        func make(_ symbol: String, _ label: String, _ action: Selector) -> NSToolbarItem {
            let item = NSToolbarItem(itemIdentifier: id)
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
            item.label = label
            item.toolTip = label
            item.isBordered = true
            item.target = self
            item.action = action
            item.autovalidates = false
            return item
        }
        switch id {
        case Item.back:
            let item = make("chevron.left", "Back", #selector(goBack))
            item.isNavigational = true
            item.isEnabled = false
            backItem = item
            return item
        case Item.forward:
            let item = make("chevron.right", "Forward", #selector(goForward))
            item.isNavigational = true
            item.isEnabled = false
            forwardItem = item
            return item
        case Item.reload: return make("arrow.clockwise", "Reload", #selector(reload))
        case Item.home: return make("square.and.pencil", "New Chat", #selector(goHome))
        case Item.safari: return make("safari", "Open in Default Browser", #selector(openInBrowser))
        default: return nil
        }
    }

    @objc func goBack() { Haptics.tap(); webView.goBack() }
    @objc func goForward() { Haptics.tap(); webView.goForward() }
    @objc func reload() { Haptics.tap(); webView.reload() }
    @objc func goHome() { Haptics.tap(); webView.load(URLRequest(url: account.service.url)) }
    @objc func openInBrowser() {
        Haptics.tap()
        NSWorkspace.shared.open(webView.url ?? account.service.url)
    }
}
