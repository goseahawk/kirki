#!/usr/bin/env python3
# The program behind System Update's window (shell.qml), which only shows what this says and passes on what's
# clicked. The work itself is done by kirk-update, as root (through pkexec) and as a background service, so
# closing the window never stops an update.
#
# It reads "kirk-update --status", /run/kirkus/status (progress), /run/kirkus/update.log and
# /var/log/kirkus/history, and asks GitHub which versions there are. In Arch mode, Arch's news too.
#
# It writes a line of JSON whenever something changes, with one or more of:
#   "now"       what the window shows: see Backend.now
#   "versions"  the kirki versions, newest first: see Backend.versions
#   "history"   this computer's updates, newest first: see history
#   "log"       new lines of a running update's output, once "log" was asked for ("fresh": from the start)
# and reads lines of JSON from the window: {"do": "check"}, {"do": "update"}, {"do": "goto", "version": "..."},
# {"do": "auto", "mode": "yes|notify|no"}, {"do": "arch", "on": true}, {"do": "days"}, {"do": "log", "on": true},
# {"do": "restart"}.
#
# For testing only: KIRK_TEST_ROOT (a folder standing in for /), KIRK_TEST_BIN (instead of /usr/local/bin),
# KIRK_TEST_GITHUB (a folder with releases.json and <version>/arch-date, standing in for GitHub),
# KIRK_TEST_ARCHNEWS (a file standing in for Arch's news feed) and KIRK_TEST_PKEXEC (instead of pkexec).
import concurrent.futures
import datetime
import email.utils
import html
import json
import locale
import os
import queue
import re
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET

ROOT = os.environ.get("KIRK_TEST_ROOT", "")
BIN = os.environ.get("KIRK_TEST_BIN", "/usr/local/bin")
TEST_GITHUB = os.environ.get("KIRK_TEST_GITHUB", "")
PKEXEC = os.environ.get("KIRK_TEST_PKEXEC", "pkexec")
ARCH_NEWS = os.environ.get("KIRK_TEST_ARCHNEWS", "https://archlinux.org/feeds/news/")
RUN = ROOT + "/run/kirkus"
LOG = RUN + "/update.log"
HISTORY = ROOT + "/var/log/kirkus/history"
VERSION_RE = re.compile(r"\d{2}\.\d{2}\.\d{2}(\.\d+)?")
DAY_RE = re.compile(r"\d{4}-\d{2}-\d{2}")
# Instead of a version's Arch day: it names none; still being asked; no connection
NO_DAY, ASKED, FAILED = "none", "asked", "failed"
WHY_NOT = {NO_DAY: "It's from before kirki chose its own system software, so it can't be installed here.",
           ASKED: "Checking whether this computer can use it…",
           FAILED: "Couldn't check whether this computer can use it."}
AUTO = {"yes": "on", "notify": "notify", "no": "off"}   # the setting, and what kirk-auto-update calls it
SHOWN_VERSIONS = 15
SHOWN_HISTORY = 200
MONTHS = ("January February March April May June July August September October November December").split()
DAYS = "Monday Tuesday Wednesday Thursday Friday Saturday Sunday".split()


def month_first():
    """Whether dates have the month before the day here, as the panel's date has it: "December 1"."""
    try:
        locale.setlocale(locale.LC_TIME, "")
        short = locale.nl_langinfo(locale.D_FMT)
    except (locale.Error, ValueError):
        return True
    return min(short.find(x) % 99 for x in ("%m", "%b", "%D")) < min(short.find(x) % 99 for x in ("%d", "%e"))


MONTH_FIRST = month_first()


# ------------------------------------------------------------------------------------------- helpers
def is_version(v):
    return bool(v) and VERSION_RE.fullmatch(v) is not None


def vkey(v):
    return tuple(int(x) for x in v.split("."))


def newer(a, b):
    return vkey(a) > vkey(b)


def number(v, default=0):
    try:
        return int(v)
    except (TypeError, ValueError):
        return default


