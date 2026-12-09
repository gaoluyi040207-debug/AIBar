import AppKit
import SwiftUI
import WebKit

/// Trackpad feedback for every press. Taps on a Force Touch trackpad; a mouse has none.
@MainActor
enum Haptics {
    /// Ordinary presses: buttons, chips, menu items.
    static func tap() { perform(.generic) }
    /// Moving between choices: switching accounts, pickers.
    static func select() { perform(.alignment) }
    /// A state flipping on or off: pin, toggles; also completed or destructive actions.
    static func toggle() { perform(.levelChange) }

    private static func perform(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }
}

enum Metrics {
    /// Spacing between the window's edge and the glass controls/content card.
    static let inset: CGFloat = 8
    /// Header band height (level with the circular glass buttons).
    static let headerHeight: CGFloat = 44
    /// The web content card's corner radius, concentric with the window's.
    static let cardRadius: CGFloat = 12
}

/// Lets the page's own clicks tap the trackpad too, so pressing ChatGPT's or Claude's
/// buttons feels the same as pressing ours. Runs in its own content world, out of the
/// page's reach.
@MainActor
enum PageHaptics {
    static let messageName = "aibarHaptic"

    static let script = WKUserScript(source: """
        (() => {
          const interactive = 'button, a[href], [role="button"], [role="menuitem"], [role="tab"], [role="option"], [role="switch"], [role="checkbox"], input[type="checkbox"], input[type="radio"], input[type="submit"], select, summary, label';
          document.addEventListener('mousedown', (event) => {
            if (event.button !== 0) return;
            const target = event.target;
            if (target && target.closest && target.closest(interactive)) {
              window.webkit.messageHandlers.\(messageName).postMessage(1);
            }
          }, true);
        })();
        """, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .defaultClient)

    /// Slim, overlay-style scrollbars that match macOS instead of the page's grey gutters.
    static let scrollbars = WKUserScript(source: """
        (() => {
          const style = document.createElement('style');
          style.textContent = `
            html { overflow-x: hidden; }
            ::-webkit-scrollbar { width: 10px; height: 10px; background: transparent; }
            ::-webkit-scrollbar-track, ::-webkit-scrollbar-corner { background: transparent; }
            ::-webkit-scrollbar-thumb { background: rgba(128,128,128,0.35); border-radius: 10px;
              border: 3px solid transparent; background-clip: content-box; }
            ::-webkit-scrollbar-thumb:hover { background-color: rgba(128,128,128,0.55); }
          `;
          (document.head || document.documentElement).appendChild(style);
        })();
        """, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient)

    static func install(in controller: WKUserContentController) {
        controller.addUserScript(script)
        controller.addUserScript(scrollbars)
        controller.add(Handler(), contentWorld: .defaultClient, name: messageName)
    }

    private final class Handler: NSObject, WKScriptMessageHandler {
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            MainActor.assumeIsolated { Haptics.tap() }
        }
    }
}

/// Glass circle used for every icon button in the app's own chrome.
struct GlassIconButton: View {
    let symbol: String
    let help: String
    var isOn: Bool = false
    var haptic: () -> Void = Haptics.tap
    let action: () -> Void

    var body: some View {
        Button {
            haptic()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 18, height: 18)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .tint(isOn ? Color.accentColor : nil)
        .help(help)
        .accessibilityLabel(help)
    }
}
