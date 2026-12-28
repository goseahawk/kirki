# Developing kirki

How kirki is put together, for anyone changing it or building their own image. If
you just want to install and use it, see the [README](README.md).

kirki is the Apple Silicon port of [kirkus](https://github.com/goseahawk/kirkus), under its own name. The
desktop (Kirkshell, the settings pages, look, login screen, updates window, firewall, snapshots) is the same, and
kirkus's [DEVELOPMENT.md](https://github.com/goseahawk/kirkus/blob/main/DEVELOPMENT.md) explains how it works.
This file is about what's different: Arch Linux ARM instead of Arch, the Asahi kernel and boot chain, a disk image
written from macOS instead of an ISO, a setup window on the first start instead of an installer, and updates
without a day of Arch's to follow.

## Project layout

| Path | What it is |
|---|---|
| `build.sh` | builds the install image on 64-bit ARM Linux |
| `build-docker.sh` | builds it anywhere else, in a container |
| `image/setup.sh` | runs inside the image while it's built: packages, GRUB, branding, services |
| `image/mirrorlist.asahi-alarm` | where the Asahi ALARM packages come from |
| `asahi/install.sh` | the script people run in macOS's Terminal; published with each release |
| `asahi/make-installer-data.py` | writes `installer_data.json` for the Asahi installer |
| `asahi/kirki.icns` | the icon in the Mac's startup picker (`branding/tools/make-icns.py` makes it) |
| `apply-to-installed.sh` | updates an existing install to the current project |
| `kirkshell/` | kirki's Kirkshell (`source/`), and `update.sh`, which puts it in `overlay/installed` |
| `overlay/installed/` | files in every installed system, including the first-start setup |
| `branding/` | the logo files and the tools that make every screen image from them |
| `docs/` | the guide for users, with `README.md` and `UPDATING.md` |
| `site/` | the website, published to GitHub Pages by `.github/workflows/website.yml` |
| `.github/workflows/build-image.yml` | builds the image on GitHub's ARM servers and publishes a release |
| `.github/workflows/follow-kirkus.yml` | brings over and publishes each new version of kirkus |
| `kirkus-version` | the version and commit of kirkus that kirki has every change of |
| `tools/` | `follow-kirkus.py` brings over a version of kirkus, `check.sh` checks the result |

## How a Mac starts kirki

    Apple's boot picker → m1n1 (stage 1, written by the installer into kirki's macOS-style stub)
      → m1n1 stage 2 + U-Boot + device trees   (EFI partition: m1n1/boot.bin)
      → GRUB                                    (EFI partition: EFI/BOOT/BOOTAA64.EFI)
      → linux-asahi + initramfs                 (root filesystem: /@/boot)

- The **Asahi installer**, run from macOS, shrinks macOS, makes three partitions (a small APFS stub
  that holds stage 1 and appears in the boot picker, a 500 MB EFI partition, and the root
  partition), copies the Mac's firmware into the EFI partition (`vendorfw/`), and writes kirki's
  `root.img` and `esp/` files.
- `m1n1/boot.bin` is kept up to date by `update-m1n1` (from `asahi-scripts`), which pacman runs
  whenever m1n1, U-Boot or the kernel changes. It's built into the image at `/boot/efi/m1n1/` and
  copied to the EFI partition's tree by `build.sh`.
- **GRUB** can't be set up with `grub-install` in an image, so `image/setup.sh` builds it with
  `grub-mkimage` (as Asahi ALARM does): a small image that finds the root filesystem by UUID and
  reads its modules, theme and `grub.cfg` from `/@/boot/grub`. That image never changes after
  installing; GRUB package updates only change the menu tools.
- The initramfs starts with Asahi's `asahi` hook, which unpacks the Mac's firmware (Wi-Fi, Bluetooth
  and so on) from the EFI partition. Keep it first, right after `base`; `apply-to-installed.sh`
  refuses to rebuild the initramfs if it's missing.
- **Never write a Mac's EFI boot variables** and never touch the APFS stub from Linux. Choosing what
  starts is done with Startup Disk (Asahi's `startup-disk`, or macOS's) or the boot picker.

The UUIDs of the root filesystem (`984ab7e1-...`) and the EFI partition (`4B1D-2E5A`) are fixed in
`build.sh` and the same on every install, as with Asahi ALARM's images: the installer copies the
filesystems as they are, and GRUB, fstab and Timeshift rely on them. Two kirki installs on one Mac
would clash; that's not supported.

