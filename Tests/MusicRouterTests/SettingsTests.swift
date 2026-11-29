import Carbon.HIToolbox
import XCTest
@testable import MusicRouter

final class SettingsTests: XCTestCase {
    private func settings(_ stored: [String: Any], overrides: [Settings.Key: String] = [:]) -> Settings {
        Settings(read: { stored[$0] }, overrides: overrides)
    }

    override func tearDown() {
        Store.reset()
        Config.overrides = [:]
        super.tearDown()
    }

    func testDefaults() {
        let s = Settings()
        XCTAssertTrue(s.enabled)
        XCTAssertNil(s.replacement)
        XCTAssertTrue(s.resumeLastPlayer)
        XCTAssertNil(s.targetApp)
        XCTAssertFalse(s.cycleShortcut)
        XCTAssertEqual(s.shortcut, .defaultCycle)
        XCTAssertTrue(s.showTargetToast)
        XCTAssertFalse(s.menuBarIconHidden)
        XCTAssertFalse(s.debugLogging)
        XCTAssertEqual(settings([:]), s)
    }

    func testStoredValuesAreRead() {
        let s = settings(["enabled": false, "replacement": "/Applications/Spotify.app", "targetApp": "com.spotify.client", "menuBarIconHidden": true])
        XCTAssertFalse(s.enabled)
        XCTAssertEqual(s.replacement, "/Applications/Spotify.app")
        XCTAssertEqual(s.targetApp, "com.spotify.client")
        XCTAssertTrue(s.menuBarIconHidden)
    }

    func testStringBoolFromDefaultsWriteWithoutType() {
        XCTAssertFalse(settings(["enabled": "false"]).enabled)
        XCTAssertTrue(settings(["debugLogging": "yes"]).debugLogging)
        XCTAssertTrue(settings(["enabled": "garbage"]).enabled, "unparseable falls back to the default")
    }

    func testBlankStoredStringsMeanNone() {
        let s = settings(["replacement": "  ", "targetApp": ""])
        XCTAssertNil(s.replacement)
        XCTAssertNil(s.targetApp)
    }

    func testOverridesBeatStoredValues() {
        let s = settings(["enabled": true, "replacement": "https://a.example/"], overrides: [.enabled: "false", .replacement: "none"])
        XCTAssertFalse(s.enabled)
        XCTAssertNil(s.replacement)
    }

    func testApplyValidates() {
        var s = Settings()
        XCTAssertThrowsError(try s.apply(.enabled, "maybe"))
        XCTAssertThrowsError(try s.apply(.replacement, "spotify"))
        XCTAssertThrowsError(try s.apply(.targetApp, "spotify"))
        XCTAssertThrowsError(try s.apply(.shortcut, "m"))
        XCTAssertThrowsError(try s.apply(.shortcut, "shift+m"), "needs cmd, opt or ctrl")
        XCTAssertEqual(s, Settings(), "a rejected value changes nothing")
    }

    func testApplyAcceptsFriendlyForms() throws {
        var s = Settings()
        try s.apply(.enabled, "off")
        XCTAssertFalse(s.enabled)
        try s.apply(.replacement, "https://music.youtube.com/")
        XCTAssertEqual(s.replacement, "https://music.youtube.com/")
        try s.apply(.replacement, "none")
        XCTAssertNil(s.replacement)
        try s.apply(.targetApp, "com.spotify.client")
        XCTAssertEqual(s.targetApp, "com.spotify.client")
        try s.apply(.targetApp, "auto")
        XCTAssertNil(s.targetApp)
    }

    func testShortcutTextRoundTrip() throws {
        var s = Settings()
        try s.apply(.shortcut, "ctrl+opt+k")
        XCTAssertEqual(s.shortcut, Shortcut(keyCode: UInt32(kVK_ANSI_K), modifiers: UInt32(controlKey | optionKey), key: "K"))
        XCTAssertEqual(s.text(.shortcut), "ctrl+opt+k")
        XCTAssertEqual(Shortcut.defaultCycle.cliText, "ctrl+opt+cmd+m")
        XCTAssertEqual(Shortcut(text: Shortcut.defaultCycle.cliText), .defaultCycle)
        XCTAssertEqual(Shortcut(text: "Cmd+Shift+F5")?.cliText, "shift+cmd+f5")
        try s.apply(.shortcut, "default")
        XCTAssertEqual(s.shortcut, .defaultCycle)
    }

