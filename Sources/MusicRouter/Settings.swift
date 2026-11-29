import Carbon.HIToolbox
import Foundation

/// What the user tunes. The window, `MusicRouter set` and `defaults write` all edit the same preferences, so
/// the raw value of a `Key` is its `defaults` key:
///
///   MusicRouter set replacement /Applications/Spotify.app
///   defaults write dev.drumandbytes.musicrouter showTargetToast -bool false
struct Settings: Equatable {
    enum Key: String, CaseIterable {
        case enabled, replacement, resumeLastPlayer, targetApp, cycleShortcut, shortcut, showTargetToast
        case menuBarIconHidden, debugLogging
    }

    struct Invalid: Error, Equatable { let message: String }

    var enabled = true
    var replacement: String? // nil = block only
    var resumeLastPlayer = true
    var targetApp: String? // nil = automatic
    var cycleShortcut = false
    var shortcut = Shortcut.defaultCycle
    var showTargetToast = true
    var menuBarIconHidden = false
    var debugLogging = false

    init() {}

    /// `read` gives the stored value of a defaults key. Mistyped or invalid values (a hand-written `defaults write`)
    /// fall back to the default. `overrides` (command-line flags) win over what is stored.
    init(read: (String) -> Any?, overrides: [Key: String] = [:]) {
        if let v = read("replacement") as? String, !v.trimmingCharacters(in: .whitespaces).isEmpty { replacement = v }
        if let v = read("targetApp") as? String, !v.trimmingCharacters(in: .whitespaces).isEmpty { targetApp = v }
        if let code = read("cycleShortcutKeyCode") as? Int,
           let mods = read("cycleShortcutModifiers") as? Int,
           let key = read("cycleShortcutKey") as? String,
           code >= 0, mods >= 0 {
            let stored = Shortcut(keyCode: UInt32(code), modifiers: UInt32(mods), key: key)
            if stored.isValid { shortcut = stored }
        }
        for key in Self.boolKeys {
            if let v = read(key.rawValue) as? Bool {
                set(key, v)
            } else if let text = read(key.rawValue) as? String {
                // `defaults write … enabled false` without -bool stores a string
                try? apply(key, text)
            }
        }
        for (key, text) in overrides { try? apply(key, text) }
    }

    static let boolKeys: [Key] = [.enabled, .resumeLastPlayer, .cycleShortcut, .showTargetToast, .menuBarIconHidden, .debugLogging]

    private mutating func set(_ key: Key, _ value: Bool) {
        switch key {
        case .enabled: enabled = value
        case .resumeLastPlayer: resumeLastPlayer = value
        case .cycleShortcut: cycleShortcut = value
        case .showTargetToast: showTargetToast = value
        case .menuBarIconHidden: menuBarIconHidden = value
        case .debugLogging: debugLogging = value
        default: break
        }
    }

    /// Sets one key from text, the way the command line and `set` give it.
    mutating func apply(_ key: Key, _ text: String) throws {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch key {
        case .replacement:
            if Self.isNone(value, also: []) {
                replacement = nil
            } else if Config.isWebURL(value) || value.hasPrefix("/") {
                replacement = value
            } else {
                throw Invalid(message: "replacement takes an app path, an http(s) URL or none")
            }
        case .targetApp:
            if Self.isNone(value, also: ["auto", "automatic"]) {
                targetApp = nil
            } else if value.contains("."), !value.contains(" ") {
                targetApp = value
            } else {
                throw Invalid(message: "targetApp takes a bundle ID (com.spotify.client) or auto")
            }
        case .shortcut:
            if value.lowercased() == "default" {
                shortcut = .defaultCycle
            } else if let parsed = Shortcut(text: value) {
                shortcut = parsed
            } else {
                throw Invalid(message: "shortcut takes default or modifiers plus a key, like ctrl+opt+cmd+m (needs ctrl, opt or cmd)")
            }
        default:
            guard let b = Self.parseBool(value) else { throw Invalid(message: "\(key.rawValue) takes true or false") }
            set(key, b)
        }
    }

