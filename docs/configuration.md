# Configuration

## Menu bar

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="img/menu-dark.png">
  <img src="img/menu-light.png" alt="Music Router menu: Enabled, Settings, Quit" width="260">
</picture>
</p>

Click the note icon for what you need at a glance:

- **Enabled**: toggle both interception mechanisms on/off. Remembered across
  relaunches.
- **Settings…** (⌘,): everything else.
- **Permission needed…**: only while Input Monitoring or Accessibility is
  missing. It opens the Permissions tab.
- **Quit**.

## Settings

Settings (⌘, or **Settings…**) is one fixed-size window with five tabs. None
of them scrolls. Changes apply at once, and the window re-reads the stored
values every 2 seconds, so a `set` from a terminal shows up while it is open.
Opening Music Router again (Finder, Spotlight, `open`) brings the window to the
front, and the very first launch opens it too.

### General

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="img/settings-general-dark.png">
  <img src="img/settings-general-light.png" alt="General tab" width="400">
</picture>
</p>

**Enabled**, **Launch at login** (via `SMAppService`, no manual System
Settings step), **Show menu bar icon**, **Debug logging**, **Reveal Log in
Finder** and the **Now Playing detection** state: Working, Starting or
Unavailable with the reason.

With the icon hidden the app has no menu. Open Music Router again to get this
window back and tick **Show menu bar icon**. Launching a second copy does the
same: it hands over to the running one and exits.

### Routing

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="img/settings-routing-dark.png">
  <img src="img/settings-routing-light.png" alt="Routing tab" width="400">
</picture>
</p>

**Replacement app**: a curated shortlist (Spotify, TIDAL, VLC, YouTube Music,
Deezer, SoundCloud; native apps only show if actually installed), **Choose
App…** for any other local app, **Custom URL…** for any other web player, or
**Block only (no redirect)**. **Resume last player** tries the app that played
last before the replacement.

### Media Keys

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="img/settings-media-keys-dark.png">
  <img src="img/settings-media-keys-light.png" alt="Media Keys tab" width="400">
</picture>
</p>

**Media key target**: pin the player that gets the media keys, or Automatic (see
[How it works](how-it-works.md#choosing-the-target-app)). **Cycle with a
shortcut** adds the recorder with **Reset** and the on-screen message that shows
when the target changes.

### Permissions

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="img/settings-permissions-dark.png">
  <img src="img/settings-permissions-light.png" alt="Permissions tab" width="400">
</picture>
</p>

The status of each grant, buttons that open its pane, and **Reset Permissions
and Relaunch…**. The reset runs `tccutil reset` for both grants and starts the
app over in place, so you can grant them again (see
[Development](development.md#signing) for why a grant goes stale). A new grant
restarts the app by itself, because macOS applies it to a fresh process only.

### About

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="img/settings-about-dark.png">
  <img src="img/settings-about-light.png" alt="About tab" width="400">
</picture>
</p>

The version, links to help, the source and the issue tracker, the other
Drumandbytes projects, and the licence notices.

## `defaults` keys

Everything is a plain `defaults` key in `dev.drumandbytes.musicrouter`, so it can
be scripted (e.g. from dotfiles). The command line above uses the same names:

| Key | Type | Meaning |
| --- | --- | --- |
| `replacement` | string | App path or URL opened when nothing plays; delete for block-only |
| `resumeLastPlayer` | bool | Resume the last playing app first (default `true`) |
| `targetApp` | string | Bundle ID pinned as the media-key target; delete for automatic |
| `cycleShortcut` | bool | The shortcut cycles the target (default `false`) |
| `showTargetToast` | bool | On-screen message when the shortcut changes the target (default `true`) |
| `cycleShortcutKeyCode`, `cycleShortcutModifiers`, `cycleShortcutKey` | int, int, string | Custom shortcut (Carbon key code and modifier mask, display label); delete all three for the ⌃⌥⌘M default |
| `enabled` | bool | Interception on/off (default `true`) |
| `debugLogging` | bool | Write `~/Library/Logs/MusicRouter.log` |
| `menuBarIconHidden` | bool | Hide the menu bar icon; open the app again for the window (default `false`) |

For example:

```bash
defaults write dev.drumandbytes.musicrouter replacement /Applications/Spotify.app
defaults delete dev.drumandbytes.musicrouter replacement   # block only
```

## Command line

The app binary doubles as a settings tool. In the bundle it is
`MusicRouter.app/Contents/MacOS/MusicRouter`:

```bash
MusicRouter settings                 # every setting and the login item
MusicRouter set <key> <value>        # validate, store, tell a running app
MusicRouter reset                    # forget all stored settings
MusicRouter login [on|off]           # launch at login: show or change
```

`set` takes any key from the table above, plus `shortcut`, which covers the three shortcut keys. Values: `true`/`false` for switches
(`on`, `off`, `yes`, `no`, `1`, `0` work too), an app path or an `http(s)` URL
for `replacement` (`none` = block only), a bundle ID for `targetApp` (`auto` =
automatic), and `shortcut` as `default` or modifiers plus a key such as
`ctrl+opt+k` (letters, digits, `space`, `f1` to `f12`, arrows; it needs
`ctrl`, `opt` or `cmd`). A bad value prints the reason and changes nothing.

A running app re-reads at once after `set` or `reset`. A plain `defaults write`
posts no notification, so the app picks it up when the menu opens or the window
refreshes.

Flags apply to one run and win over the stored value: `--disabled`,
`--replacement <app|url|none>`, `--target <bundle id|auto>`, `--hide-icon`,
`--debug`, or `--<key>=<value>` for any key. The precedence is flag, stored
value, default. A flag's value is never written to the preferences, and the
window greys out the control a flag owns and says which flags are active.
Values are validated when read: a mistyped or out-of-range `defaults write` falls
back to the default.

### `musicrouter-media`

The app also bundles a small CLI over the same adapter, so scripts (a status bar,
Hammerspoon) can read and control Now Playing without a separate
`media-control` install:

```bash
musicrouter-media stream   # JSON per change
musicrouter-media get      # JSON, or null
musicrouter-media toggle   # also play|pause|stop|next|previous
```

Installed with Homebrew it's on your `PATH`; otherwise it lives at
`MusicRouter.app/Contents/Resources/musicrouter-media`.

`stream` and `get` print the adapter's JSON (`payload` with `title`, `artist`,
`playing`, `bundleIdentifier`, …, artwork omitted). It runs its own adapter
process, independent of the app's, so it works whether or not the app is
running, as long as the bundle is installed. It follows symlinks. It reads and
controls the system's single Now Playing app, like the media keys do.
