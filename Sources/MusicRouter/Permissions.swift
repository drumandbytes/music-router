import AppKit
import ApplicationServices
import CoreGraphics

/// The two TCC grants the media key tap needs, and the way out of a dead one.
enum Permissions {
    /// `tccutil` service names, Input Monitoring and Accessibility.
    static let services = ["ListenEvent", "Accessibility"]

    static var hasInputMonitoring: Bool { CGPreflightListenEventAccess() }
    static var hasAccessibility: Bool { AXIsProcessTrusted() }
    static var hasAll: Bool { hasInputMonitoring && hasAccessibility }

    static func resetArguments(service: String, bundleID: String) -> [String] { ["reset", service, bundleID] }

    /// A rebuilt or upgraded copy has a new signature and can keep a grant that macOS no longer honours. Forgetting
    /// both grants makes the next start ask again.
    static func reset() {
        let id = Bundle.main.bundleIdentifier ?? Config.domain
        for service in services {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            p.arguments = resetArguments(service: service, bundleID: id)
            try? p.run()
            p.waitUntilExit()
        }
        Config.hasRequestedPermissions = false
    }

    /// Starts this app over in the same process. macOS applies a new grant to a fresh process only. execv doesn't
    /// search PATH and argv[0] is just the name when started from a shell, so it takes the bundle's own path.
    static func relaunch() -> Never {
        execv(Bundle.main.executablePath ?? CommandLine.arguments[0], CommandLine.unsafeArgv)
        NSLog("MusicRouter: can't restart; quit and reopen the app")
        exit(1)
    }
}
