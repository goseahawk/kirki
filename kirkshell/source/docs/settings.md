# Kirkshell Settings

[Kirkshell](../README.md) · [Install](install.md) · [Using it](using.md) ·
**Settings** · [Help](help.md) · [Tested](tested.md)

Open **Kirkshell Settings** from the launcher or the panel. It has all there
is to set, from your screens to the computer's name: you don't need Plasma's
System Settings. Changes apply straight away, unless it says otherwise. The
scroll wheel scrolls the page, also over a slider: drag a slider instead, or
click it and use the arrow keys.

- [The pages](#the-pages)
- [Screens](#screens)
- [Colors in apps](#colors-in-apps)
- [The settings file](#the-settings-file)
- [Your own Hyprland settings](#your-own-hyprland-settings)
- [When the computer is left alone](#when-the-computer-is-left-alone)

## The pages

- **Displays** (also Meta+P): your screens (see [Screens](#screens)).
- **Sound**: where sound plays and records (click a device to use it), how
  loud each device and app is, and each sound card's profile, such as HDMI or
  a headset's microphone. The volume keys change the device you chose.
- **Network**: Wi-Fi on or off, the networks around (click one to join it),
  the networks you have joined and whether to join them again by themselves,
  and your VPNs. **Edit Connections…** is there for the rest, such as adding
  a VPN or a fixed IP address.
- **Bluetooth**: Bluetooth on or off, your devices (connect, disconnect,
  forget) and **Add a device** to pair a new one.
- **Printers**: printers on your network and USB printers show up by
  themselves. Click one to make it the default, print a test page, resume it
  when it has stopped, add one found on the network for good, or remove it.
  **Printing now** lists print jobs, to cancel them. On a computer without
  printing, **Set Up Printing** installs it (CUPS) and turns it on. An older
  printer that needs a driver: **Other Printers…** opens the printing
  system's own page in your browser.
- **Power**: when the screen dims, locks and turns off, and when the computer
  sleeps, on battery and plugged in; what the power button does; the power
  profile; and the low battery warning.
- **Notifications**: do not disturb, how long pop-ups stay, which corner they
  go in, and which apps pop up.
- **Appearance**: light or dark mode and the accent color (dark and purple to
  start with), fonts, icons and the mouse pointer. Apps use them too (see
  [Colors in apps](#colors-in-apps)). Next to Conflux, whose folders are in
  the accent color, **Icons** lists the other icon themes on your computer
  (they are for apps, files and folders: Kirkshell's own buttons and menus
  keep their line icons).
  **Reduce transparency** makes the panel and pop-ups solid, with no blur
  behind them: easier to read, and easier on an older computer.
  **Match the lock screen** gives the login screen (SDDM's) the look of the
  lock screen, for everyone who uses the computer; **Preview** shows it. A
  login screen picked elsewhere, in Plasma's System Settings or with Kirkus's
  `kirk-login-theme`, is used once you turn this off.
- **Touchpad** and **Mouse**: tap to click, tap and drag, how to right-click,
  natural scrolling, pointer and scrolling speed. Each touchpad and mouse has
  its own settings: choose one under **Device**. Changes apply straight away.
  A touchpad you can press down to click does not tap to click
  until you turn that on. On Kirkus, **Physical clicks** can
  ignore a touchpad's stuck or broken click; that applies from your next
  login.
- **Keyboard**: your layouts (add them, put them in order, and choose the
  keys that switch between them; with more than one, the panel shows the one
  in use), key repeat and NumLock. **Wake from sleep** lets a key press on a
  USB keyboard wake the computer, even with the lid closed. It is on unless
  you turn it off. On a Mac, Kirkus stops USB devices from waking it, because
  some Macs then wake up again right after going to sleep; Kirkshell lets USB
  keyboards wake it, and nothing else on USB. If your computer wakes up by
  itself right after going to sleep, turn this off.
- **Desktop**: the wallpaper, the desktop icons (on or off, their size, and
  which screen they are on), whether one click opens a file, the panel (its
  height, whether it floats, the apps next to the launcher or in the middle,
  and a button that shows the desktop) and its clock.
- **Windows**: whether new windows float or tile, whether maximized windows
  keep a gap around them, the minimize animation, whether the window you are
  using has an outline in the accent color or a faint one, title bars, and
  the number of virtual desktops (one at first; with more, the panel shows
  them).
  To give an app a title bar it doesn't ask for, or take one away,
  right-click the app on the panel and click **Show Title Bar**. The page
  lists the apps you changed; click one to go back to what it asks for.
- **Default Apps**: the apps that open web links, folders, email links, text
  files, pictures, music, videos, PDFs and archives, and your terminal.
  **Other…** at the end of a list offers every app. Meta+E and Ctrl+Alt+T
  follow them, and apps that run in a terminal open in the one you chose.
- **Startup Apps**: the apps that start by themselves when you log in. Turn
  one off or on, add an app, or remove one you added. Changes apply from
  your next login.
- **Users**: your name, picture and password, and whether you are logged in
  automatically when the computer starts (with the SDDM login screen). Below,
  the other accounts: their password, whether they are an administrator (who
  may change the computer's settings), and removing them, with or without
  their files. **Add Account…** adds one.
- **Region & Language**: the language apps show their words in, and the
  formats for dates, times, numbers and money (with an example). A
  format the computer doesn't have yet is added to it first. Apps use them
  from your next login.
- **Date & Time**: the time zone, setting the time from the internet or by
  hand, and a 12- or 24-hour clock (on the panel and the lock and login
  screens).
- **About**: the computer's name (what other devices on your network see),
  its maker and model, processor, memory, graphics and disk, and the versions
  of Arch, Kirkshell, Hyprland and Quickshell, with the date and time your
  version of Kirkshell was released. **Copy Details** copies it all, for asking
  for help.

Changes to the whole computer (adding a language, the time zone, the login
screen, someone else's account, setting up printing and so on) ask for an
administrator's password. Your own password asks for your current one.

`kirkshell settings sound` opens a page straight away (`displays`, `sound`,
`network`, `bluetooth`, `printers`, `power`, `notifications`, `appearance`,
`touchpad`, `mouse`, `keyboard`, `desktop`, `windows`, `apps`, `startup`,
`users`, `region`, `datetime` or `about`).

## Screens

Click a screen on the Displays page to change it:

- **Screen**: turn it on or off.
- **Show**: its own desktop, or the same picture as another screen.
- **Resolution**, **Refresh rate**, **Scale** (bigger text and windows) and
  **Orientation**.
- Drag the screens to put them where they are on your desk.

Then click **Apply**. If you do not click **Keep** within 15 seconds, the old
settings come back, in case a screen shows nothing.

A laptop's screen turns off while its lid is closed and a monitor is plugged
in: see [A laptop with its lid closed](using.md#a-laptop-with-its-lid-closed).

## Colors in apps

What you choose on the Appearance page is for your apps too:

- **KDE's apps** (Dolphin, Konsole, Kate) and others made with Qt take all of
  it. So does the code in Kate and KWrite, unless you picked a theme for it
  there. To have Kirkshell's colors again: **Settings** > **Configure
  Kate…** > **Color Themes**, and choose **Follow System Color Scheme**.
- **GTK apps and GNOME-style apps** take all of it, and have round minimize,
  maximize and close buttons like those on Kirkshell's title bars. A
  GNOME-style app that is open goes from light to dark and back straight
  away, but takes a new accent color once you open it again.
- **Chrome and Chromium** have colors and buttons of their own until you
  choose Kirkshell's: in the browser, **Settings** > **Appearance** >
  **Theme** > **Use GTK**.
- **Firefox** follows light and dark mode, in its own grays. With the Conflux
  icons, its window buttons have the same signs as Kirkshell's title bars.
- **Apps from Flathub** (Flatpak) only follow light and dark mode.

Your own styles for GTK apps go in `gtk.css` in `~/.config/gtk-3.0` and
`~/.config/gtk-4.0`. Kirkshell keeps its own in `kirkshell.css` next to it,
and adds a line for that at the top of `gtk.css` while you are logged in. It
takes the line out when you log out, so that Plasma keeps its own look.

## The settings file

Kirkshell Settings keeps its settings in `~/.config/kirkshell/settings.json`.
You can also change them there; changes apply straight away:

| Setting | What it does |
| --- | --- |
| `desktops` | Number of virtual desktops (1) |
| `panelHeight` | Panel height in pixels (48) |
| `floatingPanel` | `true` for a panel with a gap around it, `false` for one at the edge |
| `centerApps` | `true` puts the apps in the middle of the panel instead of next to the launcher (`false`) |
| `showDesktopButton` | `true` puts a button that shows the desktop at the right end of the panel (`false`) |
| `reduceTransparency` | `true` makes the panel and pop-ups solid, with no blur behind them (`false`). Run `kirkshell reload` after changing it |
| `accentBorder` | `true` outlines the window you are using in the accent color instead of a faint line (`false`). Run `kirkshell reload` after changing it |
| `clockFormat` | `""` follows your language, or `"24h"` or `"12h"` |
| `showDate`, `showSeconds` | What the clock shows |
| `wallpaper` | A picture file, for example `"/home/you/Pictures/beach.jpg"`. Empty: the one you chose in Plasma, or else Kirkus's, which is light in light mode |
| `pinned`, `favorites` | Apps pinned to the panel and in the launcher's Favorites, for example `"org.kde.kate.desktop"` |
| `hiddenTrayItems`, `shownTrayItems` | Tray icons to keep in the hidden icons, and on the panel, by name |
| `doNotDisturb` | `true`: only urgent notifications pop up; the rest go straight to the list |
| `notificationSeconds` | How long notifications pop up, in seconds (5). Long ones stay up to twice as long |
| `notificationPosition` | Where they pop up: `"bottom-right"`, `"top-right"`, `"top-left"` or `"bottom-left"` |
| `mutedApps` | Apps whose notifications go straight to the list without popping up, by desktop file or app name, for example `"org.kde.konsole"` |
| `tiling` | `true` tiles windows side by side instead of floating them (`false`). Run `kirkshell reload` after changing it |
| `titleBars` | `false` takes the title bars away (`true`). Run `kirkshell reload` after changing it |
| `floatingMaximized` | `false` makes maximized windows fill the screen up to the panel, with no gap (`true`). Run `kirkshell reload` after changing it |
| `animateMinimize` | `false` turns off the animation of windows going into the panel when minimized (`true`) |
| `keyboardWake` | `false`: USB keyboards don't wake the computer from sleep (`true`) |
| `noTitleBar`, `withTitleBar` | Apps to show without a title bar, or with one, against what they ask for, by window class, for example `"org.kde.dolphin"`. Run `kirkshell reload` after changing them |
| `desktopIcons` | `false` hides the icons on the desktop (`true`) |
| `desktopIconSize` | Size of the desktop icons in pixels (48) |
| `desktopIconsScreen` | The screen the desktop icons are on, for example `"DP-1"`. Empty: the top-left screen |
| `lockAfter`, `screenOffAfter` | Seconds before the screen locks (300) and turns off (600) when you leave the computer alone. 0: never |
| `sleepOnBattery`, `sleepPluggedIn` | Seconds before the computer sleeps, on battery (900) and plugged in (0: never) |
| `dimScreen` | `false`: the screen doesn't dim before it locks or turns off (`true`) |
| `powerButton` | What the power button does: `"logout"` (the log out screen), `"sleep"`, `"lock"`, `"shutdown"` or `"nothing"` |
| `lowBattery` | A warning when the battery is down to this many percent (10). 0: no warning |
| `launchCounts`, `notificationApps` | Noted by Kirkshell itself: how often you opened each app from the launcher (its search puts those first), and which apps have sent notifications |

Some pages keep their settings where other desktops and apps read them too:

| Page | Kept in |
| --- | --- |
| Region & Language | `~/.config/plasma-localerc` (`LANG` under `[Formats]`, `LANGUAGE` under `[Translations]`), read by Kirkshell as you log in |
| Appearance, for the login screen | `/etc/sddm.conf.d/zz-kirkshell-theme.conf` (which one SDDM shows), and `/var/lib/kirkshell/login` (each account's wallpaper, colors and clock for it) |
| Startup Apps | `~/.config/autostart` (an app turned off there has `Hidden=true`) |
| Users | AccountsService (your name and picture), and for automatic login `/etc/sddm.conf.d/kirkshell-autologin.conf` |
| Printers | The printing system (CUPS); your default printer in `~/.cups/lpoptions` |
| Date & Time | The computer's time zone and clock (`timedatectl`) |
| About | The computer's name (`hostnamectl`) |

## Your own Hyprland settings

Your own Hyprland settings and shortcuts go in
`~/.config/kirkshell/hyprland.lua`. It has examples, and updates never change
it. After editing it, run `kirkshell reload`.

## When the computer is left alone

The screen dims after 4½ minutes, locks after 5, turns off after 10, and the
computer sleeps after 15 when it is on battery. Change that in Kirkshell
Settings > **Power**. To write the settings yourself instead, run
`kirkshell idle config > ~/.config/kirkshell/hypridle.conf`, edit that file,
and log out and in. To go back to the Power page's settings, remove the file
and log out and in. A file made before 16 December 2026 lacks two rules:
going to sleep when the charger is unplugged after the computer was left
alone, and a minute after the monitor and charger are unplugged with the lid
closed. Make it again the same way and copy your changes over.