    private static func isNone(_ value: String, also: [String]) -> Bool {
        let v = value.lowercased()
        return v.isEmpty || v == "none" || also.contains(v)
    }

    static func parseBool(_ text: String) -> Bool? {
        switch text.lowercased() {
        case "true", "yes", "on", "1": return true
        case "false", "no", "off", "0": return false
        default: return nil
        }
    }

    /// The preferences a key is stored in, as defaults key and value. A nil value removes the key, which is how a
    /// default is stored.
    func entries(_ key: Key) -> [(String, Any?)] {
        switch key {
        case .replacement: return [("replacement", replacement)]
        case .targetApp: return [("targetApp", targetApp)]
        case .shortcut:
            if shortcut == .defaultCycle || !shortcut.isValid {
                return [("cycleShortcutKeyCode", nil), ("cycleShortcutModifiers", nil), ("cycleShortcutKey", nil)]
            }
            return [("cycleShortcutKeyCode", Int(shortcut.keyCode)),
                    ("cycleShortcutModifiers", Int(shortcut.modifiers)),
                    ("cycleShortcutKey", shortcut.key)]
        case .enabled: return [(key.rawValue, enabled)]
        case .resumeLastPlayer: return [(key.rawValue, resumeLastPlayer)]
        case .cycleShortcut: return [(key.rawValue, cycleShortcut)]
        case .showTargetToast: return [(key.rawValue, showTargetToast)]
        case .menuBarIconHidden: return [(key.rawValue, menuBarIconHidden)]
        case .debugLogging: return [(key.rawValue, debugLogging)]
        }
    }

    func text(_ key: Key) -> String {
        switch key {
        case .replacement: return replacement ?? "none"
        case .targetApp: return targetApp ?? "auto"
        case .shortcut: return shortcut.cliText
        case .enabled: return "\(enabled)"
        case .resumeLastPlayer: return "\(resumeLastPlayer)"
        case .cycleShortcut: return "\(cycleShortcut)"
        case .showTargetToast: return "\(showTargetToast)"
        case .menuBarIconHidden: return "\(menuBarIconHidden)"
        case .debugLogging: return "\(debugLogging)"
        }
    }
}

extension Shortcut {
    /// Keys the text form knows: letters, digits and a few named ones.
    private static let named: [String: (code: Int, label: String)] = {
        var table: [String: (Int, String)] = [
            "space": (kVK_Space, "Space"), "return": (kVK_Return, "↩"), "tab": (kVK_Tab, "⇥"),
            "left": (kVK_LeftArrow, "←"), "right": (kVK_RightArrow, "→"), "up": (kVK_UpArrow, "↑"), "down": (kVK_DownArrow, "↓"),
            "f1": (kVK_F1, "F1"), "f2": (kVK_F2, "F2"), "f3": (kVK_F3, "F3"), "f4": (kVK_F4, "F4"),
            "f5": (kVK_F5, "F5"), "f6": (kVK_F6, "F6"), "f7": (kVK_F7, "F7"), "f8": (kVK_F8, "F8"),
            "f9": (kVK_F9, "F9"), "f10": (kVK_F10, "F10"), "f11": (kVK_F11, "F11"), "f12": (kVK_F12, "F12"),
        ]
        let chars: [(String, Int)] = [
            ("a", kVK_ANSI_A), ("b", kVK_ANSI_B), ("c", kVK_ANSI_C), ("d", kVK_ANSI_D), ("e", kVK_ANSI_E),
            ("f", kVK_ANSI_F), ("g", kVK_ANSI_G), ("h", kVK_ANSI_H), ("i", kVK_ANSI_I), ("j", kVK_ANSI_J),
            ("k", kVK_ANSI_K), ("l", kVK_ANSI_L), ("m", kVK_ANSI_M), ("n", kVK_ANSI_N), ("o", kVK_ANSI_O),
            ("p", kVK_ANSI_P), ("q", kVK_ANSI_Q), ("r", kVK_ANSI_R), ("s", kVK_ANSI_S), ("t", kVK_ANSI_T),
            ("u", kVK_ANSI_U), ("v", kVK_ANSI_V), ("w", kVK_ANSI_W), ("x", kVK_ANSI_X), ("y", kVK_ANSI_Y),
            ("z", kVK_ANSI_Z), ("0", kVK_ANSI_0), ("1", kVK_ANSI_1), ("2", kVK_ANSI_2), ("3", kVK_ANSI_3),
            ("4", kVK_ANSI_4), ("5", kVK_ANSI_5), ("6", kVK_ANSI_6), ("7", kVK_ANSI_7), ("8", kVK_ANSI_8),
            ("9", kVK_ANSI_9),
        ]
        for (c, code) in chars { table[c] = (code, c.uppercased()) }
        return table
    }()

