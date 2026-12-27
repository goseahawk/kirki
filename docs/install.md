# Installing kirki

[kirki](../README.md) · **Install** · [Using it](using.md) · [Updates](../UPDATING.md) · [Help](help.md)

- [What you need](#what-you-need)
- [Install](#install)
- [Set it up](#set-it-up)
- [Choose between macOS and kirki](#choose-between-macos-and-kirki)
- [Remove kirki](#remove-kirki)

## What you need

- A **Mac with M1 or M2** (also Pro, Max and Ultra). Macs with M3 or later don't work yet. For PCs and Intel
  Macs, there's [kirkus](https://github.com/goseahawk/kirkus).
- **macOS 13.5 or later**, fully updated, and the password of an administrator.
- **25 GB of free space** in macOS: about 2 GB while kirki downloads, and 20 GB or more for kirki itself.
- An **internet connection**, a fast one if you can: the download is about 2 GB.
- **A backup of your Mac.** The installer is careful with macOS, but it does divide up the disk anew.

## Install

1. In macOS, open **Terminal** (in Applications > Utilities), paste this and press Return:

   ```bash
   curl -fsSL https://github.com/goseahawk/kirki/releases/latest/download/install.sh | sh
   ```

   It downloads kirki and checks it, then starts the **Asahi Linux installer**. Type your Mac's password when it
   asks. If the download stops, run the same command again: it carries on from there.
2. **Follow the installer's instructions exactly.** It asks for:
   - which system to install: choose **kirki**
   - how much space to give it. macOS gets smaller to make room; it and your files stay.
   - a name for the Mac's startup screen: **kirki** is fine
3. At the end it asks you to **shut down** and finish from the startup screen. Read those steps before you shut
   down:
   - Wait 15 seconds after the Mac is off.
   - **Press and hold the power button** until "Loading startup options" appears.
   - Choose **kirki**, and follow what's on the screen. It asks for your Mac's password once more.

## Set it up

A setup window opens the first time kirki starts. It asks for these, a page at a time:

- your **language** and **time zone**
- your **keyboard**, picked already to match your Mac's
- your **name, username and password**, and a name for the computer

Click **Done** at the end, and log in with the password you chose. Then connect to Wi-Fi: click the icons next to
the clock. Some things, such as the icons of apps, arrive once you're online.

## Choose between macOS and kirki

- **Each time:** press and hold the power button when you turn the Mac on, then choose **kirki** or
  **Macintosh HD**.
- **Which one starts by itself:** in kirki, open **Startup Disk** from the launcher. In macOS, open System
  Settings > General > **Startup Disk**.
- **kirki's own boot menu is hidden.** To see it, to start from a snapshot for example, tap **Esc** while the
  kirki logo is on the screen.

Next: [your first steps](using.md).

## Remove kirki

Asahi Linux's documentation says how to
[remove a Linux system](https://asahilinux.org/docs/sw/partitioning-cheatsheet/) and give its space back to macOS.
