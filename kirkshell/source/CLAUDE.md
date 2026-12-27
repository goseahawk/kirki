# Kirkshell

A desktop for Arch Linux built on Hyprland (0.57, Lua config) and Quickshell
(0.3), in the style of the Kirkus theme (https://github.com/goseahawk/kirkus).
It uses KDE apps (Dolphin, Konsole, Kate) but does not need Plasma. Plasma was
the starting point; Kirkshell is meant to grow away from it, so don't describe
it as a Plasma copy.

The owner's computer is a 2015 MacBook Air used with the lid closed, external
monitors, a USB keyboard and a USB-C Apple trackpad. Keep that setup working.

## Layout

- `README.md` and `docs/`: the GitHub page. The README is a short front page:
  pictures, what you get, installing, the main shortcuts, all of the credits
  and the license. The rest is in `docs/`: `install.md` (what the installer
  changes, updating, removing, without Plasma), `using.md` (everything there
  is to use, every shortcut), `settings.md` (the pages of Kirkshell Settings,
  the settings file), `help.md` (if something goes wrong) and `tested.md`
  (what was tried, and what wasn't on a real computer).
- `docs/pictures/`: taken with `tests/session/pictures.sh` in a test session,
  with made-up files (`tests/session/scenery.sh` draws the landscapes). Take
  them again when the look changes, with the same script, and look at them.
- `install.sh`: the installer, run with `curl ... | bash`. It clones this repo
  to `~/.local/share/kirkshell`, installs official Arch packages, links every
  file in `systemd/` into `~/.config/systemd/user`, builds the title bar and
  tray parts, and checks the config. `kirkshell update` and `uninstall` use it.
- `bin/kirkshell`: the command line tool (`update`, `check`, `restart`,
  `reload`, `settings`, `titlebars build`, `tray build|status`,
  `login-screen on|off`, ...).
- `bin/kirkshell-start`, `bin/kirkshell-session-start`, `share/kirkshell-session`:
  session start-up. `systemd/kirkshell-session.target` pulls in the services.
- `hypr/hyprland.lua` and `hypr/kirkshell/*.lua`: the Hyprland config (binds,
  input/touchpads, displays and the lid, window rules, look, title bars).
  `share/hyprland-user.lua` is the template for the user's own file.
- `quickshell/`: the shell. `shell.qml` is the root; `services/` are
  singletons (Tasks, Apps, Session, Displays, ...); `panel/`, `settings/`
  (the Kirkshell Settings app), `lock/`, `logout/`, `switcher/`, `desktop/`,
  `notifications/`, `osd/`, `popups/`, `auth/` (admin password prompt).
- `quickshell/common/`: what the look is made of. `Theme.qml` works out every
  color, corner radius and duration (`surface` and `glassSurface` for what
  floats over the desktop; `page`, `card` and `control` in Settings), and
  `contrast.js` makes the ones for words, and behind them, easy to read. A
  pop-up is a `PanelPopup` with a `PopupHeader`; buttons are `KButton`,
  `RoundButton`, `PillButton`, `TextButton`, `IconButton`. The lock and log
  out screens are dark in light mode too, over the blurred wallpaper
  (`Backdrop`).
- What scrolling over something changes goes through `WheelSteps`, which adds
  up a touchpad's many small movements into steps (one notch of a wheel each).
  In a list that also has a selection for the keyboard, `PointerWatch` tells
  whether the pointer moved or the list did under it.
- `quickshell/services/words.js`: how long something takes, sums in the
  launcher, and a notification's text (`tests/details-test.qml`).
- Icons are of two kinds. Everything of the shell's own has line icons:
  `LineIcon` draws one from `lineicons.js`, in any color and size, by the name
  it has in Lucide (https://lucide.dev; `wifi-level-3`, `volume-level-1` and
  `battery-level-60` show how much there is, `play-filled` is filled). To use
  another one, add its drawing there; `tests/lineicons-test.sh` finds names
  without a drawing and drawings without a use. Apps, files and folders have
  pictures: `KIcon` shows one of the icon theme's, found by `Icons.qml`. An
  `EntryIcon` (menus, lists, `IconButton`) shows either: a line icon, unless
  the entry has `appIcon: true`.
  `BirdIcon` is the Kirkus bird, light or dark to suit what it is on, with
  its head in the accent color: the theme installs only a light one with an
  orange head, and doesn't allow copies of its artwork, so the installed
  picture is colored as it is shown.
- `quickshell/common/SignIn.qml` (with `LineIcon.qml`, `lineicons.js`,
  `signin.js` and `contrast.js`) is how both the lock screen
  (`quickshell/lock/`) and the login screen look. The login screen is a theme
  for SDDM: `share/sddm/` (`Main.qml`, the accounts' looks in `Account.qml`, a
  small `Theme.qml`).
  `bin/kirkshell-login-theme` puts it together with copies of those five files,
  the fonts and the bird; `login_screen` in `install.sh` installs it in
  `/usr/share/sddm/themes/kirkshell` and turns it on, once. So those files may
  use nothing else of the shell (`tests/login-screen-test.sh` looks).
- `quickshell/services/LoginScreen.qml`: SDDM can't look into home folders, so
  the shell hands over each account's look as it starts and when it changes
  (`kirkshell-admin look`, to `/var/lib/kirkshell/login/NAME`): colors, clock,
  scales, and the blurred wallpaper and picture that
  `quickshell/wallpaper/LoginPicture.qml` draws.
- `quickshell/popups/QuickSettings.qml` opens from the panel's one status
  button (`panel/StatusButton.qml`), and its arrows open the full pop-ups,
  with a way back (`Ui.popupParent`). Notifications are in the clock's
  pop-up (`CalendarPopup.qml`).
- `quickshell/services/Apps.qml`: the apps for the launcher, the lists of apps
  in Settings and the panel. `replaced` names the ones the launcher and those
  lists leave out, because Kirkshell Settings does what they do.
- `quickshell/settings/`: a page is a `SettingsPage` of `Section`s holding a
  `Card` of rows (`SettingRow`, `SwitchRow`, `ChoiceRow`, `SliderRow`,
  `ValueRow`) or a `ListBox`. The pages' names, icons and search words (for
  the launcher too) are in `Ui.settingsPages`. A quarter of the shell's code, so
  it is only loaded when it is opened (`shell.qml`).
- `plugins/minimize/`: a Hyprland plugin, built on the user's machine by
  `bin/kirkshell-titlebars` for their Hyprland version. It passes on what
  apps ask for with their own buttons, tells them whether they are maximized,
  and works out which apps draw their own title bar: it tags those windows
  `kirkshell-no-title-bar`, and one rule in `hypr/kirkshell/windows.lua` takes
  hyprbars' bar away. Change its version (at the end of `PLUGIN_INIT`, and in
  `docs/help.md`) when what it does changes.
