import AppKit
import KillCordCore
import PanelKit
import SwiftUI

/// The guided native-caps audit: for each provider, a checklist of the spend controls it offers, whether
/// each stops spend or only alerts, a link to the exact console page, and how to mark it. Kill Cord never
/// changes a cap itself.
struct CapsAuditView: View {
    let model: SpendModel
    @Bindable private var navigation: SettingsNavigation
    @State private var showsAll = false
    @State private var search = ""
    private let initialSelection: ProviderID
    private var selection: ProviderID { navigation.capProvider ?? initialSelection }

    init(model: SpendModel, selection: ProviderID? = nil, navigation: SettingsNavigation? = nil) {
        self.model = model
        // Open on the first provider with something to look at.
        let first = model.auditProviders.first { model.capProgress(for: $0).needsAttention > 0 }
        self.initialSelection = selection ?? first ?? .anthropic
        self.navigation = navigation ?? SettingsNavigation()
        _showsAll = State(initialValue: model.auditProviders.isEmpty || selection != nil)
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                TextField("Search providers", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .padding(10)
                SidebarPicker(groups: [.init(title: showsAll ? "All providers" : "Your providers", items: providers)],
                              selection: Binding(get: { selection }, set: { navigation.capProvider = $0 })) { provider in
                    CapsProviderRow(provider: provider, light: Self.light(model.capProgress(for: provider)),
                                    line: line(provider))
                }
                .overlay {
                    if providers.isEmpty {
                        Text("No matching providers").font(.callout).foregroundStyle(.secondary)
                    }
                }
                Divider()
                Toggle("Show all providers", isOn: $showsAll)
                    .toggleStyle(.checkbox)
                    .font(.callout)
                    .padding(12)
            }
            .frame(width: 230)
            Divider()
            ProviderCapsView(provider: selection, model: model)
                .id(selection)
                .frame(maxWidth: .infinity)
        }
        .frame(height: 600)
    }

    private var providers: [ProviderID] {
        var relevant = showsAll ? ProviderID.allCases : model.auditProviders
        if let requested = navigation.capProvider, !relevant.contains(requested) { relevant.append(requested) }
        return relevant.filter { provider in
            !model.capControls(for: provider).isEmpty
                && (search.isEmpty || provider.info.name.localizedStandardContains(search))
        }.alphabetized
    }

    static func light(_ progress: CapAuditState.Progress) -> SignalLight {
        if progress.isComplete { return .go }
        if progress.done == 0 { return .off }
        return .caution
    }

    private func line(_ provider: ProviderID) -> String {
        let progress = model.capProgress(for: provider)
        if progress.isComplete { return "All \(progress.total) reviewed" }
        let attention = progress.needsAttention
        return "\(progress.done) of \(progress.total) reviewed" + (attention > 0 && progress.done > 0
            ? ", \(attention) to check" : "")
    }
}

struct CapsProviderRow: View {
    let provider: ProviderID
    let light: SignalLight
    let line: String

