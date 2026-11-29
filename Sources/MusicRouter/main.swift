import AppKit

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("musicrouter: \(message)\n".utf8))
    exit(1)
}

let usage = """
    usage: MusicRouter [options]            run in the menu bar
           MusicRouter settings             show the stored settings
           MusicRouter set <key> <value>    change one; a running app follows at once
                                            keys: \(Settings.Key.allCases.map(\.rawValue).joined(separator: ", "))
           MusicRouter reset                forget all stored settings
           MusicRouter login [on|off]       launch at login: show or change
    options (for this run; they win over the stored settings and grey out that control):
      --disabled          start with interception off
      --replacement V     app path, http(s) URL or none
      --target ID         media key target bundle ID or auto
      --hide-icon         no menu bar icon (open the app again for the window)
      --debug             write ~/Library/Logs/MusicRouter.log
      --<key>=<value>     any setting, e.g. --resumeLastPlayer=false
      --version, --help
    In the app bundle the binary is MusicRouter.app/Contents/MacOS/MusicRouter.
    """

let options: Options
do { options = try Options.parse(Array(CommandLine.arguments.dropFirst())) } catch let e as Options.Invalid {
    FileHandle.standardError.write(Data("musicrouter: \(e.message)\n".utf8))
    print(usage)
    exit(2)
}
if options.help { print(usage); exit(0) }
if options.version {
    print(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")
    exit(0)
}

switch options.command {
case .show:
    let s = Settings(read: Store.read)
    for key in Settings.Key.allCases { print("\(key.rawValue) = \(s.text(key))") }
    print("login = \(LoginItem.text)")
    exit(0)
case .set(let key, let text):
    var s = Settings(read: Store.read)
    try? s.apply(key, text) // validated while parsing
    Store.write(s, key)
    Store.announce()
    print("\(key.rawValue) = \(s.text(key))")
    exit(0)
case .login(let on):
    if let on {
        do { try LoginItem.set(on) } catch { fail("can't change the login item: \(error.localizedDescription)") }
    }
    print("login = \(LoginItem.text)")
    exit(0)
case .reset:
    Store.reset()
    Store.announce()
    print("settings reset")
    exit(0)
case .run:
    break
}

// One copy only. Opening the app again (Finder, `open -n`, a second login item) shows the window of the running
// one and exits, which is how you reach it with the menu bar icon hidden.
if let id = Bundle.main.bundleIdentifier,
   NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: { $0.processIdentifier != getpid() }) {
    Store.announce(Store.showSettings)
    exit(0)
}

Config.overrides = options.overrides

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // no Dock icon, no menu bar app menu
app.run()