def parse_kv(text):
    d = {}
    for line in text.splitlines():
        k, sep, v = line.partition("=")
        if sep:
            d[k.strip()] = v.strip()
    return d


def day_and_month(d):
    return f"{MONTHS[d.month - 1]} {d.day}" if MONTH_FIRST else f"{d.day} {MONTHS[d.month - 1]}"


def nice_day(iso):
    """2026-12-01 -> December 1, 2026 (or 1 December 2026)"""
    try:
        d = datetime.date.fromisoformat(iso)
    except (TypeError, ValueError):
        return iso or ""
    return f"{day_and_month(d)}{',' if MONTH_FIRST else ''} {d.year}"


def when_day(epoch):
    """Today, Yesterday, Thursday, December 3 (or Thursday, 3 December), or with the year for another one."""
    try:
        d = datetime.date.fromtimestamp(epoch)
    except (ValueError, OverflowError, OSError):
        return ""
    ago = (datetime.date.today() - d).days
    if ago in (0, 1):
        return ("Today", "Yesterday")[ago]
    if d.year != datetime.date.today().year:
        return nice_day(d.isoformat())
    return f"{DAYS[d.weekday()]}, {day_and_month(d)}"


def words(text):
    """A line of Markdown for the window: bold, italic and links as Qt's StyledText has them, the rest plain."""
    text = html.escape(text, quote=False)
    text = re.sub(r"`([^`]+)`", r"\1", text)
    text = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", text)
    text = re.sub(r"(?<![\w*])\*([^*\s][^*]*)\*(?![\w*])", r"<i>\1</i>", text)
    return re.sub(r"\[([^\]]+)\]\((https://[^)\s\"]+)\)", r'<a href="\2">\1</a>', text)


def read_notes(body, version):
    """What a release says is new, as paragraphs and points: [{"text": ..., "point": True}, ...]. Without the
    install instructions that the release page has too, pictures, and what the window says itself."""
    body = (body or "").replace("\r\n", "\n")
    for marker in ("<!-- end of notes -->", "**Install:**"):
        i = body.find(marker)
        if i >= 0:
            body = body[:i]
    body = re.sub(r"!\[[^\]]*\]\([^)]*\)|<!--.*?-->|</?[a-zA-Z][^>\n]*>", "", body, flags=re.S)
    found, paragraph, blank = [], [], False

    def end():
        if paragraph:
            found.append({"text": words(" ".join(paragraph)), "point": False})
            paragraph.clear()
    for line in body.split("\n"):
        line = line.strip()
        point = re.match(r"(?:[-*+]|\d+[.)])\s+(.*)", line)
        heading = re.match(r"#+\s+(.*)", line)
        if not line or line == f"kirki {version}" or line.startswith("System software: Arch Linux packages from"):
            end()
        elif point:
            end()
            found.append({"text": words(point.group(1)), "point": True})
        elif heading:
            end()
            found.append({"text": f"<b>{words(heading.group(1))}</b>", "point": False})
        elif found and found[-1]["point"] and not paragraph and not blank:
            found[-1]["text"] += " " + words(line)      # a point that goes on
        else:
            paragraph.append(line)
        blank = not line
    end()
    return found


def one_line(text):
    """What a command said, short enough for a line under a setting."""
    lines = [line.strip() for line in (text or "").splitlines() if line.strip()]
    return lines[-1][:200] if lines else ""


# ------------------------------------------------------------------------------------ this computer
def local_state():
    try:
        out = subprocess.run([BIN + "/kirk-update", "--status"], capture_output=True, text=True,
                             timeout=30).stdout
    except (OSError, subprocess.SubprocessError):
        out = ""
    return parse_kv(out)


