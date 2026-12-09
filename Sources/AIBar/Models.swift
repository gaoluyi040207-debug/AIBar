import Foundation
import Combine

/// A website-based AI assistant the app can host.
struct AIService: Codable, Hashable {
    var id: String
    var name: String
    var url: URL
    var symbol: String

    var host: String { url.host?.lowercased() ?? "" }

    static let chatGPT = AIService(
        id: "chatgpt", name: "ChatGPT",
        url: URL(string: "https://chatgpt.com/")!,
        symbol: "bubble.left.and.bubble.right.fill")
    static let claude = AIService(
        id: "claude", name: "Claude",
        url: URL(string: "https://claude.ai/new")!,
        symbol: "sparkle")
    static let gemini = AIService(
        id: "gemini", name: "Gemini",
        url: URL(string: "https://gemini.google.com/app")!,
        symbol: "sparkles")
    static let perplexity = AIService(
        id: "perplexity", name: "Perplexity",
        url: URL(string: "https://www.perplexity.ai/")!,
        symbol: "magnifyingglass.circle.fill")

    static let builtIns: [AIService] = [chatGPT, claude, gemini, perplexity]
}

/// One signed-in identity on a service. Each account gets its own isolated
/// WebKit data store (cookies, local storage, caches), keyed by `id`.
struct Account: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var label: String
    var service: AIService

    var title: String { label.isEmpty ? service.name : "\(service.name) · \(label)" }
}

extension Notification.Name {
    static let accountRemoved = Notification.Name("AIBar.accountRemoved")
}

@MainActor
final class AccountStore: ObservableObject {
    static let shared = AccountStore()

    private enum Keys {
        static let accounts = "accounts.v1"
        static let active = "activeAccount.v1"
        static let pinned = "floatingPinned.v1"
    }

    @Published var accounts: [Account] {
        didSet { save() }
    }

    @Published var activeID: UUID? {
        didSet { UserDefaults.standard.set(activeID?.uuidString, forKey: Keys.active) }
    }

    /// Whether the floating window stays above all other windows.
    @Published var pinned: Bool {
        didSet { UserDefaults.standard.set(pinned, forKey: Keys.pinned) }
    }

    var active: Account? { accounts.first { $0.id == activeID } }

    private init() {
        let defaults = UserDefaults.standard
        let loaded: [Account]
        if let data = defaults.data(forKey: Keys.accounts),
           let decoded = try? JSONDecoder().decode([Account].self, from: data) {
            loaded = decoded
        } else {
            loaded = [
                Account(label: "Personal", service: .chatGPT),
                Account(label: "Personal", service: .claude),
            ]
        }
        accounts = loaded
        let storedActive = defaults.string(forKey: Keys.active).flatMap(UUID.init(uuidString:))
        activeID = loaded.contains { $0.id == storedActive } ? storedActive : loaded.first?.id
        pinned = defaults.object(forKey: Keys.pinned) as? Bool ?? true
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(accounts) {
            UserDefaults.standard.set(data, forKey: Keys.accounts)
        }
    }

    func select(_ id: UUID) {
        guard accounts.contains(where: { $0.id == id }) else { return }
        activeID = id
    }

    func select(index: Int) {
        guard accounts.indices.contains(index) else { return }
        activeID = accounts[index].id
    }

    /// Moves the active account by `offset`, wrapping around.
    func cycle(by offset: Int) {
        guard !accounts.isEmpty else { return }
        let current = accounts.firstIndex { $0.id == activeID } ?? 0
        let next = (current + offset % accounts.count + accounts.count) % accounts.count
        activeID = accounts[next].id
    }

    func suggestedLabel(for service: AIService) -> String {
        let count = accounts.filter { $0.service.id == service.id }.count
        return count == 0 ? "Personal" : "Account \(count + 1)"
    }

    @discardableResult
    func add(service: AIService, label: String) -> Account {
        let trimmed = label.trimmingCharacters(in: .whitespaces)
        let account = Account(label: trimmed.isEmpty ? suggestedLabel(for: service) : trimmed,
                              service: service)
        accounts.append(account)
        return account
    }

    func move(_ id: UUID, by offset: Int) {
        guard let from = accounts.firstIndex(where: { $0.id == id }) else { return }
        let to = from + offset
        guard accounts.indices.contains(to) else { return }
        accounts.swapAt(from, to)
    }

    func remove(_ id: UUID) {
        accounts.removeAll { $0.id == id }
        if activeID == id { activeID = accounts.first?.id }
        NotificationCenter.default.post(name: .accountRemoved, object: nil, userInfo: ["id": id])
    }
}
