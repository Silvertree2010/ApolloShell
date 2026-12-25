# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- Tiling window manager (Nexus > Tiling, off by default): dwindle and canvas
  arrangements, tab groups, scratchpad, focus follows mouse, a border around
  the focused window, keys and app rules in `twm.conf`. It keeps the bar's
  strip free on every side and pauses the window guard while it runs.

## [0.3.0] - 2026-12-14

### Added

- Optional notifications: disk almost full, battery health, overheating,
  memory pressure, network lost and back online, VPN, and Bluetooth device
  battery, each with a threshold where it makes sense.
- New blocks: temperatures and fans (display only) and disk usage for the bar,
  a Sensors dashboard widget, and Control Center cards for temperatures, drives
  with eject, and app volume (mute per app), plus quick toggles for mute, eject
  all, sleep and screen saver.
- Custom bar blocks: a shell command run on an interval, shown as text and an
  SF Symbol, with an optional click command. Runs have a timeout, an output cap
  and their own process group.
- Panels attached to the bar can open on hover (Hover settings, off by
  default).
- The performance dashboard opens with the last minutes of CPU, GPU and network
  history already drawn.
- Profiles that switch with a connected display or an active Focus.

### Changed

- Settings overhaul: split toggles merged into choices, new Region, Hover,
  Notifications and Sounds pages, sortable launcher search sources, and modes
  (Full Shell, Bar Only, Launcher Only). Existing settings are migrated.
- Hot corners are respected automatically: hover triggers stay out of assigned
  corners and follow changes live. Stage Manager and tiled window margins are
  taken into account.
- A bar corner squares off while a panel is attached at that end, so bar and
  panel read as one shape.
- The performance dashboard only redraws values that visibly change.

### Fixed

- With the bar at the top or bottom, windows are now shortened to fit instead
  of reaching under the bar.
- Settings no longer lag: changing a setting only wakes the parts that use
  it (it rebuilt every bar and toggled the media keys), and pages with many
  choice menus, such as Sounds, lay out about 25 times faster.
- Less idle work on the main thread: bars are no longer rebuilt on every
  Space switch or wake, the dock coalesces app launch bursts, and the
  fullscreen and Wi-Fi checks run in the background.

## [0.2.3] - 2026-12-07

### Fixed

- Opening the launcher no longer freezes the shell when macOS hangs while
  checking an app. The app list is now scanned off the main thread, and app
  names come from the bundle's Info.plist and localization instead of a
  file system name lookup.

## [0.2.2] - 2026-12-07

### Fixed

- Clicking an app in the bar dock, or showing it in its folder, no longer
  freezes the whole shell when macOS hangs while opening it. The call now runs
  off the main thread.

## [0.2.1] - 2026-12-03

The menu bar icon opens a small panel with the most used switches and a
theme picker.

### Added

- Clicking the menu bar icon opens a panel with Settings, About, Restart and Quit, switches for the bar, dashboard and Quick Actions, and a theme picker. Right-click still shows the full menu.

### Fixed

- The bar disappeared while dragging anything, such as an image in a browser.
  macOS puts a screen-sized window above everything during a drag, and the
  bar took it for a full-screen game.

## [0.2.0] - 2026-12-03

The bar can sit at the top or bottom of the screen, and the bar, Quick Actions
and the Dashboard are now edited right where they are. Nexus is sorted by the
part each setting changes.

### Added