    func testEntriesStoreDefaultsAsAbsence() {
        XCTAssertTrue(Settings().entries(.shortcut).allSatisfy { $0.1 == nil })
        XCTAssertNil(Settings().entries(.replacement).first?.1)
        var s = Settings()
        s.shortcut = Shortcut(keyCode: UInt32(kVK_ANSI_K), modifiers: UInt32(cmdKey), key: "K")
        XCTAssertEqual(s.entries(.shortcut).count, 3)
        XCTAssertEqual(s.entries(.shortcut).first?.1 as? Int, kVK_ANSI_K)
    }

    func testWriteStoresOnlyTheOwnKeyAndNeverTheFlagValue() {
        Config.overrides = [.enabled: "false"]
        XCTAssertFalse(Config.isEnabled, "the flag wins on read")
        Config.resumeLastPlayer = false
        XCTAssertNil(Store.read("enabled"), "a flag's value is not written back")
        Config.overrides = [:]
        XCTAssertTrue(Config.isEnabled)
        XCTAssertFalse(Config.resumeLastPlayer)
    }

    func testResetClearsEverything() {
        Config.isEnabled = false
        Config.replacement = "/Applications/Spotify.app"
        Config.cycleShortcutBinding = Shortcut(keyCode: UInt32(kVK_ANSI_K), modifiers: UInt32(cmdKey), key: "K")
        Store.reset()
        XCTAssertEqual(Config.settings, Settings())
        XCTAssertNil(Store.read("enabled"))
    }

    func testPermissionResetArguments() {
        XCTAssertEqual(Permissions.resetArguments(service: "ListenEvent", bundleID: "dev.drumandbytes.musicrouter"),
                       ["reset", "ListenEvent", "dev.drumandbytes.musicrouter"])
        XCTAssertEqual(Permissions.services, ["ListenEvent", "Accessibility"])
    }

    func testLoginText() {
        XCTAssertEqual(LoginItem.text(.enabled), "on")
        XCTAssertEqual(LoginItem.text(.notRegistered), "off")
        XCTAssertTrue(LoginItem.text(.requiresApproval).contains("Login Items"))
    }
}

final class OptionsTests: XCTestCase {
    func testNoArgumentsRuns() throws {
        XCTAssertEqual(try Options.parse([]).command, .run)
    }

    func testCommands() throws {
        XCTAssertEqual(try Options.parse(["settings"]).command, .show)
        XCTAssertEqual(try Options.parse(["reset"]).command, .reset)
        XCTAssertEqual(try Options.parse(["login"]).command, .login(nil))
        XCTAssertEqual(try Options.parse(["login", "on"]).command, .login(true))
        XCTAssertEqual(try Options.parse(["login", "off"]).command, .login(false))
        XCTAssertEqual(try Options.parse(["set", "enabled", "false"]).command, .set(.enabled, "false"))
        XCTAssertEqual(try Options.parse(["set", "replacement", "https://a.example/"]).command, .set(.replacement, "https://a.example/"))
    }

    func testBadCommandsThrow() {
        XCTAssertThrowsError(try Options.parse(["login", "maybe"]))
        XCTAssertThrowsError(try Options.parse(["set"]))
        XCTAssertThrowsError(try Options.parse(["set", "nope", "1"]))
        XCTAssertThrowsError(try Options.parse(["set", "enabled"]))
        XCTAssertThrowsError(try Options.parse(["set", "enabled", "maybe"]))
    }

    func testFlagsBecomeOverrides() throws {
        let o = try Options.parse(["--disabled", "--hide-icon", "--debug", "--replacement", "none", "--target", "com.spotify.client"])
        XCTAssertEqual(o.command, .run)
        XCTAssertEqual(o.overrides, [.enabled: "false", .menuBarIconHidden: "true", .debugLogging: "true",
                                     .replacement: "none", .targetApp: "com.spotify.client"])
    }

    func testKeyEqualsValueFlag() throws {
        XCTAssertEqual(try Options.parse(["--resumeLastPlayer=false"]).overrides, [.resumeLastPlayer: "false"])
        XCTAssertEqual(try Options.parse(["--shortcut=ctrl+opt+k"]).overrides, [.shortcut: "ctrl+opt+k"])
    }

    func testBadFlagsThrow() {
        XCTAssertThrowsError(try Options.parse(["--nope"]))
        XCTAssertThrowsError(try Options.parse(["--enabled=maybe"]))
        XCTAssertThrowsError(try Options.parse(["--replacement"]))
        XCTAssertThrowsError(try Options.parse(["--replacement", "spotify"]))
    }

    func testHelpVersionAndLaunchServicesArguments() throws {
        XCTAssertTrue(try Options.parse(["--help"]).help)
        XCTAssertTrue(try Options.parse(["-h"]).help)
        XCTAssertTrue(try Options.parse(["--version"]).version)
        XCTAssertEqual(try Options.parse(["-psn_0_12345"]).command, .run)
    }
}
