import AppKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

enum SettingsTab: Hashable {
    case general, routing, mediaKeys, permissions, about
}

struct SettingsActions {
    /// Applies the new settings: interception, the shortcut, the menu bar item.
    var changed: () -> Void
    var nowPlayingHealth: () -> NowPlayingObserver.Health
    /// `false` = the shortcut is on but couldn't register.
    var shortcutRegistered: () -> Bool
    var shortcutRecording: (Bool) -> Void
    var resetPermissions: () -> Void
}

/// Mirrors the settings, the permissions and the login item. The window writes straight through: each change is
/// applied at once and stores just its own key.
final class SettingsModel: ObservableObject {
    @Published var settings = Config.settings
    @Published var locked = Config.locked
    @Published var tab = SettingsTab.general
    @Published var loginStatus = LoginItem.status
    @Published var loginError: String?
    @Published var shortcutError: String?
    @Published var iconStyle = SystemIconStyle.current
    @Published var inputMonitoring = Permissions.hasInputMonitoring
    @Published var accessibility = Permissions.hasAccessibility
    @Published var nowPlayingHealth = NowPlayingObserver.Health.starting
    @Published var confirmReset = false
    weak var window: NSWindow?
    private let actions: SettingsActions
    private var healthObserver: NSObjectProtocol?

    init(actions: SettingsActions) {
        self.actions = actions
        refresh()
        healthObserver = NotificationCenter.default.addObserver(
            forName: NowPlayingObserver.healthChangedNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() }
    }

    deinit { healthObserver.map(NotificationCenter.default.removeObserver) }

    /// Reads everything again: a `defaults write` posts nothing and the permissions change under us. Only changed
    /// values are published, so an open menu isn't redrawn every few seconds.
    func refresh() {
        func assign<T: Equatable>(_ path: ReferenceWritableKeyPath<SettingsModel, T>, _ value: T) {
            if self[keyPath: path] != value { self[keyPath: path] = value }
        }
        assign(\.settings, Config.settings)
        assign(\.locked, Config.locked)
        assign(\.loginStatus, LoginItem.status)
        assign(\.iconStyle, SystemIconStyle.current)
        assign(\.inputMonitoring, Permissions.hasInputMonitoring)
        assign(\.accessibility, Permissions.hasAccessibility)
        assign(\.nowPlayingHealth, actions.nowPlayingHealth())
    }

    func update(_ key: Settings.Key, _ change: (inout Settings) -> Void) {
        Config.update(key, change)
        settings = Config.settings
        actions.changed()
        shortcutError = actions.shortcutRegistered() ? nil : "That shortcut is taken by another app. Pick a different one."
    }

    func setLogin(_ on: Bool) {
        do { try LoginItem.set(on); loginError = nil } catch { loginError = error.localizedDescription }
        loginStatus = LoginItem.status
    }

    func shortcutRecording(_ on: Bool) { actions.shortcutRecording(on) }
    func resetPermissions() { actions.resetPermissions() }

