# Install, update and remove

[Kirkshell](../README.md) · **Install** · [Using it](using.md) ·
[Settings](settings.md) · [Help](help.md) · [Tested](tested.md)

- [Install](#install)
- [What the installer changes](#what-the-installer-changes)
- [Update](#update)
- [Remove](#remove)
- [Without Plasma](#without-plasma)
- [Text console](#text-console)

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
login screen.

## What the installer changes

Your keyboard layouts, colors, fonts, icons, pointer, mouse and touchpad
settings and default apps stay as you had them, and so does your wallpaper
until you choose another. If you never chose one, it is Kirkus's: dark in dark
mode, light in light mode. Kirkus's touchpad settings carry over too (physical
clicks ignored, tap to click).

Where you never picked anything, you get Kirkshell's look:

- **Colors.** Kirkshell starts out dark, with a purple accent color. If your
  colors are still KDE's default Breeze, the installer switches KDE apps to
  the Kirkus theme's too (the old settings are kept in
  `~/.local/state/kirkshell`). A color scheme or an accent color you picked
  yourself is left alone. (Kirkshell used to start out orange: if you never
  picked an accent color, updating changes it to purple, once.)
- **Icons.** They are
  [Conflux](https://github.com/MoshiurRahmanAdib/Conflux-Icon-Theme), by
  [MoshiurRahmanAdib](https://github.com/MoshiurRahmanAdib). The installer
  downloads them from their author's page on GitHub (about 5 MB) and uses
  them, once, in place of KDE's Breeze icons and the Kirkus theme's, which
  Kirkshell had before. Icons you picked yourself are kept, and so are all
  icons if you use a color scheme of your own.
- **Fonts.** The font is Google Sans: the installer downloads it from Google
  Fonts (it is free, but not an Arch package) and uses it wherever the font is
  still KDE's default, Noto Sans; a font you picked yourself is kept. The
  clock on the lock and login screens uses DM Sans, which comes the same way.
- **The login screen**, if it is SDDM's. It gets the look of the lock screen.

If you use Plasma too, it gets the same colors, icons and fonts: KDE's apps
and both desktops share one set of them.

Choose light mode, another accent color, other icons or another font any time
in Kirkshell Settings > **Appearance**, where you can also go back to the
login screen you had.

To skip the theme, the icons, the fonts and the login screen, install with:

```bash
curl -fsSL https://raw.githubusercontent.com/goseahawk/Kirkshell/HEAD/install.sh | bash -s -- --no-theme
```

## Update

```bash
kirkshell update
```

If your terminal says `kirkshell: command not found`, use
`~/.local/bin/kirkshell update`, or run the install line again.

When an Arch update brings a new version of Hyprland, there is nothing to do:
once the update is done, Kirkshell gets the title bars ready for it by itself
in the background (a minute or two), and they are there the next time you log
in. Until then your windows keep the title bars they have. If you updated
outside Kirkshell, they are set up as you log in instead: a notification says
so, and they appear a minute or two later.

## Remove

Log out of Kirkshell, log in on a [text console](#text-console), then run:

```bash
kirkshell uninstall
```

The login screen you had before comes back. Your settings, the Kirkus theme,
the Conflux icons and the packages stay. To remove the icons too, first pick
others in the settings of the desktop you use now, then delete the folders
whose names start with `Conflux-Kirkshell` in `~/.local/share/icons`.

## Without Plasma

If you only use Kirkshell, you can remove Plasma:

1. Run `kirkshell update`, so Kirkshell has everything it needs without
   Plasma.
2. In Kirkshell, open Konsole and run:

   ```bash
   sudo pacman -Rsc plasma-workspace
   ```

   Before it removes anything, pacman lists what goes: Plasma, KWin, Plasma's
   pages in System Settings and the like (Kirkshell Settings has its own
   pages for what they did). Kirkshell's packages and your login
   screen stay. If an app you use is on the list, answer no, keep it with
   `sudo pacman -D --asexplicit spectacle` (with its name in place of
   spectacle) and run the line again. If your login screen is Plasma Login
   Manager, switch to SDDM first: `sudo pacman -S --needed sddm`, then
   `sudo systemctl enable --force sddm`.
3. Log out and log in again.

Without Plasma:

- Qt and KDE apps get your colors, fonts and icons from Kirkshell Settings
  through qt6ct. A KDE app that is open takes new colors, and folders in a
  new accent color, once you open it again.
- Open and Save windows are GTK's.
- Dolphin and other KDE apps open files with a double-click, even if you
  chose one click.
- Meta+. (the emoji selector) does nothing.

To get Plasma back: `sudo pacman -S plasma-meta`.

## Text console

For removing Kirkshell, or fixing it when it won't start, you don't need
another desktop:

1. On the login screen, press Ctrl+Alt+F3 (on a Mac keyboard, Ctrl+Alt+Fn+F3).
2. Type your user name, press Enter, then your password.
3. Run the commands, for example `kirkshell check`.
4. Type `logout`, then press Ctrl+Alt+F1 (or Ctrl+Alt+F2) for the login
   screen again.

If it says `kirkshell: command not found`, use `~/.local/bin/kirkshell`
instead.
