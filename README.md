<h1 align="center">kirki</h1>

<p align="center">
  An operating system for Kirk, by Kirk, for Macs with Apple silicon.<br>
  It installs next to macOS, and keeps itself up to date.
</p>

<p align="center">
  <a href="#install"><b>Install</b></a> &nbsp;·&nbsp;
  <a href="#what-you-get"><b>What you get</b></a> &nbsp;·&nbsp;
  <a href="docs/using.md"><b>Using it</b></a> &nbsp;·&nbsp;
  <a href="UPDATING.md"><b>Updates</b></a> &nbsp;·&nbsp;
  <a href="docs/help.md"><b>Help</b></a>
</p>

kirki is [kirkus](https://github.com/goseahawk/kirkus) for Macs with an M1 or M2 chip: a computer set up the way
Kirk likes it. If you like it too, it's yours to use. Its desktop is
[Kirkshell](https://github.com/goseahawk/Kirkshell), with KDE's apps. Underneath is Arch Linux ARM, with the Mac
support of [Asahi Linux](https://asahilinux.org), so nothing is hidden or locked down if you want to dig in.

kirki is a project of its own, not affiliated with or endorsed by Arch Linux, Arch Linux ARM, Asahi Linux, Asahi
ALARM or Apple.

## What you get

<table>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/pictures/quick-settings.webp" alt="Quick Settings: buttons for Wi-Fi, Bluetooth, Do Not Disturb and Dark Mode, and sliders for volume and brightness"><br>
      <b>Quick Settings.</b> Wi-Fi, Bluetooth, sound, brightness and dark mode, one click away.
    </td>
    <td width="50%" valign="top">
      <img src="docs/pictures/light-mode.webp" alt="The desktop in light mode, with blue folders and buttons"><br>
      <b>Light or dark, in the color you like.</b> Your apps, folders and window buttons follow.
    </td>
  </tr>
</table>

- **Easy to install.** One command in macOS's Terminal. macOS stays, and you choose which one to start.
- **Your Mac's hardware is set up for you.** Wi-Fi, graphics, sound, the keyboard and the battery work with
  Asahi Linux's support for them.
- **Updates that take care of themselves.** New versions of kirki, system software and your apps install when
  you're plugged in.
- **A way back.** Snapshots of your system are taken every day, every week and before every update. If an update
  breaks something, start from one.
- **A launcher that starts with search.** Find apps, files and settings, do sums, or open a web address.
- **Everyday apps are there:** Firefox, a file manager, a text editor, and apps for photos and documents.
  Discover has more.
- **A desktop with everything in its place.** Windows float and snap, the panel has your apps and the clock,
  and one app has all the settings, updates and snapshots included.
  [Kirkshell's page](https://github.com/goseahawk/Kirkshell#readme) shows the rest.
- **A firewall is on from the start.** It keeps other computers out, without getting in the way of anything
  you do.

## Install

You need a Mac with an **M1 or M2** chip, **macOS 13.5 or later**, and 25 GB of free space. Macs with M3 or later
don't work yet. For PCs and Intel Macs, there's [kirkus](https://github.com/goseahawk/kirkus).

1. **Back up your Mac**, with Time Machine for example.
2. **Open Terminal** in macOS, paste this and press Return:

   ```bash
   curl -fsSL https://github.com/goseahawk/kirki/releases/latest/download/install.sh | sh
   ```

3. **Choose kirki** in the installer, and how much space to give it. Then follow its instructions exactly.
4. **Set it up.** The first time kirki starts, it asks for your language, keyboard, name and password.

Read the [install guide](docs/install.md) first: it goes through every step, starting the Mac from the startup
screen included.

## Keyboard shortcuts

Meta is the Command key (the Windows key on other keyboards).

| Shortcut | Does |
| --- | --- |
| Meta | Application launcher |
| Meta+E, Ctrl+Alt+T | File manager, terminal |
| Alt+Tab | Switch windows |
| Meta+W | See all windows side by side |
| Meta+arrow keys | Snap the window to a half or a quarter of the screen |
| Meta+Q | Close the window |
| Meta+V | Clipboard history |
| Meta+L | Lock the screen |
| Print | Screenshot of an area |

[All the shortcuts](https://github.com/goseahawk/Kirkshell/blob/HEAD/docs/using.md#keyboard-shortcuts) are in
Kirkshell's guide.

## Guide

- [Installing kirki](docs/install.md): what you need, every step, and choosing between macOS and kirki
- [Using kirki](docs/using.md): your first steps, apps, the look, the touchpad and snapshots
- [Updates](UPDATING.md): how they work, and what to do if one breaks something
- [If something goes wrong](docs/help.md): what to do, and how to report it

## Credits

**The icons of apps, files and folders are
[Conflux](https://github.com/MoshiurRahmanAdib/Conflux-Icon-Theme), by
[MoshiurRahmanAdib](https://github.com/MoshiurRahmanAdib)**, under the
[GNU GPL 3.0](https://github.com/MoshiurRahmanAdib/Conflux-Icon-Theme/blob/main/LICENSE). They aren't part of
kirki: your computer downloads them from their author's page. Kirkshell changes a few things in its copy,
which its author has no part in, and [says which](https://github.com/goseahawk/Kirkshell#credits).

kirki is also made of:

- [Arch Linux ARM](https://archlinuxarm.org): the system and its software.
- [Asahi Linux](https://asahilinux.org) and [Asahi ALARM](https://asahi-alarm.org): everything that makes Linux
  run on these Macs, and the installer.
- [kirkus](https://github.com/goseahawk/kirkus): what kirki is made from.
- [Kirkshell](https://github.com/goseahawk/Kirkshell): the desktop, built on
  [Hyprland](https://hypr.land) and [Quickshell](https://quickshell.org), with line icons from
  [Lucide](https://lucide.dev).
- [KDE](https://kde.org): the apps, and the Breeze icons in them.
- [Calamares](https://calamares.io): the setup window.
- [Timeshift](https://github.com/linuxmint/timeshift) and
  [grub-btrfs](https://github.com/Antynea/grub-btrfs): the snapshots, and starting from one.
- [Google Sans](https://fonts.google.com/specimen/Google+Sans) and
  [DM Sans](https://fonts.google.com/specimen/DM+Sans), under the SIL Open Font License: the fonts.

## Building the image yourself

Most people should just use the install command above. To build your own, for example with
your own changes:

- **On ARM Linux** (including Asahi on a Mac): `sudo ./build.sh`.
- **On a Mac with Docker or Podman, or any other computer:** `./build-docker.sh`. On an Apple Silicon
  Mac it runs at full speed; on an Intel or AMD computer it takes hours.

The image lands in `out/`, named for today's date (set `KIRK_VERSION=26.11.18` to choose the
version). See [DEVELOPMENT.md](DEVELOPMENT.md) for how it's put together and how to install your
own build.

## License

kirki's code is under the [MIT License](LICENSE): you may use it, change it and share it. Parts of the install
script and the first-start setup are based on Asahi ALARM's (also MIT). These aren't part of that:

- The kirki bird and logo, also on the wallpaper and in the pictures above, and the files in `branding/`.
  They may not be reused without permission.
- The software, icons and fonts that kirki installs, each under its own license (see [Credits](#credits)).

Arch Linux, Arch Linux ARM and Asahi Linux are trademarks of their owners. Apple, Mac and macOS are trademarks of
Apple Inc.