def run_state():
    """The progress file kirk-update writes, checked for an update that stopped without saying so."""
    try:
        with open(RUN + "/status", encoding="utf-8", errors="replace") as f:
            d = parse_kv(f.read())
            changed = int(os.fstat(f.fileno()).st_mtime)
    except OSError:
        return {}
    if d.get("STATE") == "running":
        pid = d.get("PID", "")
        if not (pid.isdigit() and os.path.exists(f"/proc/{pid}")):
            d["STATE"] = "failed"
            d["RESULT"] = d.get("RESULT") or "The update stopped unexpectedly."
            d["FINISHED"] = d.get("FINISHED") or str(changed)
    elif d.get("STATE") == "starting" and time.time() - number(d.get("STARTED")) > 90:
        d["STATE"] = ""                     # the service never took over
    return d


def plain(text):
    """Without a terminal's colors; what a progress line said last."""
    text = re.sub(r"\x1b\[[0-9;?]*[A-Za-z]", "", text)
    return [line.rstrip("\r").rpartition("\r")[2] for line in text.split("\n")]


class Log:
    """The running (or last) update's output, a piece at a time."""
    MOST = 200000

    def __init__(self):
        self.file = None        # which file: a new update starts a new one
        self.at = 0

    def read(self):
        """(whether it starts afresh, the whole lines since the last time)"""
        try:
            with open(LOG, "rb") as f:
                st = os.fstat(f.fileno())
                fresh = self.file != st.st_ino or st.st_size < self.at
                if fresh:
                    self.file, self.at = st.st_ino, max(0, st.st_size - self.MOST)
                f.seek(self.at)
                data = f.read(self.MOST * 2)
        except OSError:
            fresh, data = self.file is not None, b""
            self.file, self.at = None, 0
            return fresh, []
        whole = data.rfind(b"\n") + 1
        self.at += whole
        return fresh, plain(data[:whole].decode("utf-8", "replace"))[:-1]


def last_log_line():
    try:
        with open(LOG, "rb") as f:
            f.seek(0, 2)
            f.seek(max(0, f.tell() - 8192))
            lines = plain(f.read().decode("utf-8", "replace"))
    except OSError:
        return ""
    for line in reversed(lines):
        line = line.strip()
        if line and not line.startswith("=="):
            return line
    return ""


def describe(action, frm, to, ok=True):
    """What a line of the history was: done, or what didn't finish."""
    back = is_version(frm) and is_version(to) and newer(frm, to)
    new = is_version(to) and to != frm
    done, doing = {
        "install": (f"Installed kirki {to}", f"Installing kirki {to}"),
        "update": (f"Updated to kirki {to}", f"Updating to kirki {to}") if new else
                  ("Updated the system and apps", "Updating the system and apps"),
        "goto": (f"Went back to kirki {to}", f"Going back to kirki {to}") if back else
                (f"Switched to kirki {to}", f"Switching to kirki {to}"),
        "main": (f"Installed the newest changes (kirki {to})", "Installing the newest changes"),
        "arch-on": ("Turned on Arch mode", "Turning on Arch mode"),
        "arch-off": ("Turned off Arch mode", "Turning off Arch mode"),
    }.get(action, (action, action))
    return done if ok else f"{doing} didn't finish"


def history():
    """This computer's updates, newest first."""
    rows = []
    try:
        with open(HISTORY, encoding="utf-8", errors="replace") as f:
            for line in f:
                parts = line.rstrip("\n").split("\t")
                if len(parts) != 6 or not parts[0].isdigit():
                    continue
                when, action, frm, to, day, result = parts
                software = ("The newest system software from Arch Linux ARM" if day == "arch" else
                            f"System software from {nice_day(day)}" if day and day != "-" else "")
                rows.append({"when": int(when), "day": when_day(int(when)), "software": software,
                             "what": describe(action, frm, to, result == "ok"), "ok": result == "ok"})
    except OSError:
        pass
    return rows[::-1][:SHOWN_HISTORY]


