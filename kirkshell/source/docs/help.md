# If something goes wrong

[Kirkshell](../README.md) · [Install](install.md) · [Using it](using.md) ·
[Settings](settings.md) · **Help** · [Tested](tested.md)

`kirkshell update` puts most things right: it brings the newest version,
downloads what couldn't be downloaded before and checks the settings. If
Kirkshell won't start, run it on a [text console](install.md#text-console).

- [The panel and pop-ups](#the-panel-and-pop-ups)
- [Colors, icons and fonts](#colors-icons-and-fonts)
- [Windows and title bars](#windows-and-title-bars)
- [Starting, logging in and logging out](#starting-logging-in-and-logging-out)
- [Sleeping and waking up](#sleeping-and-waking-up)
- [Apps, printers and accounts](#apps-printers-and-accounts)
- [Report a problem](#report-a-problem)

## The panel and pop-ups

- **The panel is gone.** Run `kirkshell restart`.
- **The launcher or Quick Settings open slowly, or moving windows isn't
  smooth.** Try Hyprland's setting for slower computers first, which changes
  nothing about the look. Add this line to
  [your own Hyprland settings](settings.md#your-own-hyprland-settings), then
  run `kirkshell reload`:
  `hl.config({ render = { new_render_scheduling = true } })`.
  If it doesn't help, take the line out again, and turn on **Reduce
  transparency** in Kirkshell Settings > **Appearance**: the blur is the part
  of the look that an older computer's graphics have the most work with.
- **Something is hard to read.** Turn on **Reduce transparency**, so that
  nothing shows through the panel and pop-ups, or choose a bigger font size,
  both in Kirkshell Settings > **Appearance**.
- **The panel's bell, network, volume and battery icons are gone.** They are
  now in two places. Your notifications are behind the clock, the rest behind
  the button next to it. The button that shows the desktop is off unless you
  turn it on in Kirkshell Settings > **Desktop**; Meta+D does the same.
- **Qt6 Settings or Manage Printing isn't in the launcher.** Kirkshell
  Settings does what they do. If you still need one, run `qt6ct` in Konsole,
  or open `http://localhost:631` in your browser.
- **An older app's icon is missing from the tray.** Run `kirkshell tray build`
  and read what it says, then log out and in again.
- **An older app's tray menu stays open.** Pick an item, or click the app's
  icon again. These menus don't work with the keyboard.

## Colors, icons and fonts

- **An open app keeps its old colors, or its folders keep theirs, after you
  picked others.** Close the app and open it again.
- **The icons aren't Conflux, or folders aren't in your accent color.** Run
  `kirkshell update`, or pick **Conflux** in Kirkshell Settings >
  **Appearance** > **Icons**. Both download the icons if that failed before.
- **An app's, a file's or a folder's icon looks wrong, or you like others
  better.** Pick others, such as KDE's Breeze, in Kirkshell Settings >
  **Appearance** > **Icons**. Please report icons that look wrong here, not to
  Conflux's or Lucide's authors: Kirkshell changes a few things about them
  (see [Credits](../README.md#credits)).
- **The font isn't Google Sans, or the clock on the lock or login screen isn't
  thin.** Run `kirkshell update` (the fonts are downloaded then, if that
  failed before). Fonts for everything else are in Kirkshell Settings >
  **Appearance**.
- **Chrome's window buttons or colors don't match the rest.** In Chrome,
  choose **Settings** > **Appearance** > **Theme** > **Use GTK**.
- **The code in Kate or KWrite isn't in colors to match.** Choose **Follow
  System Color Scheme** in **Settings** > **Configure Kate…** > **Color
  Themes**.
- **A GTK or GNOME-style app has gray colors or other window buttons.** Run
  `kirkshell restart`, then open the app again. (An app from Flathub only
  follows light and dark mode.)

## Windows and title bars

- **Windows have no title bars, Firefox and Chrome get a second one, or an
  app's own minimize or maximize button does nothing.** Run
  `kirkshell titlebars build` and read what it says. Both are made for your
  version of Hyprland, and made again by themselves when Hyprland is updated.
  If that doesn't work (with no network, say), a notification tells you, and
  Kirkshell tries again every hour. To see what happened:
  `journalctl --user -u kirkshell-titlebars`. Built by hand right after an
  update, they are for the new Hyprland: log out and in again to use them.
- **An app's own minimize or maximize button does nothing, its maximize button
  doesn't make its window smaller, or the border doesn't fit round a window
  that draws its own buttons (a gap above it, cut off on the right).** Run
  `kirkshell update`, then `hyprctl plugin list`. It should list
  kirkshell-minimize with version 2.6; if it lists an older version, log out
  and in again. Then close the app and open it again. If it still doesn't
  work, run `hyprctl clients` and report what it shows for that app's window.
- **A window has two sets of minimize, maximize and close buttons, or none.**
  Right-click the app on the panel and click **Show Title Bar**. If the app
  has a setting for its title bar (in Chrome: **Use system title bar and
  borders**), you can change that instead; if its window stays the same, close
  the app and open it again. Please report apps that get the wrong one.
- **An app opens maximized, though its window was smaller when you closed
  it.** Kirkshell used to tell every app that its window was maximized, and
  some still remember that. Make the window smaller with its maximize button,
  then close it: from then on it opens as you leave it.
- **Swiping up with three or four fingers doesn't show your windows.** Try
  Meta+W. If Meta+W works, run `kirkshell check` and read what it says; if
  neither works, run `kirkshell restart`. Windows that show only their app's
  icon instead of what is in them: report which apps they are.

## Starting, logging in and logging out

- **Kirkshell does not start, or a shortcut stopped working.** Run
  `kirkshell check` (on a [text console](install.md#text-console) if Kirkshell
  won't start). Hyprland checks the settings, your own `hyprland.lua`
  included, and it says what is wrong. To edit your file there:
  `nano ~/.config/kirkshell/hyprland.lua`. If Kirkshell's own files are
  broken, run the install line again; it puts them back and checks the
  settings too.
- **You can't log in on Kirkshell's login screen, or it looks wrong.** On a
  [text console](install.md#text-console), run `kirkshell login-screen off`,
  then `sudo reboot`. The login screen you had before is back. Please report
  what `journalctl -b -1 | grep sddm-greeter` shows.
- **The login screen doesn't look like the lock screen.** Turn on **Match the
  lock screen** in Kirkshell Settings > **Appearance**. If that isn't there,
  your login screen isn't SDDM; if it can't be turned on, run
  `kirkshell update` first. The login screen gets your wallpaper and colors a
  few seconds after you log in to Kirkshell, or change them; before the first
  time it is plain. With **Reduce transparency**, both screens are.
- **The screens stay black after you log out with the lid closed (opening the
  lid brings the login screen back).** The computer went to sleep before the
  login screen came on. Kirkshell waits up to a minute for it. After logging
  in again, run `journalctl --user -b -u kirkshell-lid` (the last line says
  when and why Kirkshell let go of the lid) and
  `journalctl -b -u systemd-logind` (whether the computer went to sleep), and
  report what they show.

## Sleeping and waking up

- **The computer goes to sleep with the lid closed while a monitor is in
  use.** Run `systemctl --user status kirkshell-lid` (it should say "active")
  and `systemd-inhibit --list` (Kirkshell should be listed with
  "handle-lid-switch").
- **The computer wakes up again right after going to sleep.** Turn off **Wake
  from sleep** in Kirkshell Settings > **Keyboard**.
- **A USB keyboard doesn't wake the computer.** Plug it straight into the
  computer. A monitor or dock may turn its USB ports off while the computer
  sleeps. On a Mac, `journalctl -b -u systemd-suspend` shows which keyboards
  could wake it the last time it went to sleep.
- **The computer went to sleep and won't wake up, so you have to hold the
  power button to turn it off.** Next time, try opening the lid to wake it. If
  that doesn't work either, run these after it has started again and report
  what they show: `journalctl -b -1 -u systemd-logind -u systemd-suspend` (why
  it went to sleep, and whether it woke up) and `journalctl -b -1 -k -n 50`
  (the last things the computer itself said).

## Apps, printers and accounts

- **Links still open in the browser you had before.** Choose your browser
  again in Kirkshell Settings > **Default Apps**. It now also changes the list
  of default apps that only Hyprland reads
  (`~/.config/hyprland-mimeapps.list`) and KDE's old browser setting, if you
  have them. `gio mime x-scheme-handler/https` shows which browser opens
  links.
- **Apps still use the old language or formats after you changed them.** Log
  out and in again. `locale` shows what apps get.
- **No printers show up.** Check that the printer is on and on the same
  network (or plugged in with USB), then wait a minute. `lpstat -l -e` lists
  the printers the computer can see. A printer that is listed but won't add
  may need a driver: use **Other Printers…** on the Printers page.
- **A change in Kirkshell Settings that needs an administrator's password says
  "Kirkshell's helper is missing".** Run `kirkshell update`. It installs the
  helper (`/usr/local/lib/kirkshell/kirkshell-admin`) and the rules for its
  password prompts.
- **The Users page has no switch for logging in automatically.** It is there
  with the SDDM login screen only.
- **After changing your password, apps ask for your old one to open saved
  passwords (KDE Wallet).** Type the old one there, or change the wallet's
  password in KDE Wallet Manager.

## Report a problem

Please report what isn't on this page, or doesn't help, on Kirkshell's
[Issues page](https://github.com/goseahawk/Kirkshell/issues). What helps:

- What you did, what you expected and what happened instead. A screenshot, if
  it is something you can see (Print).
- Your computer and versions: **Copy Details** in Kirkshell Settings >
  **About**.
- What the panel reported: `journalctl --user -u kirkshell-shell`.
