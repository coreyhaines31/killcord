import AppKit
import KillCordCore
import PanelKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let updater = Updater()
    private var model: SpendModel?
    private var alerts: Alerts?
    private var statusItemController: StatusItemController?
    private var settingsWindow: SettingsWindow?
    private var teams: TeamsModel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        PanelFont.register()
        Preferences.registerDefaults()
        installEditMenu()
        #if !DEBUG
        applyLaunchAtLoginDefault()
        #endif
        let model = makeModel()
        self.model = model
        let alerts = Alerts()
        self.alerts = alerts
        // Teams is off unless `teamsEnabled` is set; then, and only then, its session exists and talks to the cloud.
        let teams = makeTeams()
        self.teams = teams
        let settingsWindow = SettingsWindow(updater: updater, model: model, alerts: alerts, teams: teams)
        self.settingsWindow = settingsWindow
        let statusItemController = makeStatusItem(model: model, settingsWindow: settingsWindow)
        self.statusItemController = statusItemController
        alerts.openPanel = { statusItemController?.show() }
        model.onChange = { [weak self] in self?.statusItemController?.update() }
        model.onSpend = { [weak self, weak model] states in
            guard let model, !model.isDemo else { return }
            self?.alerts?.check(states, names: model.registry.names)
        }
        NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.statusItemController?.update() }
        }
        observeSleepAndWake(model)
        model.start()
        #if DEBUG
        if let url = DemoMode.snapshotURL {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                DemoMode.snapshot(model: model, updater: self.updater, alerts: alerts, to: url)
            }
        }
        #endif
    }

    private func makeStatusItem(model: SpendModel, settingsWindow: SettingsWindow) -> StatusItemController? {
        #if DEBUG
        // A snapshot draws offscreen and quits; it never puts an item in the menu bar.
        if DemoMode.snapshotURL != nil { return nil }
        #endif
        return StatusItemController(
            model: model,
            openSettings: { settingsWindow.show(tab: $0) },
            checkForUpdates: { [updater] in updater.checkForUpdates() },
            openConnection: { settingsWindow.show(connectionID: $0) }
        )
    }

    /// The free app polls only while the Mac is awake. On sleep it stops; on wake it checks again, and until
    /// then every reading shows as not live.
    private func observeSleepAndWake(_ model: SpendModel) {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { model.sleep() }
        }
        center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { model.wake() }
        }
    }

    private func makeTeams() -> TeamsModel? {
        guard let session = TeamsSession.makeIfEnabled(defaults: Preferences.defaults, http: URLSessionHTTPClient(),
                                                       store: KeychainSecretStore()) else { return nil }
        let model = TeamsModel(session: session)
        model.resume()
        return model
    }

    /// A menu bar app shows no menu bar, but its text fields still find Cut, Copy, Paste, Select All and Undo
    /// through the main menu's key equivalents. Without one, Command-V does nothing in a field.
    private func installEditMenu() {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let app = NSMenu(title: "Kill Cord")
        app.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        app.addItem(withTitle: "Quit Kill Cord", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let main = NSMenu()
        for menu in [app, edit] {
            let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
            item.submenu = menu
            main.addItem(item)
        }
        NSApp.mainMenu = main
    }

    private func makeModel() -> SpendModel {
        #if DEBUG
        if DemoMode.isOn {
            DemoMode.prepare()
            return SpendModel(secrets: InMemorySecretStore(), http: MockHTTPClient { _ in
                HTTPResponse(status: 503)
            }, isDemo: true)
        }
        #endif
        return SpendModel()
    }

    /// Turns on launch at login once, so checks resume after a restart. Tries again next launch if it fails.
    /// Debug builds skip it so a DerivedData copy never becomes the login item.
    private func applyLaunchAtLoginDefault() {
        guard !Preferences.appliedLaunchAtLoginDefault else { return }
        guard (try? SMAppService.mainApp.register()) != nil else { return }
        Preferences.appliedLaunchAtLoginDefault = true
    }
}
