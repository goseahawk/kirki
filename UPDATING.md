# Keeping kirki up to date

[kirki](README.md) · [Install](docs/install.md) · [Using it](docs/using.md) · **Updates** · [Help](docs/help.md)

**You don't have to do anything.** New versions of kirki install by themselves, and so do updates of the system
software and your apps. A notification tells you when an update is done, and whether to restart. While one
installs, an icon on the panel shows how far it is.

Everything about updates is in Kirkshell Settings > **Updates**. (**System Update**, in the launcher, opens it too.)

- [Update right now](#update-right-now)
- [Automatic updates](#automatic-updates)
- [When kirki asks you to update yourself](#when-kirki-asks-you-to-update-yourself)
- [What's in a new version](#whats-in-a-new-version)
- [If an update breaks something](#if-an-update-breaks-something)
- [Commands](#commands)

## Update right now

Open Kirkshell Settings > **Updates** and click **Update Now**. It updates kirki, the system software (with Asahi
Linux's Mac support) and your apps from Discover. You can keep working, or close the window: the update carries on.

- If it asks you to restart when it's done, click **Restart Now**.
- To update only your apps, open **Flatpak Update** from the launcher.

In Konsole, `sudo kirk-update` does the same as Update Now.

## Automatic updates

On **Updates**, next to **Automatic updates**, choose one:

- **On:** new versions of kirki install once they're out. The system software and your apps update once a week.
  This is how kirki comes.
- **Just tell me:** a notification says when there's a new version, and you install it when it suits you.
  Until then, the panel shows that it's ready.
- **Off:** nothing happens by itself. Look in **Updates** about once a week.

kirki waits until your Mac is **plugged in** and **not on a metered connection**, such as a phone's hotspot. If
you're offline, or an update doesn't finish, it tries again later. Your Mac doesn't turn off or go to sleep while
system software is being installed.

## When kirki asks you to update yourself

Now and then an update needs you to do something by hand. [Arch's news](https://archlinux.org/news/) says so.
When there's news since your last update, automatic updates wait, and **Updates** and a notification tell you.

1. Read the news. Most of it only matters if you use the software it's about.
2. Do what it says, if it's about you.
3. Click **Update Now** on **Updates**. From then on, updates install by themselves again.

## What's in a new version

A new version of kirki brings what's new in kirki itself and in its desktop,
[Kirkshell](https://github.com/goseahawk/Kirkshell). It comes with the newest system software from Arch Linux ARM and
Asahi ALARM.

On **Updates**, **What's New** says what changed. **Versions** has the notes of earlier ones too, and **History**
has every update your Mac got. kirki has the same versions as [kirkus](https://github.com/goseahawk/kirkus), its
twin for PCs, named after the day they were made: 26.12.31 is from December 31, 2026. Yours is at the top of **Updates**, and on **About**.

## If an update breaks something

kirki takes a snapshot before every update. Go back to it, and your files stay as they are.

**If your Mac starts,** open Kirkshell Settings > **Snapshots**, click the one from just before the update, then
**Restore…**, and restart.

**If it doesn't start properly:**

1. Restart, and tap **Esc** while the kirki logo is on the screen. That opens the boot menu.
2. Choose **kirki snapshots**, then the snapshot from just before the update, then a line that starts with
   **vmlinuz**. Your Mac starts as it was then, with your files as they are now. What you change in the system is
   gone after a restart, so kirki doesn't update meanwhile.
3. If everything works, open Kirkshell Settings > **Snapshots** and click **Restore…** to keep it. Then
   restart.

kirki notices this, and doesn't install the version you came from again by itself. It waits for the next one. The
weekly system software doesn't wait, though: if that was the problem, choose **Just tell me** for a while.

## Commands

All of this works in Konsole too.

| Command | Does |
| --- | --- |
| `sudo kirk-update` | Update now: kirki, the system software and your apps |
| `kirk-update --check` | Look for a newer version of kirki |
| `sudo kirk-update --main` | Get the newest changes to kirki, also those that aren't in a version yet |
| `kirk-auto-update status` | Show how automatic updates are set, and when the last update was |
| `sudo kirk-auto-update on` (or `notify`, `off`) | Set automatic updates |
| `journalctl -u 'kirk-*update*'` | Show what the updates did |
