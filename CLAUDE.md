# kirki: notes for Claude

This repo (github.com/goseahawk/kirki) is kirki, the Apple Silicon (M1/M2) port of kirkus
(github.com/goseahawk/kirkus), a simple, easy-to-use Arch Linux distribution with the owner's own desktop,
Kirkshell (Hyprland and Quickshell, with KDE's apps). Here
it's built on Arch Linux ARM with Asahi ALARM's kernel and Mac support: a disk image the Asahi
installer writes from macOS, a setup window (Calamares) on the first start, and the same desktop,
branding and self-updating as kirkus. How it works inside is in `DEVELOPMENT.md`; read that before
changing anything.

- **kirki is just kirkus on an Apple Silicon Mac, and follows its versions.** The Follow kirkus workflow brings each
  kirkus release over (`tools/follow-kirkus.py`) and publishes it under the same version. So make shared changes in
  kirkus, not here, and keep kirki's own differences few and small: each is a possible clash. Hardware, boot and
  update scripts differ on purpose. DEVELOPMENT.md → "Following kirkus" has what's left out. For anything about the shared desktop, kirkus's
  CLAUDE.md and DEVELOPMENT.md hold here too.
- The name shown to people is **kirki** everywhere (os-release, boot menu, setup window, theme names,
  website, release files). Internal IDs keep kirkus's names so changes carry over between the two:
  theme IDs (icon/SDDM/Plymouth theme folders, `KirkusDark`), QML names (`qs.kirkus`, `Kirkus.qml`),
  folders like `/usr/share/kirkus` and `calamares-kirkus`, the `kirk-*` commands. Never rename an ID to kirki; change display names (`Name=`, `"Name"`) only.

## Working with the owner

- The owner usually wants each change committed and pushed to `main` when it's done, with a clear
  commit message. Commits use the owner's GitHub noreply address. Never put the owner's personal
  email address in the repo, commits or anything sent to an outside service.
- For appearance and branding changes (logo, colours, splash, login screen, wallpaper, themes), keep
  commit messages vague, e.g. "Update branding" or "Appearance tweaks". Don't describe the details.
- Keep replies short and plain: what changed, anything to watch out for, and what the owner needs to
  do (usually: publish a release, or run `sudo kirk-update --main` on the Mac).
- For visual changes (logo, splash, login screen), render previews and offer a few options to choose
  from before applying.
- The owner's own kirkus computer is a 2015 MacBook Air (Intel), which runs kirkus, not
  this port.

## Docs

- `README.md`, `docs/` and `UPDATING.md` are for **users**: plain steps, no internals, no maintainer notes.
  Don't add lines about small internal features. They and `site/` are laid out and worded like kirkus's
  (American spelling, short sentences).
- Pictures (`docs/pictures/`, `site/pictures/`) are kirkus's, and only ones that don't show its name. Better ones
  need a Mac with kirki.
- `DEVELOPMENT.md` is for maintainers: internals, the release process and the project layout.
- License stays the last section of the README, after "Building the image yourself".

## Rules that matter

- **Versions** are kirkus's: `YY.MM.DD`, or `YY.MM.DD.N`. kirki's own builds in between add the next `.N` to the
  latest one. `kirkus-version` is written by `tools/follow-kirkus.py`. Release tags are the
  bare version (no `v`). `kirk-update` compares versions with `sort -V`.
- **Published releases go to every installed system automatically** (within hours),
  and to every new install (the install command follows the latest release). Test with a draft
  release or "Just build" in the Build image workflow first.
- A release needs all of `out/`: `install.sh`, `installer_data.json`, the zip and its checksum. The
  zip must stay under 2 GiB (GitHub's limit).
- Never write a Mac's EFI variables, and never touch the EFI partition or the macOS-side stub from
  `apply-to-installed.sh`. Keep the `asahi` mkinitcpio hook first after `base`.
- The Asahi installer can't follow GitHub's redirects (it drops the query string), which is why
  `asahi/install.sh` downloads the image first. Don't point `installer_data.json` at a GitHub URL.
- **No Arch date here:** Arch Linux ARM keeps no old packages, so kirki always works like kirkus's Arch mode
  (`kirk-update --status` says `ARCH_MODE=yes`), always updates everything, and can't go back to an earlier
  version; snapshots are the way back. Only ever add to the history format and the `--status` keys.
- **`kirk-update` does every update**, one at a time; other scripts don't run `pacman -Syu`.
- **Kirkshell** is in `kirkshell/source`; `kirkshell/update.sh` writes the copy in `overlay/installed`: never edit
  that by hand. Never commit built parts (`usr/lib/kirkus`): kirkus's are x86, and the image makes its own.
- `apply-to-installed.sh` copies the whole `overlay/installed` tree (files in its `KEEP` list, like
  `/etc/kirk-update.conf`, are only installed when missing). It has no migration code for old names;
  keep it that way.
- Packages go in `image/setup.sh`: `PKGS` (required) or `OPTIONAL` (skipped with a warning if Arch
  Linux ARM lacks them). Check a package exists for aarch64 before adding it.
- kirki's pages in Kirkshell Settings are in `kirkshell/source/quickshell/kirkus`. App menu entries are
  `.desktop` files in `overlay/installed/usr/share/applications/`. Discover's "Software Update" page is hidden in
  `/etc/xdg/kdeglobals`.

## Branding

- The mark is a vulture (the bird) with a purple head. The logo files are in `branding/build/`:
  `logo.svg` (lockup on light), `logo-dark.svg` (on dark), `logo-one-color.svg`, `icon.svg` (app
  icon: the bird on a purple rounded square), `mark.svg` (one-colour bird), `mark-color.svg` and
  `mark-dark.svg` (the bird cut out of the two lockups). The wordmark is DM Sans Bold, always
  lowercase; DM Sans is bundled in `overlay/installed/usr/share/fonts/kirkus/`.
- `branding/tools/make-screens.py` builds every screen image, the wallpaper and the app icon from
  those files; `make-fastfetch-logo.py` and `make-icns.py` do the rest. Rerun them after any
  logo change, copy the three files in `site/` and the setup window's `icon.png` and `welcome.png`,
  and check that the login and boot menu bird are pixel-identical.
- How the desktop looks is Kirkshell's. kirki brings the colour schemes, icons (Breeze with the bird as KDE's start
  icon) and wallpaper, all called kirki, with kirki Light as the twin.
- Kirkshell's icons are Conflux, by MoshiurRahmanAdib (GPL-3.0). Each account downloads them from their author's
  page: never put them in this repo, and name their author wherever they're mentioned.
- The colour schemes, `/etc/xdg/kdeglobals` and Konsole's profile come from
  `branding/tools/make-color-schemes.py`.
- The wallpaper is "Quiet": flat Ink with a large bird one shade lighter (flat Graphite `#2e2f34` for the light
  look), as the package `/usr/share/wallpapers/kirkus`. No gradients (the owner found the old one cheap; they band
  on real screens). Kirkshell recolours exactly its greys for light mode: don't change them.
- SVG icons must suit Qt's strict SVG reader: self-closing elements, nothing nested oddly, no filters. A file Qt
  rejects shows nothing at all.
- Every screen is Ink and centres its image at `x = W/2`, `y = H/2 - 50`, with even image sizes:
  GRUB background = the bird; boot splash (Plymouth) = the word "kirki", fading in; kirki's own login
  screen (SDDM) = the bird at 30% opacity. The login screen in use is Kirkshell's, like its lock screen.
- Palette: Ink `#16171b`, Bone `#f3efe6`, purple `#9b6ef3` (`#8852f1` behind white words, `#b294f7` for words on Ink).
  Amber `#f2a93b` is only for warnings and the terminal's yellow.

## Testing

There's no way to boot kirki or build the image from here (no ARM machine, and Arch Linux ARM's
servers are blocked), so:

