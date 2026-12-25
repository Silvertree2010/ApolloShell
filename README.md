<p align="center">
  <img src="docs/images/icon.png" width="128" alt="ApolloShell app icon">
</p>

<h1 align="center">ApolloShell</h1>

<p align="center">
  A desktop shell for macOS 26 Tahoe: a sidebar with its own dock, a launcher,
  a dashboard and a control centre, all built from blocks you arrange yourself.
</p>

<p align="center">
  <a href="https://github.com/Silvertree2010/ApolloShell/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/Silvertree2010/ApolloShell/ci.yml?branch=main&amp;label=CI" alt="CI"></a>
  <a href="https://github.com/Silvertree2010/ApolloShell/releases/latest"><img src="https://img.shields.io/github/v/release/Silvertree2010/ApolloShell" alt="Latest release"></a>
  <a href="https://github.com/Silvertree2010/ApolloShell/releases"><img src="https://img.shields.io/github/downloads/Silvertree2010/ApolloShell/total" alt="Downloads"></a>
  <a href="https://github.com/Silvertree2010/homebrew-apolloshell"><img src="https://img.shields.io/badge/Homebrew-tap-FBB040?logo=homebrew&amp;logoColor=black" alt="Homebrew tap"></a>
  <img src="https://img.shields.io/badge/macOS-26%20Tahoe-000000?logo=apple" alt="macOS 26 Tahoe">
  <img src="https://img.shields.io/badge/Swift-6.2%2B-F05138?logo=swift&amp;logoColor=white" alt="Swift 6.2+">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/Silvertree2010/ApolloShell" alt="License: AGPL-3.0"></a>
  <a href="https://www.producthunt.com/products/apolloshell"><img src="https://img.shields.io/badge/Product%20Hunt-ApolloShell-DA552F?logo=producthunt&amp;logoColor=white" alt="ApolloShell on Product Hunt"></a>
</p>

<p align="center"><a href="https://silvertree2010.github.io/ApolloShell/">Website</a></p>

![ApolloShell on a desktop: sidebar with dock on the left, dashboard open at the top](docs/images/hero.png)

ApolloShell brings the look of Linux shells like [Caelestia][caelestia] to the
Mac. It doesn't replace Finder or the window manager. It adds panels to the
edges of your screen and stays out of the way otherwise.

> [!NOTE]
> This is an early release. It relies on private macOS interfaces, so a macOS
> update can break parts of it. The design follows Caelestia, but ApolloShell
> is an independent project and contains no Caelestia code.

If you like it, a star on GitHub helps other Mac users find it.

## What's inside

- **Sidebar** on any edge of the screen with Spaces, a clock, status icons
  and a power button. Add, remove and reorder blocks right in the bar, or
  start from a preset.
- **Dock** in the sidebar with your pinned and running apps. Clicks, menus,
  drag and drop and badges work like in Apple's Dock.
- **Launcher.** Press ⌥Space, type, hit Return. Apps you use often come first.
- **Dashboard** from the top edge: pages of widgets you place and resize
  yourself, for weather, calendar, system stats, what's playing, a timer and
  more.
- **Control centre** in the bottom-right corner: keep awake, sound, Wi-Fi, dark
  mode, Night Shift, a colour picker and your own buttons.
- **Themes** as one CSS file: colours, gradients, fonts and sizes for the
  whole shell, applied the moment you save the file.
- **Nexus**, the settings app. Right-click the bar, the Dashboard or the
  control centre to edit it in place: dashed frames, drag to move, a red
  minus to remove.
- Volume display, notifications for power and audio, a desktop clock and a
  session menu.
- **Keeps itself up to date**, through Sparkle (the `.dmg` build) or
  through `brew upgrade` (Homebrew).

| Dashboard | Control centre | Launcher |
| --- | --- | --- |
| <img src="docs/images/dashboard.png" alt="Dashboard with weather, calendar, resources and now playing"> | <img src="docs/images/utilities.png" alt="Control centre with keep awake, sound and quick toggles"> | <img src="docs/images/launcher.png" alt="Launcher with a search field and a list of apps"> |

## Install

You need **macOS 26 Tahoe** or later, on Apple silicon or Intel.

**Download.** Get the `.dmg` from the [latest release][releases] and drag
ApolloShell into Applications. The app isn't notarised (that needs a paid Apple
developer account), so macOS blocks the first launch. Open **System Settings →
Privacy & Security** and click **Open Anyway**, or run:

```sh
xattr -dr com.apple.quarantine /Applications/ApolloShell.app
```

**Homebrew.** Builds it from source on your Mac:

```sh
brew trust --tap Silvertree2010/apolloshell   # Homebrew 7 and newer
brew tap Silvertree2010/apolloshell
brew install apolloshell
```

**From source.** Only the Command Line Tools are needed, no Xcode:

```sh
git clone https://github.com/Silvertree2010/ApolloShell.git
cd ApolloShell
scripts/setup-signing.sh   # once, keeps permissions across rebuilds
./build.sh
```

More about building and testing is in [CONTRIBUTING.md](CONTRIBUTING.md).

## Themes