# ------------------------------------------------------------------------------------------- GitHub
def fetch(url, timeout=20):
    req = urllib.request.Request(url, headers={"User-Agent": "kirkus-system-update",
                                               "Accept": "application/vnd.github+json"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def releases(repo):
    """Published kirki versions, newest first."""
    if TEST_GITHUB:
        with open(os.path.join(TEST_GITHUB, "releases.json"), encoding="utf-8") as f:
            data = json.load(f)
    else:
        data = json.loads(fetch(f"https://api.github.com/repos/{repo}/releases?per_page=50"))
    out = []
    for r in data:
        tag = r.get("tag_name") or ""
        if r.get("draft") or r.get("prerelease") or not is_version(tag):
            continue
        out.append({"version": tag, "notes": read_notes(r.get("body"), tag),
                    "published": (r.get("published_at") or "")[:10]})
    out.sort(key=lambda r: vkey(r["version"]), reverse=True)
    return out


def arch_date_of(repo, version):
    """The Arch day a version uses; NO_DAY for versions from before kirki chose its packages."""
    try:
        if TEST_GITHUB:
            with open(os.path.join(TEST_GITHUB, version, "arch-date"), encoding="utf-8") as f:
                text = f.read()
        else:
            text = fetch(f"https://raw.githubusercontent.com/{repo}/{version}/arch-date").decode()
    except FileNotFoundError:
        return NO_DAY
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return NO_DAY
        raise
    for line in text.splitlines():
        if DAY_RE.fullmatch(line.strip()):
            return line.strip()
    return NO_DAY


def arch_news(since):
    """Arch's news posted after `since` (epoch seconds), newest first, as (epoch, title, link)."""
    if ARCH_NEWS.startswith("/"):
        with open(ARCH_NEWS, "rb") as f:
            data = f.read()
    else:
        data = urllib.request.urlopen(urllib.request.Request(
            ARCH_NEWS, headers={"User-Agent": "kirkus-system-update"}), timeout=20).read()
    found = []
    for item in ET.fromstring(data).iter("item"):
        try:
            when = int(email.utils.parsedate_to_datetime(item.findtext("pubDate") or "").timestamp())
        except (TypeError, ValueError):
            continue
        link = (item.findtext("link") or "").strip()
        if when > since:
            found.append((when, (item.findtext("title") or "").strip(),
                          link if link.startswith("https://") else "https://archlinux.org/news/"))
    return sorted(found, reverse=True)


# ------------------------------------------------------------------------------------ what to show
class Backend:
    def __init__(self):
        self.events = queue.Queue()   # things to do in the main thread: functions, or None to stop
        self.pool = concurrent.futures.ThreadPoolExecutor(6)
        self.local = local_state()
        self.run = run_state()
        self.releases = None          # None until GitHub answers
        self.github_failed = False
        self.days = {}                # version -> its Arch day, or NO_DAY, ASKED or FAILED
        self.all_days = False         # the Versions page wants every version's
        self.news = []                # Arch's news since the last update (Arch mode)
        self.watching = False         # saw an update running while open
        self.asking = ""              # what waits for the password, or for its command: start, auto, arch
        self.problem = {"where": "", "text": ""}      # what went wrong, and by which of those
        self.log = None               # the update's output, while the window shows it
        self.polled = self.read_local = time.monotonic()
        self.sent = {}

    def later(self, then, fn, *args):
        """Run fn(*args) in another thread, then then(result, error) in this one."""
        def work():
            try:
                result, error = fn(*args), None
            except Exception as e:   # shown as "couldn't check"
                result, error = None, e
            self.events.put(lambda: then(result, error))
        self.pool.submit(work)

    # ---- state
    def busy(self):
        return self.run.get("STATE") in ("running", "starting")

    def repo(self):
        return self.local.get("REPO") or "goseahawk/kirki"

    def arch_mode(self):
        return self.local.get("ARCH_MODE") == "yes"

    def newest(self):
        return self.releases[0]["version"] if self.releases else ""

    def has_update(self):
        ver, n = self.local.get("VERSION", ""), self.newest()
        return bool(n) and (not is_version(ver) or newer(n, ver))

    def went_back(self):
        """From the newest version: it doesn't install by itself."""
        skip = self.local.get("SKIP", "")
        return is_version(skip) and not newer(self.newest(), skip)

    def check_github(self):
        self.github_failed = False
        self.later(self.got_releases, releases, self.repo())

    def got_releases(self, found, error):
        if error is not None:
            self.github_failed, self.releases = True, None
            return
        self.releases = found
        self.ask_days([self.newest(), self.local.get("PREVIOUS", "")])
        if self.all_days:
            self.ask_all_days()

    def day(self, version):
        """The Arch day a version uses, if it's known."""
        day = self.days.get(version, "")
        return day if DAY_RE.fullmatch(day) else ""

    def ask_days(self, versions):
        if self.arch_mode():        # (kirki, always: its versions name no day)
            return
        for v in versions:
            if is_version(v) and self.days.get(v, FAILED) == FAILED:
                self.days[v] = ASKED
                self.later(lambda day, _error, v=v: self.days.__setitem__(v, day or FAILED),
                           arch_date_of, self.repo(), v)

    def ask_all_days(self):
        self.all_days = True
        self.ask_days([r["version"] for r in (self.releases or [])[:SHOWN_VERSIONS]])

    def check_news(self):
        if not self.arch_mode():
            self.news = []
            return
        self.later(lambda news, error: setattr(self, "news", news if error is None else []),
                   arch_news, number(self.local.get("LAST_UPDATE")))

    def reread(self):
        self.local = local_state()
        self.read_local = time.monotonic()

    def poll(self):
        """Every second: an update's progress; and now and then, the rest."""
        self.polled = time.monotonic()
        before = self.busy()
        self.run = run_state()
        if self.busy():
            self.watching = True
            self.problem = {"where": "", "text": ""}
        elif before:                        # it just finished: new version, restart flag...
            self.reread()
            self.check_github()
            self.check_news()
        elif time.monotonic() - self.read_local > 30:
            self.reread()

    # ---- what the window shows
    def now(self):
        loc = self.local
        previous = loc.get("PREVIOUS", "")
        card = self.card()
        news = None
        if self.arch_mode() and self.news and not self.busy():
            news = {"title": self.news[0][1], "more": len(self.news) - 1, "link": self.news[0][2]}
        return {
            "version": loc.get("VERSION", ""),
            "about": self.about(),
            "card": card,
            "restart": loc.get("RESTART") == "yes" and not self.busy() and card["name"] != "restart",
            "news": news,
            "busy": self.busy(),
            "asking": self.asking,
            "problem": self.problem,
            "auto": loc.get("AUTO") if loc.get("AUTO") in AUTO else "yes",
            "arch": self.arch_mode(),
            "snapshots": loc.get("FS") == "btrfs",
            # only to a version that names its Arch day
            "previous": previous if self.day(previous) and not self.arch_mode() else "",
            "lastUpdate": number(loc.get("LAST_UPDATE")),
            "guide": f"https://github.com/{self.repo()}/blob/main/UPDATING.md",
        }

    def about(self):
        ver, day = self.local.get("VERSION", ""), self.local.get("ARCH_DATE", "")
        text = f"kirki {ver}" if ver else "kirki"
        if self.local.get("SOURCE", "").startswith("main"):
            text += " and unreleased changes"
        if self.arch_mode():
            return text + ", with the newest system software from Arch Linux ARM."
        return text + (f", with system software from {nice_day(day)}." if day else ".")

    def versions(self):
        rows = []
        for r in (self.releases or [])[:SHOWN_VERSIONS]:
            v = r["version"]
            rows.append({"version": v, "published": nice_day(r["published"]), "notes": r["notes"],
                         "here": v == self.local.get("VERSION"), "newest": v == self.newest(),
                         "update": v == self.newest() and self.has_update() and not self.went_back(),
                         "software": nice_day(self.day(v)), "whyNot": WHY_NOT.get(self.days.get(v, ASKED), "")})
        return rows

    def card(self):
        """What the big card says: {name, heading, body, and optionally button {text, primary, do}, whatsNew
        (there's something new to read about), details (there's output to show), progress (0 to 1, or -1 when
        there's no telling), line (what it's doing right now)}."""
        state = self.run.get("STATE")
        if self.busy():
            return self.running()
        if state in ("done", "failed") and (self.watching or
                                            time.time() - number(self.run.get("FINISHED")) < 15 * 60):
            return self.finished()
        return self.checked()

    def running(self):
        run = self.run
        n, total = number(run.get("STEP_NO")), number(run.get("STEPS"))
        step, line = run.get("STEP", ""), last_log_line()
        progress = -1
        m = re.search(r"\((\d+)/(\d+)\)", line)
        if n and total:
            part = min(1, int(m.group(1)) / int(m.group(2))) if m and int(m.group(2)) else 0
            progress = round((max(n, 1) - 1 + part) / total, 3) or -1
        carry_on = "You can keep using your computer, or close this window: the update carries on."
        if run.get("STATE") == "starting":
            return {"name": "running", "heading": "Starting…", "body": carry_on, "progress": -1}
        return {"name": "running", "heading": (run.get("TITLE") or "Updating") + "…",
                "body": (f"Step {n} of {total}: {step[:1].lower() + step[1:]}. " if n and total and step else "")
                + carry_on, "progress": progress, "line": line, "details": True}

    def finished(self):
        run = self.run
        result = run.get("RESULT", "")
        if run.get("STATE") == "failed":
            again = {"do": "goto", "version": run.get("TARGET")} \
                if run.get("ACTION") == "goto" and is_version(run.get("TARGET")) else {"do": "update"}
            return {"name": "failed", "heading": "The update didn't finish", "body": result, "details": True,
                    "button": {"text": "Try Again", "primary": True, "do": again}}
        if self.local.get("RESTART") == "yes":
            return {"name": "restart", "heading": "Restart to finish", "body": result, "details": True,
                    "button": {"text": "Restart Now", "primary": True, "do": {"do": "restart"}}}
        return {"name": "done", "heading": "Update finished", "body": result, "details": True}

    def checked(self):
        ver = self.local.get("VERSION", "")
        if self.github_failed:
            return {"name": "offline", "heading": "Couldn't check for updates",
                    "body": "Check that you're connected to the internet, then try again.",
                    "button": {"text": "Try Again", "primary": False, "do": {"do": "check"}}}
        if self.releases is None:
            return {"name": "checking", "heading": "Checking for updates…", "body": ""}
        # (one button in the accent color at most: a restart that's due has it)
        update = {"text": "Update Now", "primary": self.local.get("RESTART") != "yes", "do": {"do": "update"}}
        n = self.newest()
        if self.has_update():
            if self.went_back():
                return {"name": "skipped", "heading": f"kirki {n} is available", "whatsNew": True,
                        "body": "You went back from this version, so kirki won't install it by itself. The next "
                                "version installs as usual.",
                        "button": {"text": "Install It Anyway…", "primary": False,
                                   "do": {"do": "goto", "version": n, "ask": True}}}
            day, has = self.day(n), self.local.get("ARCH_DATE", "")
            if self.arch_mode():
                body = "New in kirki itself. The newest system software from Arch Linux ARM comes with it."
            elif day and day == has:
                body = "New in kirki itself. Your system software stays as it is."
            elif day and day < has:         # (a day that went wrong is taken back)
                body = f"New features, and system software from {nice_day(day)}, a little older than yours."
            else:
                body = "New features, and newer system software" + (f" (from {nice_day(day)})." if day else ".")
            return {"name": "ready", "heading": f"kirki {n} is ready", "whatsNew": True, "button": update,
                    "body": body + " It takes a few minutes, and you can keep working while it installs."}
        if self.arch_mode():
            return {"name": "arch", "heading": "You have the newest version of kirki", "button": update,
                    "body": "Update Now installs the newest system software from Arch Linux ARM, and updates your "
                            "apps from Discover."}
        return {"name": "current", "heading": "Your computer is up to date", "button": dict(update, primary=False),
                "body": (f"kirki {ver} is the newest version. " if ver else "") +
                "Update Now also updates your apps from Discover."}

    # ---- what the window asks for
    def asked(self, line):
        try:
            c = json.loads(line)
            what = c.get("do")
        except (ValueError, AttributeError):
            return
        if what == "check":
            self.releases, self.github_failed = None, False
            self.check_github()
        elif what == "days":
            self.ask_all_days()
        elif what == "log":
            self.log = Log() if c.get("on") else None
        elif what == "update":
            self.root("start", [BIN + "/kirk-update", "--start"], "The update didn't start.")
        elif what == "goto" and is_version(c.get("version")):
            self.root("start", [BIN + "/kirk-update", "--start", "--goto", c["version"]],
                      "The update didn't start.")
        elif what == "auto" and c.get("mode") in AUTO:
            self.root("auto", [BIN + "/kirk-auto-update", AUTO[c["mode"]]], "The setting wasn't changed.")
        elif what == "arch":
            self.root("arch", [BIN + "/kirk-update", "--arch-mode", "on" if c.get("on") else "off"],
                      "Arch mode wasn't changed.")
        elif what == "restart":
            self.later(lambda _result, _error: None, restart)

    def root(self, what, command, failed):
        """Run a kirki command as root: the desktop asks for an administrator's password."""
        if self.asking:
            return
        self.asking, self.problem = what, {"where": "", "text": ""}

        def run():
            p = subprocess.run([PKEXEC] + command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, text=True, errors="replace")
            return p.returncode, p.stdout

        def done(result, error):
            code, said = result or (1, str(error))
            self.asking = ""
            if "No authentication agent" in said:
                self.problem = {"where": what, "text": "Kirkshell's password prompt isn't running. Log out and back in, "
                                                       "then try again."}
            elif code not in (0, 126, 127):     # 126, 127: nobody gave the password
                self.problem = {"where": what, "text": f"{failed} {one_line(said)}".strip()}
            self.reread()
            self.poll()
            if what == "arch":
                self.check_news()
                if code == 0:
                    self.write({"done": what})
        self.later(done, run)

    # ---- talking to the window
    def write(self, message):
        try:
            sys.stdout.write(json.dumps(message, ensure_ascii=False) + "\n")
            sys.stdout.flush()
        except (BrokenPipeError, ValueError):   # the window is gone
            os._exit(0)

    def send(self):
        changed = {}
        for part, value in (("now", self.now()), ("versions", self.versions()), ("history", history())):
            if self.sent.get(part) != value:
                self.sent[part] = changed[part] = value
        if self.log is not None:
            fresh, lines = self.log.read()
            if fresh or lines:
                changed["log"], changed["fresh"] = lines, fresh
        if changed:
            self.write(changed)

    def listen(self):
        for line in sys.stdin:
            self.events.put(lambda line=line: self.asked(line))
        self.events.put(None)

    def loop(self):
        threading.Thread(target=self.listen, daemon=True).start()
        self.check_github()
        self.check_news()
        while True:
            self.send()
            try:
                event = self.events.get(timeout=max(0.05, 1 - (time.monotonic() - self.polled)))
            except queue.Empty:
                self.poll()
                continue
            if event is None:
                os._exit(0)             # (not waiting for what the other threads still do)
            event()


def restart():
    """The desktop's own restart, which lets apps ask to save your work: Kirkshell's log out screen, or Plasma's.
    Without one, systemd's."""
    ways = [["gdbus", "call", "--session", "--dest", "org.kde.Shutdown", "--object-path", "/Shutdown",
             "--method", "org.kde.Shutdown.logoutAndReboot"]]
    shell = os.environ.get("KIRKSHELL_DIR")
    if shell:
        ways.insert(0, ["qs", "ipc", "-p", os.path.join(shell, "quickshell"), "call", "session", "reboot"])
    for way in ways:
        try:
            if subprocess.run(way, capture_output=True, timeout=15).returncode == 0:
                return
        except (OSError, subprocess.TimeoutExpired):
            pass
    subprocess.Popen(["systemctl", "reboot"])


if __name__ == "__main__":
    Backend().loop()
