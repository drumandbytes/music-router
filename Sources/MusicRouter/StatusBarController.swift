import AppKit

/// The menu bar item. Only what is needed at a glance: the on/off switch, Settings…, a warning while a permission
/// is missing, Quit. Everything else is in the settings window, which also opens when the app is opened again
/// (with the icon hidden that is the way back).
final class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let enabledItem = NSMenuItem(title: "Enabled", action: #selector(toggleEnabled), keyEquivalent: "")
    private let permissionItem = NSMenuItem(title: "Permission needed…", action: #selector(openPermission), keyEquivalent: "")
    private var flashWork: DispatchWorkItem?
    private let onSettings: () -> Void
    private let onPermission: () -> Void
    private let onToggle: (Bool) -> Void
    private let onWillOpen: () -> Void

    init(onSettings: @escaping () -> Void, onPermission: @escaping () -> Void,
         onToggle: @escaping (Bool) -> Void, onWillOpen: @escaping () -> Void) {
        self.onSettings = onSettings
        self.onPermission = onPermission
        self.onToggle = onToggle
        self.onWillOpen = onWillOpen
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        let quit = NSMenuItem(title: "Quit Music Router", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for item in [enabledItem, settings, permissionItem] { item.target = self }
        enabledItem.setIcon(Self.symbol("power"))
        settings.setIcon(Self.symbol("gearshape"))
        permissionItem.setIcon(Self.symbol("exclamationmark.triangle.fill"))
        quit.setIcon(Self.symbol("xmark.circle"))
        [enabledItem, .separator(), settings, permissionItem, .separator(), quit].forEach(menu.addItem)
        statusItem.menu = menu
        statusItem.button?.image = NSImage(systemSymbolName: "music.quarternote.3", accessibilityDescription: "Music Router")
        statusItem.button?.image?.isTemplate = true
    }

    private static func symbol(_ name: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .regular))
    }

    /// Updates the item and the menu from the current settings and permissions. A hidden icon has no menu: the
    /// settings window (open the app again) is the way back.
    func refresh() {
        let settings = Config.settings
        statusItem.isVisible = !settings.menuBarIconHidden
        enabledItem.state = settings.enabled ? .on : .off
        enabledItem.isEnabled = !Config.locked.contains(.enabled) // a flag owns it for this run
        // appearsDisabled dims it natively, no "off" asset
        statusItem.button?.appearsDisabled = !settings.enabled
        permissionItem.isHidden = Permissions.hasAll
    }

    func menuWillOpen(_ menu: NSMenu) { onWillOpen() }

    /// Brief status-bar label so a shortcut change is visible without opening the menu.
    func flash(_ text: String) {
        flashWork?.cancel()
        statusItem.button?.title = " \(text)"
        let work = DispatchWorkItem { [weak self] in self?.statusItem.button?.title = "" }
        flashWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    @objc private func openSettings() { onSettings() }
    @objc private func openPermission() { onPermission() }
    @objc private func toggleEnabled() { onToggle(!Config.settings.enabled) }
}
