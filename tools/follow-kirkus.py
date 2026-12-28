#!/usr/bin/env python3
"""Brings a new version of kirkus over to kirki: everything that changed in kirkus since the version named in
kirkus-version, with kirki's own changes kept.

    tools/follow-kirkus.py 26.12.31        that version (a release's tag)
    tools/follow-kirkus.py main            what's in kirkus now, released or not
    KIRKUS_REPO=~/kirkus tools/follow-kirkus.py main      from a copy on this computer
    tools/follow-kirkus.py --notes < NOTES                kirki's release notes, from kirkus's

Each file is merged three ways, as git does it. In kirkus's two versions of a file, the name people see becomes
kirki first (shown_name, below), so only real changes are left. Then it runs kirkshell/update.sh and notes the new
version in kirkus-version. It commits nothing.

It exits with 3 if one of kirkus's changes and one of kirki's change the same lines. Those files then have git's
marks (<<<<<<<) in them: keep both changes, run kirkshell/update.sh and commit it all. The Follow kirkus
workflow runs this for each release of kirkus. DEVELOPMENT.md, "Following kirkus".
"""
import fnmatch, os, re, subprocess, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MARK = os.path.join(ROOT, "kirkus-version")
REPO = os.environ.get("KIRKUS_REPO", "https://github.com/goseahawk/kirkus")

# Only about PCs, Arch's x86 packages or the Arch date, or made here by kirkshell/update.sh: never brought over.
# (In these patterns, * also stands for folders.)
LEFT_OUT = """
arch-date arch-date-history .github/* .gitignore tools/* overlay/hardware/*
kirkshell/check.sh kirkshell/ci.sh kirkshell/merge.sh kirkshell/mock-hyprland.py
overlay/installed/usr/share/kirkshell/* overlay/installed/usr/share/sddm/themes/kirkshell/*
overlay/installed/usr/lib/kirkus/* overlay/installed/usr/share/licenses/hyprland-plugins/*
overlay/installed/usr/local/bin/kirk-grub-update overlay/installed/usr/local/bin/kirk-mirrorlist
overlay/installed/usr/local/bin/kirk-new-desktop overlay/installed/etc/pacman.d/hooks/kirk-grub.hook
overlay/installed/etc/xdg/autostart/kirk-new-desktop.desktop
overlay/installed/boot/grub/themes/kirkus/snapshots.txt
""".split()

# kirki has its own of these, or none. What changed in them may matter to kirki too, but a release doesn't wait for it:
# this names them, for someone to look at.
BY_HAND = """
README.md UPDATING.md DEVELOPMENT.md CLAUDE.md LICENSE docs/* site/* branding/* build.sh build-docker.sh
overlay/airootfs/* *.png *.webp *.svg
""".split()

NAME = re.compile(r"""(?<![\w/.\-@=`$#])kirkus(?=(?:'s|’s)?(?:[ ,;:)!?\n…"]|\.(?:\s|$|["'])|$))""")
# "kirkus" after one of these is an ID (a theme, an icon, a name in a command)
ID_BEFORE = re.compile(r"""(call|[Ii]con|[Tt]hemes?|-u|-c|name|[Ii]d|[Kk]ey|>>>|<<<|bin|lookandfeel|--notify"""
                       r"""|kirk-login-preview|kirk-login-theme)[ =:"]+$""")


def shown_name(text):
    """The name people see, or read in a comment, becomes kirki. IDs stay (CLAUDE.md)."""
    def line(l):
        def one(m):
            before, after = l[:m.start()], l[m.end():]
            if after.startswith(":") and re.search(r"(#|//|/\*|\()\s*$", before):
                return "kirkus"          # the "kirkus:" marks on changes to Kirkshell's files
            if before.endswith('"') and after.startswith('"') or ID_BEFORE.search(before):
                return "kirkus"
            return "kirki"
        return NAME.sub(one, l)
    return "\n".join(line(l) for l in text.split("\n"))


def renamed(data):
    try:
        return shown_name(data.decode()).encode()
    except UnicodeDecodeError:
        return data


def git(*args, **kw):
    return subprocess.run(["git", "-C", ROOT, *args], check=True, stdout=subprocess.PIPE, **kw).stdout


def matches(path, patterns):
    return any(fnmatch.fnmatchcase(path, p) for p in patterns)


def tree(commit):
    """{path: (mode, blob)}"""
    out = {}
    for entry in git("ls-tree", "-rz", "--full-tree", commit).decode().split("\0"):
        if entry:
            info, path = entry.split("\t", 1)
            mode, _type, blob = info.split()
            out[path] = (mode, blob)
    return out


def fetch(ref):
    subprocess.run(["git", "-C", ROOT, "fetch", "-q", "--no-tags", "--depth=1", REPO, ref], check=True)
    return git("rev-parse", "FETCH_HEAD^{commit}").decode().strip()


