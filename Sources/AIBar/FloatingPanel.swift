import AppKit
import SwiftUI
import Combine

/// Borderless, non-activating panel: it takes typing focus without pulling AIBar to the
/// front, so the app underneath stays active. Escape the page doesn't use hides it.
final class FloatingPanel: NSPanel {
    var onCancel: () -> Void = {}
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel() }
}

/// The Option+Space chat window: always on top, on every Space, over full-screen apps.
@MainActor
final class FloatingPanelController: NSObject, NSWindowDelegate {
    static let cornerRadius: CGFloat = 20

    let panel: FloatingPanel
    private let store = AccountStore.shared
    private var cancellables = Set<AnyCancellable>()
    private let hosting: NSHostingView<AnyView>
    private var background: NSView

    var onOpenInWindow: ((Account) -> Void)?
    var onManageAccounts: (() -> Void)?

    override init() {
        panel = FloatingPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 720),
                              styleMask: [.titled, .closable, .resizable, .nonactivatingPanel, .fullSizeContentView],
                              backing: .buffered, defer: false)
        hosting = NSHostingView(rootView: AnyView(EmptyView()))
        background = NSView()
        super.init()

        panel.delegate = self
        panel.onCancel = { [weak self] in self?.hide() }
        panel.title = "AIBar"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(kind)?.isHidden = true
        }
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.minSize = NSSize(width: 360, height: 440)
        panel.animationBehavior = .utilityWindow
        panel.tabbingMode = .disallowed

        hosting.rootView = AnyView(FloatingRootView(controller: self).environmentObject(store))
        hosting.sizingOptions = []
        hosting.safeAreaRegions = []
        installBackground()

        if !panel.setFrameUsingName("FloatingPanel") { positionNearMouse() }
        panel.setFrameAutosaveName("FloatingPanel")

        store.$pinned
            .sink { [weak self] pinned in self?.panel.level = pinned ? .floating : .normal }
            .store(in: &cancellables)
        store.$activeID.combineLatest(store.$accounts)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _ in self?.panel.title = self?.store.active?.title ?? "AIBar" }
            .store(in: &cancellables)

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(accessibilityDisplayChanged),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    /// Liquid Glass behind everything, tinted 55% with the window colour so the page and
    /// controls stay readable over busy desktops. Reduce Transparency gets a solid window.
    private func installBackground() {
        hosting.removeFromSuperview()
        let view: NSView
        if NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
            let plain = NSView()
            plain.wantsLayer = true
            plain.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
            plain.layer?.cornerRadius = Self.cornerRadius
            plain.layer?.cornerCurve = .continuous
            plain.layer?.masksToBounds = true
            hosting.frame = plain.bounds
            hosting.autoresizingMask = [.width, .height]
            plain.addSubview(hosting)
            view = plain
        } else {
            let glass = NSGlassEffectView()
            glass.style = .regular
            glass.cornerRadius = Self.cornerRadius
            glass.tintColor = NSColor.windowBackgroundColor.withAlphaComponent(0.55)
            glass.contentView = hosting
            view = glass
        }
        background = view
        panel.contentView = view
        panel.invalidateShadow()
    }

    @objc private func accessibilityDisplayChanged() {
        installBackground()
    }

    private func positionNearMouse() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { panel.center(); return }
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: visible.maxX - size.width - 24,
                                     y: visible.maxY - size.height - 24))
    }

    var isFrontmost: Bool { panel.isVisible && panel.isKeyWindow }

    func toggle() {
        isFrontmost ? hide() : show()
    }

    func show() {
        // If the window was left on a screen that's gone, bring it back.
        if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(panel.frame) }) {
            positionNearMouse()
        }
        panel.makeKeyAndOrderFront(nil)
        focusActive()
    }

    func hide() {
        panel.orderOut(nil)
    }

    func switchTo(_ id: UUID) {
        guard id != store.activeID else { focusActive(); return }
        store.select(id)
        DispatchQueue.main.async { self.focusActive() }
    }

    func switchTo(index: Int) {
        guard store.accounts.indices.contains(index) else { return }
        Haptics.select()
        switchTo(store.accounts[index].id)
    }

    func cycle(by offset: Int) {
        Haptics.select()
        store.cycle(by: offset)
        DispatchQueue.main.async { self.focusActive() }
    }

    func focusActive() {
        guard let account = store.active, let webView = WebViewPool.shared.existing(account.id) else { return }
        webView.focusPrompt()
    }

    func reloadActive() {
        guard let account = store.active else { return }
        WebViewPool.shared.existing(account.id)?.reload()
    }

    func goHome(_ account: Account) {
        WebViewPool.shared.webView(for: account).load(URLRequest(url: account.service.url))
        if account.id == store.activeID {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.focusActive() }
        }
    }

    func openActiveInWindow() {
        if let account = store.active { onOpenInWindow?(account) }
    }

    /// Native menu for adding an account, opened where the pointer is.
    func showAddMenu() {
        let menu = NSMenu()
        menu.addItem(.sectionHeader(title: "Add Account"))
        for service in AIService.builtIns {
            let item = ClosureMenuItem(title: service.name) { [weak self] in
                guard let self else { return }
                let account = self.store.add(service: service, label: "")
                self.switchTo(account.id)
            }
            item.image = NSImage(systemSymbolName: service.symbol, accessibilityDescription: nil)
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(title: "Manage Accounts…") { [weak self] in self?.onManageAccounts?() })
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    // Closing hides rather than destroys, so conversations survive.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hide()
        return false
    }
}