- `systemd/kirkshell-titlebars.{service,path,timer}`: when Hyprland is updated
  (the path unit watches `/usr/bin/Hyprland`), at session start and hourly,
  `bin/kirkshell-titlebars session` builds the title bars for the Hyprland
  installed. While a Hyprland from before the update runs, builds go to
  `~/.local/state/kirkshell/plugins/next/`, and `kirkshell-titlebars check`
  (in `bin/kirkshell-start`) moves them in before the new one starts.
- `bin/kirkshell-wallpaper`, `quickshell/wallpaper/Wallpaper.qml`: the
  wallpaper. The script finds the picture for the mode and the screen's size
  (the one set in Kirkshell, else Plasma's, else Kirkus's). Kirkus's light
  picture is dark gray too, and doesn't belong in this repo, so for light mode
  the script makes a copy of the installed one in light colors (`GRAYS` and
  `LIGHT`), in `~/.cache/kirkshell`. It prints a second file, the dark version,
  for what is dark in light mode too: the lock, log out and login screens
  (`Overview.darkWallpapers`). Names of files on the desktop are dark on a
  bright picture, whatever the mode (`bright`). The desktop's window is only
  drawn for a moment after `wake()`: whatever changes how it looks has to be in
  its `look` list, or call `desktop.changed()`.
- `hypr/kirkshell/overview.lua`, `quickshell/services/Overview.qml`,
  `quickshell/overview/`: the window overview. Hyprland's swipe callbacks
  send the shell how far the fingers have gone (and Meta+W a toggle), with
  where the windows are; the shell draws pictures of the windows moving
  into rows (`layout.js`) over a copy of the wallpaper.
- `tray/xembed-tray.c`: bridges old X11 (XEmbed) tray icons to the panel's
  StatusNotifierItem tray. Built on the user's machine by
  `bin/kirkshell-xembed-tray` (rebuilt when the source changes) and run by
  `systemd/kirkshell-xembed-tray.service`.