    /// Parses `ctrl+opt+cmd+m`. Nil unless it names a known key and holds a valid modifier set.
    init?(text: String) {
        let parts = text.lowercased().split(separator: "+", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count >= 2, let keyName = parts.last, let key = Self.named[keyName] else { return nil }
        var mods: UInt32 = 0
        for part in parts.dropLast() {
            switch part {
            case "ctrl", "control": mods |= UInt32(controlKey)
            case "opt", "option", "alt": mods |= UInt32(optionKey)
            case "cmd", "command": mods |= UInt32(cmdKey)
            case "shift": mods |= UInt32(shiftKey)
            default: return nil
            }
        }
        let candidate = Shortcut(keyCode: UInt32(key.code), modifiers: mods, key: key.label)
        guard candidate.isValid else { return nil }
        self = candidate
    }

    /// The text form `init(text:)` reads back. A key outside its table has no text form and shows its label.
    var cliText: String {
        var parts: [String] = []
        if modifiers & UInt32(controlKey) != 0 { parts.append("ctrl") }
        if modifiers & UInt32(optionKey) != 0 { parts.append("opt") }
        if modifiers & UInt32(shiftKey) != 0 { parts.append("shift") }
        if modifiers & UInt32(cmdKey) != 0 { parts.append("cmd") }
        let name = Self.named.first { $0.value.code == Int(keyCode) }?.key ?? key.lowercased()
        return (parts + [name]).joined(separator: "+")
    }
}

/// The app's preferences, under an explicit domain so the app, the command line and `defaults write` agree no
/// matter how the binary was started (`UserDefaults.standard` follows the bundle ID, which a bare binary lacks).
enum Store {
    /// Tests get a domain of their own so they never touch the real settings. `MUSICROUTER_DOMAIN` does the same for
    /// a development copy that runs next to the installed one.
    static let id: CFString = {
        let env = ProcessInfo.processInfo.environment
        if let domain = env["MUSICROUTER_DOMAIN"], !domain.isEmpty { return domain as CFString }
        return (env["XCTestConfigurationFilePath"] != nil ? "dev.drumandbytes.musicrouter.tests" : Config.domain) as CFString
    }()
    static let changed = Notification.Name("dev.drumandbytes.musicrouter.settings-changed")
    static let showSettings = Notification.Name("dev.drumandbytes.musicrouter.show-settings")

    static func read(_ key: String) -> Any? { CFPreferencesCopyAppValue(key as CFString, id) }

    static func write(_ key: String, _ value: Any?) {
        CFPreferencesSetAppValue(key as CFString, value as CFPropertyList?, id)
        CFPreferencesAppSynchronize(id)
    }

    static func write(_ settings: Settings, _ key: Settings.Key) {
        for (name, value) in settings.entries(key) { write(name, value) }
    }

    /// Removes every setting, so each falls back to its default.
    static func reset() {
        for key in Settings.Key.allCases {
            for (name, _) in Settings().entries(key) { write(name, nil) }
        }
    }

    /// Tells a running app to re-read (`set`, `reset`), or to show its window.
    static func announce(_ name: Notification.Name = changed) {
        DistributedNotificationCenter.default().postNotificationName(name, object: nil, userInfo: nil, deliverImmediately: true)
    }
}