    func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        update(.replacement) { $0.replacement = url.path }
    }

    func chooseURL() {
        let current = settings.replacement.flatMap { Config.isWebURL($0) ? $0 : nil } ?? ""
        Dialog.present(DialogSpec(
            symbol: "link",
            color: .blue,
            title: "Custom Replacement URL",
            message: "Opened instead of Music.app, e.g. a web player not in the list.",
            primary: "Set",
            field: .init(placeholder: "https://example.com/player", initial: current, validate: Config.urlError)
        ), relativeTo: window?.isVisible == true ? window : nil) { [weak self] result in
            guard result.accepted else { return }
            let url = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
            self?.update(.replacement) { $0.replacement = url }
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    private static let blockOnly = "__block_only__"
    private static let automatic = "__automatic__"

    private func bind<T>(_ key: Settings.Key, _ path: WritableKeyPath<Settings, T>) -> Binding<T> {
        Binding(get: { model.settings[keyPath: path] }, set: { v in model.update(key) { $0[keyPath: path] = v } })
    }

    private func locked(_ key: Settings.Key) -> Bool { model.locked.contains(key) }

    private var targetChoices: [String] {
        var ids = TargetApps.installed().map(\.bundleID)
        if let current = model.settings.targetApp, !ids.contains(current) { ids.append(current) }
        return ids
    }

    static func targetLabel(_ id: String) -> String {
        let name = TargetApps.name(for: id)
        return TargetApps.isScriptable(id) ? name : "\(name) (launch only)"
    }

    var body: some View {
        TabView(selection: $model.tab) {
            general.tabItem { Label("General", systemImage: "gearshape") }.tag(SettingsTab.general)
            routing.tabItem { Label("Routing", systemImage: "arrow.triangle.turn.up.right.circle") }.tag(SettingsTab.routing)
            mediaKeys.tabItem { Label("Media Keys", systemImage: "playpause") }.tag(SettingsTab.mediaKeys)
            permissions.tabItem { Label("Permissions", systemImage: "lock.shield") }.tag(SettingsTab.permissions)
            AboutView().tabItem { Label("About", systemImage: "info.circle") }.tag(SettingsTab.about)
        }
        .frame(width: 460, height: 440)
        .environment(\.systemIconStyle, model.iconStyle)
        .windowGlass()
    }

    private var lockedNote: some View {
        Group {
            if !model.locked.isEmpty {
                Section {
                    Text("Set on the command line for this run: " + model.locked.map { "--\($0.rawValue)" }.sorted().joined(separator: ", "))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: General

    private var general: some View {
        Form {
            lockedNote
            Section {
                Toggle(isOn: bind(.enabled, \.enabled)) { Tile("Enabled", "power", .green) }
                    .disabled(locked(.enabled))
                Toggle(isOn: Binding(get: { model.loginStatus == .enabled }, set: { model.setLogin($0) })) {
                    Tile("Launch at login", "sunrise", .orange)
                }
                if model.loginStatus == .requiresApproval {
                    Button("Allow in Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                }
                if let error = model.loginError { Text(error).font(.footnote).foregroundStyle(.red) }
                Toggle(isOn: Binding(
                    get: { !model.settings.menuBarIconHidden },
                    set: { v in model.update(.menuBarIconHidden) { $0.menuBarIconHidden = !v } }
                )) { Tile("Show menu bar icon", "menubar.rectangle", .indigo) }
                    .disabled(locked(.menuBarIconHidden))
                Toggle(isOn: bind(.debugLogging, \.debugLogging)) { Tile("Debug logging", "ladybug", .brown) }
                    .disabled(locked(.debugLogging))
                Button { DebugLog.shared.reveal() } label: {
                    Label("Reveal Log in Finder", systemImage: "doc.text.magnifyingglass")
                }
            } footer: {
                if model.settings.menuBarIconHidden { note("Open Music Router again to bring this window back.") }
            }

            Section {
                LabeledContent { detectionStatus } label: { Tile("Now Playing detection", "waveform", .green) }
            } footer: {
                if case .failed = model.nowPlayingHealth, model.settings.enabled {
                    note("Using a basic check (is any audio playing?) instead. Music is still blocked and keys still routed, but a paused player is no longer detected.")
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    // MARK: Routing

    private var routing: some View {
        Form {
            lockedNote
            Section {
                Picker(selection: Binding(
                    get: { model.settings.replacement ?? Self.blockOnly },
                    set: { v in model.update(.replacement) { $0.replacement = v == Self.blockOnly ? nil : v } }
                )) {
                    Label("Block only (no redirect)", systemImage: "nosign").tag(Self.blockOnly)
                    ForEach(Config.availablePredefinedApps, id: \.target) { app in
                        appLabel(Config.isWebURL(app.target) ? "\(app.name) (Web)" : app.name, target: app.target)
                            .tag(app.target)
                    }
                    if let current = model.settings.replacement,
                       !Config.availablePredefinedApps.contains(where: { $0.target == current }) {
                        let label = Config.isWebURL(current) ? current : (current as NSString).lastPathComponent
                        appLabel("\(label)\(Config.replacementIsMissing ? " (not found)" : "")", target: current)
                            .tag(current)
                    }
                } label: { Tile("Replacement app", "arrow.triangle.turn.up.right.circle", .blue) }
                    .disabled(locked(.replacement))

                HStack {
                    Button("Choose App…") { model.chooseApp() }
                    Button("Custom URL…") { model.chooseURL() }
                }
                .disabled(locked(.replacement))

                Toggle(isOn: bind(.resumeLastPlayer, \.resumeLastPlayer)) { Tile("Resume last player", "play.circle", .orange) }
                    .disabled(locked(.resumeLastPlayer))
                    .help("With nothing playing, the play key resumes the app that played last (if it's still running and scriptable) instead of launching the replacement.")
            } footer: {
                note("Opened instead of Music.app when nothing is playing. With no replacement, Music.app is only blocked.")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    // MARK: Media keys

    private var mediaKeys: some View {
        Form {
            lockedNote
            Section {
                Picker(selection: Binding(
                    get: { model.settings.targetApp ?? Self.automatic },
                    set: { v in model.update(.targetApp) { $0.targetApp = v == Self.automatic ? nil : v } }
                )) {
                    Label("Automatic (Now Playing)", systemImage: "sparkles").tag(Self.automatic)
                    ForEach(targetChoices, id: \.self) { id in
                        Label {
                            Text(Self.targetLabel(id))
                        } icon: {
                            Image(nsImage: TargetApps.icon(bundleID: id))
                        }
                        .tag(id)
                    }
                } label: { Tile("Media key target", "scope", .pink) }
                    .disabled(locked(.targetApp))
            } footer: {
                note("The player that always gets the media keys. Automatic follows whatever owns Now Playing.")
            }

            Section {
                Toggle(isOn: bind(.cycleShortcut, \.cycleShortcut)) { Tile("Cycle with a shortcut", "keyboard", .purple) }
                    .disabled(locked(.cycleShortcut))

                if model.settings.cycleShortcut {
                    LabeledContent {
                        HStack {
                            ShortcutRecorder(
                                shortcut: model.settings.shortcut,
                                onCapture: { v in model.update(.shortcut) { $0.shortcut = v } },
                                onRecordingChange: { model.shortcutRecording($0) }
                            )
                            .frame(width: 130)
                            Button("Reset") { model.update(.shortcut) { $0.shortcut = .defaultCycle } }
                                .disabled(model.settings.shortcut == .defaultCycle)
                        }
                    } label: { Tile("Shortcut", "command", .gray) }
                        .disabled(locked(.shortcut))

                    Toggle(isOn: bind(.showTargetToast, \.showTargetToast)) { Tile("Show a message on change", "bubble.left", .teal) }
                        .disabled(locked(.showTargetToast))

                    if let error = model.shortcutError {
                        Text(error).font(.footnote).foregroundStyle(.red)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    // MARK: Permissions

    private var permissions: some View {
        Form {
            Section {
                LabeledContent {
                    status(model.inputMonitoring ? "Granted" : "Not granted", ok: model.inputMonitoring)
                } label: { Tile("Input Monitoring", "keyboard.badge.eye", .blue) }
                // macOS 27 renamed Accessibility to "Device Control and Data Access"
                LabeledContent {
                    status(model.accessibility ? "Granted" : "Not granted", ok: model.accessibility)
                } label: { Tile("Accessibility / Device Control", "accessibility", .blue) }
            } footer: {
                note("Both are needed to intercept the media keys. Granting the last one restarts the app.")
            }

            Section {
                Button { NSWorkspace.shared.open(Links.inputMonitoringPane) } label: {
                    Label("Open Input Monitoring…", systemImage: "arrow.up.forward.app")
                }
                Button { NSWorkspace.shared.open(Links.accessibilityPane) } label: {
                    Label("Open Accessibility / Device Control…", systemImage: "arrow.up.forward.app")
                }
                Button { model.confirmReset = true } label: {
                    Label("Reset Permissions and Relaunch…", systemImage: "lock.rotation")
                }
            } footer: {
                note("A rebuilt or upgraded copy can keep a grant that macOS no longer honours, with the switch still on in System Settings. Resetting forgets both and asks again.")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .confirmationDialog("Reset the permissions?", isPresented: $model.confirmReset) {
            Button("Reset and Relaunch", role: .destructive) { model.resetPermissions() }
        } message: {
            Text("Music Router forgets its Input Monitoring and Accessibility grants and restarts, then asks again.")
        }
    }

    // MARK: Pieces

    /// Section footer text, left-aligned (a multi-line footer is right-aligned by default).
    private func note(_ text: String) -> some View {
        Text(text).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func status(_ text: String, ok: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(ok ? .green : .red)
            Text(text).foregroundStyle(.secondary)
        }
    }

    private var detectionStatus: some View {
        let enabled = model.settings.enabled
        let color: Color
        switch (enabled, model.nowPlayingHealth) {
        case (false, _): color = .gray
        case (_, .ok): color = .green
        case (_, .starting): color = .yellow
        case (_, .failed): color = .red
        }
        return HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(Self.statusText(model.nowPlayingHealth, enabled: enabled)).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func appLabel(_ title: String, target: String) -> some View {
        if Config.isWebURL(target) {
            Label(title, systemImage: "globe")
        } else {
            Label {
                Text(title)
            } icon: {
                Image(nsImage: TargetApps.icon(path: target))
            }
        }
    }
}

/// Row label: an `IconTile` plus the title, in the style of System Settings.
struct Tile: View {
    let title: String
    let symbol: String
    let color: Color

    init(_ title: String, _ symbol: String, _ color: Color) {
        self.title = title
        self.symbol = symbol
        self.color = color
    }

    var body: some View {
        Label {
            Text(title)
        } icon: {
            IconTile(symbol: symbol, color: color, size: 24)
        }
    }
}

extension SettingsView {
    static func statusText(_ health: NowPlayingObserver.Health, enabled: Bool) -> String {
        guard enabled else { return "Off" }
        switch health {
        case .starting: return "Starting…"
        case .ok: return "Working"
        case .failed(let reason): return "Unavailable: \(reason)"
        }
    }
}

final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    let model: SettingsModel
    private var timer: Timer?

    init(actions: SettingsActions) {
        model = SettingsModel(actions: actions)
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model)))
        window.title = "Music Router Settings"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.applyGlassChrome()
        window.isReleasedWhenClosed = false
        model.window = window
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(tab: SettingsTab? = nil) {
        if let tab { model.tab = tab }
        model.refresh()
        // accessory app: activate or the window opens behind
        NSApp.activate(ignoringOtherApps: true)
        // center() runs before the hosted content has sized the window and can push the
        // top under the menu bar; place it by hand inside the visible area instead
        if let window, !window.isVisible, let area = (window.screen ?? NSScreen.main)?.visibleFrame {
            window.layoutIfNeeded()
            let size = window.frame.size
            window.setFrameOrigin(NSPoint(
                x: area.midX - size.width / 2,
                y: max(area.minY, area.midY - size.height / 2)
            ))
        }
        window?.makeKeyAndOrderFront(nil)
        // the permissions and `MusicRouter set` change while the window is open
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.model.refresh() }
    }

    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
    }
}
