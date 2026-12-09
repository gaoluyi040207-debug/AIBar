import AppKit
import WebKit

/// Loading state of a page, for the floating window's progress line.
@MainActor
final class PageState: ObservableObject {
    @Published var progress: Double = 0
    @Published var isLoading = false
}

/// WKWebView that remembers which account it belongs to and owns its delegate.
final class AIWebView: WKWebView {
    var account: Account?
    var coordinator: WebDelegate?
    let state = PageState()
    private var observations: [NSKeyValueObservation] = []

    override init(frame: CGRect, configuration: WKWebViewConfiguration) {
        super.init(frame: frame, configuration: configuration)
        observations = [
            observe(\.estimatedProgress, options: [.new]) { webView, _ in
                MainActor.assumeIsolated { webView.state.progress = webView.estimatedProgress }
            },
            observe(\.isLoading, options: [.new]) { webView, _ in
                MainActor.assumeIsolated { webView.state.isLoading = webView.isLoading }
            },
        ]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    /// Puts the caret in the site's prompt box so you can start typing immediately.
    func focusPrompt() {
        window?.makeFirstResponder(self)
        let js = """
        (() => {
          const el = document.querySelector('#prompt-textarea, div.ProseMirror[contenteditable="true"], rich-textarea [contenteditable="true"], textarea, [contenteditable="true"]');
          if (el) { el.focus(); return true; }
          return false;
        })();
        """
        evaluateJavaScript(js, completionHandler: nil)
    }
}

@MainActor
enum WebViewFactory {
    private static var stores: [UUID: WKWebsiteDataStore] = [:]

    /// Persistent, per-account data store. Separate stores are what make it
    /// possible to be signed in to several accounts on the same site.
    static func dataStore(for id: UUID) -> WKWebsiteDataStore {
        if let store = stores[id] { return store }
        let store = WKWebsiteDataStore(forIdentifier: id)
        stores[id] = store
        return store
    }

    static func deleteDataStore(for id: UUID) {
        stores[id] = nil
        // Give WebKit a moment to tear down web views still using the store.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            WKWebsiteDataStore.remove(forIdentifier: id) { error in
                if let error { NSLog("AIBar: could not remove data store \(id): \(error)") }
            }
        }
    }

    static func make(account: Account, load: Bool = true) -> AIWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore(for: account.id)
        // Makes the user agent identical to Safari's so sites (and Google sign-in)
        // treat this like a regular browser.
        config.applicationNameForUserAgent = "Version/26.0 Safari/605.1.15"
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.preferences.isElementFullscreenEnabled = true
        config.mediaTypesRequiringUserActionForPlayback = []
        PageHaptics.install(in: config.userContentController)

        let webView = AIWebView(frame: .zero, configuration: config)
        configure(webView, account: account)
        if load { webView.load(URLRequest(url: account.service.url)) }
        return webView
    }

    static func configure(_ webView: AIWebView, account: Account) {
        let delegate = WebDelegate(account: account)
        webView.account = account
        webView.coordinator = delegate
        webView.navigationDelegate = delegate
        webView.uiDelegate = delegate
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        webView.isInspectable = true
        webView.underPageBackgroundColor = .windowBackgroundColor
    }
}

/// Keeps one live web view per account for the floating window, so switching
/// accounts is instant and conversations keep their state.
@MainActor
final class WebViewPool {
    static let shared = WebViewPool()
    private var views: [UUID: AIWebView] = [:]

    func webView(for account: Account) -> AIWebView {
        if let existing = views[account.id] {
            existing.account = account
            return existing
        }
        let view = WebViewFactory.make(account: account)
        views[account.id] = view
        return view
    }

    func existing(_ id: UUID) -> AIWebView? { views[id] }

    func discard(_ id: UUID) {
        guard let view = views.removeValue(forKey: id) else { return }
        view.stopLoading()
        view.removeFromSuperview()
    }
}

enum LinkPolicy {
    /// Domains that must stay inside the app because they're part of signing in.
    static let authDomains: Set<String> = [
        "google.com", "googleusercontent.com", "gstatic.com", "youtube.com",
        "apple.com", "icloud.com",
        "microsoftonline.com", "live.com", "microsoft.com",
        "openai.com", "chatgpt.com", "oaistatic.com",
        "anthropic.com", "claude.ai", "claude.com",
        "perplexity.ai",
        "auth0.com", "okta.com", "stripe.com", "hcaptcha.com", "cloudflare.com",
    ]

    static func baseDomain(_ host: String) -> String {
        host.lowercased().split(separator: ".").suffix(2).joined(separator: ".")
    }

    static func isFirstParty(_ url: URL, for account: Account?) -> Bool {
        guard let host = url.host, !host.isEmpty else { return true }
        let base = baseDomain(host)
        if let account, base == baseDomain(account.service.host) { return true }
        return authDomains.contains(base)
    }

    static func isWebScheme(_ url: URL) -> Bool {
        ["http", "https", "about", "blob", "data"].contains(url.scheme?.lowercased() ?? "")
    }
}

