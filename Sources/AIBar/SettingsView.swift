import SwiftUI
import ServiceManagement
import WebKit

struct SettingsView: View {
    @EnvironmentObject var store: AccountStore
    let hotKeyAvailable: Bool

    @State private var newServiceID = AIService.chatGPT.id
    @State private var newLabel = ""
    @State private var customName = ""
    @State private var customURL = ""
    @State private var pendingRemoval: Account?
    @State private var clearedID: UUID?
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    private var isCustom: Bool { newServiceID == "custom" }

    private var customService: AIService? {
        var text = customURL.trimmingCharacters(in: .whitespaces)
        if !text.isEmpty, !text.contains("://") { text = "https://" + text }
        guard let url = URL(string: text), let host = url.host, host.contains(".") else { return nil }
        let name = customName.trimmingCharacters(in: .whitespaces)
        return AIService(id: "custom-\(host)", name: name.isEmpty ? host : name,
                         url: url, symbol: "globe")
    }

    private var selectedService: AIService? {
        isCustom ? customService : AIService.builtIns.first { $0.id == newServiceID }
    }

    var body: some View {
        Form {
            SettingsHeader(hotKeyAvailable: hotKeyAvailable)

            Section {
                if store.accounts.isEmpty {
                    Text("No accounts. Add one below.").foregroundStyle(.secondary)
                }
                ForEach(store.accounts) { account in
                    AccountRow(account: account,
                               index: store.accounts.firstIndex(of: account) ?? 0,
                               justCleared: clearedID == account.id,
                               onClear: { clearData(account) },
                               onRemove: { pendingRemoval = account })
                }
            } header: {
                Text("Accounts")
            } footer: {
                Text("Every account has its own isolated cookies and storage, so you can stay signed in to several accounts on the same service. The order here is the order of ⌘1–⌘9.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Add Account") {
                Picker("Service", selection: $newServiceID) {
                    ForEach(AIService.builtIns, id: \.id) { service in
                        Label(service.name, systemImage: service.symbol).tag(service.id)
                    }
                    Divider()
                    Label("Custom Website…", systemImage: "globe").tag("custom")
                }
                .onChange(of: newServiceID) { _, _ in Haptics.select() }
                if isCustom {
                    TextField("Name", text: $customName, prompt: Text("e.g. Mistral"))
                    TextField("URL", text: $customURL, prompt: Text("https://chat.example.com"))
                }
                TextField("Label", text: $newLabel,
                          prompt: Text(selectedService.map { store.suggestedLabel(for: $0) } ?? "Work"))
                HStack {
                    Spacer()
                    Button("Add Account") {
                        guard let service = selectedService else { return }
                        Haptics.toggle()
                        let account = store.add(service: service, label: newLabel)
                        store.select(account.id)
                        newLabel = ""
                        customName = ""
                        customURL = ""
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .disabled(selectedService == nil)
                }
            }

            Section("General") {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        Haptics.toggle()
                        setLaunchAtLogin(enabled)
                    }
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
                LabeledContent("Floating chat") {
                    if hotKeyAvailable {
                        KeyCaps(keys: ["⌥", "Space"])
                    } else {
                        Label("⌥ Space is used by another app", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }
                LabeledContent("Switch accounts") {
                    HStack(spacing: 10) {
                        KeyCaps(keys: ["⌘", "1–9"])
                        KeyCaps(keys: ["⌃", "Tab"])
                    }
                }
                LabeledContent("Hide floating chat") {
                    KeyCaps(keys: ["Esc"])
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 540)
        .frame(minHeight: 560)
        .confirmationDialog("Remove “\(pendingRemoval?.title ?? "")”?",
                            isPresented: Binding(get: { pendingRemoval != nil },
                                                 set: { if !$0 { pendingRemoval = nil } }),
                            presenting: pendingRemoval) { account in
            Button("Remove Account", role: .destructive) {
                Haptics.toggle()
                store.remove(account.id)
            }
        } message: { _ in
            Text("This signs you out and deletes the account’s cookies and website data from this Mac.")
        }
    }

    private func clearData(_ account: Account) {
        Task { @MainActor in
            let dataStore = WebViewFactory.dataStore(for: account.id)
            await dataStore.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                                       modifiedSince: .distantPast)
            WebViewPool.shared.existing(account.id)?.load(URLRequest(url: account.service.url))
            clearedID = account.id
            Haptics.toggle()
            try? await Task.sleep(for: .seconds(2))
            if clearedID == account.id { clearedID = nil }
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

private struct AccountRow: View {
    @EnvironmentObject var store: AccountStore
    let account: Account
    let index: Int
    let justCleared: Bool
    let onClear: () -> Void
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: account.service.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: 28, height: 28)
                .background(.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            Text(account.service.name)
                .fontWeight(.medium)
                .frame(width: 80, alignment: .leading)
            TextField("Label", text: Binding(
                get: { store.accounts.first { $0.id == account.id }?.label ?? "" },
                set: { newValue in
                    if let i = store.accounts.firstIndex(where: { $0.id == account.id }) {
                        store.accounts[i].label = newValue
                    }
                }))
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
            if index < 9 {
                Text("⌘\(index + 1)")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .frame(width: 28)
            }
            GlassEffectContainer(spacing: 4) {
                HStack(spacing: 4) {
                    RowButton(symbol: "chevron.up", help: "Move up") { store.move(account.id, by: -1) }
                        .disabled(index == 0)
                    RowButton(symbol: "chevron.down", help: "Move down") { store.move(account.id, by: 1) }
                        .disabled(index == store.accounts.count - 1)
                    RowButton(symbol: justCleared ? "checkmark" : "arrow.counterclockwise",
                              help: "Sign out and clear this account’s website data", action: onClear)
                    RowButton(symbol: "trash", help: "Remove account", action: onRemove)
                        .tint(.red)
                }
            }
        }
    }
}

private struct RowButton: View {
    let symbol: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 14, height: 14)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.small)
        .help(help)
        .accessibilityLabel(help)
    }
}

private struct SettingsHeader: View {
    let hotKeyAvailable: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text("AIBar").font(.title2.weight(.semibold))
                Text("Your AI assistants, one keystroke away.")
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.vertical, 4)
    }
}

/// Keyboard shortcut shown as key caps.
private struct KeyCaps: View {
    let keys: [String]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(keys, id: \.self) { key in
                Text(key)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
        }
        .foregroundStyle(.secondary)
    }
}
