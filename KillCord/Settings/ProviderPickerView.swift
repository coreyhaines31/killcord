import KillCordCore
import SwiftUI

struct ProviderPickerView: View {
    let model: SpendModel
    let select: (ProviderID) -> Void
    @State private var search = ""
    @FocusState private var searchFocused: Bool
    @Environment(\.dismiss) private var dismiss

    private var providers: [ProviderID] {
        ProviderID.allCases.alphabetized.filter { provider in
            search.isEmpty || provider.info.name.localizedStandardContains(search)
                || provider.info.capabilityLabel.localizedStandardContains(search)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Add provider").font(.title2.bold())
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Text("Choose what you want to track. Keys stay in your Mac's Keychain.")
                .font(.callout).foregroundStyle(.secondary)
            TextField("Search providers", text: $search)
                .textFieldStyle(.roundedBorder)
                .focused($searchFocused)
                .onSubmit { if let first = providers.first { select(first) } }
                .accessibilityLabel("Search providers by name or tracking type")
            List(providers) { provider in
                Button { select(provider) } label: {
                    HStack(spacing: 10) {
                        ProviderMark(provider: provider)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(provider.info.name).fontWeight(.medium)
                                if provider.isBeta { BetaChip(compact: true) }
                            }
                            Text(provider.info.capabilityLabel).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if model.connected.contains(provider) {
                            Text("Add another account").font(.caption).foregroundStyle(.secondary)
                        }
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
            .listStyle(.inset)
            .overlay {
                if providers.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
        }
        .padding(20)
        .frame(width: 520, height: 520)
        .onAppear { searchFocused = true }
    }
}