- `bin/kirkshell-icons`, `quickshell/services/IconTheme.qml`: the default
  icons are Conflux, by MoshiurRahmanAdib (GPL-3.0,
  https://github.com/MoshiurRahmanAdib/Conflux-Icon-Theme). They are never in
  this repo: the script downloads them (one commit, `COMMIT`, that was tried
  with Kirkshell) to `~/.local/share/icons/Conflux-Kirkshell`, with their
  license and credits, and makes an icon theme for each accent color and mode
  (`Conflux-Kirkshell-Dark-9b6ef3`) with folders in that color and Breeze's
  icons for the rest. `IconTheme.qml` switches to the right one when the
  colors change. The installer uses Conflux once in place of Breeze's and
  Kirkus's icons (`icons` in `install.sh`). If what the script does to Conflux
  changes, raise `RECIPE` (it is downloaded again); if only the icon themes
  made from it do, `THEMES`. `SIGNS` are the window buttons' signs, for Firefox
  (it takes them from the icon theme) and apps' menus.
- `quickshell/services/AppStyles.qml` and `appstyles.js`, `share/gtk/`,
  `bin/kirkshell-gtk`, `systemd/kirkshell-gtk.service`: what apps don't get
  from KDE's settings: colors for GNOME-style (libadwaita) apps, window
  buttons like Kirkshell's for those and GTK apps, and a light and a dark
  theme for the code in Kate. The shell writes them (`kirkshell.css` in
  `~/.config/gtk-3.0` and `gtk-4.0`, `kirkshell-*.theme` for Kate) when the
  colors change. `kirkshell-gtk on` (as the session starts, and after the
  shell has written) has `gtk.css` import `kirkshell.css` and takes KDE's
  window buttons away; `off`, as the session ends, takes the import out, so
  Plasma keeps its own look.
- `share/kirkshell-colors.qml`: puts a color scheme with an accent color into
  kdeglobals for the installer, with the code Kirkshell Settings uses
  (`quickshell/services/kconfig.js`). The default look is dark with a purple
  accent color: the installer sets it where neither was picked. The purple is
  in five places: `Theme.purple` (Settings uses it too), `kde.lua`,
  `install.sh`, `bin/kirkshell` and `share/sddm/`.
- `share/kirkshell-keyboard-wake`: system-sleep hook letting USB keyboards
  wake the Mac with the lid closed.
- `share/kirkshell-admin` (installed as `/usr/local/lib/kirkshell/kirkshell-admin`)
  and `share/org.kirkshell.admin.policy`: the root helper Kirkshell Settings
  runs with pkexec for the system changes no D-Bus service makes (languages
  in `/etc/locale.gen`, SDDM automatic login, the login screen, installing CUPS,
  passwords, new accounts). One polkit action per command, and only `look` (your
  own look on the login screen) asks for no password; it checks everything it is
  given.
  The rest goes through the system's own services: AccountsService (busctl),
  timedated, hostnamed, CUPS (lpadmin), with Kirkshell's own password prompt
  (`quickshell/auth/`).
- `bin/kirkshell-lid`, run by `systemd/kirkshell-lid.service`: holds logind
  off the lid while a monitor is in use, and through log out until the login
  screen has a monitor on.

## Rules

- Every user-facing setting goes in Kirkshell Settings (`quickshell/settings/`),
  stored in `~/.config/kirkshell/settings.json`, and is listed in
  `docs/settings.md`.
- Efficiency is the name of the game, without giving up any of the look: draw
  only what changes, ask Hyprland only for what Quickshell doesn't know, run
  nothing on a clock that something can tell of, and start no program for what
  can be read or done without one. Measure before and after
  (`tests/session/work.sh`).
- Only official Arch packages. Things that must match the user's Hyprland
  (plugins, the tray bridge) are compiled on their machine with gcc.
- Conflux's author is named wherever the icons are (README's Credits, `docs/`,
  the Appearance and About pages, `KIRKSHELL.txt` next to the icons), and what
  Kirkshell changes about them too. So is Lucide, and its license stays with
  its drawings, at the end of `lineicons.js`.
- Kirkshell is under the MIT License (`LICENSE`). The Kirkus bird isn't, and
  its artwork doesn't go in this repo (the pictures of the desktop show it).
  What isn't Kirkshell's own is named under License in the README.
- US spelling ("color"). Plain wording in the UI, the README and `docs/`:
  steps the user takes, not internals.
- Capitals: one on each word (but small ones) on buttons, in menus, in pop-ups'
  titles and in names (pages, the panel's buttons, modes such as Do Not
  Disturb). Everything else reads like a sentence: names of settings, headings,
  choices, notes, messages. `tests/words-test.sh` looks.
