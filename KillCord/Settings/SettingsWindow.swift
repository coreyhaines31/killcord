import AppKit
import Foundation
import SwiftUI

/// Standard macOS settings window: icon tabs in the toolbar, sized to each pane.
@MainActor
final class SettingsWindow {
    typealias Tab = SettingsTab

    static let paneWidth: CGFloat = 560
    /// Providers and Caps Audit have a sidebar, so they open wider.
    static let sidebarPaneWidth: CGFloat = 700

    private let updater: Updater
    private let model: SpendModel
    private let alerts: Alerts
    /// Nil unless the Teams flag is on; then the Teams tab appears.
    private let teams: TeamsModel?
    private var window: NSWindow?
    private let navigation = SettingsNavigation()

    init(updater: Updater, model: SpendModel, alerts: Alerts, teams: TeamsModel? = nil) {
        self.updater = updater
        self.model = model
        self.alerts = alerts
        self.teams = teams
    }

    func show(tab: Tab? = nil) {
        if window == nil {
            window = makeWindow()
        }
        if let tab, let tabs = window?.contentViewController as? NSTabViewController,
           let index = tabs.tabViewItems.firstIndex(where: { $0.label == tab.rawValue }) {
            tabs.selectedTabViewItemIndex = index
        }
        alerts.refreshPermission()
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        // A menu bar app isn't active when its panel opens Settings, and macOS 14's cooperative activate()
        // can be declined. A window that isn't key spends the first click on becoming key, so insist.
        DispatchQueue.main.async { [weak self] in
            guard let window = self?.window, !window.isKeyWindow || !NSApp.isActive else { return }
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        }
    }

    func show(connectionID: UUID) {
        navigation.provider = .connection(connectionID)
        show(tab: .providers)
    }

    private func makeWindow() -> NSWindow {
        let tabs = SettingsTabController()
        tabs.tabStyle = .toolbar
        for tab in SettingsTab.visible(teamsEnabled: teams != nil) {
            switch tab {
            case .general:
                tabs.add(.general, view: GeneralSettingsView(updater: updater, model: model))
            case .providers:
                tabs.add(.providers, view: ProvidersSettingsView(model: model, navigation: navigation) { [weak self] in
                    self?.show(tab: $0)
                },
                         width: Self.sidebarPaneWidth)
            case .thresholds:
                tabs.add(.thresholds, view: ThresholdsSettingsView(model: model, alerts: alerts))
            case .caps:
                tabs.add(.caps, view: CapsAuditView(model: model, navigation: navigation), width: Self.sidebarPaneWidth)
            case .teams:
                if let teams { tabs.add(.teams, view: TeamsSettingsView(model: teams)) }
            }
        }
        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }
}

private final class SettingsTabController: NSTabViewController {
    func add(_ tab: SettingsWindow.Tab, view: some View, width: CGFloat = SettingsWindow.paneWidth) {
        let controller = NSHostingController(rootView: view.frame(width: width))
        controller.sizingOptions = .preferredContentSize
        controller.title = tab.rawValue
        let item = NSTabViewItem(viewController: controller)
        item.label = tab.rawValue
        item.image = NSImage(systemSymbolName: tab.symbol, accessibilityDescription: tab.rawValue)
        addTabViewItem(item)
    }
}