/// A menu item that runs a closure and taps the trackpad when chosen.
final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, key: String = "", handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: key)
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func run() {
        MainActor.assumeIsolated { Haptics.tap() }
        handler()
    }
}

// MARK: - SwiftUI content

struct FloatingRootView: View {
    @EnvironmentObject var store: AccountStore
    let controller: FloatingPanelController

    var body: some View {
        VStack(spacing: 0) {
            HeaderBar(controller: controller)
            Group {
                if let account = store.active {
                    WebCard(account: account)
                } else {
                    EmptyAccountsView(controller: controller)
                }
            }
            .padding(.horizontal, Metrics.inset)
            SwitcherBar(controller: controller)
        }
        .ignoresSafeArea()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Top band: hide on the left, title in the middle (drag it to move the window), and the
/// account's actions on the right, grouped so their glass reads as one set.
struct HeaderBar: View {
    @EnvironmentObject var store: AccountStore
    let controller: FloatingPanelController

    var body: some View {
        HStack(spacing: Metrics.inset) {
            GlassIconButton(symbol: "xmark", help: "Hide  (Esc or ⌥Space)") { controller.hide() }

            HStack(spacing: 6) {
                if let account = store.active {
                    Image(systemName: account.service.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tint)
                    Text(account.service.name)
                        .font(.system(size: 13, weight: .semibold))
                    if !account.label.isEmpty {
                        Text(account.label)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("AIBar").font(.system(size: 13, weight: .semibold))
                }
            }
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false)
            .animation(.smooth(duration: 0.2), value: store.activeID)

            GlassEffectContainer(spacing: Metrics.inset) {
                HStack(spacing: Metrics.inset) {
                    GlassIconButton(symbol: "square.and.pencil", help: "New chat") {
                        if let account = store.active { controller.goHome(account) }
                    }
                    GlassIconButton(symbol: "macwindow.on.rectangle", help: "Open in its own window  ⇧⌘O") {
                        controller.openActiveInWindow()
                    }
                    GlassIconButton(symbol: store.pinned ? "pin.fill" : "pin",
                                    help: store.pinned ? "Always on top — click to unpin  ⇧⌘P" : "Keep on top  ⇧⌘P",
                                    isOn: store.pinned, haptic: Haptics.toggle) {
                        store.pinned.toggle()
                    }
                }
            }
        }
        .padding(.horizontal, Metrics.inset)
        .frame(height: Metrics.headerHeight + Metrics.inset)
        .background(WindowDragArea())
    }
}

/// Empty header space that moves the window, like a title bar.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    final class DragView: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override var mouseDownCanMoveWindow: Bool { true }
        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 {
                window?.zoom(nil)
            } else {
                window?.performDrag(with: event)
            }
        }
    }
}

/// The page on a rounded card, concentric with the window, with a hairline progress bar.
struct WebCard: View {
    let account: Account

    var body: some View {
        let webView = WebViewPool.shared.webView(for: account)
        WebContainer(account: account)
            .overlay(alignment: .top) { LoadingLine(state: webView.state) }
            .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
            )
            .shadow(color: .black.opacity(0.08), radius: 1, y: 0.5)
    }
}