## Building the image

- **On 64-bit ARM Linux:** `sudo ./build.sh`. Needs `bsdtar`, `arch-chroot` (arch-install-scripts),
  `btrfs-progs`, `zip`, `rsync`, `curl`, `python3` and loop devices. Ubuntu and Debian have all of
  them (`apt install libarchive-tools arch-install-scripts btrfs-progs zip rsync`), so the host
  doesn't need to be Arch.
- **Anywhere else:** `./build-docker.sh` does the same in a privileged Ubuntu container. Native on
  an Apple Silicon Mac (Docker Desktop, or Podman with a rootful machine); emulated, and slow, on
  Intel and AMD computers.
- **On GitHub:** Actions → **Build image** → Run workflow. It runs on `ubuntu-24.04-arm`, so nothing is
  emulated.

`KIRK_VERSION` sets the version (default: today's date), and `KIRK_REPO` the GitHub repository the
release will be published in (default `goseahawk/kirki`; it ends up in `installer_data.json` and
`install.sh`). Expect 30–90 minutes, and about 20 GB of free space.

What `build.sh` does:

1. Downloads the Arch Linux ARM root filesystem (`ArchLinuxARM-aarch64-latest.tar.gz`, checked
   against its `.md5`; reused for a week) and unpacks it.
2. Runs `image/setup.sh` inside it with `arch-chroot`. It has to get to its last line, which leaves
   a marker (`/kirk-src/setup-complete`) that `build.sh` checks; otherwise the build stops. That adds the Asahi ALARM repository and its
   signing key, swaps the generic kernel for `linux-asahi` + `asahi-meta` + `asahi-desktop-meta`,
 installs the desktop (Kirkshell's packages come from `usr/share/kirkshell/packages`), builds the GRUB image, writes fstab, installs `overlay/installed`,
   rebuilds the initramfs and enables the services. Packages in its `OPTIONAL` list (Timeshift,
   grub-btrfs, ufw, fastfetch and a few more) are skipped with a warning if Arch Linux ARM doesn't
   have them; everything else is required.
3. Makes `root.img`: Btrfs with the kirki subvolumes `@`, `@home`, `@log` and `@cache`, written with
   zstd compression to keep the image small, then runs `grub-mkconfig` on it.
4. Zips `root.img`, the EFI partition files (`esp/`) and `kirki.icns` into
   `out/kirki-VERSION-asahi.zip`, and writes `installer_data.json`, `install.sh` and checksums.

**Size:** GitHub release files must be under 2 GiB, and the workflow stops if the zip is bigger.
The package list in `image/setup.sh` is where to make room. The December 2026 test build came to
1923 MiB, with firmware for PC graphics and processors left out.

## Installing: `install.sh` and the Asahi installer

`asahi/install.sh` is published with each release, so the install command always runs the newest
one. It:

1. downloads `installer_data.json` from the newest release,
2. downloads the image named in its `kirki` block to `/tmp/kirki-download` (resumable) and checks
   its SHA-256,
3. downloads the Asahi installer as Asahi ALARM publishes it (`asahi-alarm.org/latest`), and
4. starts it with `REPO_BASE` pointing at the local copy.

Why download first: the Asahi installer reads the zip over HTTP with range requests, and when it
follows a redirect it keeps only the path and drops the query string. GitHub's release downloads
redirect to signed URLs whose signature is in the query string, so the installer can't read them.
Giving it a local file avoids that, and means GitHub Releases is the only hosting kirki needs.

`installer_data.json` follows the Asahi installer's format: one OS entry with a 500 MB EFI partition
(`copy_firmware`, `copy_installer_data`, files from `esp/`) and the root partition (`root.img`,
`expand`: it takes the rest of the space you give kirki). The top-level `kirki` block is ours;
the installer ignores it.

### Testing an image

Build it, then on an Apple Silicon Mac, from the folder with the `out/` files:

    KIRK_INSTALLER_DATA=file://$PWD/out/installer_data.json KIRK_PACKAGE=$PWD/out/kirki-*-asahi.zip sh out/install.sh

Or publish a **draft** release from the workflow: drafts aren't "latest", so nobody else gets them.
Point `KIRK_INSTALLER_DATA` at the draft's `installer_data.json` (download it first; draft files need
you to be signed in).

## The first start

The image has no accounts (Arch Linux ARM's `alarm` account is removed and root is locked).
`kirk-setup.service` runs before the login screen (`Before=display-manager.service`) and shows
**Calamares** full screen in the `cage` compositor, configured in
`overlay/installed/usr/share/calamares-kirkus/`: welcome, language and time zone (suggested from
`ipapi.co`, as kirkus does on PCs), keyboard, and the account. It's the same approach and the same
Calamares package as Asahi ALARM's own first-boot setup, without its "choose a desktop" step.

- `kirk-setup` reads the Mac's keyboard type from the device tree (as Asahi does) and pre-selects the
  matching layout.
- When Calamares has made the account, `kirk-setup-finish` records the install date in
  `/etc/kirk-release`, locks root, writes `/var/lib/kirkus/setup-done` and disables the service. Then
  the login screen starts.
- `kirk-keyboard-default` gives the desktop the keyboard layout chosen there.
- If Calamares is closed or crashes before that, it's shown again (three times), and then at the
  next start. Weekly updates and release updates wait until setup is done.
- Logs: `journalctl -u kirk-setup`.

## Hardware detection

`kirk-detect` reads the device tree, since Apple Silicon Macs have no DMI tables:

| Variable | From |
|---|---|
| `KIRK_APPLE_SILICON` | `apple,arm-platform` in `/proc/device-tree/compatible` |
| `KIRK_MODEL` | `/proc/device-tree/model`, e.g. "Apple MacBook Air (M1, 2020)" |
| `KIRK_CHIP` | the `apple,tNNNN` entry, e.g. t8103 (M1), t8112 (M2), t6020 (M2 Pro) |
| `KIRK_LAPTOP` | a system battery in `/sys/class/power_supply` (Asahi calls it `macsmc-battery`) |

The battery and power checks (`kirk-auto-update`, `kirk-touchpad-setup`) go by
a power supply's `type` rather than its name, so they work with Asahi's `macsmc-battery` and
`macsmc-ac`. Everything else Mac-specific (keyboard, Touch Bar, speakers, firmware) comes from the
Asahi packages; kirki doesn't add its own fixes. `speakersafetyd` is enabled, since the speakers stay
off without it.

## Applying changes to an installed system

Get the project onto the Mac (`git clone https://github.com/goseahawk/kirki.git`, or `git pull`),
then from its folder:

    sudo ./apply-to-installed.sh

It takes a snapshot, brings all packages to the newest and adds missing ones, then installs the same files and
settings as the image. If the packages can't be updated, or Arch Linux ARM's Hyprland or Quickshell is still older
than Kirkshell needs, it stops before changing any of kirki's files. It never touches the EFI partition, and
refuses to run on anything but an Apple Silicon Mac (`KIRK_FORCE=yes` overrides that), so a PC can't pick up this
project by mistake.

## How updates work

As on kirkus (`kirk-update` does every update; `kirk-auto-update` starts it; Kirkshell Settings > Updates shows it),
with one big difference: **there's no Arch date.** kirkus takes its packages from one day of the Arch Linux Archive.
Arch Linux ARM and Asahi ALARM keep no old packages, so kirki always has the newest ones. It works like kirkus's
Arch mode, for good:

- `kirk-update --status` always says `ARCH_MODE=yes`, which is what the pages in Kirkshell Settings and
  `backend.py` go by, and the history has `arch` as each update's day. There is no switch for it,
  no `kirk-mirrorlist`, `arch-date` or catching up in steps.
- **Nothing goes back to an earlier version.** `kirk-update --goto` only takes a newer one (for a version the Mac
  went back from by restoring a snapshot, which isn't installed by itself). The way back is a snapshot.
- Automatic updates install a new kirki version once it's out, and update packages and apps once a week. Both wait
  while Arch has posted news since the last update (Arch Linux ARM follows Arch), and until setup is done.
- `archlinuxarm-keyring` and `asahi-alarm-keyring` are updated first, then everything else.
- Packages Arch Linux ARM has dropped are only removed if they were packaged there (`archlinuxarm.org`), nothing
  needs them any more, and they were never installed by hand.
- Releases come from `REPO=goseahawk/kirki` in `/etc/kirk-update.conf`.
- The pre-upgrade snapshot hook also covers `linux-asahi`, `m1n1`, `uboot-asahi`, `asahi-scripts` and
  `asahi-fwextract`.

GRUB on the EFI partition is the one from the image, whatever the grub package does (kirkus's `kirk-grub-update`
isn't here: kirki never writes to the EFI partition). So the boot menu doesn't have kirkus's separate page for
snapshots; they're a normal submenu.

## Kirkshell

kirki has its own Kirkshell in `kirkshell/source`: kirkus's, with kirki's name in what people see, and other words on
the update pages (no Arch mode, no going back). Change it there, then run `kirkshell/update.sh`, which writes the
copies in `overlay/installed`. New versions of Kirkshell come by way of kirkus.

Window title bars and older apps' tray icons are small programs that only fit the exact Hyprland they were built
for. kirkus has them built by a workflow, for x86. Here `image/setup.sh` builds them while making the image, into
`/usr/lib/kirkus/kirkshell`; if that fails, or Hyprland is updated later, Kirkshell builds its own on the Mac at the
next login (a minute or two, and online the first time). They're never in the repository.

## Following kirkus

kirki is kirkus for Macs with Apple silicon, and has the same versions: kirki 26.12.31 is kirkus 26.12.31, with the
newest packages from Arch Linux ARM. The **Follow kirkus** workflow sees to it. Every hour it looks for a new
release of kirkus, and then:

1. `tools/follow-kirkus.py VERSION` brings over what changed since the commit in `kirkus-version`. It merges each
   file three ways, with the shown name changed to kirki first, and runs `kirkshell/update.sh`.
2. `tools/check.sh` checks the result. It can't try the desktop: kirkus's own workflows did, on x86.
3. It commits that to main, builds the image and publishes it under the same version, with kirkus's release notes
   (without what's about PCs). Every Mac with kirki installs it within hours.

If a change clashes with kirki's own, or the checks or the build fail, nothing is published and it opens an issue. A
clash: run `tools/follow-kirkus.py VERSION` on a copy, keep both changes in the files it names, run
`kirkshell/update.sh` and `tools/check.sh`, commit and push to main; the workflow does the rest. The rest it tries
again once a day. The update scripts (`kirk-update`, `kirk-auto-update`, `backend.py`, the Updates page) differ most
from kirkus's, so that's where to expect clashes.

The commit's message also lists what changed in kirkus but isn't brought over, because kirki has its own (`BY_HAND`
in the script): the guide, the website, branding, the build, and the installer's package list, whose counterpart
is `image/setup.sh`. Look at it now and then. To hold kirki back: Actions → Follow kirkus → … → Disable workflow.

Left out on purpose:

- the Arch date and all that belongs to it: `arch-date`, `kirk-mirrorlist`, the weekly release, the long jump test
- `kirk-grub-update` and `snapshots.txt`; writing to the EFI partition
- moving over from KDE Plasma: no kirki with Plasma was ever released
- the live USB, the text installer, and drivers and fixes for PCs and Intel Macs
- the Kirkshell and Pictures workflows, which need Arch's x86 packages

## Versions and releases

kirki's versions are kirkus's (see "Following kirkus"). A build of kirki's own in between, for a fix that's only
about Macs, adds a number to the latest one: `26.12.31.1`. **Build image** picks that by itself when the version is
left empty. Tag releases with the bare version. A release must contain every file in `out/`:
`install.sh`, `installer_data.json` and the zip with its checksum. The workflow does this.

Published releases reach every installed system by themselves within hours, and new installs at
once (the install command follows "latest"). Test with a draft first.

## The website

`site/` is the website, at https://goseahawk.github.io/kirki/, made from kirkus's: plain HTML and
CSS, with DM Sans bundled (SIL Open Font License, `site/fonts/OFL.txt`) so nothing loads from other
sites. Instead of a download button it shows the install command with a Copy button. The command
never changes, since it always follows the latest release. `release.js` asks GitHub's API for the
latest release and shows its version, download size and date under it; if that fails, the plain
description stays. So publishing a release updates the website by itself.

Any change to `site/` on main is published by the **Website** workflow. One-time setup: Settings →
Pages → Source: **GitHub Actions**.

## Not yet confirmed on real hardware

Everything here has only been checked by syntax checks and by running the scripts against mock commands and fake
device trees. The image builds on GitHub (December 2026). Not yet confirmed on a Mac: the install from macOS, the first start (GRUB theme
and splash under U-Boot, Plymouth, the setup window), Kirkshell on Asahi's graphics (Hyprland, its title bars and
tray icons, sleep, screens with a notch), and updates.
