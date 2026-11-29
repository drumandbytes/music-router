import AppKit

/// The settings as the rest of the app reads and writes them. Precedence: command-line flag, stored value,
/// default. A write goes to the stored value only, so a flag's value is never written back.
enum Config {
    static let domain = "dev.drumandbytes.musicrouter"

    /// Flags of this run (`--disabled`, `--replacement …`); set once in `main.swift`.
    static var overrides: [Settings.Key: String] = [:]
    static var locked: Set<Settings.Key> { Set(overrides.keys) }

    static var settings: Settings { Settings(read: Store.read, overrides: overrides) }

    /// Changes one key of the stored settings (not the flag-adjusted ones) and writes just that key.
    static func update(_ key: Settings.Key, _ change: (inout Settings) -> Void) {
        var stored = Settings(read: Store.read)
        change(&stored)
        Store.write(stored, key)
    }

    /// App path or URL to open instead of Music.app. `nil` = block only (noTunes default).
    static var replacement: String? {
        get { settings.replacement }
        set { update(.replacement) { $0.replacement = newValue } }
    }

    /// Set once the permission prompt has shown; later launches poll silently.
    static var hasRequestedPermissions: Bool {
        get { Store.read("hasRequestedPermissions") as? Bool ?? false }
        set { Store.write("hasRequestedPermissions", newValue) }
    }

    /// Menu bar icon hidden. Opening the app again shows the settings window, where it comes back.
    static var menuBarIconHidden: Bool {
        get { settings.menuBarIconHidden }
        set { update(.menuBarIconHidden) { $0.menuBarIconHidden = newValue } }
    }

    static var debugLogging: Bool {
        get { settings.debugLogging }
        set { update(.debugLogging) { $0.debugLogging = newValue } }
    }

    /// Persisted, or switching off silently undid itself at the next login.
    static var isEnabled: Bool {
        get { settings.enabled }
        set { update(.enabled) { $0.enabled = newValue } }
    }

    static var resumeLastPlayer: Bool {
        get { settings.resumeLastPlayer }
        set { update(.resumeLastPlayer) { $0.resumeLastPlayer = newValue } }
    }

    /// Bundle ID of the player that always gets the media keys. `nil` =
    /// automatic (Now Playing decides).
    static var targetApp: String? {
        get { settings.targetApp }
        set { update(.targetApp) { $0.targetApp = newValue } }
    }

    /// Invalid or partial stored values fall back to ⌃⌥⌘M.
    static var cycleShortcutBinding: Shortcut {
        get { settings.shortcut }
        set { update(.shortcut) { $0.shortcut = newValue } }
    }

    static var showTargetToast: Bool {
        get { settings.showTargetToast }
        set { update(.showTargetToast) { $0.showTargetToast = newValue } }
    }

    /// Off by default.
    static var cycleShortcut: Bool {
        get { settings.cycleShortcut }
        set { update(.cycleShortcut) { $0.cycleShortcut = newValue } }
    }

    /// Shortcuts for the "Replacement App" picker. Native apps only if installed.
    static let predefinedApps: [(name: String, target: String)] = [
        (name: "Spotify", target: "/Applications/Spotify.app"),
        (name: "TIDAL", target: "/Applications/TIDAL.app"),
        (name: "VLC", target: "/Applications/VLC.app"),
        (name: "YouTube Music", target: "https://music.youtube.com/"),
        (name: "Deezer", target: "https://www.deezer.com/"),
        (name: "SoundCloud", target: "https://soundcloud.com/"),
    ]

    static var availablePredefinedApps: [(name: String, target: String)] {
        predefinedApps.filter { isWebURL($0.target) || FileManager.default.fileExists(atPath: $0.target) }
    }

    /// Configured native app since uninstalled/moved. Both launch paths fail
    /// silently then, so the window flags it.
    static var replacementIsMissing: Bool {
        guard let replacement, !isWebURL(replacement) else { return false }
        return !FileManager.default.fileExists(atPath: replacement)
    }

    /// `nil` = acceptable.
    static func urlError(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "Enter a URL." }
        return isWebURL(trimmed) ? nil : "It needs to start with http:// or https://. Use Choose App… for a local app."
    }

    static func isWebURL(_ target: String) -> Bool {
        guard let url = URL(string: target), let scheme = url.scheme else { return false }
        return scheme.hasPrefix("http")
    }

    /// Opens the replacement, if any. Shared by `MusicLauncherGuard` and `MediaKeyTap`'s handler.
    static func openReplacement() {
        guard let replacement else { return }

        if isWebURL(replacement) {
            NSWorkspace.shared.open(URL(string: replacement)!)
        } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: replacement))
        }
    }
}
