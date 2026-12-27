# What has been tested

[Kirkshell](../README.md) · [Install](install.md) · [Using it](using.md) ·
[Settings](settings.md) · [Help](help.md) · **Tested**

Kirkshell is tested in a test system, with Arch Linux packages from 1 December
2026: Hyprland 0.57.2, Quickshell 0.3.2, Plasma 6.8 and SDDM 0.21. Some of
what it runs on there is pretend: the graphics card, screens, the lid, the
network. So the second list is as important as the first. Please
[report](https://github.com/goseahawk/Kirkshell/issues) what you find.

- [Tested](#tested)
- [Not yet checked on a real computer](#not-yet-checked-on-a-real-computer)

## Tested

### Installing and updating

- The installer on new and existing accounts, with Plasma and after
  [removing it](install.md#without-plasma), and the settings it puts in place
  checked by Hyprland itself.
- A first session without Plasma, with the installer's colors and with none
  set.
- The Conflux icons downloaded from their author's page by the installer and
  by an update, also after a download that stopped halfway, with no
  connection, and with a server that doesn't answer. Icons picked by hand are
  kept.
- The purple accent color set by the installer and by an update, and one
  picked by hand kept. Google Sans downloaded and set as the font, and a font
  picked by hand kept. DM Sans downloaded for the lock screen's clock, and the
  installer going on without it.
- The title bars and the part for apps' own title bars and buttons, built for
  Hyprland 0.57.2, and a new build of that part replacing the old one (with a
  pretend compiler).
- Both of them built ahead for a new Hyprland while the old one still runs,
  and moved in at the next login: the real ones, and with a pretend Hyprland,
  pacman, git and compiler (waiting for pacman to finish, the network coming
  up late, a failed build tried again). The Settings page while they are being
  set up.

### Windows and apps

In the real Hyprland, on a pretend graphics card, with real apps:

- Title bars, the minimize buttons of Chromium 159, Firefox 161 and the GNOME
  calculator and their icons on the panel, a window too big for the screen,
  and one almost as tall as it.
- Konsole, Dolphin, Kate, Chromium, Firefox, the GNOME calculator and small
  GTK 3 and GTK 4 test apps closed and opened again at their size and
  maximized, and their own maximize buttons.
- Dragging a maximized window away, full screen, tiling, KDE's file window,
  and an update while apps were open.
- The window overview, Alt+Tab, the previews over the panel and the minimize
  animation (slowed down), with the pictures of real windows.
- The volume, mute, brightness and keyboard light keys and Alt+Tab, tapped and
  held down on a pretend keyboard, with pretend speakers and lights, and the
  volume keys without the panel running.

In a test session, with a pretend Hyprland:

- Maximizing (apps' own buttons too, with pretend apps), the maximize and
  restore buttons of Chromium 159 (and double clicks on its tabs bar) and of
  an Electron 44 app, and quick tiling.
- Which title bar Firefox 161, Chromium 159 (with its own title bar and with
  the system one), Konsole, Kate, System Settings and foot ask for (Chromium,
  Firefox and Konsole as X11 apps too).
- The window overview following a pretend swipe, a quick flick, the pointer
  and clicks.

### Screens, the lid and sleep

- The lid, screens and sleep, with a pretend Hyprland, lid and battery.
- Logging out with the lid closed, with a pretend lid, monitors and login
  screen.
- The idle settings, read by hypridle 0.1.8.
- Waking up with a USB keyboard, on the USB devices of a pretend MacBook Air.

### The look

- The panel, launcher, Quick Settings, the other pop-ups, notifications, lock
  screen and log out screen in light and dark mode and with **Reduce
  transparency**.
- How well every word on them and in Kirkshell Settings can be read: a
  contrast of at least 4.5 to 1, with five accent colors, worked out for a
  white or a black window behind the pop-ups, and on a very bright wallpaper.
- The line icons: each one compared with Lucide's own picture of it, and
  looked at on the panel, in every pop-up, menu and settings page and on the
  lock, login and log out screens, in light and dark mode, on a normal and a
  sharp screen, with a low battery too.
- How KDE's, other Qt, GTK 3 and GTK 4 apps find every icon in Conflux and
  Breeze, at each size. Folders in a new accent color on the desktop, on the
  panel and in Dolphin, with the part of Plasma that sets the look of Qt apps
  and without it.
- Color schemes put in place the same way as Plasma's own tool does it, and
  Dolphin's colors and icons in light and dark mode without Plasma.
- Kirkus's own icons in place of Conflux, in light and dark mode: also on a
  Kirkus computer, which comes with them.
- The colors and window buttons of GTK and GNOME-style apps (GTK 3's and
  GTK 4's demos, a test app with every GNOME-style control, the GNOME
  calculator and Chromium with **Use GTK**), the signs on Firefox's window
  buttons, and the colors of Konsole and of the code in Kate: all of these in
  light and dark mode, with several accent colors, also changed while the apps
  were open, with that part of Plasma and without it. KDE's own look for GTK
  apps is back once Kirkshell's is taken away.
- Kirkus's wallpaper in light and dark mode (switched with the desktop in
  view, on one and two screens and on a sharp one), and the names of files on
  it, on a bright photo and on a dark one.

### Speed

- How much work Kirkshell is for the computer, before and after it was made
  lighter in December 2026: starting, at rest, switching windows, titles that
  change, pointing at the panel, opening pop-ups, typing in the launcher, and
  the volume keys held down.
- That it still looks the same: pictures of the desktop, every pop-up,
  Kirkshell Settings, the window overview and the lock and log out screens
  from before and after, compared dot by dot.

### The login screen

- In SDDM's own login program, on one and two pretend monitors, from 1024x600
  to 4K, unplugged and plugged in while it is shown.
- Logging in, a wrong password, no password, a locked account, other accounts,
  picking the desktop, keyboard layouts, Caps Lock and Qt's on-screen
  keyboard, all with a stand-in for the part of SDDM that checks passwords.
- How it gets your wallpaper, picture, colors and clock from a real Hyprland
  session, and its preview.
- Turning it on (by the installer and by an update), off, and removing it.

### Settings and the rest

- Desktop icons, drag and drop, the password prompt (with a pretend request),
  older apps' tray icons and Kirkshell Settings, in a test session with
  pretend screens, touchpads, mice, keyboards, networks, Bluetooth devices,
  speakers, tray icons and a pretend music player. (Startup apps were turned
  off and removed for real there.)
- Default apps as KDE, GTK and xdg-utils apps see them.
- The helper for changes to the whole computer, on a pretend system
  (languages, automatic login, the login screen, setting up printing,
  passwords and new accounts) and for real in the test system (adding
  languages, the login screen), and the password prompt each of its changes
  asks for.
- The accounts read from and changed through AccountsService (a name and a
  picture).
- Print jobs and test pages, with CUPS 2.4 and a pretend printer on the
  network.
- The scroll wheel over sliders, with a pretend mouse and speakers: it scrolls
  the page in Kirkshell Settings, and changes the volume in Quick Settings and
  the Sound pop-up. Scrolling with two fingers on a pretend touchpad too, also
  over the calendar and the button with the sound icon.
- Notifications with several lines, stray signs, buttons and progress, ones
  that change while they are shown, and clicking one to go to its app.
- The list of Wi-Fi networks while their signals change, with a pretend
  network.
- The pop-ups and the pages of Kirkshell Settings, looked at in dark and light
  mode and with a pale accent color, and the pop-ups with **Reduce
  transparency**.

The pictures on the [front page](../README.md) come from the test system too:
they are Kirkshell and the apps themselves, with sample files, and a pretend
network and battery.

## Not yet checked on a real computer

- **Speed.** How fast the panel's pop-ups open, and how smooth the window
  overview and the minimize animation are, on a 2015 MacBook Air. How much
  lighter Kirkshell became was measured without a graphics card, and
  Hyprland's setting for slower computers (see
  [Help](help.md#the-panel-and-pop-ups)) only checked to load.
- **Keys.** The volume, mute, brightness and keyboard light keys and Alt+Tab,
  since they were changed in December 2026.
- **The look on your screens.** How sharp the line icons are, how the light
  wallpaper looks, windows' rounded corners, shadows and outline, and the blur
  behind the panel, pop-ups and the log out screen (darker than what is behind
  it in dark mode, to keep words easy to read).
- **Other apps.** The Conflux icons and the colors and window buttons of GTK
  and GNOME-style apps with all the apps you may have, and how those look in
  Plasma after using Kirkshell.
- **Windows.** Title bars and which apps get one, the border round Chrome and
  other apps that draw their own buttons, apps minimizing and maximizing
  themselves, apps opening again at the size they had, and clicking a window
  behind a maximized one.
- **Updates.** The title bars made again by themselves after a real Hyprland
  update, and an update loading the new part for apps' own title bars and
  buttons without logging out.
- **Real screens, mice and touchpads**, the window overview with a real
  touchpad included, scrolling past the sliders in Kirkshell Settings, and how
  far the volume, the calendar and the desktops go when you scroll over them.
- **Your networks and computer.** Signing in to Wi-Fi after a wrong password,
  and how much memory the About page says there is.
- **The lid**, staying awake with it closed (also while logging out), and
  waking up with a keyboard.
- **The login screen.** Logging in with it for real, on your monitors with the
  lid closed, after logging out of Kirkshell too.
- **Changes from Kirkshell Settings.** A real password request, setting the
  time zone and the time, changing a password, adding and removing accounts,
  automatic login, setting up printing, adding a printer, a real printer, and
  the computer's name.
- **Older apps' tray icons.**
