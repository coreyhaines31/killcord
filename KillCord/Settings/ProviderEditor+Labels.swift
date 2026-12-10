import AppKit
import KillCordCore
import SwiftUI

/// The words that change with the kind of connection: built-in, custom, or entered by hand.
extension ProviderEditor {
    func pasteTitle(replacing: Bool) -> String {
        if replacing { return "Paste the new key. Leave a secret empty to keep the saved one." }
        let fields = provider.info.fields
        if fields.count == 1, let field = fields.first {
            // "Admin API key" reads "admin API key"; "API key" keeps its acronym.
            let label = field.label.dropFirst().first?.isLowercase == true
                ? field.label.prefix(1).lowercased() + field.label.dropFirst() : field.label
            return "Paste the \(label) here"
        }
        return "Fill in these fields"
    }

    /// Who the key is sent to, for the privacy line. A custom service is named as the person typed it.
    func privacyName(typed: String?) -> String {
        guard provider == .custom else { return provider.info.name }
        let name = typed?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? "the address above" : name
    }

    /// What the first check shows, so a balance-only service isn't promised spend.
    var firstReadingLine: String {
        let capability = provider.info.capability
        if capability.showsBalance {
            return capability.showsMoney ? "The balance and spend show up here next." : "The balance shows up here next."
        }
        if capability.countsToday { return "Today's spend shows up here next." }
        if capability.countsMonth { return "This month's spend shows up here next." }
        if capability == .usageUnitsOnly { return "Usage shows up here next." }
        return ""
    }

    func connectTitle(replacing: Bool) -> String {
        if provider == .manual { return replacing ? "Save Changes" : "Save" }
        if replacing { return "Save New Key" }
        return provider == .custom ? "Test and Save" : "Connect \(provider.info.name)"
    }

    var sectionTitle: String {
        if provider == .manual { return "Plan" }
        let capability = provider.info.capability
        return capability.showsBalance && !capability.showsMoney ? "Balance" : "Spend"
    }

    var anotherTitle: String {
        switch provider {
        case .custom: "Add Another Custom Service…"
        case .manual: "Add Another Manual Entry…"
        default: "Add Another \(provider.info.name) Account…"
        }
    }

    /// Where a custom connection's numbers come from and how often it's asked.
    func customNote(_ config: CustomConfig) -> String {
        let minutes = Int(config.interval / 60)
        var note = "Read from \(config.url.host ?? "your address"), at most every \(minutes) minutes. Kill Cord "
            + "can't verify these numbers, so compare them with the service's own dashboard."
        if config.checksCostMoney { note += " Each check costs money on this service." }
        return note
    }

    var refreshButton: some View {
        Button {
            if let connectionID { model.refresh(connectionID) }
        } label: {
            Label("Refresh", systemImage: "arrow.clockwise")
        }
        .fixedSize()
        .disabled(connectionID.map(model.inFlight.contains) ?? true || model.isDemo)
        .help(model.isDemo ? "Sample data doesn't refresh" : "Check \(provider.info.name) now")
    }

    @ViewBuilder var compareButton: some View {
        if provider != .custom {
            Button {
                NSWorkspace.shared.open(provider.info.consoleURL)
            } label: {
                Label("Compare in \(provider.info.consoleName)", systemImage: "arrow.up.forward.app")
            }
            .fixedSize()
        }
    }
}
