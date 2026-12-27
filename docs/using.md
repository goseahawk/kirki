# Using kirki

[kirki](../README.md) · [Install](install.md) · **Using it** · [Updates](../UPDATING.md) · [Help](help.md)

- [First steps](#first-steps)
- [Apps](#apps)
- [The look](#the-look)
- [Touchpad](#touchpad)
- [Snapshots](#snapshots)
- [Firewall](#firewall)
- [Keyboard shortcuts](#keyboard-shortcuts)

## First steps

Your apps are in the launcher. Click the bird on the panel, or tap the **Meta** key (Command, or the
Windows key on another keyboard), and type what you're looking for.

Settings are in **Kirkshell Settings**: your screens, sound, network, printers, colors, touchpad, accounts and
the rest, and kirki's [updates](../UPDATING.md), snapshots and firewall.

The desktop is called [Kirkshell](https://github.com/goseahawk/Kirkshell). Its own guide says more about
[the panel, windows and gestures](https://github.com/goseahawk/Kirkshell/blob/HEAD/docs/using.md) and
[every page of the settings](https://github.com/goseahawk/Kirkshell/blob/HEAD/docs/settings.md).

## Apps

These come with kirki, among others:

| App | For |
| --- | --- |
| Firefox | the web |
| Dolphin | your files |
| Kate | writing and changing text |
| Gwenview, Okular | photos, documents |
| Konsole | the terminal |
| Discover | getting more apps |
| System Monitor | what your computer is busy with |

Get more in **Discover**. Its apps come from [Flathub](https://flathub.org), most of which has apps for Apple
silicon; a few are only made for Intel and AMD computers. They update once a week by
themselves; **Flatpak Update**, in the launcher, updates them right away.

Arch Linux ARM's packages work too: `sudo pacman -S` and a name, in Konsole. They update along with kirki.

## The look

![The desktop in light mode, with blue folders and buttons](pictures/light-mode.webp)

kirki starts out dark, with a purple accent color. Light mode, other colors, the wallpaper, icons and fonts are
in Kirkshell Settings > **Appearance**. Dark mode is in Quick Settings too: click the button next to the clock.

## Touchpad

**Tap to click:** on a MacBook, kirki asks once whether you want it. You can change it in Kirkshell
Settings > **Touchpad**.

## Snapshots

A snapshot is your system as it was at one moment. kirki takes one every day, every week
and before every update, and clears away old ones. If something breaks, you can
[start your computer from one](../UPDATING.md#if-an-update-breaks-something), and put it back.

- They're in Kirkshell Settings > **Snapshots**. Take one there before you change something that could go
  wrong, or put the system back as it was: click a snapshot, then **Restore…**, and restart.
- They cover the system, not the files in your home folder. (To add those, click **Open Timeshift** at the
  bottom of **Snapshots**, then **Settings** > **Users**.)
- They're on the same disk, so they help after a bad update, not with a broken disk. Keep a real backup of
  your files somewhere else.

## Firewall

It's on from the start: other computers can't connect to yours, and everything you do yourself works as usual.
To turn it off, or to let other computers connect to an app such as a game, open Kirkshell Settings >
**Firewall**.

## Keyboard shortcuts

The [most useful ones](../README.md#keyboard-shortcuts) are on kirki's page, and
[all of them](https://github.com/goseahawk/Kirkshell/blob/HEAD/docs/using.md#keyboard-shortcuts) in Kirkshell's
guide.
