import Foundation

enum Links {
    static let repo = URL(string: "https://github.com/drumandbytes/music-router")!
    static let help = URL(string: "https://github.com/drumandbytes/music-router/blob/main/docs/help.md")!
    static let issues = URL(string: "https://github.com/drumandbytes/music-router/issues")!
    static let projects = URL(string: "https://drumandbytes.com/projects/?ref=music-router-app")!
    static let adapterLicense = URL(string: "https://github.com/drumandbytes/music-router/blob/main/third_party/mediaremote-adapter/LICENSE")!
    static let inputMonitoringPane = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!
    // macOS 27 renamed Accessibility to "Device Control and Data Access"; the anchor stayed
    static let accessibilityPane = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
}
