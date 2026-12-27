<h1 align="center">Kirkshell</h1>

<p align="center">
  A complete desktop for Arch Linux, built on Hyprland and Quickshell.<br>
  One command installs it, and one app has all of its settings.
</p>

<p align="center">
  <a href="#install"><b>Install</b></a> &nbsp;·&nbsp;
  <a href="#what-you-get"><b>What you get</b></a> &nbsp;·&nbsp;
  <a href="docs/using.md"><b>Using it</b></a> &nbsp;·&nbsp;
  <a href="docs/settings.md"><b>Settings</b></a> &nbsp;·&nbsp;
  <a href="docs/help.md"><b>Help</b></a>
</p>

<p align="center">
  <img src="docs/pictures/desktop.webp" alt="Kirkshell in dark mode: a file manager and a terminal over a dark wallpaper with a big bird, and the panel at the bottom">
</p>

Kirkshell has the style of the [Kirkus](https://github.com/goseahawk/kirkus)
theme, and the
[Conflux](https://github.com/MoshiurRahmanAdib/Conflux-Icon-Theme) icons by
[MoshiurRahmanAdib](https://github.com/MoshiurRahmanAdib) (see
[Credits](#credits)). It uses KDE apps: Dolphin, Konsole, Kate and the rest.
It doesn't need Plasma; if Plasma is installed, it stays, and you choose which
one to use on the login screen.

## What you get

<table>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/pictures/launcher.webp" alt="The launcher: a search box, favorite apps and recent files"><br>
      <b>A launcher that starts with search.</b> Find apps, files and settings, do sums, or open a web address.
    </td>
    <td width="50%" valign="top">
      <img src="docs/pictures/quick-settings.webp" alt="Quick Settings: buttons for Wi-Fi, Bluetooth, Do Not Disturb and Dark Mode, and sliders for volume and brightness"><br>
      <b>Quick Settings.</b> Wi-Fi, Bluetooth, sound, brightness and dark mode, one click away.
    </td>
  </tr>
  <tr></tr>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/pictures/overview.webp" alt="Six open windows, made smaller and put side by side"><br>
      <b>All windows side by side.</b> Swipe up with three or four fingers, or press Meta+W.
    </td>
    <td width="50%" valign="top">
      <img src="docs/pictures/settings.webp" alt="Kirkshell Settings, open at the Appearance page"><br>
      <b>Kirkshell Settings.</b> Your screens, sound, network, printers, colors, touchpad, accounts and the rest, in one app.
    </td>
  </tr>
  <tr></tr>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/pictures/lock-screen.webp" alt="The lock screen: a big clock, a picture, a name and a box for the password"><br>
      <b>Lock and login screens that match.</b> With your wallpaper, your picture and your accent color.
    </td>
    <td width="50%" valign="top">
      <img src="docs/pictures/light-mode.webp" alt="Kirkshell in light mode, with blue folders and buttons"><br>
      <b>Light or dark, in the color you like.</b> Your apps, folders and window buttons follow.
    </td>
  </tr>
</table>

- **Windows float**, with title bars to minimize, maximize and close them.
  They snap to a half or a quarter of the screen, go into their icon on the
  panel when you minimize them, and open again as you left them. New ones can
  also tile side by side, if you like that better.
- **The panel** has your pinned and open apps, with previews of their windows,
  the tray, and the clock with your calendar and notifications behind it. Drag
  apps to pin them and to change their order.
- **Your apps match.** KDE, GTK and GNOME-style apps get your colors, icons and
  fonts, and window buttons like Kirkshell's. Apps that draw their own title
  bar, such as Firefox and Chrome, get no second one.
- **A laptop works like a desktop computer.** Close the lid with a monitor
  plugged in, and only the laptop's screen turns off. A key press on a USB
  keyboard wakes the computer from sleep, with the lid closed too.
- **Everything is easy to read**, in light and dark mode and with any accent
  color. One switch turns off the see-through parts, which also helps older
  computers.
- **It stays out of your way.** What you picked before, such as your keyboard
  layouts and default apps, stays as it was, and after an Arch update with a
  new Hyprland, Kirkshell gets itself ready for it.

There are also icons on the desktop, clipboard history, screenshots, Alt+Tab
with pictures of your windows, virtual desktops and older apps' tray icons.
[Using Kirkshell](docs/using.md) goes through all of it.

## Install

You need Arch Linux (or kirkus) with a login screen such as SDDM. Open a
terminal, such as Konsole, and run:

```bash
curl -fsSL https://raw.githubusercontent.com/goseahawk/Kirkshell/HEAD/install.sh | bash
```

It asks for your password, to install a few packages, add Kirkshell to the
login screen, make SDDM's look like Kirkshell's lock screen, and let a USB
keyboard wake the computer. When it is done:

1. Log out.
2. On the login screen, choose **Kirkshell** as the session (at the bottom
   left, with SDDM).
3. Log in.

To use Plasma again (if it's installed), log out and choose **Plasma** on the
login screen. [What the installer changes](docs/install.md#what-the-installer-changes)
says what happens to your colors, icons and fonts, and how to keep them.

To update Kirkshell:

```bash
kirkshell update
```

To remove it, log in on a [text console](docs/install.md#text-console) and run
`kirkshell uninstall`. The login screen you had before comes back, and
[your settings stay](docs/install.md#remove).

## Keyboard shortcuts

Meta is the Windows key (the Command key on a Mac).

| Shortcut | Does |
| --- | --- |
| Meta | Application launcher |
| Meta+E, Ctrl+Alt+T | File manager, terminal |
| Alt+Tab | Switch windows |
| Meta+W | See all windows side by side |
| Meta+arrow keys | Snap the window to a half or a quarter of the screen |
| Meta+F | Maximize the window, and back |
| Meta+Q | Close the window |
| Meta+D | Show the desktop |
| Meta+V | Clipboard history |
| Meta+L | Lock the screen |
| Print | Screenshot of an area |

[All the shortcuts](docs/using.md#keyboard-shortcuts), and
[adding your own](docs/settings.md#your-own-hyprland-settings).

## Guide

- [Using Kirkshell](docs/using.md): the panel, windows, desktop icons, the lid
  and every shortcut
- [Kirkshell Settings](docs/settings.md): every page, the settings file, and
  your own Hyprland settings
- [If something goes wrong](docs/help.md): what to do, and how to report it
- [Install, update and remove](docs/install.md): what the installer changes,
  and Kirkshell without Plasma

## Tested

Kirkshell is tested in a test system, with Arch Linux packages from 1 December
2026 (Hyprland 0.57.2, Quickshell 0.3.2, SDDM 0.21). Some things haven't been
checked on a real computer yet: [What has been tested](docs/tested.md) lists
both. Please [report](https://github.com/goseahawk/Kirkshell/issues) what you
find.

## Credits

**The icons of apps, files and folders are
[Conflux](https://github.com/MoshiurRahmanAdib/Conflux-Icon-Theme), by
[MoshiurRahmanAdib](https://github.com/MoshiurRahmanAdib)**, under the
[GNU GPL 3.0](https://github.com/MoshiurRahmanAdib/Conflux-Icon-Theme/blob/main/LICENSE).
Some are original, some are based on apps' official logos, and some are taken
and changed from other icon themes: WhiteSur, McMuse, Kora, MoreWaita,
MacTahoe, Papirus, Cutefish, Deepin, Stylish Icon Theme, Plane, Fluent, Win11
Icon Theme and Mojave CT. Conflux's
[CREDITS.md](https://github.com/MoshiurRahmanAdib/Conflux-Icon-Theme/blob/main/CREDITS.md)
says which came from where, with links. Logos and product names belong to
their owners.

They are not in this repository. The installer downloads them from their
author's page and puts them in `~/.local/share/icons/Conflux-Kirkshell`, with
their license and credits. There Kirkshell changes a few things, which its
author has no part in:

- Folders and the icons of file managers are drawn in your accent color.
- A few folders still have an older drawing in Conflux. They get its newer
  one, so that all folders look alike.
- A few files are written differently, so that KDE and other Qt apps draw
  them right.
- Conflux doesn't support KDE apps yet. In Kirkshell's copy, KDE's Breeze
  icons are there for everything Conflux has no icon for, and for apps'
  buttons, menus and star ratings. The signs for minimizing, maximizing and
  restoring windows are Kirkshell's own.
- Some apps' icons are there under more names.

**The line icons on Kirkshell's panel, buttons, menus and settings, and on the
lock, login and log out screens, are [Lucide](https://lucide.dev)**, by
[Lucide's contributors](https://github.com/lucide-icons/lucide/graphs/contributors),
under the [ISC License](https://lucide.dev/license). Some of them come from
[Feather](https://feathericons.com), by Cole Bemis, under the MIT License. The
ones Kirkshell uses are in this repository, in
[`quickshell/common/lineicons.js`](quickshell/common/lineicons.js), with both
licenses. Kirkshell draws the lines of small ones a little thicker and of big
ones thinner, and changes Lucide's signal, sound and battery icons to show how
much there is. The icons for restoring a window and for the keyboard's light
are its own, in the same style.

Kirkshell also uses:

- [Kirkus](https://github.com/goseahawk/kirkus): the style, the colors, the
  wallpaper and the bird. For light mode, Kirkshell makes a copy of the
  wallpaper in lighter colors on your computer.
- [Breeze](https://invent.kde.org/frameworks/breeze-icons), by KDE, under the
  GNU LGPL: the line icons in apps, and the icons that Conflux doesn't have.
- [Google Sans](https://fonts.google.com/specimen/Google+Sans) and
  [DM Sans](https://fonts.google.com/specimen/DM+Sans), under the SIL Open
  Font License: the fonts.
- [Hyprland](https://hypr.land), with the title bars of
  [hyprland-plugins](https://github.com/hyprwm/hyprland-plugins), and
  [Quickshell](https://quickshell.org): what Kirkshell is built on.

## License

Kirkshell is under the [MIT License](LICENSE): you may use it, change it and
share it. These aren't part of that:

- The Kirkus bird, also on the wallpaper and in the pictures above. It belongs
  to [Kirkus](https://github.com/goseahawk/kirkus) and may not be reused
  without permission.
- Lucide's icons, in
  [`quickshell/common/lineicons.js`](quickshell/common/lineicons.js). Their
  own licenses are next to them.
- The Conflux icons and the fonts. They aren't in this repository: the
  installer downloads them, each under its own license (see
  [Credits](#credits)).