- Colors come from `Theme` (only what sits on the wallpaper, such as the lock
  screen and the desktop icons' names, has its own). Text needs a contrast of
  4.5 to 1, also in a lit row on a pop-up with a white window behind it. So
  words in the accent color use `Theme.accentWords`; behind words (they are in
  `Theme.accentText`) goes `Theme.accentFill`, not `Theme.accent`; gray words
  are `Theme.textMuted`, never text made see-through, and what can't be used
  gets gray words instead of being faded.
  Look at every change in light and dark mode, with a pale accent color and
  with Reduce transparency too.
- Update `docs/` with each user-visible change: `using.md` or `settings.md`,
  and also `help.md` and `tested.md`. Say plainly what has not been tried on a
  real computer. The README only changes with what a visitor sees first.
- Commit messages: one short, plain subject line (e.g. "Run without Plasma").
- Don't run `rm` with variables in product scripts; prefer `mv -f`.

## Checks

From the repository folder:

```bash
bash -n install.sh bin/*
shellcheck -S warning install.sh bin/* share/kirkshell-session share/kirkshell-keyboard-wake share/kirkshell-admin
lua tests/config-test.lua
bash tests/start-test.sh
bash tests/keyboard-wake-test.sh
bash tests/idle-test.sh
bash tests/titlebars-test.sh
bash tests/lid-test.sh
bash tests/admin-test.sh
bash tests/colors-test.sh
bash tests/icons-test.sh
bash tests/lineicons-test.sh
bash tests/gtk-test.sh
bash tests/applook-test.sh
bash tests/login-screen-test.sh
bash tests/words-test.sh
bash tests/wallpaper-test.sh
bash tests/docs-test.sh
QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qml tests/overview-test.qml
QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qml tests/printers-test.qml
QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qml tests/contrast-test.qml
QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qml tests/appstyles-test.qml
QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qml tests/signin-test.qml
QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qml tests/details-test.qml
Hyprland --verify-config --config "$PWD/hypr/hyprland.lua"
```

Build the tray bridge to check it compiles:

```bash
gcc -O2 -Wall -Wextra -o /tmp/kirkshell-xembed-tray tray/xembed-tray.c $(pkg-config --cflags --libs xcb xcb-composite xcb-damage xcb-randr xcb-shape xcb-xfixes xcb-xtest libsystemd)
```

The real Hyprland runs without a graphics card too (in a container, say), on a
pretend one drawn by the CPU, with title bars and real apps. This opens the
apps that are installed, and looks whether they open again as they were:

```bash
NOSHELL=1 bash tests/session/run.sh tests/session/sizes.sh
```

`tests/session/run.sh` says how to run a script of your own in such a session
and take pictures. Look there first at what changes windows: it found faults
that a pretend Hyprland can't show. The shell shows what is in windows there
too (the overview, Alt+Tab, the previews over the panel). What it can't show
either: how smooth anything is, real screens and touchpads, the lid. The shell
alone also runs under headless sway, with a pretend Hyprland IPC.

How much work the shell and Hyprland have, and how much of the screen they
draw, at rest, switching windows, with pop-ups and with titles that change (run
it before a change too, and compare):

```bash
bash tests/session/run.sh tests/session/work.sh
```

To look at the login screen, `bin/kirkshell-login-theme FOLDER`, then
`sddm-greeter-qt6 --test-mode --theme FOLDER` (Esc closes it). That way nobody
answers. For the rest (a wrong password, more monitors), run the login program
on an Xorg with pretend monitors (the dummy driver), with `--socket` and a small
stand-in for SDDM behind it (its messages are in SDDM's `src/common/Messages.h`).

## Things learned the hard way

- Hyprland lists X11 menus and tooltips (override-redirect windows) as clients
  but gives them no Wayland handle; `Tasks.windows` filters them out.
- Quickshell's tray can't send a context-menu call: right-click on an item
  without a menu calls `secondaryActivate()`.
- XWayland drops the first XTest event after it starts, and may drop requests
  sent right before a client disconnects (do a round trip first).
- logind only counts an external monitor while its picture is on: Hyprland
  detaches a screen it turns off, and logind re-checks a closed lid after
  everything it handles (a key press on a USB keyboard too). So with the lid
  closed the computer slept once the screens turned off. Kirkshell holds the
  lid itself while a monitor is in use (`kirkshell-lid.service`, started and
  stopped by `hypr/kirkshell/displays.lua`).
- Hyprland turns its monitors off as it quits, so letting go of the lid at log
  out slept the computer before the login screen turned them on again.
  `bin/kirkshell-lid` keeps the same inhibitor until another session (the login
  screen's) has had a monitor on for 3 seconds (60 at most): a new one may be
  refused once the session has ended, and one held from a user service counts
  with no session. The unit needs `KillMode=mixed` (the stop signal goes to the
  script, not to `systemd-inhibit`), and the session stops it with
  `--no-block`: the login screen waits for the session to end. Hyprland stops
  `graphical-session.target` without waiting, and the user manager's own stop
  (10 seconds after log out) waits for the hand-over.
- Hyprland fires `monitor.removed` while the screen is still in
  `hl.get_monitors({ all = true })`, and stands in a `FALLBACK` screen when no
  real one is left.
- `hl.dsp.dpms` skips disabled screens, and a screen enabled again keeps the
  picture state it had: one disabled while its picture was off comes back
  black, and a key press only turns pictures on while Hyprland thinks all of
  them are off. Don't turn a picture off just before disabling its screen.
- `hl.monitor` rules take effect at the next frame Hyprland draws, so while
  every picture is off a screen turned on or off by a rule waits. The lid
  switch isn't activity for the idle settings; `hl.dsp.force_idle(0)` is.
- Hyprland's own maximize keeps a window under floating ones yet lets it take
  their clicks, so Kirkshell maximizes floating windows itself (tags
  `kirkshell-maximized...`, `hypr/kirkshell/windows.lua`).
- Hyprland tells every Wayland app it is maximized, as it maps, and some have
  to hear it: Hyprland 0.57.2 draws a window's whole buffer from the window's
  corner, ignoring its xdg window geometry (see the FIXME in
  `src/render/ElementRenderer.cpp`), so an app that leaves room for a shadow
  when it isn't maximized (geometry at 10,10 in Chrome, 20,20 in GTK 4 apps,
  45,45 in Firefox and GTK 3 apps) shows a gap inside the border, and the
  window is cut off on the other side. But an app that believes it keeps
  "maximized" in place of its size: KDE's opened tiny or at their first size.
  So the plugin looks at the first picture, which an app draws before it hears
  anything: apps that leave no room (KDE's, foot) hear the truth and keep
  their size themselves, the others (`leaves_room`) always hear "maximized".
  The configure goes out only at the end of the event loop's turn, so what the
  plugin says in `window.open` is all the app ever hears.
- From an app that always hears "maximized", unset_maximized is a click (nil),
  set_maximized is true (read from `m_state.requestsMaximize`, as Hyprland's
  own `stateRequest` is the same for both). Chrome's restore button then works
  once and never again (it remembers it was maximized before and asks for
  that), so after each unset the plugin sends a configure without MAXIMIZED
  and, from a `doLater`, one with it: Chrome reads both before drawing and
  forgets.
- Such an app asks to be maximized the next time, before its window is open,
  and Hyprland drops that: the plugin hears it with libwayland's protocol
  logger (`hear`, only while a window is being made). It only means that the
  app was open before: `reopen()` in `windows.lua` gives the window the size
  Kirkshell kept for the app (`~/.local/state/kirkshell/window-sizes.json`, by
  class), unless a window rule of the user's sets one, and the tag
  `kirkshell-reopened`. GTK apps that ask that early draw their first picture
  without room, so one that draws its own title bar and asks then counts as
  leaving room.
- KDE's apps keep `1440x900 screen: Window-Maximized=true` (`2 screens: ...`
  with more than one) in `~/.local/state/*staterc` and `~/.config/*rc`. The
  false ones from before are taken out once (`forget_maximized` in
  `install.sh`).
- Hyprland reads window rules (`suppress_event` too) only as a window opens,
  so a rule added by a reload misses the windows already open.
- Hyprland answers every app's decoration request (xdg-decoration and KDE's
  server decoration) with "server side" and ignores X11 `_MOTIF_WM_HINTS`,
  so it can't tell which apps draw their own title bar; the plugin reads what
  they asked for. Qt and foot ask server side (xdg-decoration) before their
  first commit. GTK 3 uses only KDE's protocol, asking "client" with a header
  bar or its own title bar (Firefox), right after its first, empty commit.
  GTK 4 apps with their own title bar and frameless Qt windows make no
  decoration object at all (KWin gives those none too). Chromium 159 asks
  client side for its own frame, server side with "Use system title bar and
  borders", and ignores the answer, but newer Chromium follows it (and would
  draw no frame), so the plugin answers client side to those that ask. X11
  apps drawing their own frame set MOTIF decorations to 0 (Chromium:
  `2,0,0,0,0`; with the system title bar `2,0,1,0,0`).