struct LoadingLine: View {
    @ObservedObject var state: PageState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            Capsule()
                .fill(.tint)
                .frame(width: max(geometry.size.width * state.progress, 24), height: 2)
                .opacity(state.isLoading ? 1 : 0)
                .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: state.progress)
                .animation(.easeOut(duration: 0.3).delay(state.isLoading ? 0 : 0.15), value: state.isLoading)
        }
        .frame(height: 2)
        .allowsHitTesting(false)
    }
}

/// Hosts the pooled web view for the active account, cross-fading when it changes.
struct WebContainer: NSViewRepresentable {
    let account: Account

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.cornerRadius = Metrics.cardRadius
        view.layer?.cornerCurve = .continuous
        view.layer?.masksToBounds = true
        return view
    }

    func updateNSView(_ container: NSView, context: Context) {
        let webView = WebViewPool.shared.webView(for: account)
        guard webView.superview !== container else { return }
        if !container.subviews.isEmpty, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.18
            fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            container.layer?.add(fade, forKey: "swap")
        }
        container.subviews.forEach { $0.removeFromSuperview() }
        webView.frame = container.bounds
        webView.autoresizingMask = [.width, .height]
        container.addSubview(webView)
    }
}

struct EmptyAccountsView: View {
    let controller: FloatingPanelController

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "person.crop.circle.badge.plus")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.secondary)
                .symbolRenderingMode(.hierarchical)
            VStack(spacing: 4) {
                Text("No accounts yet").font(.title3.weight(.semibold))
                Text("Add ChatGPT, Claude or another assistant to get started.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 260)
            }
            Button {
                Haptics.tap()
                controller.showAddMenu()
            } label: {
                Label("Add Account", systemImage: "plus")
                    .padding(.horizontal, 6)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Bottom band: one glass pill per account, plus adding a new one.
struct SwitcherBar: View {
    @EnvironmentObject var store: AccountStore
    let controller: FloatingPanelController
    @Namespace private var glass

    var body: some View {
        HStack(spacing: Metrics.inset) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    GlassEffectContainer(spacing: 6) {
                        HStack(spacing: 6) {
                            ForEach(Array(store.accounts.enumerated()), id: \.element.id) { index, account in
                                AccountChip(account: account, index: index,
                                            isActive: account.id == store.activeID,
                                            controller: controller)
                                    .glassEffectID(account.id, in: glass)
                                    .id(account.id)
                            }
                        }
                        .padding(.vertical, 4)
                        .padding(.horizontal, 2)
                    }
                }
                .mask(
                    LinearGradient(stops: [.init(color: .clear, location: 0),
                                           .init(color: .black, location: 0.04),
                                           .init(color: .black, location: 0.92),
                                           .init(color: .clear, location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
                )
                .onChange(of: store.activeID) { _, id in
                    withAnimation(.smooth) { proxy.scrollTo(id, anchor: .center) }
                }
            }

            GlassIconButton(symbol: "plus", help: "Add an account") { controller.showAddMenu() }
        }
        .padding(.leading, Metrics.inset - 2)
        .padding(.trailing, Metrics.inset)
        .padding(.top, Metrics.inset - 4)
        .padding(.bottom, Metrics.inset - 2)
        .animation(.smooth(duration: 0.25), value: store.accounts)
    }
}

struct AccountChip: View {
    @EnvironmentObject var store: AccountStore
    let account: Account
    let index: Int
    let isActive: Bool
    let controller: FloatingPanelController

    var body: some View {
        Button {
            Haptics.select()
            controller.switchTo(account.id)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: account.service.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                Text(account.service.name)
                    .font(.system(size: 12, weight: .semibold))
                if !account.label.isEmpty {
                    Text(account.label)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(isActive ? Color.accentColor.opacity(0.28) : nil).interactive(),
                     in: Capsule())
        .animation(.smooth(duration: 0.2), value: isActive)
        .help(index < 9 ? "\(account.title)  ⌘\(index + 1)" : account.title)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .contextMenu {
            Button("Open in Window") { Haptics.tap(); controller.onOpenInWindow?(account) }
            Button("New Chat") { Haptics.tap(); controller.goHome(account) }
            Button("Reload") {
                Haptics.tap()
                WebViewPool.shared.existing(account.id)?.reload()
            }
            Divider()
            Button("Move Left") { Haptics.tap(); store.move(account.id, by: -1) }
                .disabled(index == 0)
            Button("Move Right") { Haptics.tap(); store.move(account.id, by: 1) }
                .disabled(index == store.accounts.count - 1)
            Divider()
            Button("Manage Accounts…") { Haptics.tap(); controller.onManageAccounts?() }
        }
    }
}
