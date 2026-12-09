import AppKit
import SwiftUI
import Combine
import Carbon.HIToolbox
import ServiceManagement
import WebKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = AccountStore.shared
    private var statusItem: NSStatusItem!
    private var panelController: FloatingPanelController!
    private var hotKey: HotKey?
    private var browserWindows: [UUID: BrowserWindowController] = [:]
    private var settingsWindow: NSWindow?
    private var accountsMenu = NSMenu(title: "Accounts")
    private var cancellables = Set<AnyCancellable>()

    // MARK: Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        panelController = FloatingPanelController()
        panelController.onOpenInWindow = { [weak self] in self?.openWindow(for: $0) }
        panelController.onManageAccounts = { [weak self] in self?.showSettings() }

        hotKey = HotKey(keyCode: kVK_Space, modifiers: optionKey) { [weak self] in
            self?.panelController.toggle()
        }

        buildMainMenu()
        setupStatusItem()

        store.$accounts
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.rebuildAccountsMenu() }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: .accountRemoved)
            .compactMap { $0.userInfo?["id"] as? UUID }
            .sink { [weak self] id in self?.purge(id) }
            .store(in: &cancellables)

        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: "hasLaunched") {
            defaults.set(true, forKey: "hasLaunched")
            panelController.show()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panelController.show()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // MARK: Status item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "bubble.left.and.bubble.right",
                                accessibilityDescription: "AIBar")
            image?.isTemplate = true
            button.image = image
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === statusItem.menu else { return }
        menu.removeAllItems()

        let toggle = NSMenuItem(title: panelController.panel.isVisible ? "Hide Floating Chat" : "Show Floating Chat",
                                action: #selector(toggleFloating), keyEquivalent: " ")
        toggle.keyEquivalentModifierMask = [.option]
        toggle.target = self
        toggle.image = NSImage(systemSymbolName: "rectangle.on.rectangle", accessibilityDescription: nil)
        menu.addItem(toggle)

        if hotKey?.isRegistered == false {
            let warn = NSMenuItem(title: "⌥Space is taken by another app", action: nil, keyEquivalent: "")
            warn.isEnabled = false
            menu.addItem(warn)
        }

        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "Open in Window"))
        if store.accounts.isEmpty {
            let none = NSMenuItem(title: "No Accounts", action: nil, keyEquivalent: "")
            none.isEnabled = false
            menu.addItem(none)
        }
        for account in store.accounts {
            let item = NSMenuItem(title: account.title, action: #selector(openWindowFromMenu(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = account.id
            item.image = NSImage(systemSymbolName: account.service.symbol, accessibilityDescription: nil)
            item.state = browserWindows[account.id] != nil ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())
        let manage = NSMenuItem(title: "Manage Accounts…", action: #selector(showSettings), keyEquivalent: ",")
        manage.target = self
        manage.image = NSImage(systemSymbolName: "person.2", accessibilityDescription: nil)
        menu.addItem(manage)

        let login = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        login.image = NSImage(systemSymbolName: "power", accessibilityDescription: nil)
        menu.addItem(login)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit AIBar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    // MARK: Main menu (provides ⌘C/⌘V/⌘R/⌘1… key equivalents even as a menu bar app)

    private func buildMainMenu() {
        let main = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About AIBar", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(item("Settings…", #selector(showSettings), ","))
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide AIBar", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit AIBar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(submenu(appMenu, title: "AIBar"))

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        let plain = edit.addItem(withTitle: "Paste and Match Style",
                                 action: #selector(NSTextView.pasteAsPlainText(_:)), keyEquivalent: "v")
        plain.keyEquivalentModifierMask = [.command, .option, .shift]
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Find…", action: #selector(NSResponder.performTextFinderAction(_:)), keyEquivalent: "f")
            .tag = NSTextFinder.Action.showFindInterface.rawValue
        main.addItem(submenu(edit, title: "Edit"))

        let view = NSMenu(title: "View")
        view.addItem(item("Reload Page", #selector(reloadPage), "r"))
        view.addItem(.separator())
        view.addItem(item("Actual Size", #selector(resetZoom), "0"))
        view.addItem(item("Zoom In", #selector(zoomIn), "="))
        view.addItem(item("Zoom Out", #selector(zoomOut), "-"))
        main.addItem(submenu(view, title: "View"))

        let history = NSMenu(title: "History")
        history.addItem(item("Back", #selector(goBack), "["))
        history.addItem(item("Forward", #selector(goForward), "]"))
        main.addItem(submenu(history, title: "History"))

        main.addItem(submenu(accountsMenu, title: "Accounts"))

        let window = NSMenu(title: "Window")
        window.addItem(item("Toggle Floating Chat", #selector(toggleFloating), " ", [.option]))
        window.addItem(item("Toggle Always on Top", #selector(togglePinned), "p", [.command, .shift]))
        window.addItem(.separator())
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        main.addItem(submenu(window, title: "Window"))
        NSApp.windowsMenu = window

        NSApp.mainMenu = main
        rebuildAccountsMenu()
    }

    private func rebuildAccountsMenu() {
        accountsMenu.removeAllItems()
        for (index, account) in store.accounts.enumerated() {
            let key = index < 9 ? "\(index + 1)" : ""
            let entry = item(account.title, #selector(switchAccountFromMenu(_:)), key)
            entry.tag = index
            accountsMenu.addItem(entry)
        }
        accountsMenu.addItem(.separator())
        accountsMenu.addItem(item("Next Account", #selector(nextAccount), "\t", [.control]))
        accountsMenu.addItem(item("Previous Account", #selector(previousAccount), "\t", [.control, .shift]))
        accountsMenu.addItem(.separator())
        accountsMenu.addItem(item("Open Current Account in Window", #selector(openCurrentInWindow), "o", [.command, .shift]))
        accountsMenu.addItem(item("Manage Accounts…", #selector(showSettings), ""))
    }

    private func item(_ title: String, _ action: Selector, _ key: String,
                      _ modifiers: NSEvent.ModifierFlags = [.command]) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.target = self
        return item
    }

    private func submenu(_ menu: NSMenu, title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        menu.title = title
        item.submenu = menu
        return item
    }

    // MARK: Actions

    @objc private func toggleFloating() { panelController.toggle() }
    @objc private func togglePinned() { Haptics.toggle(); store.pinned.toggle() }

    @objc private func switchAccountFromMenu(_ sender: NSMenuItem) {
        panelController.switchTo(index: sender.tag)
        if !panelController.isFrontmost { panelController.show() }
    }

    @objc private func nextAccount() { panelController.cycle(by: 1) }
    @objc private func previousAccount() { panelController.cycle(by: -1) }
    @objc private func openCurrentInWindow() { panelController.openActiveInWindow() }

    @objc private func openWindowFromMenu(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              let account = store.accounts.first(where: { $0.id == id }) else { return }
        openWindow(for: account)
    }

    @objc private func reloadPage() { currentWebView()?.reload() }
    @objc private func goBack() { currentWebView()?.goBack() }
    @objc private func goForward() { currentWebView()?.goForward() }
    @objc private func resetZoom() { currentWebView()?.pageZoom = 1 }
    @objc private func zoomIn() { if let w = currentWebView() { w.pageZoom = min(w.pageZoom + 0.1, 3) } }
    @objc private func zoomOut() { if let w = currentWebView() { w.pageZoom = max(w.pageZoom - 0.1, 0.5) } }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }

    private func currentWebView() -> WKWebView? {
        guard let key = NSApp.keyWindow else { return nil }
        if key === panelController.panel {
            return store.active.flatMap { WebViewPool.shared.existing($0.id) }
        }
        if let controller = browserWindows.values.first(where: { $0.window === key }) {
            return controller.webView
        }
        return key.contentView as? WKWebView
    }

    // MARK: Windows

    func openWindow(for account: Account) {
        let controller: BrowserWindowController
        if let existing = browserWindows[account.id] {
            controller = existing
        } else {
            controller = BrowserWindowController(account: account)
            controller.onClose = { [weak self] id in
                guard let self else { return }
                self.browserWindows[id] = nil
                DispatchQueue.main.async { self.updateActivationPolicy() }
            }
            browserWindows[account.id] = controller
        }
        // Dedicated windows behave like a normal app: Dock icon and ⌘Tab.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
    }

    private func updateActivationPolicy() {
        let settingsOpen = settingsWindow?.isVisible ?? false
        if browserWindows.isEmpty && !settingsOpen {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    @objc func showSettings() {
        if settingsWindow == nil {
            let view = SettingsView(hotKeyAvailable: hotKey?.isRegistered ?? false)
                .environmentObject(store)
            let hosting = NSHostingController(rootView: view)
            let window = NSWindow(contentViewController: hosting)
            window.title = "AIBar Settings"
            window.styleMask = [.titled, .closable, .resizable]
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 540, height: 620))
            window.center()
            window.setFrameAutosaveName("Settings")
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window,
                                                   queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    DispatchQueue.main.async { self?.updateActivationPolicy() }
                }
            }
            settingsWindow = window
        }
        // Keep settings above the floating window so it isn't hidden behind it.
        settingsWindow?.level = store.pinned && panelController.panel.isVisible ? .floating : .normal
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func purge(_ id: UUID) {
        browserWindows[id]?.close()
        browserWindows[id] = nil
        WebViewPool.shared.discard(id)
        WebViewFactory.deleteDataStore(for: id)
    }
}