- `window.create` comes before the app's first commit and its decoration
  request; `window.openEarly` comes before `window.open` (where hyprbars
  makes its bar) and before the rules are applied, so the plugin tags windows
  there.
- Rules on different properties (class, title, tag) setting the same plugin
  effect (`hyprbars:no_bar`) go wrong: when one property changes, Hyprland
  clears the effect but applies again only the rules on that property. So
  there is one tag rule, and the plugin works out the tag.
- A floating window leaving Hyprland's maximize or full screen goes back to
  its size from before, in the middle of the screen (not where it was).
- Hyprland tells apps what it can do for a window (`wm_capabilities`), and
  minimizing isn't on its list: GTK 4 then dims its minimize button, and
  Chromium after 159 ignores a click on its own. The plugin sends its own
  list as a window is made. Don't send a configure without the size and the
  states after it: GTK 4 takes that as "not maximized" and makes room for a
  shadow (`configureAgain`).
- A new window taller than the free part of the screen gets its top above the
  screen from Hyprland (Chrome's first window is 20 px less than the whole
  screen), so `windows.lua` makes it fit as it opens. Hyprland also puts a
  window in the middle without counting its title bar, so one almost as tall
  as the screen is moved down.
- A bind with a function that sends the shell something (`hl.dsp.global`) is
  run once more as the key is let go, so that the shell hears that too: the
  mute key turned the sound on again. Such a function may do nothing else (a
  second bind on the same key can, see Alt+Tab in `binds.lua`).
- Hyprland looks up a key that is let go among the binds there were when it was
  pressed: one in a submap that opened since is never called, unless it is
  `submap_universal`. A shortcut used meanwhile also stops it, unless it is
  `transparent`.
- Quickshell follows windows opening, closing, their titles, desktops and which
  is active by itself. Only `lastIpcObject` (tags, sizes, X11 classes) has to be
  asked for (`Tasks.qml`), and Hyprland answers with everything about every
  window. `activewindowv2` also comes with each new title of the active one.
