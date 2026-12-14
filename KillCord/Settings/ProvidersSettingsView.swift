import KillCordCore
import PanelKit
import SwiftUI

/// What the Providers sidebar can select: a saved connection, or a provider to connect (its first account,
/// or another one).
enum ProviderSidebarItem: Hashable {
    case connection(UUID)
    case new(ProviderID)
}

/// Connect, check, rename, replace or remove each connection's key. A provider can have several (two
/// Anthropic organizations). The sidebar is a status board grouped by provider; the detail walks through
/// setup, then shows what Kill Cord read. Keys go to the Keychain only after the provider accepts them, and
/// are never shown again.
struct ProvidersSettingsView: View {
    let model: SpendModel
    var openTab: @MainActor (SettingsTab) -> Void = { _ in }
    @Bindable private var navigation: SettingsNavigation
    private let initialSelection: ProviderSidebarItem
    private var selection: ProviderSidebarItem { navigation.provider ?? initialSelection }
    @State private var justConnected: UUID?
    @State private var showingPicker = false
    private let startsWithoutSelection: Bool
    private let editorStart: ProviderEditor.Start

    init(model: SpendModel, selection: ProviderSidebarItem? = nil, editorStart: ProviderEditor.Start = .init(),
         navigation: SettingsNavigation? = nil,
         openTab: @escaping @MainActor (SettingsTab) -> Void = { _ in }) {
        self.model = model
        self.openTab = openTab
        self.editorStart = editorStart
        let first = model.connections.first.map { ProviderSidebarItem.connection($0.id) } ?? .new(.anthropic)
        self.initialSelection = selection ?? first
        self.startsWithoutSelection = selection == nil && model.connections.isEmpty
        self.navigation = navigation ?? SettingsNavigation()
    }

    var body: some View {
        HStack(spacing: 0) {
            if !startsWithoutSelection || navigation.provider != nil {
                VStack(spacing: 0) {
                    ProvidersSidebar(model: model, selection: Binding(get: { selection }, set: { navigation.provider = $0 }),
                                     showsNewSelection: !startsWithoutSelection || navigation.provider != nil)
                    Divider()
                    Button("Add provider…", systemImage: "plus") { showingPicker = true }
                        .frame(maxWidth: .infinity)
                        .padding(12)
                }
                .frame(width: 230)
                Divider()
            }
            editor
                .id(selection)
                .frame(maxWidth: .infinity)
        }
        .frame(height: 600)
        .sheet(isPresented: $showingPicker) {
            ProviderPickerView(model: model) { provider in
                navigation.provider = .new(provider)
                justConnected = nil
                showingPicker = false
            }
        }
    }

    @ViewBuilder
    private var editor: some View {
        if startsWithoutSelection && navigation.provider == nil {
            ContentUnavailableView {
                Label("Connect your first provider", systemImage: "link")
            } description: {
                Text("Choose a service to track its spend, balance, or usage.")
            } actions: {
                Button("Add provider…") { showingPicker = true }.buttonStyle(.borderedProminent)
            }
        } else {
            selectedEditor
        }
    }

    @ViewBuilder
    private var selectedEditor: some View {
        switch selection {
        case .connection(let id):
            if let record = model.connection(id) {
                ProviderEditor(provider: record.provider, connectionID: id, model: model, start: editorStart,
                               justConnected: justConnected == id, select: select, openTab: navigate)
            } else {
                ProviderEditor(provider: .anthropic, connectionID: nil, model: model, select: select, openTab: navigate)
            }
        case .new(let provider):
            ProviderEditor(provider: provider, connectionID: nil, model: model, start: editorStart, select: select,
                           openTab: navigate)
        }
    }

    private func navigate(_ tab: SettingsTab) {
        if tab == .caps {
            switch selection {
            case .connection(let id): navigation.capProvider = model.connection(id)?.provider
            case .new(let provider): navigation.capProvider = provider
            }
        }
        openTab(tab)
    }

    private func select(_ item: ProviderSidebarItem, connected: Bool) {
        if case .connection(let id) = item, connected { justConnected = id } else { justConnected = nil }
        navigation.provider = item
    }
}

/// The sidebar: each connected provider's accounts under its name, then the providers not connected yet.
struct ProvidersSidebar: View {
    let model: SpendModel
    @Binding var selection: ProviderSidebarItem
    var showsNewSelection = true

    var body: some View {
        SidebarPicker(groups: groups, selection: $selection, row: row)
    }

    private var groups: [SidebarGroup<ProviderSidebarItem>] {
        let connected = model.connected.alphabetized
        let accounts = connected.map { provider -> SidebarGroup<ProviderSidebarItem> in
            var items = model.connections(for: provider).map { ProviderSidebarItem.connection($0.id) }
            if selection == .new(provider) { items.append(.new(provider)) }
            return SidebarGroup(title: provider.info.name, items: items)
        }
        if showsNewSelection, case .new(let provider) = selection, !connected.contains(provider) {
            return accounts + [SidebarGroup(title: "Adding provider", items: [.new(provider)])]
        }
        return accounts
    }

    private func row(_ item: ProviderSidebarItem) -> ProviderRow {
        switch item {
        case .connection(let id):
            let record = model.connection(id)
            return ProviderRow(provider: record?.provider ?? .anthropic, title: record?.name ?? "",
                               status: model.status(id))
        case .new(let provider):
            if model.connected.contains(provider) {
                return ProviderRow(provider: provider, title: "New \(provider.info.name) account",
                                   status: ProviderStatus(light: .off, label: "Not connected", line: "Not connected yet"))
            }
            return ProviderRow(provider: provider, title: provider.info.name, status: model.status(provider))
        }
    }
}

/// One sidebar row: mark, name, and a status line with its light.
struct ProviderRow: View {
    let provider: ProviderID
    let title: String
    let status: ProviderStatus

    var body: some View {
        HStack(spacing: 9) {
            ProviderMark(provider: provider, serviceName: title)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(title).lineLimit(1).truncationMode(.tail)
                    if provider.isBeta { BetaChip(compact: true) }
                }
                HStack(spacing: 5) {
                    StatusLED(status.light.panel, size: 6)
                    Text(status.line).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
        .padding(.vertical, 3)
        .help("\(title): \(status.line)" + (provider.isBeta ? ". Beta: \(ProviderVerification.betaDetail)" : ""))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)\(provider.isBeta ? ", beta" : ""), \(status.line)")
    }
}
