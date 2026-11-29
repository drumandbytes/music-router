# Music Router

A menu-bar utility that stops Music.app/iTunes from launching when you don't
want it to, and routes your keyboard's media keys to whichever app should
actually get them.

[More Drumandbytes projects](https://drumandbytes.com/projects/?ref=music-router-readme)

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/menu-dark.png">
  <img src="docs/img/menu-light.png" alt="Music Router menu: Enabled, Settings, Quit" width="260">
</picture>
</p>

An actively maintained alternative to [noTunes](https://github.com/tombonez/noTunes). It stops Music.app by quitting it the instant it launches, the approach that works without weakening the system: Music.app lives on macOS's sealed, SIP-protected system volume, so it can't be removed, renamed or locked down, and there is no public API to veto another app's launch. Reacting to the launch covers every trigger (a media key, AirPlay, Handoff, Siri). A lower-level fix also means a media key never launches Music in the first place, and the replacement app is played, not just opened. See [How it works](docs/how-it-works.md#two-blocking-mechanisms).

I wrote it because noTunes hadn't been updated for about 15 months (last commit
August 2024, as of November 2026) and I wanted it to keep working on current
macOS, with the media keys behaving too. I use Music Router myself every day.

## What it does

- Blocks Music.app/iTunes from launching: media keys are intercepted
  before macOS can launch it (no flash), and anything else that launches it
  (AirPlay, Handoff, Siri) is terminated immediately.
- Leaves alone what's already playing. If any app or browser tab owns
  Now Playing, the key goes straight through to it, exactly as without this
  app.
- Starts something useful when nothing is playing: the last app that
  played (if still running and scriptable), otherwise your replacement app
  (Spotify, TIDAL, VLC, a web player, any app), actually playing, not just
  opened.
- Pin a media-key target among several players (Spotify, VLC) from the
  Settings window or with a remappable global shortcut (⌃⌥⌘M by default).
- Keeps working when Now Playing detection breaks: it falls back to a
  CoreAudio check, restarts the adapter and shows the state in Settings.
- No extra install for Now Playing: the MediaRemote adapter is bundled,
  and a small `musicrouter-media` command-line tool exposes it to scripts.
- Menu bar icon (hideable), a tabbed Settings window, launch at login,
  permission reset, opt-in debug logging and a command line for every setting.

## Install

```bash
brew install drumandbytes/tap/music-router
```

No other dependencies: the MediaRemote adapter is bundled (earlier versions
needed `brew install media-control`, which you can remove if nothing else uses
it), and the cask also links the `musicrouter-media` command-line tool onto your
`PATH`.

It's ad-hoc signed (no Apple Developer Program enrollment, unnecessary for a
personally-distributed tool), so macOS shows the normal one-time "unidentified
developer" prompt on first launch: approve it in System Settings → Privacy &
Security → Open Anyway.

First launch asks for **Input Monitoring** and **Accessibility** (called
**Device Control and Data Access** on macOS 27). Both are needed to intercept
the media keys. The prompt only shows once; Settings shows each
grant and its status afterwards.

## Use

The menu keeps to what you need at a glance: **Enabled**, **Settings…** (⌘,),
a warning while a permission is missing, and **Quit**. Everything else is in the
Settings window, which has five tabs and never scrolls:

- **General**: Enabled, launch at login, show the menu bar icon, debug logging,
  Now Playing detection status.
- **Routing**: the replacement app (a shortlist, any local app, a web player, or
  block only) and Resume last player.
- **Media Keys**: the target player, the cycle shortcut and its on-screen message.
- **Permissions**: each grant, shortcuts to its pane, and **Reset Permissions and
  Relaunch…**.
- **About**: version, links and the other Drumandbytes projects.

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/settings-general-dark.png">
  <img src="docs/img/settings-general-light.png" alt="Music Router Settings, General tab" width="400">
</picture>
</p>

Opening Music Router again (Finder, Spotlight, `open`) shows the window of the
running copy, so hiding the menu bar icon is safe. The first launch opens it too.

Every setting also has a command line, handy for dotfiles:

```bash
MusicRouter=/Applications/MusicRouter.app/Contents/MacOS/MusicRouter
$MusicRouter settings                                  # show everything
$MusicRouter set replacement /Applications/Spotify.app
$MusicRouter set shortcut ctrl+opt+k
$MusicRouter login on                                  # launch at login
$MusicRouter reset                                     # back to the defaults
```

A running app follows at once. See [Configuration](docs/configuration.md#command-line).

With the optional shortcut on, ⌃⌥⌘M cycles which player gets the media keys and
shows a short message:

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/toast-dark-spotify.png">
  <img src="docs/img/toast-light-spotify.png" alt="Toast: Media keys, Spotify" width="168">
</picture>
&nbsp;&nbsp;
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/toast-dark-automatic.png">
  <img src="docs/img/toast-light-automatic.png" alt="Toast: Media keys, Automatic" width="197">
</picture>
</p>

## Documentation

- [Help](docs/help.md): keys do nothing, wrong app gets the key, detection
  status, the shortcut, reporting a bug, removal.
- [Configuration](docs/configuration.md): the menu and Settings tab by tab, every
  `defaults` key, the `MusicRouter` and `musicrouter-media` command lines.
- [How it works](docs/how-it-works.md): the two blocking mechanisms, how keys
  are routed, the Now Playing adapter, the fallback, and the known limits.
- [Development](docs/development.md): building, testing, signing, third-party
  code and how the project is maintained and released.

## Compared with quit-on-launch apps

Quitting Music as it launches is an established technique, and Music Router builds on it: media keys never launch Music at all, so there's no launch-then-quit flash, and the app keeps working through macOS changes by falling back when Now Playing detection breaks. It adds a Settings window, every option as a `defaults` key, and a `musicrouter-media` command line for status bars and scripts.

The trade-off: intercepting keys needs **Input Monitoring** and **Accessibility** permission, which a simpler quit-on-launch app doesn't. Music Router doesn't control browser tabs itself; it leaves that to macOS and routes the keys to whichever tab owns Now Playing.

## Limits

Music launched by AirPlay, Handoff or Siri is closed right after it starts, not
prevented. Targeting and resume work for scriptable native apps only. Now
Playing detection uses a private framework and can break on a macOS update (a
fallback keeps blocking and routing working). It's ad-hoc signed. Details in
[How it works](docs/how-it-works.md#known-limits).

## How it was made

Built with the help of an AI coding assistant (Claude). I review and test what gets published.

## License

MIT
