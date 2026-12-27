# If something goes wrong

[kirki](../README.md) · [Install](install.md) · [Using it](using.md) · [Updates](../UPDATING.md) · **Help**

- [Installing](#installing)
- [Starting and logging in](#starting-and-logging-in)
- [Hardware](#hardware)
- [The desktop](#the-desktop)
- [Updates](#updates)
- [Report a problem](#report-a-problem)

## Installing

**The install command says GitHub can't be reached.** Check your internet connection. Some networks block GitHub;
try another one.

**The download stopped.** Run the same command again. It carries on from there.

**The setup window closed before it was finished.** Hold the power button until the Mac turns off, then start kirki
again. Setup comes back until it's done.

## Starting and logging in

**My Mac starts macOS instead.** Press and hold the power button when you turn it on, and choose **kirki**.
[Startup Disk](install.md#choose-between-macos-and-kirki) changes which one starts by itself.

**The login screen is blank, or I can't log in on it.** Press Control+Option+F2 (hold Fn too if that changes
the brightness), log in with your username and password, and run these. They switch to a plain login screen:

```bash
sudo kirk-login-theme plain
```

```bash
sudo systemctl restart sddm
```

**It doesn't start properly after an update.** Start it from a
[snapshot](../UPDATING.md#if-an-update-breaks-something).

**I want to see what it does while it starts.** Press Esc while the word kirki is on the screen.

## Hardware

**Something about the hardware doesn't work** (sound, the camera, sleep, an external screen). Not everything works
on every Mac yet: look at Asahi Linux's
[list of what does](https://asahilinux.org/docs/platform/feature-support/overview/) first. If it should work,
[report it](#report-a-problem), with what `kirk-detect --summary` shows in Konsole.

**My Bluetooth headphones cut out.** Wi-Fi on 2.4 GHz is often why. While headphones or a speaker are connected,
kirki moves Wi-Fi to 5 GHz by itself, if your network has that under the same name. To keep a network off 2.4 GHz
all the time, open Kirkshell Settings > **Network**, and under **Saved networks** turn off **2.4 GHz** next to it.
5 GHz doesn't reach as far: if Wi-Fi then stops working in some rooms, turn it back on.

**My touchpad's click is stuck or broken.** Tap to click instead. So that a stuck click doesn't get in the way,
open Kirkshell Settings > **Touchpad** and set **Physical clicks** to **Ignore them**. (With more than one
touchpad, choose it first.) It takes effect the next time you log in.

## The desktop

**Something doesn't look or work right.** Log out and in again. If that doesn't help, run `kirkshell check` in
Konsole and read what it says. Kirkshell's [help page](https://github.com/goseahawk/Kirkshell/blob/HEAD/docs/help.md)
has answers for the panel, windows, icons, sleep, printers and more. (Where it says `kirkshell update`, use
**Updates** in Kirkshell Settings: on kirki they come together.)

## Updates

**Something stopped working after an update.** Restore the
[snapshot from before it](../UPDATING.md#if-an-update-breaks-something).

**An update didn't finish.** Check your connection, then click **Try Again** on **Updates**. Otherwise kirki
tries again by itself. **Show Details** has the update's output.

**kirki doesn't update by itself.** It waits until the computer is plugged in and not on a metered connection,
such as a phone's hotspot. **Update Now** on **Updates** doesn't wait.

**kirki says there's news to read first.** Now and then an update needs you to do something by hand.
[Read it](../UPDATING.md#when-kirki-asks-you-to-update-yourself), then update.

## Report a problem

Please report what isn't on this page, or doesn't help, on kirki's
[Issues page](https://github.com/goseahawk/kirki/issues). What helps:

- What you did, what you expected, and what happened instead. A screenshot, if it's something you can see
  (press Print).
- Your computer and its versions: **Copy Details** in Kirkshell Settings > **About**.
- For an update: what `journalctl -u 'kirk-*update*'` shows in Konsole.
