import AppKit
import Carbon.HIToolbox

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let launcherGuard = MusicLauncherGuard()
    private let nowPlayingObserver = NowPlayingObserver()
    private var mediaKeyTap: MediaKeyTap?
    private var statusBar: StatusBarController?
    private var permissionCheckTimer: Timer?
    private var hasRequestedAccessibility = false
    private var lastKeySwallowed = false
    private var cycleHotKey: GlobalHotKey?
    private var appliedEnabled: Bool?
    private var appliedShortcut: (on: Bool, binding: Shortcut)?
    private var settingsWindow: SettingsWindowController?
    private var shortcutRecording = false
    private lazy var settingsActions = SettingsActions(
        changed: { [weak self] in self?.reloadSettings() },
        nowPlayingHealth: { [weak self] in self?.nowPlayingObserver.health ?? .starting },
        shortcutRegistered: { [weak self] in self?.shortcutRegistered ?? true },
        shortcutRecording: { [weak self] in self?.setShortcutRecording($0) },
        resetPermissions: { [weak self] in self?.relaunch(afterReset: true) }
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        let tap = MediaKeyTap { [weak self] key, isPressed in
            self?.shouldSwallow(key, isPressed: isPressed) ?? false
        }
        mediaKeyTap = tap

        if !tap.hasPermission {
            // prompt once ever; after that, poll silently
            if !Config.hasRequestedPermissions {
                tap.requestInputMonitoringPermission()
                Config.hasRequestedPermissions = true
            }
            // Sequences the second prompt, and starts the app over once both grants exist: macOS applies a new
            // grant to a fresh process only. Must never start the tap itself (it once did, re-arming a disabled app).
            permissionCheckTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
                guard let self, let tap = self.mediaKeyTap else { timer.invalidate(); return }
                if tap.hasPermission {
                    timer.invalidate()
                    self.permissionCheckTimer = nil
                    DebugLog.shared.log("permissions granted, restarting")
                    self.relaunch(afterReset: false)
                } else if tap.hasInputMonitoring, !self.hasRequestedAccessibility {
                    // Input Monitoring granted; safe to prompt for Accessibility without collision
                    tap.requestAccessibilityPermission()
                    self.hasRequestedAccessibility = true
                }
            }
        }

        let statusBar = StatusBarController(
            onSettings: { [weak self] in self?.showSettings() },
            onPermission: { [weak self] in self?.showSettings(tab: .permissions) },
            onToggle: { [weak self] enabled in
                Config.isEnabled = enabled
                self?.reloadSettings()
            },
            onWillOpen: { [weak self] in self?.reloadSettings() }
        )
        self.statusBar = statusBar
        reloadSettings()

        // `set` and `reset` post this; a plain `defaults write` doesn't, so the menu re-reads when it opens
        let center = DistributedNotificationCenter.default()
        center.addObserver(forName: Store.changed, object: nil, queue: .main) { [weak self] _ in self?.reloadSettings() }
        center.addObserver(forName: Store.showSettings, object: nil, queue: .main) { [weak self] _ in self?.showSettings() }

        // no icon means no other way in; the first launch also opens it, so the permissions and settings are in view
        if Config.menuBarIconHidden { showSettings() }
        if Store.read("welcomed") == nil {
            Store.write("welcomed", true)
            showSettings()
        }
    }

    // else the adapter child outlives us
    func applicationWillTerminate(_ notification: Notification) {
        nowPlayingObserver.stop()
    }

    // Catches every "opened while running" (Finder, `open`), unlike
    // applicationDidBecomeActive, which missed most reopens in testing.
    // Works with the menu bar icon hidden, so it's the way back to settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    func showSettings(tab: SettingsTab? = nil) {
        if settingsWindow == nil { settingsWindow = SettingsWindowController(actions: settingsActions) }
        settingsWindow?.show(tab: tab)
    }

    /// Applies what is stored (and the flags of this run): interception, the shortcut, the menu bar item. Runs after
    /// every change from the window or the menu and when `set` announces one.
    func reloadSettings() {
        let settings = Config.settings
        setEnabled(settings.enabled)
        applyCycleShortcut()
        statusBar?.refresh()
        settingsWindow?.model.refresh()
    }

    /// Stops the adapter child (else it outlives the exec), then starts over in the same process.
    private func relaunch(afterReset: Bool) {
        nowPlayingObserver.stop()
        if afterReset { Permissions.reset() }
        Permissions.relaunch()
    }

    private func shouldSwallow(_ key: MediaKeyTap.MediaKey, isPressed: Bool) -> Bool {
        // A chosen scriptable player always gets the keys, whatever owns Now Playing.
        if let target = Self.driveTarget(selected: Config.targetApp, isScriptable: TargetApps.isScriptable) {
            let swallow = Self.decideSwallow(isPressed: isPressed, isSomethingOpen: false, lastKeySwallowed: lastKeySwallowed)
            if isPressed {
                lastKeySwallowed = swallow
                DebugLog.shared.log("key=\(key) target=\(target) swallowed=\(swallow)")
                sendToTarget(key, bundleID: target)
            }
            return swallow
        }
        // read once: with the audio fallback the answer can change between reads
        let isSomethingOpen = nowPlayingObserver.isSomethingOpen
        let swallow = Self.decideSwallow(
            isPressed: isPressed,
            isSomethingOpen: isSomethingOpen,
            lastKeySwallowed: lastKeySwallowed
        )
        if isPressed {
            lastKeySwallowed = swallow
            DebugLog.shared.log("key=\(key) open=\(isSomethingOpen) swallowed=\(swallow)")
            if swallow { handleMediaKey(key) }
        }
        return swallow
    }

    /// Releases mirror the press so no stray key-up leaks.
    static func decideSwallow(isPressed: Bool, isSomethingOpen: Bool, lastKeySwallowed: Bool) -> Bool {
        guard isPressed else { return lastKeySwallowed }
        return !isSomethingOpen
    }

    /// TIDAL (no dictionary) can't take keys, so it never intercepts; see `handleMediaKey`.
    static func driveTarget(selected: String?, isScriptable: (String) -> Bool) -> String? {
        guard let selected, isScriptable(selected) else { return nil }
        return selected
    }

    /// Not running: launch by path (AppleScript does it implicitly) so the first press plays.
    private func sendToTarget(_ key: MediaKeyTap.MediaKey, bundleID: String) {
        if TargetApps.isRunning(bundleID) {
            let sent = AppleScriptRemote.send(key, toBundleID: bundleID)
            DebugLog.shared.log("target=\(bundleID) sent=\(sent)")
        } else if let url = TargetApps.appURL(for: bundleID) {
            let sent = AppleScriptRemote.send(key, toAppAtPath: url.path)
            DebugLog.shared.log("target=\(bundleID) launched sent=\(sent)")
            if !sent { NSWorkspace.shared.open(url) }
        }
    }

    /// Last player to resume instead of the replacement; never Music or ourselves.
    static func resumeTarget(
        enabled: Bool,
        lastPlaying: String?,
        isRunning: (String) -> Bool
    ) -> String? {
        guard enabled, let id = lastPlaying,
              id != Bundle.main.bundleIdentifier,
              !MusicLauncherGuard.shouldBlock(bundleID: id),
              isRunning(id)
        else { return nil }
        return id
    }

    private func handleMediaKey(_ key: MediaKeyTap.MediaKey) {
        if let id = Self.resumeTarget(
            enabled: Config.resumeLastPlayer,
            lastPlaying: nowPlayingObserver.lastPlayingBundleID,
            isRunning: { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
        ) {
            let sent = AppleScriptRemote.send(key, toBundleID: id)
            DebugLog.shared.log("resume lastPlaying=\(id) sent=\(sent)")
            if sent { return }
        }
        // a chosen but unscriptable target (TIDAL) is launched instead of the replacement
        if let selected = Config.targetApp, let url = TargetApps.appURL(for: selected) {
            DebugLog.shared.log("launch target=\(selected)")
            NSWorkspace.shared.open(url)
            return
        }
        // AppleScript forces play where it can; web players and unscriptable apps just open
        if let replacement = Config.replacement,
           !Config.isWebURL(replacement),
           AppleScriptRemote.send(key, toAppAtPath: replacement) {
            return
        }
        Config.openReplacement()
    }

    var shortcutRegistered: Bool { !Config.cycleShortcut || cycleHotKey != nil }

    /// `false` = enabled but couldn't register (usually taken by another app).
    @discardableResult
    func applyCycleShortcut() -> Bool {
        guard !shortcutRecording else { return true }
        let wanted = (on: Config.cycleShortcut, binding: Config.cycleShortcutBinding)
        if let applied = appliedShortcut, applied == wanted, shortcutRegistered { return true }
        appliedShortcut = wanted
        cycleHotKey?.unregister()
        cycleHotKey = nil
        guard wanted.on else {
            DebugLog.shared.log("cycle shortcut off")
            return true
        }
        let shortcut = wanted.binding
        cycleHotKey = GlobalHotKey(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers) { [weak self] in
            self?.cycleTarget()
        }
        DebugLog.shared.log("cycle shortcut \(shortcut.display) " + (cycleHotKey == nil ? "registration failed" : "registered"))
        return cycleHotKey != nil
    }

    /// While the recorder listens, the current hotkey must not swallow the press.
    private func setShortcutRecording(_ recording: Bool) {
        DebugLog.shared.log("shortcut recording=\(recording)")
        shortcutRecording = recording
        if recording {
            cycleHotKey?.unregister()
            cycleHotKey = nil
            appliedShortcut = nil
        } else {
            applyCycleShortcut()
        }
    }

    private func cycleTarget() {
        let next = TargetApps.nextTarget(after: Config.targetApp, running: TargetApps.running().map(\.bundleID).filter(TargetApps.isScriptable))
        Config.targetApp = next
        let label = next.map(TargetApps.name(for:)) ?? "Automatic"
        DebugLog.shared.log("target cycled to \(next ?? "automatic")")
        statusBar?.flash(label)
        settingsWindow?.model.refresh()
        if Config.showTargetToast {
            Toast.shared.show(Toast.targetContent(bundleID: next))
        }
    }

    private func setEnabled(_ enabled: Bool) {
        guard enabled != appliedEnabled else { return }
        appliedEnabled = enabled
        DebugLog.shared.log("enabled=\(enabled)")
        if enabled {
            launcherGuard.start()
            nowPlayingObserver.start()
            mediaKeyTap?.start()
        } else {
            launcherGuard.stop()
            nowPlayingObserver.stop()
            mediaKeyTap?.stop()
        }
    }
}