- Quickshell keeps the last active window as `activated` when none is
  (Hyprland's `activewindowv2` with nothing in it): use `Tasks.isActive()`.
- Without the plugin, Hyprland drops an X11 app's request to stop being
  maximized unless Hyprland itself maximized it for the app.
- Arch often rebuilds hyprland without a new version, and a plugin has to be
  built for the program itself (`installed()` notes its size and time). The
  Lua config only compares the version, so the plugin folder must never hold
  builds for a newer program while an older Hyprland runs (it could load
  them as it reloads). A Hyprland from before an update shows by its
  `/proc/PID/exe` (pid: first line of
  `$XDG_RUNTIME_DIR/hypr/<signature>/hyprland.lock`) no longer being the
  file at `/usr/bin/Hyprland`; `stat -L` of it still works once pacman has
  replaced it.
- A path unit with `PathChanged=/usr/bin/Hyprland` fires as pacman takes the
  old file away (the link count changing), before the new files are all in.
  pacman holds `/var/lib/pacman/db.lck` for the whole update, hooks
  included, so the service waits for that to go.
- A target orders itself after what it `Wants=` (default dependencies), so a
  slow oneshot service wanted by `kirkshell-session.target` would hold up the
  session and autostart: start it with `systemctl --user start --no-block`.
- A plugin path Hyprland has loaded already is not loaded again, even if the
  file changed: `bin/kirkshell-titlebars` names the minimize plugin after its
  source, so a reload unloads the old one and loads the new one.
- `Hyprland --verify-config` crashes on the way out if the config made a
  timer: only make one once Hyprland runs (it has screens).
- `hl.gesture` takes `action = { start, update, finish }` (each gets
  `delta`, `time_ms`; `finish` gets `cancelled`); once a swipe has matched a
  gesture, every later movement goes to it, whichever way. "up" and "down"
  can share a finger count with "horizontal", but not with "vertical".
- A window picture (ScreencopyView of a toplevel) is the window's content
  only: no title bar, border, shadow or rounded corners (so it goes in a
  `ClippingRectangle`). It takes a frame or two to arrive, and Quickshell asks
  for one only if Hyprland can share pictures with apps (linux-dmabuf), which
  the pretend graphics card (`tests/session/softgpu.cpp`) says it can.
- A `GridLayout` or `RowLayout` has no size before it is first drawn: a window
  whose size comes from one opens too small for a moment. Work the size out
  from what goes in it (`SwitcherWindow.qml`).
- pkexec runs a program under the first polkit action whose `exec.path`
  matches it, and one without `exec.argv1` matches any command: every
  action for the helper names its command (`exec.argv1`), so "your own
  password" can ask for your password (auth_self) and the rest for an
  administrator's.
- AccountsService lets you change your own name and picture without a
  password, but your own password needs an administrator's (Arch's
  defaults), so passwords go through the helper and chpasswd instead.
  `ListCachedUsers` lists accounts made with useradd too; `IconFile` names
  `~/.face` even when there is none.
- Quickshell has a `Region` type (window masks): a singleton of that name
  breaks every `mask: Region {}`. QML inline components can't see the
  file's ids; give them what they need as properties and signals.
- CUPS's command line tools (lpstat, lpadmin, lpoptions) are in `cups`, not
  `libcups`; each lpstat or lpoptions call waits about a second for printers
  on the network. Members of wheel can use lpadmin and cupsenable without a
  password; others get "Forbidden".
- systemd starts XDG autostart entries (`xdg-desktop-autostart.target`),
  skips ones with `X-systemd-skip=true` or `X-GNOME-Autostart-Phase`, and
  checks OnlyShowIn/NotShowIn as each starts, against `XDG_CURRENT_DESKTOP`
  (Hyprland): KDE-only entries don't run in Kirkshell.
- After the time zone changes, QML's clocks keep the old one until
  `Date.timeZoneUpdated()` is called. Languages are named in
  `/usr/share/i18n/SUPPORTED` ("de_DE.UTF-8 UTF-8", "sr_RS@latin UTF-8");
  `locale -a` writes them "de_DE.utf8".
- `Qt.formatDate(date, "...")` writes English names in any language: use
  `Settings.dateText()` or `Qt.locale().toString()`.
- Qt's time format for English (US) has a narrow space (U+202F) before "PM",
  which Google Sans doesn't have. A letter from another font makes the whole
  line taller, so words in the middle of something sit a pixel lower than the
  ones next to them. `Settings.timeFormat()` has a plain space instead.
- An app's tray icon and `notify-send -i` come as `image://icon/NAME`, and a
  name the icon theme doesn't have draws a pink checkerboard: `KIcon` takes
  the name out and has a fallback.
- qt6ct gives running apps a new icon theme only 3 seconds after its file
  changes, so the shell draws all pictures again after that
  (`Theme.iconRevision`). An app started before the folder
  `~/.config/qt6ct` is there never sees it, so `bin/kirkshell-start` makes
  one naming the icon theme (the shell had no icons in a first session).
