import AppKit
import KillCordCore
import PanelKit
import SwiftUI

/// One connection: today, this month, when it was last checked, and anything wrong, inline.
struct ProviderCard: View {
    let connectionID: UUID
    let provider: ProviderID
    let name: String
    let model: SpendModel
    let now: Date
    let openSettings: (SettingsTab?) -> Void
    var openConnection: (UUID) -> Void = { _ in }

    @State private var showsDetails = false
    @Environment(\.panelTheme) private var theme

    private var state: ProviderState? { model.states[connectionID] }
    private var freshness: Freshness { model.freshness(connectionID, now: now) }
    private var snapshot: SpendSnapshot? { state?.snapshot }
    private var capability: SpendCapability { provider.info.capability }
    private var currentRow: SpendSummary.Row? {
        model.summary(now: now).rows.first { $0.connectionID == connectionID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center) {
                HStack(spacing: 6) {
                    ProviderMark(provider: provider, size: 16, serviceName: name)
                    Button { openConnection(connectionID) } label: {
                        Text(name).font(PanelFont.condensed(14, .semibold))
                    }
                    .buttonStyle(.plain)
                    .help("Open this account in Settings")
                    if provider.isBeta { BetaChip(compact: true) }
                }
                Spacer()
                Button {
                    withAnimation(.snappy) { showsDetails.toggle() }
                } label: {
                    Image(systemName: showsDetails ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(showsDetails ? "Hide" : "Show") details for \(name)")
                .accessibilityValue(showsDetails ? "Expanded" : "Collapsed")
            }
            if provider == .manual {
                manualRows
            } else {
                readingRows
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            Rectangle().fill(theme.line).frame(height: 1)
        }
    }

    /// A plan the person typed in: never read, never live, never in the totals.
    @ViewBuilder
    private var manualRows: some View {
        Text(ManualText.notLive).font(PanelFont.body(11)).foregroundStyle(theme.sub)
        if let plan = snapshot?.manual {
            amount([plan.plan, ManualText.price(plan)].compactMap { $0 }.joined(separator: ", ").nonEmpty ?? "Plan",
                   ManualText.renewal(plan, now: now))
            if showsDetails, let allowance = ManualText.allowance(plan) {
                Text(allowance).font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var readingRows: some View {
        if let balance = snapshot?.balance {
            balanceRow(balance)
        } else if capability.showsBalance {
            amount("Balance", snapshot == nil ? "Not read yet" : "Not reported")
        }
        if capability.showsMoney {
            money
        } else if !capability.showsBalance {
            usage
        }
        if let reason = SpendText.staleReason(freshness) {
            Text(reason).font(.system(size: 11)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        Text(freshnessLine)
            .font(PanelFont.body(11))
            .foregroundStyle(freshness.isLive ? theme.sub : theme.caution)
            .fixedSize(horizontal: false, vertical: true)
        if provider == .custom {
            Text("Custom source, not verified by Kill Cord")
                .font(.system(size: 11)).foregroundStyle(.secondary)
        }
        if let alert = alertLine {
            Label(alert, systemImage: "exclamationmark.circle.fill")
                .font(.system(size: 12)).foregroundStyle(theme.caution)
        }
        if showsDetails { details }
        if let error = state?.lastError {
            errorRow(error)
        }
    }

    private var money: some View {
        HStack(alignment: .firstTextBaseline, spacing: 18) {
            if capability.countsToday {
                amount("Today", snapshot.map {
                    SpendText.amount(currentRow?.today, isEstimate: $0.isEstimate)
                } ?? "Not read yet")
            }
            if capability.countsMonth {
                amount(snapshot.map { SpendText.monthLabel($0.monthKind, now: now) } ?? "This month",
                       snapshot.map { SpendText.amount(currentRow?.month, isEstimate: $0.isEstimate) } ?? "Not read yet")
            }
            Spacer()
        }
    }

    private func balanceRow(_ balance: Balance) -> some View {
        amount(balance.kind == .prepaid ? "Prepaid balance" : "Left this period", BalanceText.remaining(balance))
    }

    private var freshnessLine: String {
        var line = SpendText.freshness(freshness, now: now)
        if let asOf = snapshot?.dataAsOf {
            line += " · Data through " + SpendText.time(asOf, now: now)
        } else if provider.info.lag.typical >= 3600 {
            line += " · Data may lag " + SpendText.duration(provider.info.lag.typical)
        }
        return line
    }

    private var alertLine: String? {
        let limits = Preferences.thresholds.perConnection[connectionID]
        if let balance = snapshot?.balance, let limit = limits?.lowBalance, balance.remaining <= limit {
            return "Low balance"
        }
        if let today = currentRow?.today, today.currency == .usd, let limit = limits?.daily, today.amount >= limit {
            return "Daily alert amount reached"
        }
        if let month = currentRow?.month, month.currency == .usd, let limit = limits?.monthly, month.amount >= limit {
            return "Monthly alert amount reached"
        }
        return nil
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let balance = snapshot?.balance {
                ForEach(BalanceText.details(balance, now: now), id: \.self) { line in
                    Text(line).fixedSize(horizontal: false, vertical: true)
                }
            }
            if provider.info.lag.typical >= 3600 {
                Text(provider.info.lag.note).fixedSize(horizontal: false, vertical: true)
            }
            Button("Account settings…") { openConnection(connectionID) }
                .buttonStyle(.panelCompact)
        }
        .font(.system(size: 11))
        .foregroundStyle(theme.sub)
        .padding(.top, 4)
    }

    private var usage: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Usage this month")
                .font(.system(size: 11)).foregroundStyle(.secondary)
            if let metrics = snapshot?.usage, !metrics.isEmpty {
                ForEach(metrics) { metric in
                    HStack {
                        Text(metric.name).font(.system(size: 12))
                        Spacer()
                        Text(SpendText.usage(metric)).font(.system(size: 12).monospacedDigit())
                    }
                }
            } else {
                Text("Not read yet").font(.system(size: 12))
            }
        }
    }

    private func amount(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 14, weight: .semibold).monospacedDigit())
        }
    }

    private func errorRow(_ error: SpendError) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(error.message(for: provider), systemImage: "exclamationmark.circle")
                .font(.system(size: 12))
                .fixedSize(horizontal: false, vertical: true)
            if provider.isBeta, !error.isTransient { BetaReportLine(fontSize: 11) }
            if !error.isTransient {
                Button("Fix in Settings…") { openConnection(connectionID) }
                    .buttonStyle(.panelCompact)
            }
        }
    }
}

extension String {
    /// Nil for an empty string.
    var nonEmpty: String? { isEmpty ? nil : self }
}