A theme is a CSS file in
`~/Library/Application Support/ApolloShell/themes`: colours, sizes, fonts and
gradients as `--apollo-*` tokens, a dark-mode block, and nothing else - no
scripting, no selectors of your own. Pick one in **Nexus > Appearance**, where you can also change the accent colour, sizes and motion on top of any theme. Saving
the file applies it at once, and anything that could not be read falls back
to the built-in value and is listed on that page. The format and every token
are in [docs/THEMES.md](docs/THEMES.md).

The same shell, three themes. Colours, fonts, corners, sidebar width and dock
size all come out of the theme file.

| Afterglow | Marble | Tide |
| --- | --- | --- |
| <img src="docs/images/theme-afterglow.jpg" alt="Dark navy theme with coral accents, dashboard and launcher open"> | <img src="docs/images/theme-marble.jpg" alt="Light grey theme with a serif font, dashboard and control centre open"> | <img src="docs/images/theme-tide.jpg" alt="Indigo theme with round corners, weather page open"> |

## Updates

The `.dmg` build keeps itself up to date: it checks once a day in the
background, downloads a new version when it finds one, and installs it the
next time the app quits. Nexus also offers **Restart now** as soon as an
update is waiting, because a shell rarely quits on its own. Both switches are
on by default and can be turned off in **Nexus > About**.

A Homebrew install belongs to Homebrew, so ApolloShell does not replace its
own files there. It checks once a day and, when a new version is out, runs
this in the background:

```sh
brew upgrade apolloshell
```

The new version starts the next time ApolloShell starts; Nexus offers
**Restart now** once the upgrade is done. Turn it off with **Install updates
automatically** in **Nexus > About**.

## Shortcuts

| Keys | Opens |
| --- | --- |
| ⌥Space | Launcher |
| ⌃⌥D | Dashboard |
| ⌃⌥U | Control centre |
| ⌃⌥, | Nexus |

You can change them in Nexus → Keyboard Shortcuts.

## Good to know

**Permissions.** A short welcome guide walks you through them on first launch.

- *Accessibility* keeps windows out of the sidebar and powers the dock's window
  list. Without it, ApolloShell still runs, but windows can slide under the
  sidebar.
- *Automation → System Events* is only used to log out, restart and shut down.
- *Keep awake with the lid closed* needs admin rights once. ApolloShell then
  adds a rule to `/etc/sudoers.d/apolloshell` that allows only
  `pmset -a disablesleep 1` and `0`. You can remove it in Nexus.

**Privacy.** No telemetry, no accounts. The only network traffic is weather:
the place you picked goes to Open-Meteo, MET Norway or wttr.in. After a crash,
ApolloShell asks whether to send the crash report (versions, Mac model and
where in the code it crashed; you can read it first). Nexus → Updates can set
that to always or never. Settings live
in `~/Library/Application Support/ApolloShell/`. Delete that folder to reset
everything.

**Apple's Dock.** Nexus → General can hide it while ApolloShell runs. It comes
back when ApolloShell quits.

**Private interfaces.** Spaces, fullscreen detection, Night Shift, dark mode,
window lists and "now playing" use undocumented macOS APIs (SkyLight,
CoreBrightness, HIServices, MediaRemote through [mediaremote-adapter][mra]).
ApolloShell checks for them at launch and turns a feature off if one is
missing. That's also why it can't be in the Mac App Store.

**After an update Accessibility stops working?** Remove ApolloShell from the
list in System Settings, add it again and restart it.

## Credits

- [Caelestia shell][caelestia] for the design. No code is copied, and this
  project isn't affiliated with it.
- [mediaremote-adapter][mra] by ungive (BSD-3-Clause) for "now playing".
- Weather from [Open-Meteo][open-meteo] and [MET Norway][met] (both
  CC BY 4.0) and [wttr.in][wttr].

Full notices are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## AI disclosure

<img src="https://img.shields.io/badge/Core-written%20by%20humans-2EA44F" alt="Core written by humans">
<img src="https://img.shields.io/badge/Built%20with-Claude%20Opus%205.5%20%7C%20Fable%205.1-D97757?logo=claude&amp;logoColor=white" alt="Built with Claude Opus 5.5 and Fable 5.1">

The core was written by me and two friends in our free time. I do most of
the work; my friends help out. Since then we have used Claude (Opus 5.5
and Fable 5.1) for new features, for several refactors and for large multi-agent bug hunts.

This stays the same for new releases:

| Part | Done by |
| --- | --- |
| New features | Us and Claude |
| Refactoring and bug hunts | Claude |
| Patch releases (fixes only) | Claude |
| Commits and code comments | Claude |

## License

[AGPL-3.0](LICENSE) © 2026 Silvertree2010. Contributions are welcome, see
[CONTRIBUTING.md](CONTRIBUTING.md).

[releases]: https://github.com/Silvertree2010/ApolloShell/releases/latest
[caelestia]: https://github.com/caelestia-dots/shell
[mra]: https://github.com/ungive/mediaremote-adapter
[open-meteo]: https://open-meteo.com/
[met]: https://api.met.no/
[wttr]: https://wttr.in/