- Icon themes, as each kind of app reads them: KDE's apps go theme by theme,
  and within one shorten a name it doesn't have at each "-" ("folder" for
  "folder-new") before they ask the next, so a theme can't leave the rest to
  `Inherits`. Of a theme's folders, KDE takes the first that fits in the order
  of the lists, Qt the first by name (its sections, sorted), GTK the closest
  `Size` (a folder of just that size first, then plain ones before
  `Type=Scalable`), and KDE looks first in folders with the screen's `Scale`.
  So each name should be in one place only: Breeze's folders are linked
  without the names Conflux has. Of two folders for the same size, GTK 3
  takes the last in the list and GTK 4 the first: the window buttons' signs,
  which Breeze's folders have too, are in both places (`signs`, `z-signs`).
- Apps look at their icons again only when the icon theme's name changes: one
  theme for each color. Without Plasma, KDE's apps have the name from qt6ct,
  3 seconds after `qt6ct.conf` changes, so they are told (`iconChanged`) after
  4. An open Dolphin still keeps the folders it has drawn.
- KDE's apps recolor SVGs with `ColorScheme-...` classes only if the theme has
  `FollowsColorScheme=true`; others show them as they are, so dark mode needs
  `breeze-dark`.
- Qt's SVGs have no clip paths (masks work), and a gradient that points to
  another with `xlink:href` gets that one's colors instead of its own.
- Finding an icon takes Qt about a millisecond, and the shell stands still
  meanwhile: `Theme.redrawIcons` is only for when the icons really change.
- Starting a program takes about a millisecond on a fast computer, one of KDE's
  (`kreadconfig6`) five, and at login everything waits: `kirkshell-start` reads
  KDE's files itself (`read_kde`), and the shell reads several with one bash
  (`KConfig.READ`). In bash, `$(<file)` starts no program, `$(cat file)` does.
- git asks for a password for a GitHub repository that is gone: anything that
  downloads sets `GIT_TERMINAL_PROMPT=0` and `GIT_ASKPASS=true`.
- An `Image`'s `sourceSize` counts the picture's own pixels, not the screen's
  scale: multiply it by `devicePixelRatio`, or photos are blurry on a sharp
  screen.
- MultiEffect colorizes before it changes the brightness, so it can't paint
  a picture in a color: use the picture as a mask instead
  (`maskThresholdMin: 0.5`, `maskSpreadAtMin: 1` for soft edges).
- A `Shape` sets its own implicit size from what it draws: put it in an
  `Item`. A `ShapePath`'s `scale` changes its path, not how thick its line is.
  A see-through line is darker where parts of it cross: give it a color mixed
  with what is behind it (`Theme.mix`). QML refuses some function names (`unescape`), and an inline
  component can't have an alias named like a property it already has.
- Pop-ups are made as they open, already `shown`, so `onShownChanged` doesn't
  run then: use `PanelPopup`'s `opened`.
- As anything starts to move in one window, Qt draws all of the shell's windows
  again, whole, and Hyprland then the screens they are on, with all that is
  blurred over them: for a button under the pointer, every monitor's wallpaper.
  Quickshell's `updatesEnabled: false` stops a window, but then nothing of it
  reaches Hyprland, whether it wants the keyboard neither (`Wallpaper.qml`).
- Quickshell reads all of the QML from its source each time it starts, and
  keeps none of it compiled. What isn't needed at first goes in a `LazyLoader`:
  with `source` (set before `active`) its files aren't even read until then,
  but `shell.qml` has to import their folder all the same.
- `Image`s share one picture in memory if they ask for the same `source`,
  `sourceSize` and `fillMode`, and none has `cache: false`.
- Qt 6.12 draws words that change (another text or color, or less room) with
  gray edges from then on, and new ones with colored edges, which look sharper.
  So the launcher makes new rows instead of changing old ones.
- Quickshell's `ScriptModel` with `objectProp` puts new objects in the rows after
  the first one that changed by their place, not by their key. Rows that should
  stay need the very same objects, or strings.
- A `Repeater` or `ListView` with a JavaScript array for its model makes all
  of its rows again with every change, so what was typed in one, or the
  pointer over it, is lost, and rows blink. Lists that change while they are
  shown use a `ScriptModel` (`NetworkPopup.qml`, `TaskPreview.qml`).
- A row that comes up under a resting pointer hears `entered` and even
  `positionChanged`: only a pointer that moved may take the selection
  (`PointerWatch`).
- An object with the id `wheel` hides the event of the same name in
  `onWheel: ...`, without a word.
- Hyprland sends a touchpad's scrolling as many small `wheel` events, with
  `angleDelta`s far below 120; only `wheel.phase` tells them from a wheel's.
- When a drag starts, `Drag.onActiveChanged` comes first, then no hover
  events until it ends: take highlights away there (the launcher does).
- fontconfig compares whole seconds of a folder's time, so a font folder
  added right after a scan is never seen: `fc-cache -f` on the whole fonts
  folder.