- **Bar at the top or bottom** (#13): Nexus > Bar > Placement > Position now
  offers Top and Bottom next to Left and Right. The bar runs across the whole
  screen; the dock, spaces, clock and status icons lay out in a row, and
  popouts and dock stacks open toward the screen.
- **Over Menu Bar**: with the bar at the top, it sits below the macOS menu bar
  by default or covers it when this is on. On a Mac with a camera notch,
  nothing sits under the notch: the dock splits around it.
- Panels at the bar's edge come out of the bar instead of the screen edge:
  the Dashboard with the bar at the top, Quick Actions and the Launcher with
  the bar at the bottom. Toasts and the desktop clock move up above a bottom
  bar.
- Keep Windows Clear works for the top and bottom edge as well.
- **Edit the bar in place**: Edit Bar (Nexus > Bar, right-click the bar, or
  the menu bar icon) frames every building block with a dashed outline. Drag
  to move, − or drag off the bar to remove, click for options. Fixed spacers
  have a handle to drag them longer or shorter right in the bar.
- **Edit Quick Actions in place**: the panel opens and stays open with dashed
  frames on its cards and buttons. Drag to reorder, also from one row to the
  next, − or drag out to hide a card or remove a button, click a button for
  its options.
- **One way to edit**: the bar, Quick Actions and the Dashboard share the same
  toolbar (+, presets, Cancel, Done), the same red − on every block, and the
  same Esc: it closes an open popover first and asks before throwing away
  changes. A dragged block follows the pointer while the others make room.
- **Appearance** (was Themes): light or dark, accent color, Liquid Glass on or
  off, bar thickness, text size, card corners and animation speed. They sit on
  top of the chosen theme.
- **Desktop clock**: corner, size and date on or off.
- How long the **OSD** and **toasts** stay.
- **Dashboard size** in Nexus, and **Launcher size** from Compact to Extra
  Large.
- **Temperature unit** for weather: like macOS, Celsius or Fahrenheit.
- Right-click the bar, Quick Actions or the Dashboard for "Edit…" and
  "Settings…", which opens Nexus at the right page.

### Changed

- The Marketplace no longer uses the keychain, so opening it never asks for
  your login password. The sign-in session lives in a file in Application
  Support that only your account can read. Existing sign-ins need one new
  sign-in.
- **Nexus is sorted by part**: every setting now sits on the page of the thing
  it changes. Turning the bar, Dashboard or Quick Actions on and off, and
  opening them on hover, moved from Desktop to their own pages. Timer Sound
  moved to Dashboard, Menu Bar Icon to General. Desktop keeps the clock, OSD
  and toasts.
- **New Advanced page** with Launcher Only, backup, reset and uninstall,
  which were hidden at the bottom of About.
- On the Bar page, Position comes before the building blocks. The Launcher
  page leads with size and search.
- The previews and block lists in Nexus are gone; editing happens on the real
  bar and panel.
- The bar's Utilities button is now called Quick Actions, like its panel.
- The Dashboard no longer wobbles while editing; its widgets get the same
  dashed frames as the bar and Quick Actions.
- Settings are written to disk a quarter second after the last change instead
  of on every step of a slider or drag.

### Fixed

- The CPU ring in the bar, the logo in the session menu, the Media card and
  a few check marks used the macOS accent color instead of the theme's.
  They now follow the theme, like the rest of the shell.
- Panels (Dashboard, Quick Actions, Launcher) ignored the theme's
  `--apollo-panel-blur`, so windows behind a see-through panel stayed sharp
  and readable. They are blurred now, like behind the bar.

## [0.1.9.2] - 2026-11-29

Switches for the parts people asked to turn off, plus ten more that were
missing. Everything is on by default, so nothing changes until you flip one.

### Added

- **Nexus > Desktop > Shell**: turn off the **Bar**, the **Dashboard**,
  **Quick Actions** or the **Menu Bar Icon** entirely. Each takes effect at
  once. Without the Dashboard or Quick Actions their bar buttons, hover edge
  and shortcut go away too; without the bar, shortcuts and the menu bar icon
  still reach everything.
- **Nexus > Bar > Behavior**: **Hide in Full Screen**, **Popouts on Hover**
  (status icons and folder stacks then open only on click), **Window
  Previews** and **App Badges**.
- **Nexus > Launcher > Search**: **Clipboard History** (off stops recording
  and clears what was kept), **File Search** and **Math in Search**.
- **Nexus > Desktop > Timer Sound**.

## [0.1.9.1] - 2026-11-24

Fixes from a user report (#12) and a CPU fix for desktop lyrics.

### Fixed

- **The bar now steps aside for games and players that fill the screen
  without a full-screen Space** - borderless windows the size of the screen
  and exclusive full screen (Civ 6 and others,
  [#12](https://github.com/Silvertree2010/ApolloShell/issues/12)). It comes
  back as soon as another app's window is in front. Transparent overlays of
  tools running in the background don't count, and the window guard no
  longer tries to push such a window out of the bar's strip.
- Desktop lyrics kept redrawing at the full display rate while windows
  covered them, which kept ApolloShell near 50 % CPU during playback. They
  pause while covered now, and lyrics animate at most at 60 fps.

## [0.1.9] - 2026-11-13

Lyrics and glitter: synced lyrics, and a Nexus rebuilt from the ground up.
Lyrics are off until you turn them on in Nexus > Lyrics.

### Added
- **Synced lyrics.** Lyrics follow the song word by word where
  [LRCLIB](https://lrclib.net) has word timings, and line by line
  otherwise. The current line fills as it is sung, the others blur with
  distance, and clicking a line jumps there. They show in the Media tab
  next to the player and in the new **Lyrics** widget.
- **Desktop Lyrics.** The current line and the next one sit on the desktop,
  above the wallpaper, at the bottom, centre or top. Lines move as one
  springy column: the next line grows into place, no fades. Clicks go through.
  **Above Windows** keeps them over everything.
- **Timing that holds.** The position is extrapolated every frame and the
  latency of the output device is taken off, so Bluetooth headphones no
  longer run behind (AirPods Max report about 170 ms). Spotify reports its
  position to macOS about 0.9 s late, so for Spotify and Music ApolloShell
  reads the real position from the app (macOS asks once for permission).
  Each song can be nudged in 0.1 s steps; the nudge is remembered.
- **Auto Sync.** With Screen Recording access, ApolloShell listens to the
  system audio, matches sung syllables against the word timings and corrects
  the timing by up to ±0.35 s. It only steps in when the match is clear.
- **Style by Mood.** Font, weight, size and motion follow the song: rap is
  condensed, upper case and hits hard, metal shakes, ballads are thin and
  drift, electronic is monospaced. The genre comes from Apple Intelligence
  on this Mac when it is on, otherwise from the iTunes catalogue; the energy
  comes from the beats it hears.
- **Live Pulse.** Lines react to loudness and beats.

- **A new Nexus.** The settings window is no longer a copy of System
  Settings. A narrow rail with a search field on the left, dense cards on
  the right, and three looks to pick from (Graphite, Glass, Plain) under
  Themes.
- **Search finds single settings.** Type "desk ly" and Desktop Lyrics is the
  first hit, with its switch right in the list. Return jumps to the row and
  highlights it, ⌘Return switches it without leaving the search. The rail
  shows how many hits each page has.
- **You see what you changed.** A dot marks every setting that differs from a
  fresh install, each row has its own reset, and "modified" at the bottom of
  the rail (or `@modified` in the search) lists them all with Reset All.
- **Keyboard first.** ⌘F focuses the search, ⌘1 to ⌘0 switch pages, the arrow
  keys move through pages and results, Esc clears. Hold ⌘P (or the eye) to
  see the desktop behind Nexus while you tune something on it.
- **Help where you need it.** The explanation sits under each setting
  instead of behind an ⓘ.
- **Settings in the Launcher.** `>` followed by a few letters switches a
  setting directly ("> desk ly" turns Desktop Lyrics on) or opens Nexus at
  it. `ApolloShell --settings lyrics.desktop` does the same from a script.
- **Shortcut recorder.** Keys show as chips while you press them. A
  combination that is taken turns red and Return hands it over.
- Lyrics have their own page in Nexus.

### Changed
- Nexus fits itself to small screens instead of running off the edge.

### Privacy
- Each new song asks lrclib.net once (and itunes.apple.com for its genre
  when Apple Intelligence is off); answers are cached in
  ~/Library/Caches/ApolloShell/lyrics. Audio is analysed in memory and
  never recorded.

## [0.1.8] - 2026-11-04

### Added
- **The Dashboard as a bento grid.** Each page holds widgets you place
  freely, in several sizes and display modes: an analogue clock, CPU and
  GPU as a graph or a gauge, memory and storage as bars, the battery as a
  ring, the hourly weather as a curve, the next days as a list, and more.
  New widgets: weather overview, hourly and next days, CPU, GPU, storage,
  network, memory, battery, connection, apps, photos, clipboard, recent
  files, drives, sun and moon.
- **Edit the Dashboard in place.** Edit Dashboard in Nexus > Dashboard or
  in the menu bar icon pins the Dashboard open with a toolbar and a
  gallery. Drag widgets, resize them, open their options, add, rename and
  reorder pages, and scale the whole Dashboard. Cancel leaves everything as
  it was.
- **Timer with stopwatch and pomodoro**, with a toast and a sound at the
  end, even with the Dashboard closed.
- Each weather widget has its own places.
- Homebrew installs update themselves: once a day ApolloShell checks for a
  new release and runs `brew upgrade apolloshell` in the background. When the
  upgrade is done, **Restart now** in Nexus > About starts the new version.
  On by default; **Install updates automatically** turns it off. **Upgrade
  now** starts it by hand.

### Changed
- Your Dashboard from 0.1.7.1 carries over on the first start: tabs become
  pages, cards become widgets at the same places with the same options.
  Hidden tabs are left out; Restore Default Pages in Nexus > Dashboard
  brings them back.
- Nexus > Dashboard: the card editor makes way for Edit Dashboard, the
  weather source and Restore Default Pages.
- The player tells music from video and shapes its card after it.

## [0.1.7.1] - 2026-10-31

Fixes and an option from user reports (#8, #9, #10, #11).

### Added

- **12-hour clock in the bar.** Nexus > Bar > Clock > 12-Hour Time. Shows
  AM or PM under the minutes.

### Fixed

- Drag to reorder did nothing in Nexus: bar building blocks, Quick Actions
  cards, pinned launcher apps, Dashboard tabs and cards, and weather
  favorites can be dragged again. The context menu still has Move Up and
  Move Down.
- `--apollo-bar-radius` had no effect. The inner corners of the bar are now
  rounded with it. `--apollo-panel-radius` is only for panels.
- The percentage in the OSD could slip out of its circle while holding the
  volume or brightness key.

## [0.1.7] - 2026-10-30

Fixes and options from user reports.

### Added

- **Replace macOS OSD.** Nexus > Desktop > OSD. ApolloShell now handles the
  volume and brightness keys itself, so only its own OSD shows instead of both.
  It also hides the macOS keyboard layout and Caps Lock popup (a logout may be
  needed for that one). Needs Accessibility; without it both OSDs still show.
  Shift+Option with the keys moves in quarter steps, like macOS.
- **The OSD can be turned off.** Nexus > Desktop > OSD > Show OSD, for people
  who use another OSD app.
- **Open on hover can be turned off** for the Dashboard and Quick Actions,
  separately. Nexus > Desktop > Open on Hover. Useful with hot corners or a
  notch app. The bar buttons and shortcuts keep working.

### Fixed

- `--apollo-bar-blur` had no effect. A translucent bar now blurs what is
  behind it, with the radius from the theme.

## [0.1.6.1] - 2026-10-26

A patch on 0.1.6 with two options for the bar, both asked for by users.

### Added

- **The bar can sit on the right.** Nexus > Bar > Placement > Position. The
  status popouts open to the left, and the panels that used to slide in from
  the right edge (Quick Actions, the power menu, the volume and brightness
  display, notifications) and the desktop clock move to the left side.
- **Keep Windows Clear can be turned off.** Nexus > Bar > Placement. When it
  is off, ApolloShell no longer moves windows out from under the bar, so it
  works with window managers that place windows themselves, such as tiling
  or scrolling ones.

## [0.1.6] - 2026-10-23

A small release with one new option and two fixes in the Media tab.

### Added

- **Uninstall ApolloShell.** Nexus > Advanced removes ApolloShell completely:
  it restores Apple's Dock, removes the lid-closed sleep rule, the login item,
  its permissions, settings, themes and caches, moves the app to the Trash and
  quits. Homebrew installs keep the app and show the `brew uninstall` command.

### Fixed

- The Media tab sometimes kept the cover of an earlier track after reopening
  the Dashboard.

### Changed

- The Media tab no longer draws a blurred cover behind it, so it fits every
  theme.

## [0.1.5] - 2026-10-10

A feature release: a Dock that stays tidy with any number of apps, a launcher
that does more than open apps, and a calmer Nexus.

### Added

- **Smart groups in the Dock.** With more than nine apps, related ones share
  a group (notes and writing, developer tools, design, media, chat, web …),
  so the Dock never shows more than nine places. Your most used apps stay
  single. Hovering a group opens a second bar next to it with its apps.
  ApolloShell also learns which apps you use together, on your Mac only.
  Nexus > Bar > Dock turns it off.
- **Files, folders and the Trash in the Dock.** Drop files or folders on an
  empty spot to pin them; folders open as a stack in the second bar. Drop a
  file on a folder to move it there, or on the Trash to delete it. Right-click
  the Trash to empty it.
- **Window previews.** Hovering a running app in the Dock lists its windows;
  a click brings one to the front. With Screen Recording permission the list
  shows thumbnails.
- **A busier launcher.** `=` is a calculator (simple sums work without it),
  `>` runs actions like Lock Screen, Sleep, Dark Mode or Screenshot, and `:`
  lists the last 40 copied texts, kept in memory only. Searching also finds
  files from your Desktop, Documents, Downloads and iCloud Drive.
- **Sound in the status icons.** A new speaker icon opens volume, output and
  input, like the Quick Actions card.
- **Status popouts open on hover** and close when the pointer leaves; a
  click keeps them open.
- **Wi-Fi: speed test and saved networks.** The Wi-Fi popout measures
  download, upload and responsiveness with Apple's networkQuality and shows
  the numbers live. It lists your saved networks to join with one click,
  all of them in a menu. No Location Services needed.
- **More on-screen displays:** brightness, keyboard layout and Caps Lock.
- **Timer card** for the Dashboard: countdown with presets, Pomodoro and a
  stopwatch, with a toast and a sound at the end.
- **Liquid Glass everywhere.** One native look for the bar, popouts, panels
  and toasts: clear glass with a light fill on the bar, so it keeps its
  color when a popout opens, and blurring glass behind the Dashboard,
  Utilities, launcher and session menu, so text behind them stays out of
  sight. The old bar background choices are gone; existing settings move
  to the new look on their own.
- **Menu bar icon** with Settings, Edit Bar, Themes, Marketplace, updates,
  Start at Login, Restart and Quit. Opening ApolloShell a second time shows
  this menu too.
- **Nexus: backup and reset.** Export and import all settings as JSON,
  restore defaults per page, and a Launcher Only switch, under About >
  Advanced.

### Changed

- **Nexus is tidier.** Nine pages instead of thirteen: Providers, Updates,
  System Settings and Toasts moved into General, Dashboard, About and
  Desktop. Smaller page headers, a wider sidebar, and explanations only
  where they help, as info tooltips.
- Nexus no longer links into macOS System Settings.
- A status popout opened with a click stays put while the pointer passes
  other status icons; clicking another icon still switches.
- Status popouts taller than the screen scroll instead of being cut off.
- **A new introduction.** On a fresh install the bar, Dock hiding and
  shortcuts wait until the introduction is done, then the bar slides in. The
  welcome page shows what the shell does, and the last step asks whether to
  start at login and hide Apple's Dock.

### Fixed

- The restart helper passes the app path as an argument instead of building
  a shell command from it.
- The calendar card was still called "Kalender" in the card gallery, and the
  System Events permission prompt was German.

## [0.1.4.3] - 2026-10-06

A patch on 0.1.4: leftover German text, and weather in the units set in macOS.

### Added

- **Weather follows the units set in macOS.** Temperature uses the
  Temperature setting from System Settings > General > Language & Region,
  so a US Mac shows Fahrenheit. Wind is in mph where the measurement system
  is US or UK, and sunrise, sunset and the hourly forecast use the Mac's
  12- or 24-hour time.

### Fixed

- **No more German in the English interface.** Several labels in Nexus and
  the Utilities panel were still German ("Vorlage laden …", "Platz",
  "Verschieben nach", "Quellenangabe", "Sperren", "Einstellungen" and
  others). Place names from the location search now come back in English
  as well.
- **English sample data in the previews.** The Dashboard and Quick Actions
  previews in Nexus showed German sample names ("Alex Beispiel", "Musik",
  "Lautsprecher", "Mikrofon").

## [0.1.4.2] - 2026-09-23

A patch on 0.1.4: two more crashes, both found through the new crash reports.

### Fixed

- **Quitting from outside no longer ends in a crash report.** When another
  program told ApolloShell to quit (`launchctl`, `kill`), it crashed on the
  way out instead of quitting cleanly, and the next start offered to send a
  report for it.
- **The launcher's list no longer crashes the shell.** macOS 26 lays out the
  rows of a long list in the background, and building a row there tripped a
  safety check meant for the main thread. The rows are now built so that
  they can come from any thread.

## [0.1.4.1] - 2026-09-22

A patch on 0.1.4: two crashes, and a way to tell me about the next one.

### Added

- **Crash reports, only with your yes.** After a crash, ApolloShell asks the
  next time it starts whether to send the report, and shows the full text
  first. It holds the ApolloShell and macOS versions, the Mac model, where
  in the code it crashed and the errors ApolloShell logged just before; no
  files, names or device IDs. Nexus > Updates sets it to ask, always or
  never. The privacy policy says the rest.

### Fixed

- **Right-clicking an app in the Dock or the launcher no longer crashes the
  shell** when the row went away while its menu was loading. The error was
  caught quietly, but it left Swift's concurrency runtime pointing at freed
  memory, and the shell crashed a few seconds later somewhere unrelated,
  often while the mouse moved over the bar.
- **Hover effects** now report one run-loop turn later and drop their
  tracking area when their window goes, so a hover can no longer reach a view
  that is being torn down.

## [0.1.4] - 2026-09-22

### Added

- **A theme Marketplace, in Nexus > Themes.** Browse themes other people
  made, each shown with a live preview the shell draws from the theme's own
  tokens, and install one with a click. Sign in with GitHub (device flow, no
  scopes) to share your own themes or upload a new version; the shell only
  ever sends and stores plain token CSS, checked against the same catalogue
  the app reads. Report a theme, or, as the maintainer, review the queue.

### Changed

- **A new app icon and logo mark**, an A with an orbiting moon, drawn from
  one set of paths. The mark is the session menu's emblem: the A in the
  accent colour, glowing, with its moon going round the orbit and behind the
  A on the far side. The reactions stay: a fast lap before shutting down or
  restarting, the night side and stars for sleep, the thinking dots for
  logging out. A theme's `icons/session-emblem.png` still replaces it.

## [0.1.3.1] - 2026-09-21

A patch on 0.1.3: the bar and its Dock across desktops.

### Fixed

- **The bar stays put when you switch desktops.** It used to vanish for
  the length of the swipe and come back after it. It now sits in a space
  of its own that does not take part in the swipe, the way SketchyBar keeps
  its bar still.
- **Clicking an app in the Dock takes you to it**, also when its windows
  are on another desktop. The click used to make the app active without
  showing anything: the menu bar changed, the desktop stayed. Now one of
  its windows comes forward and macOS switches to that desktop.

## [0.1.3] - 2026-09-21

The interface is in English, all of it.

Until now the shell was bilingual: the text in the code was German, and an
English translation sat beside it in `Support/Localization`. That worked for
the strings the check knew about, and quietly did not for the rest - a
handful of labels in the control centre and in Nexus were German whatever
language you had picked ("Mikrofon", "Dunkelmodus", "Bildschirmfoto"). One
language, written where it is used, cannot drift like that.

German is gone with it, and that is a loss for the people who used it. It
comes back when there is a way to keep translations honest; for now every
string is in English, in the code, where a change to it is a change to the
thing itself.

### Changed

- **The interface is written in English**, directly in the source. The
  translation layer (`Support/Localization`, `scripts/check-l10n.py`) is
  gone.
- **Nexus has no language picker any more.** The setting it wrote is not
  read; macOS' own language setting has no effect on the shell either.

### Fixed

- **Labels that were German in every language**: the quick toggles
  ("Microphone", "Dark Mode", "Screenshot", "Color Picker", "Desktop"), the
  cards of the control centre, the block names of the bar and the lines that
  describe them in Nexus.

## [0.1.2.2] - 2026-09-20

A patch on 0.1.2.1: a light theme on a dark Mac, and three ways to lose
work or run an action twice.

### Fixed

- **A light theme lights up the whole shell**, and a dark one darkens it.
  Around a hundred places take their text colour from macOS, so a light
  theme on a dark Mac wrote white on its own light surfaces. The token
  `--apollo-theme-appearance: light` or `dark` now sets the appearance of
  the app itself; `auto` follows the system as before.
- **A click on the screenshot, lock or colour picker button runs once.**
  The control centre stays clickable while it fades out, so a double
  click ran the action at once, with the glass still on screen, and a
  second time after the fade.
- **An unreadable `pinned.json` is kept.** Nexus read a broken file as an
  empty list and the next pin wrote that empty list over it, so a typo
  made while editing by hand cost every pinned app. The file is copied to
  `pinned.json.unreadable` first, as `settings.json` and `usage.json`
  already were.
- **"Restart now" stays while an update waits.** Checking again picked the
  downloaded update up a second time, and Nexus > Updates showed it as
  found instead of ready, without the button.

## [0.1.2.1] - 2026-09-18

A patch on 0.1.2: what a theme reaches, and what the icon list promised.

### Fixed

- **The launcher, the session menu and the introduction follow the theme.**
  All three were glass with the colours of macOS, so a theme stopped at
  their edge.
- **Every icon name in the documentation works.** The catalog listed the
  status glyphs, the toasts and the panel icons, but only the bar and the
  session menu read them.
- **A theme that only wrote `--apollo-bar-gradient: none` made the sidebar
  invisible.** A gradient of `none` no longer counts as painting a surface.
- **Glyphs on accent areas went dark** when a theme did not name its own
  on-accent colour; they are white again, as before themes existed.
- **An icon from a theme is drawn at the size of the symbol it replaces**
  instead of filling the whole button.

### Added

- `--apollo-icon-style: monochrome` tints the images a theme brings along
  like the symbols they replace. `auto` stays the default and leaves them
  exactly as they were drawn.

## [0.1.2] - 2026-09-17

### Added

- **App commands in the launcher**: a right click on a row opens the same
  menu as the dock - the app's own commands (new window, settings), and
  Show in Finder.
- **The app's own dock menu**: a right click on a dock icon mirrors the
  menu Apple's Dock shows for that app, so every app brings whatever it
  offers - recent documents, its own commands, the Options submenu. Keep in
  Dock is the one entry bound to this shell's dock instead of Apple's. When
  Apple's Dock has no icon for the app, the shell falls back to the menu it
  builds itself, in Apple's order: windows first with a tick on the front
  one, then the app's commands, then Options, then Show All Windows, Hide
  and Quit.
- **Commands are found by their keyboard shortcut** (⌘N, ⌘,) rather than by
  the wording of the menu item, so they also show up in other languages.

- **Themes apply to the shell.** Pick one in Nexus > Themes and the bar,
  the panels, the launcher, the toasts and the accent colour follow the
  file. Editing the file applies at once, without a restart, and the page
  lists what could not be read. Themes can be added from Finder, and the
  folder opens from the same page.
- **Icons from a theme**: a folder `icons/` next to `theme.css`, where the
  file name is the icon it replaces - the session emblem included. Anything
  not in there keeps its built-in symbol; see docs/THEMES.md.
- **Sizes, spacing and borders follow the theme** as well: corner radii,
  the bar's width, padding and item spacing, the dock's icon size and
  spacing, the launcher's row height, font family and size, and an optional
  border around cards.
- **Gradients in themes**: the backdrop, surfaces, the accent, the bar,
  panels, cards, the launcher highlight and toasts each have a gradient
  token next to their colour, `none` by default.

- **Automatic updates** for the `.dmg` build: a daily check in the
  background, the download right after, and the install when the app next
  quits. Nexus > Updates shows the state, has both switches (on by default)
  and offers **Restart now** while an update waits. A Homebrew install is
  never replaced by the app itself; it shows `brew upgrade apolloshell`
  instead. Updates are signed with an EdDSA key and with a fixed release
  certificate, so the Accessibility grant survives an update.

## [0.1.1] - 2026-09-16

First public release. It also contains everything listed under 0.1.0.

### Added

- **A bar on every screen** (Nexus → Bar → Screens: all, main screen only,
  or one screen). Dashboard, utilities, launcher, session menu and toasts
  open on the screen the pointer is on.
- **Bar background** setting (Nexus → Bar): system material (default),
  Liquid Glass, tinted Liquid Glass, or Liquid Glass on a solid surface.
- **Status popouts** (Wi-Fi, Bluetooth, battery) grow out of the bar as one
  surface.
- **Themes** as CSS files in
  `~/Library/Application Support/ApolloShell/themes`: a single `.css` or a
  folder with `theme.css` and images next to it. Tokens for colours, sizes,
  fonts and metadata, a dark-mode block, and guarantees that keep old themes
  working - see [docs/THEMES.md](docs/THEMES.md). Symlinked themes work.
  Reading and checking them is in place; applying them to the interface
  comes next.
- **Keep awake with the lid closed** without repeated password prompts: the
  first administrator prompt adds `/etc/sudoers.d/apolloshell`, which allows
  only `pmset -a disablesleep 1` and `0`. Nexus → Quick Actions shows the
  rule and can remove it.

### Changed

- **Dock clicks** follow Apple's Dock: launch, bring forward, restore the
  last minimized window, or open a new one. A window on the current desktop
  wins over windows on other desktops, so a click no longer jumps to
  another desktop. Clicking the app that is already in front only brings
  up a window that another app covers.
- **Fullscreen** is detected per screen from its active space, without the
  Accessibility permission. A fullscreen video stays free of the bar while
  you work on another screen.

### Fixed

- The bar could disappear from all desktops but one after leaving
  fullscreen.
- A theme with a huge number crashed the app.
- The contrast fix for theme text replaced colours with pure black on
  mid-light backgrounds.
- Clicking an app without visible windows could fail to open one when the
  app kept closed windows in memory.
- Toasts could end up off-screen after a display was unplugged.
- Quitting during the lid-closed administrator prompt could leave lid sleep
  disabled for good.
- The Apple Dock is no longer hidden when its original settings could not be
  saved, and it is restored first when ApolloShell quits.
- Unreadable `settings.json` and `usage.json` files are kept as
  `*.unreadable` instead of being overwritten.
- The session menu runs only one command per opening.
- A relaunch after a language change could end with no ApolloShell running.

## 0.1.0 - 2026-09-15

Not published on its own; it ships as part of 0.1.1.

### Added

- **Sidebar** built from blocks:
  - blocks: dashboard button, Spaces, dock, clock, utilities button, status
    icons, power, spacers, gaps, dividers, app buttons, battery, CPU, weather
    and media
  - presets: Caelestia, Minimal, Dock only, Everything
- **Dock** in the sidebar:
  - pinned and running apps, with badges
  - click, click-and-hold and right-click menus, including windows on all
    Spaces and the app's "New …" commands
  - drag to reorder, drop files on an app, scroll to cycle windows
  - pinned apps kept in sync with Apple's Dock
  - status popouts for Wi-Fi, Bluetooth and battery
- **Window guard**: keeps windows out of the sidebar's strip and hides the
  sidebar for full-screen apps. Needs Accessibility.
- **Launcher**: fuzzy search, ranking by usage, pinned apps on top.
- **Dashboard** with Dashboard, Media, Performance and Weather tabs:
  - cards and tabs can be rearranged
  - presets: Caelestia, Compact, Calendar & Weather
- **Utilities** panel:
  - keep awake (optionally with the lid closed)
  - sound card with output and input device
  - twelve quick toggles and actions
  - custom buttons for apps, links and Shortcuts
  - presets
- **OSD** for volume, **toasts** for power and audio events, **desktop clock**,
  **session menu** with an animated emblem that reacts to the chosen action.
- **Nexus** settings window with a page for every panel, live previews and
  presets.
- **Welcome guide** on first launch: what ApolloShell is, Accessibility with a
  live status, the launcher shortcut, start at login. Skippable, and available
  again under Nexus → About.
- **Configurable global shortcuts** (Nexus → Keyboard Shortcuts) with a
  shortcut recorder, live re-registration and conflict feedback. New defaults:
  ⌥Space, ⌃⌥D, ⌃⌥U, ⌃⌥,; existing settings keep F20 and Hyper + D / U / ,.
- **Start at login** switch (`SMAppService`) in the welcome guide and in Nexus
  → General.
- **Hide Apple's Dock while ApolloShell runs** (Nexus → General, off by
  default): saves the original `com.apple.dock` autohide values and restores
  them when ApolloShell quits or the setting turns off.
- **Keep awake with the lid closed** is now a setting. Without passwordless
  `sudo` macOS asks for an administrator password instead.
- **Weather providers**: Open-Meteo, MET Norway, wttr.in.
- **Weather favorites**: search and add places in Nexus, reorder and choose
  among them; the weather tab shows them as chips. No place by default -
  Nexus opens from the weather tab or card until you add one.
  A selectable **file manager** for the dock.
- **English and German** interface. It follows the macOS language order, and
  Nexus › General can override it for ApolloShell alone. Dates and weekdays
  follow the chosen language. `scripts/check-l10n.py` finds untranslated text.
- **Single instance**: opening ApolloShell again brings up Nexus instead of
  starting a second copy.
- **Release tooling**:
  - app icon (`scripts/make-icon.swift`)
  - universal disk image (`scripts/make-dmg.sh`)
  - Homebrew formula template (`packaging/homebrew/apolloshell.rb`)
  - stable local code signing (`scripts/setup-signing.sh`)

### Known limitations

- The Intel (x86_64) build has not been tested on Intel hardware.
- Relies on private macOS interfaces that may change with macOS updates.

[0.1.2.1]: https://github.com/Silvertree2010/ApolloShell/releases/tag/v0.1.2.1
[0.1.2]: https://github.com/Silvertree2010/ApolloShell/releases/tag/v0.1.2
[0.1.1]: https://github.com/Silvertree2010/ApolloShell/releases/tag/v0.1.1
