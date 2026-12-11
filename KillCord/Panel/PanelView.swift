import KillCordCore
import PanelKit
import SwiftUI

/// What opens from the menu bar: totals, a card per connection (with a provider subtotal when a provider
/// has more than one), and the caps audit's progress.
struct PanelView: View {
    let model: SpendModel
    var space = PanelSpace()
    let openSettings: (SettingsTab?) -> Void
    let checkForUpdates: () -> Void
    var openConnection: (UUID) -> Void = { _ in }

    /// The heights of the parts outside the cards' scroll area, measured as drawn.
    @State private var chrome: [ChromePart: CGFloat] = [:]
    @Environment(\.panelTheme) private var theme

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let summary = model.summary(now: context.date)
            Panel(accent: theme.stop, fillsHeight: true) {
                Fascia(nameplate: "Kill Cord", timestamp: model.isDemo ? "Sample data" : status,
                       isLit: model.isOnline && !model.isAsleep) {
                    if model.connected.contains(where: { $0.info.capability.showsMoney }) {
                        TotalsView(summary: summary, hasBalances: model.hasBalances,
                                   hasManualPlans: !model.connections(for: .manual).isEmpty)
                    }
                }
                .trailingAccessory {
                    KeyCap("arrow.clockwise", accessibilityLabel: "Refresh spend") { model.refreshNow() }
                        .disabled(model.isDemo || model.connected.isEmpty || model.isRefreshing)
                }
                .onHeightChange { chrome[.fascia] = $0 }
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if model.connected.isEmpty {
                            EmptyStateView(connect: { openSettings(.providers) }, reviewCaps: { openSettings(.caps) })
                        } else {
                            ForEach(summary.groups) { group in
                                if group.rows.count > 1 {
                                    ProviderSubtotal(group: group)
                                }
                                ForEach(group.rows) { row in
                                    ProviderCard(connectionID: row.connectionID, provider: row.provider, name: row.name,
                                                 model: model, now: context.date, openSettings: openSettings,
                                                 openConnection: openConnection)
                                }
                            }
                            capsRow
                        }
                    }
                }
            } footer: {
                Footer(appName: Brand.name, openSettings: { openSettings(nil) }, quit: { NSApp.terminate(nil) })
                    .onHeightChange { chrome[.footer] = $0 }
            }
            .frame(height: PanelLayout.panelHeight(available: space.availableHeight,
                                                   chrome: Double(chrome.values.reduce(0, +))))
        }
    }

    private enum ChromePart { case fascia, footer }

    private var status: String {
        if model.isAsleep { return "Asleep, not live" }
        if !model.isOnline { return "Offline, not live" }
        return model.isRefreshing ? "Checking…" : "Local monitoring"
    }

    private var capsRow: some View {
        let attention = model.capsNeedingAttention
        return VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Native spending caps")
            Button { openSettings(.caps) } label: {
                HStack {
                    StatusLight(attention == 0 ? .go : .caution,
                                attention == 0 ? "Nothing to review" : "\(attention) to review")
                    Spacer()
                    Image(systemName: "chevron.right")
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 14)
            Text("Review provider limits. Kill Cord does not stop spending.")
                .font(PanelFont.body(11))
                .foregroundStyle(theme.sub)
                .padding(.horizontal, 14)
        }
        .padding(.bottom, 14)
    }

}

/// First run: nothing connected yet. Connect is the primary action.
struct EmptyStateView: View {
    let connect: () -> Void
    let reviewCaps: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("See today's and this month's API spend").font(.system(size: 13, weight: .semibold))
            Text("Connect Anthropic, Google Cloud, OpenAI, Vercel, Cloudflare, Twilio, or Neon with a billing key, "
                + "or watch a prepaid balance on OpenRouter, DataForSEO, and more. Keys are stored in Keychain and "
                + "sent only to their provider for authentication.")
                .font(.system(size: 12)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Connect a Provider…", action: connect)
                    .buttonStyle(.panelPrimary)
                Button("Review Caps…", action: reviewCaps)
                    .buttonStyle(.panelSecondary)
            }
            .controlSize(.small)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)

    }
}

/// Today and this month across providers, with what the totals leave out said plainly.
struct TotalsView: View {
    let summary: SpendSummary
    var hasBalances = false
    var hasManualPlans = false
    @State private var showsDetails = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                total(.today)
                total(.month)
            }
            HStack {
                if summary.hasEstimates {
                    Text("Includes estimates").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer()
                Button("About these totals", systemImage: "info.circle") { showsDetails.toggle() }
                    .font(.system(size: 11))
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .popover(isPresented: $showsDetails) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("About these totals").font(.headline)
                            ForEach(notes, id: \.self) { note in
                                Text(note).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .font(.callout)
                        .padding(16)
                        .frame(width: 290)
                    }
            }
        }
    }

    private func total(_ period: SpendText.MenuBarPeriod) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ReadingTile(period.title, value: SpendText.total(summary, period: period))
                .minimumScaleFactor(0.75)
                .fixedSize(horizontal: false, vertical: true)
            if let coverage = SpendText.coverage(summary, period: period) {
                Text(coverage).font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var notes: [String] {
        var notes: [String] = []
        if !summary.stale.isEmpty {
            notes.append("Includes numbers that aren't live: " + names(summary.stale) + ".")
        }
        if !summary.missingToday.isEmpty {
            notes.append("Today leaves out " + names(summary.missingToday) + " (not reported yet or not read).")
        }
        if !summary.missingMonth.isEmpty {
            notes.append("This month leaves out " + names(summary.missingMonth) + " (not reported yet or not read).")
        }
        if summary.hasEstimates { notes.append("Includes estimates.") }
        if hasBalances { notes.append("Balances are what's left, not spend, so they're not in these totals.") }
        if hasManualPlans { notes.append("Plans you entered by hand aren't live and aren't in these totals.") }
        notes.append("Checks run only while your Mac is awake and Kill Cord is running.")
        notes.append("Each provider's day and month follow its own billing clock.")
        return notes
    }

    private func names(_ ids: [UUID]) -> String {
        ListFormatter.localizedString(byJoining: summary.names(ids))
    }
}

/// Above a provider's cards when it has more than one account: what they add up to.
struct ProviderSubtotal: View {
    let group: SpendSummary.Group

    @Environment(\.panelTheme) private var theme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 18) {
            HStack(spacing: 6) {
                ProviderMark(provider: group.provider, size: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text(group.provider.info.name).font(PanelFont.condensed(14, .semibold))
                    Text("\(group.rows.count) accounts").font(PanelFont.body(11)).foregroundStyle(theme.sub)
                }
            }
            Spacer()
            if group.provider.info.capability.countsToday { amount("Today", group.today) }
            if group.provider.info.capability.countsMonth { amount("This month", group.month) }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
    }

    private func amount(_ label: String, _ totals: MoneyTotals) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
            Text(totals.isEmpty ? "Not available" : MoneyText.string(totals))
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
            if !totals.isEmpty, group.rows.contains(where: { label == "Today" ? $0.today == nil : $0.month == nil }) {
                Text("Partial total").font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
    }
}

private extension View {
    func onHeightChange(_ action: @escaping (CGFloat) -> Void) -> some View {
        onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: action)
    }
}
