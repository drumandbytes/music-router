import ServiceManagement

/// Launch at login, kept by macOS itself (not in the preferences).
enum LoginItem {
    static var status: SMAppService.Status { SMAppService.mainApp.status }

    static func set(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }

    static func text(_ status: SMAppService.Status) -> String {
        switch status {
        case .enabled: return "on"
        case .requiresApproval: return "needs approval in System Settings > General > Login Items"
        default: return "off"
        }
    }

    static var text: String { text(status) }
}