- KDE's helper for GTK apps (kded's gtkconfig) writes
  `gtk-3.0/window_decorations.css` (Plasma's window buttons) as it starts and
  with each new color scheme or accent color, and the buttons' order
  (`gtk-decoration-layout`, gsettings' `button-layout`) as it starts. Open
  GTK 3 apps watch that file, so an empty one takes the buttons away at once.
  It also writes `gtk.css` anew, for its own import: `kirkshell-gtk` runs
  before kded starts, and one at a time (two at once made a mess of
  `gtk.css`).
- Apps read `gtk.css` once, as they start. In it, libadwaita's colors by name
  (`@define-color`) inside `@media (prefers-color-scheme: ...)` make an open
  app follow light and dark. GTK's `shade()` turns a near-white that was
  rounded to whole numbers pink (`exact` in `appstyles.js`). Flatpak apps
  can't see these files.
- Chromium's GTK theme shows only what is on the window button itself, not
  the icon in it, and colors a picture (`-gtk-recolor`) only if its name ends
  in `-symbolic.svg`.
- Kate's **Follow System Color Scheme** takes the theme whose background and
  selection are the color scheme's own, so Kirkshell's must have just those.
- Konsole's first start (no `ConfigVersion` in `konsolerc`) writes an empty
  `[UiSettings] ColorScheme=`, which beats the one in kdeglobals: without
  Plasma's part it was white in dark mode (`konsoleFix` in `kconfig.js`).
- Qt's JavaScript has no `matchAll`, and a QML test that throws never ends:
  run it with a time limit.
- Hyprland blurs what is behind a layer's own popups (the window previews
  over the panel) only with `blur_popups`.
- Hyprland's window shadow fades only outside its own box, so with an offset
  a band of that height is at full strength below the window. A `scale` a
  little under 1 tucks it under the window (`look.lua`), but by a part of the
  window's height: look at a small one (`kdialog --msgbox`) too.
- Hyprland's blur keeps the brightness of what is behind it, for every layer
  the same (`decoration.blur.brightness`, 1.0 unless set): a white window
  turned a dark pop-up so light that gray words on it had a contrast of 3 to
  1. In dark mode it is 0.5 (`look.lua`), and `contrast.js` counts on that.
- In the test session, Qt's software renderer draws no ClippingRectangle
  content (round pictures look empty); run it with `GL=1`.
- In a test session with a home of its own, wait for the shell to write
  `color_scheme_path=$HOME/...` to `qt6ct.conf` before opening apps (they keep
  the colors they start with), and run `hyprctl reload` after changing the
  colors in files (the title bars). KDE's apps make no thumbnails in a chroot
  unless its folder is mounted (`mount --rbind` onto itself).
- To compare pictures of two test sessions, name the fonts' folders by a fixed
  path (`FONTCONFIG_FILE`): Google Sans has no semi-bold, and whether Qt takes
  the medium or the bold one instead depends on the path of the home folder.
- `wtype` plugs a keyboard in for each call. When a seat's only keyboard goes
  away, Qt's Wayland apps hear nothing from the next one, so keep one there
  meanwhile (`wtype -s 9000 -k F13 &`). Real computers always have another (the
  power button is one).
- SDDM (0.21) reads its settings again for each login screen: logging out shows
  a new theme. Of `/usr/lib/sddm/sddm.conf.d`, `/etc/sddm.conf.d` (by name) and
  `/etc/sddm.conf` the last wins, so `/etc/sddm.conf` beats every file of ours;
  Plasma writes `kde_settings.conf`, Kirkus `00-kirkus.conf`. A theme needs
  `QtVersion=6` in its `metadata.desktop`, or SDDM starts its Qt 5 program. One
  that doesn't load gets SDDM's own in its place, not a black screen.
- SDDM's login program runs as the user `sddm`, with a window and a QML engine
  of its own for each monitor. All they share is `config` (theme.conf): QML can
  write to it, but only keys that are in the file already, and not those named
  like something a QQmlPropertyMap has (`keys`, `value`, `size`, ...).
- X11, where SDDM's login screen usually is, calls a monitor `HDMI-1` that
  Hyprland calls `HDMI-A-1`.
- SDDM uses Qt's on-screen keyboard unless told otherwise (Arch's
  `default.conf` tells it), and that opens by itself, over half the screen.
- Qt draws words from small pictures of the letters, so big ones (from about 60
  pixels) get corners on their curves: `renderType: Text.CurveRendering`.
- A font loaded from a file (`FontLoader`) has its other weights only through
  `font.variableAxes`. `Qt.formatTime` counts to 24 when the format has no AM
  or PM in it. A `layer` in something scaled keeps its own size: set
  `layer.textureSize`. `grabToImage` multiplies the size it is given by the
  screen's scale.
- `diff` and `cmp` aren't on every Arch: don't use them in product scripts.
- Arch's Qt logs to the journal when stderr is not a terminal; set
  `QT_FORCE_STDERR_LOGGING=1` to see `console.warn` in tests. In a container,
  run a copy of `sway` (the installed one has file capabilities, which the
  container refuses).
