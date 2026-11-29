import Foundation

/// The command line: a command (`settings`, `set`, `reset`, `login`) or flags for a normal run. Pure, so the
/// parsing is unit-tested.
struct Options: Equatable {
    enum Command: Equatable {
        case run
        case show
        case set(Settings.Key, String)
        case reset
        case login(Bool?) // nil = just show
    }

    var command = Command.run
    var overrides: [Settings.Key: String] = [:] // flags win over the stored settings for this run
    var help = false
    var version = false

    struct Invalid: Error, Equatable { let message: String }

    static func parse(_ args: [String]) throws -> Options {
        var o = Options()
        var it = args.makeIterator()
        func value(_ flag: String) throws -> String {
            guard let v = it.next() else { throw Invalid(message: "\(flag) needs a value") }
            return v
        }
        func override(_ key: Settings.Key, _ text: String) throws {
            var scratch = Settings()
            do { try scratch.apply(key, text) } catch let e as Settings.Invalid { throw Invalid(message: "--\(key.rawValue): \(e.message)") }
            o.overrides[key] = text
        }
        while let a = it.next() {
            switch a {
            case "--disabled": try override(.enabled, "false")
            case "--hide-icon": try override(.menuBarIconHidden, "true")
            case "--debug": try override(.debugLogging, "true")
            case "--replacement": try override(.replacement, try value(a))
            case "--target": try override(.targetApp, try value(a))
            case "--help", "-h": o.help = true
            case "--version": o.version = true
            case "login":
                switch it.next() {
                case nil: o.command = .login(nil)
                case "on": o.command = .login(true)
                case "off": o.command = .login(false)
                default: throw Invalid(message: "login takes on or off")
                }
            case "settings": o.command = .show
            case "reset": o.command = .reset
            case "set":
                guard let name = it.next(), let key = Settings.Key(rawValue: name) else {
                    throw Invalid(message: "set takes a key (\(Settings.Key.allCases.map(\.rawValue).joined(separator: ", "))) and a value")
                }
                let text = try value("set \(name)")
                var scratch = Settings()
                do { try scratch.apply(key, text) } catch let e as Settings.Invalid { throw Invalid(message: e.message) }
                o.command = .set(key, text)
            default:
                // launchd and Finder can pass a process serial number on older systems
                if a.hasPrefix("-psn_") { continue }
                // --key=value for any setting
                let parts = a.dropFirst(2).split(separator: "=", maxSplits: 1).map(String.init)
                guard a.hasPrefix("--"), parts.count == 2, let key = Settings.Key(rawValue: parts[0]) else {
                    throw Invalid(message: "unknown option \(a)")
                }
                try override(key, parts[1])
            }
        }
        return o
    }
}