- `tools/check.sh` syntax-checks every script, validates XML/JSON and runs the Kirkshell tests that work anywhere.
- Test scripts against mocks of the commands they call (pacman, nmcli, gdbus, curl, kdialog), with
  paths redirected to a temporary folder, covering each case. `kirk-detect` takes
  `KIRK_DT` / `KIRK_SYS` for a fake device tree and sysfs.
- `asahi/install.sh` can be run on Linux with mocks of curl, uname, shasum, df, sudo and caffeinate,
  after replacing its `/System` check and its `PATH` line in a copy.
- The Asahi ALARM repository's package and file lists can be downloaded from
  github.com/asahi-alarm/asahi-alarm/releases/download/aarch64/ (`asahi-alarm.db`, `.files`).
- Say clearly what has only been tested that way.
- The desktop and its pages are tested in kirkus's project, on Arch's x86 packages. `kirkshell/source/tests` has
  Kirkshell's own tests. `kirk-update`, `kirk-auto-update` and `backend.py` take `KIRK_TEST_ROOT`,
  `KIRK_TEST_BIN` and the other `KIRK_TEST_*` variables, as in kirkus.

Not yet confirmed on real hardware: everything specific to this port (see the end of
DEVELOPMENT.md), plus, as on kirkus, tap to click and weekly automatic updates.