def merge(ours, base, theirs):
    """(the merged file, whether it clashes)"""
    with tempfile.TemporaryDirectory() as d:
        names = []
        for name, data in (("kirki", ours), ("before", base), ("kirkus", theirs)):
            names.append(os.path.join(d, name))
            with open(names[-1], "wb") as f:
                f.write(data)
        r = subprocess.run(["git", "merge-file", "-p", "-L", "kirki", "-L", "before", "-L", "kirkus", *names],
                           stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        if r.returncode > 127:           # not text
            return ours, True
        return r.stdout, r.returncode != 0


def read(path):
    if os.path.islink(path):
        return os.readlink(path).encode()
    if os.path.isfile(path):
        with open(path, "rb") as f:
            return f.read()
    return None


def write(path, mode, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if os.path.lexists(path):
        os.remove(path)
    if mode == "120000":
        os.symlink(data.decode(), path)
        return
    with open(path, "wb") as f:
        f.write(data)
    os.chmod(path, 0o755 if mode == "100755" else 0o644)


def follow(ref):
    if git("status", "--porcelain"):
        sys.exit("Commit your changes first (or put them aside: git stash).")
    with open(MARK) as f:
        mark = f.read()
    has = dict(re.findall(r"^(\w+)=(.*)$", mark, re.M))
    is_version = re.fullmatch(r"\d\d\.\d\d\.\d\d(\.\d+)?", ref)
    old = fetch(has["commit"])
    new = fetch(f"refs/tags/{ref}" if is_version else ref)
    before, after = tree(old), tree(new)
    merged, clashes, by_hand = [], [], []

    for path in sorted(before.keys() | after.keys()):
        was, now = before.get(path), after.get(path)
        if was == now or matches(path, LEFT_OUT):
            continue
        if matches(path, BY_HAND):
            by_hand.append(path)
            continue
        here = os.path.join(ROOT, path)
        ours = read(here)
        content = lambda f: None if f is None else renamed(git("cat-file", "blob", f[1]))
        base, theirs = content(was), content(now)
        if ours is None and was is not None:      # kirki doesn't have this file
            by_hand.append(path)
        elif now is None:                         # gone from kirkus
            if ours == base:
                os.remove(here)
                merged.append(path)
            else:
                clashes.append(f"{path} (gone from kirkus; kirki's own version is still there)")
        else:
            mode = now[0]
            if was is not None and was[0] == now[0] and not os.path.islink(here):
                mode = "100755" if os.access(here, os.X_OK) else "100644"
            if ours is None or ours == base:
                result, clash = theirs, False
            elif ours == theirs or base == theirs:
                result, clash = ours, False
            elif "120000" in (mode, was and was[0]):
                result, clash = ours, True
                mode = "120000" if os.path.islink(here) else mode
            else:
                result, clash = merge(ours, base or b"", theirs)
            write(here, mode, result)
            (clashes if clash else merged).append(path)

    mark = re.sub(r"^commit=.*$", f"commit={new}", mark, flags=re.M)
    if is_version:
        mark = re.sub(r"^version=.*$", f"version={ref}", mark, flags=re.M)
    with open(MARK, "w") as f:
        f.write(mark)

    def say(title, paths):
        if paths:
            print(f"\n{title}\n" + "\n".join(f"  {p}" for p in paths))
    print(f"kirkus {has['version']} ({old[:7]}) -> {ref} ({new[:7]})")
    say("Brought over:", merged)
    say("Changed in kirkus, but not brought over (see if kirki needs any of it):", by_hand)
    say("These clash with kirki's own changes:", clashes)
    sys.stdout.flush()
    if clashes:
        sys.exit(3)
    subprocess.run([os.path.join(ROOT, "kirkshell/update.sh")], check=True)


def notes(text):
    """kirkus's release notes, without what's about PCs, Arch's packages of the day and the ISO"""
    text = text.replace("\r", "").split("<!-- end of notes -->")[0]
    keep, packages = [], False
    for line in text.split("\n"):
        if line.startswith("Newer system software"):
            packages = True              # the list below it has Arch's x86 versions
        elif packages and line and not line.startswith("- "):
            packages = False
        if packages or re.search(r"of Arch's packages changed|^System software: Arch|\bISO\b|\bUSB\b|start screen"
                                 r"|^- Install|\binstaller\b|Arch mode|Intel", line):
            continue
        keep.append(shown_name(line))
    text = re.sub(r"\n{3,}", "\n\n", "\n".join(keep)).strip()
    return (text + "\n\n" if text else "") + "The newest system software from Arch Linux ARM and Asahi Linux."


if __name__ == "__main__":
    if sys.argv[1:] == ["--notes"]:
        print(notes(sys.stdin.read()))
    elif len(sys.argv) == 2 and not sys.argv[1].startswith("-"):
        follow(sys.argv[1])
    else:
        sys.exit(__doc__)