@MainActor
final class WebDelegate: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    let account: Account
    var onClose: (() -> Void)?

    init(account: Account) {
        self.account = account
    }

    // MARK: Navigation

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        if navigationAction.shouldPerformDownload { return .download }
        guard let url = navigationAction.request.url else { return .allow }

        if !LinkPolicy.isWebScheme(url) {
            NSWorkspace.shared.open(url)   // mailto:, tel:, app links…
            return .cancel
        }
        let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? false
        if navigationAction.navigationType == .linkActivated, isMainFrame,
           navigationAction.modifierFlags.contains(.command) || !LinkPolicy.isFirstParty(url, for: account) {
            NSWorkspace.shared.open(url)
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        navigationResponse.canShowMIMEType ? .allow : .download
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    // MARK: Windows & popups

    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        // Ordinary external links (citations, sources) open in the default browser;
        // sign-in popups and blank windows stay in-app so OAuth can complete.
        if let url = navigationAction.request.url, url.host != nil,
           !LinkPolicy.isWebScheme(url) || !LinkPolicy.isFirstParty(url, for: account) {
            NSWorkspace.shared.open(url)
            return nil
        }
        let popup = PopupWindowController(configuration: configuration, account: account,
                                          parent: webView.window, features: windowFeatures)
        popup.show()
        return popup.webView
    }

    func webViewDidClose(_ webView: WKWebView) {
        onClose?()
    }

    // MARK: Panels

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo) async -> [URL]? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.canChooseFiles = true
        let response: NSApplication.ModalResponse
        if let window = webView.window {
            response = await panel.beginSheetModal(for: window)
        } else {
            response = panel.runModal()
        }
        return response == .OK ? panel.urls : nil
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async {
        let alert = NSAlert()
        alert.messageText = account.service.name
        alert.informativeText = message
        alert.runModal()
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async -> Bool {
        let alert = NSAlert()
        alert.messageText = account.service.name
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? {
        let alert = NSAlert()
        alert.messageText = prompt
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = defaultText ?? ""
        alert.accessoryView = field
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn ? field.stringValue : nil
    }

    func webView(_ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin,
                 initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision {
        // Voice mode on the account's own site is allowed; anything else asks.
        LinkPolicy.baseDomain(origin.host) == LinkPolicy.baseDomain(account.service.host) ? .grant : .prompt
    }

    // MARK: Downloads

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                  suggestedFilename: String) async -> URL? {
        let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        let name = (suggestedFilename as NSString).deletingPathExtension
        let ext = (suggestedFilename as NSString).pathExtension
        var candidate = folder.appendingPathComponent(suggestedFilename)
        var n = 1
        while FileManager.default.fileExists(atPath: candidate.path) {
            n += 1
            candidate = folder.appendingPathComponent(ext.isEmpty ? "\(name) \(n)" : "\(name) \(n).\(ext)")
        }
        return candidate
    }

    func downloadDidFinish(_ download: WKDownload) {
        // Bounces the Downloads stack in the Dock, like Safari does.
        if let path = download.progress.fileURL?.path {
            DistributedNotificationCenter.default().post(
                name: .init("com.apple.DownloadFileFinished"), object: path)
        }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        NSLog("AIBar: download failed: \(error)")
    }
}

/// Small window used for OAuth / sign-in popups (e.g. "Continue with Google").
@MainActor
final class PopupWindowController: NSObject, NSWindowDelegate {
    private static var open: Set<PopupWindowController> = []

    let webView: AIWebView
    let window: NSWindow

    init(configuration: WKWebViewConfiguration, account: Account, parent: NSWindow?, features: WKWindowFeatures) {
        // WebKit requires the popup to use exactly the configuration it hands us.
        webView = AIWebView(frame: .zero, configuration: configuration)
        let width = features.width.map { CGFloat($0.doubleValue) } ?? 520
        let height = features.height.map { CGFloat($0.doubleValue) } ?? 680
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                          styleMask: [.titled, .closable, .resizable, .miniaturizable],
                          backing: .buffered, defer: false)
        super.init()

        WebViewFactory.configure(webView, account: account)
        webView.coordinator?.onClose = { [weak self] in self?.window.close() }
        window.title = account.service.name
        window.contentView = webView
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.level = parent?.level ?? .normal
        window.collectionBehavior = parent?.collectionBehavior ?? []

        if let parent {
            let p = parent.frame
            window.setFrameOrigin(NSPoint(x: p.midX - width / 2, y: p.midY - height / 2))
        } else {
            window.center()
        }
        webView.addObserver(self, forKeyPath: "title", options: [.new], context: nil)
    }

    func show() {
        Self.open.insert(self)
        window.makeKeyAndOrderFront(nil)
    }

    override nonisolated func observeValue(forKeyPath keyPath: String?, of object: Any?,
                                           change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        MainActor.assumeIsolated {
            if let title = webView.title, !title.isEmpty { window.title = title }
        }
    }

    func windowWillClose(_ notification: Notification) {
        webView.removeObserver(self, forKeyPath: "title")
        webView.stopLoading()
        Self.open.remove(self)
    }
}