    var body: some View {
        HStack(spacing: 9) {
            ProviderMark(provider: provider)
            VStack(alignment: .leading, spacing: 2) {
                Text(provider.info.name).lineLimit(1)
                HStack(spacing: 5) {
                    StatusLED(light.panel, size: 6)
                    Text(line).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(provider.info.name), \(line)")
    }
}

struct ProviderCapsView: View {
    let provider: ProviderID
    let model: SpendModel
    @State private var checking = false

    private var canCheck: Bool {
        model.connected.contains(provider)
            && model.capControls(for: provider).contains { $0.verification == .api }
    }

    var body: some View {
        let progress = model.capProgress(for: provider)
        VStack(spacing: 0) {
            ProviderHeader(
                provider: provider, title: provider == .manual ? "Manual entries' caps" : "\(provider.info.name) caps",
                status: CapsAuditView.light(progress).panel,
                statusLabel: progress.isComplete ? "Reviewed" : "\(progress.done) of \(progress.total) reviewed",
                chips: [],
                message: "Set limits in the provider's console, then confirm them here. Kill Cord reads settings "
                    + "where an API supports it; other limits need your confirmation every 30 days."
            )
            Form {
                if canCheck {
                    Section {
                        LabeledContent {
                            HStack(spacing: 8) {
                                if checking { ProgressView().controlSize(.small) }
                                Button("Check Now") {
                                    checking = true
                                    Task {
                                        await model.checkCaps(provider)
                                        checking = false
                                    }
                                }
                                .disabled(checking || model.isDemo)
                            }
                        } label: {
                            Text("Check with your key")
                            Text("\(provider.info.name)'s API can confirm some of these. Kill Cord also checks "
                                + "every 6 hours.")
                        }
                    }
                }
                ForEach(model.capControls(for: provider)) { control in
                    CapRow(control: control, model: model)
                }
            }
            .formStyle(.grouped)
        }
    }
}

struct CapRow: View {
    let control: CapControl
    let model: SpendModel
    @State private var showsSteps: Bool?

    var body: some View {
        let status = model.audit.status(of: control, now: Date())
        let expanded = showsSteps ?? status.needsAttention
        Section {
            Text(control.summary).font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            DisclosureGroup(isExpanded: Binding(get: { expanded }, set: { showsSteps = $0 })) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(control.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(index + 1).").monospacedDigit().foregroundStyle(.secondary)
                            Text(step).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if let caveat = control.caveat {
                        Label(caveat, systemImage: "info.circle")
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .font(.callout)
                .padding(.top, 4)
            } label: {
                Text("How to turn it on").font(.callout)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                StatusLED(status.light.panel)
                Text(statusSentence(status)).font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 8) {
                if status.isDone {
                    Button("Open Setting") { NSWorkspace.shared.open(control.consoleURL) }
                } else {
                    Button("Open Setting") { NSWorkspace.shared.open(control.consoleURL) }
                        .buttonStyle(.borderedProminent)
                }
                Button("Read Docs") { NSWorkspace.shared.open(control.docURL) }
                Spacer()
            }
            switch status {
            case .verifiedOn, .enforced:
                EmptyView()
            default:
                HStack {
                    Spacer()
                    markButtons(status)
                }
            }
        } header: {
            // One line when it fits; otherwise the chips move under the name instead of squeezing it.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    title(status).fixedSize()
                    Spacer()
                    chips
                }
                VStack(alignment: .leading, spacing: 5) {
                    title(status)
                    chips.padding(.leading, 16)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func title(_ status: CapAuditState.Status) -> some View {
        HStack(spacing: 8) {
            StatusLED(status.light.panel)
            Text(control.name).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var chips: some View {
        HStack(spacing: 6) {
            Chip(text: control.enforcement.label, tint: enforcementTint)
            Chip(text: verificationLabel)
        }
    }

    private var verificationLabel: String {
        switch model.audit.status(of: control, now: Date()) {
        case .verifiedOn, .enforced: "Verified by provider"
        case .markedDone: "Confirmed by you"
        case .notApplicable: "Not applicable"
        case .notDone, .verifiedOff: control.verification == .api ? "API check available" : "You confirm it"
        }
    }

    private var enforcementTint: Color {
        switch control.enforcement {
        case .hardStop: .green
        case .partialStop: .teal
        case .alertOnly: .secondary
        }
    }

    private func statusSentence(_ status: CapAuditState.Status) -> String {
        switch status {
        case .notDone: "Not confirmed yet."
        case .markedDone(let at, let recheck):
            recheck ? "Confirmed by you \(SpendText.time(at)). Check it's still on."
                : "Confirmed by you \(SpendText.time(at))."
        case .notApplicable: "Marked not needed."
        case .verifiedOn(let detail, _), .verifiedOff(let detail, _), .enforced(let detail, _): detail
        }
    }

    @ViewBuilder
    private func markButtons(_ status: CapAuditState.Status) -> some View {
        switch status {
        case .notDone, .verifiedOff:
            Button("Not Needed") { model.mark(control.id, .notApplicable(at: Date())) }
            Button("I enabled this") { model.mark(control.id, .done(at: Date())) }
        case .markedDone(_, let recheck):
            if recheck {
                Button("It’s still enabled") { model.mark(control.id, .done(at: Date())) }
            }
            Button("Undo") { model.mark(control.id, nil) }
        case .notApplicable:
            Button("Undo") { model.mark(control.id, nil) }
        case .verifiedOn, .enforced:
            EmptyView()
        }
    }
}
