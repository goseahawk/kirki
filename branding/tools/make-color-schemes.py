#!/usr/bin/env python3
"""Writes the kirki desktop colour schemes, and makes the dark one the default.

usage: make-color-schemes.py [PROJECT_DIR]        (default: the project this script is in)

  overlay/installed/usr/share/color-schemes/KirkusDark.colors    Ink, Bone and purple (default)
  overlay/installed/usr/share/color-schemes/KirkusLight.colors   Bone, Ink and purple
  overlay/installed/etc/xdg/kdeglobals                           the dark scheme, icons and fonts, as everyone's default
  overlay/installed/usr/share/konsole/kirkus.colorscheme, .profile, etc/xdg/konsolerc   Konsole

The purple is Kirkshell's accent colour, and what is made of it here is what Kirkshell makes of it when an
account has it as its accent colour (its quickshell/services/kconfig.js, applyScheme, which does it like
KDE Plasma): the colours are the same with and without. Putting another accent colour on top works as with
any KDE colour scheme.
"""
import os, re, sys

ROOT = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else
                       os.path.join(os.path.dirname(__file__), "..", ".."))
INST = os.path.join(ROOT, "overlay", "installed")

INK, BONE, PURPLE = (22, 23, 27), (243, 239, 230), (155, 110, 243)
AMBER = (242, 169, 59)          # warnings, and the terminal's yellow
BLACK, WHITE = (0, 0, 0), (255, 255, 255)

# The desktop's fonts, as KDE writes them (QFont's text form). Google Sans is Kirkshell's font.
qfont = lambda family, size: f"{family},{size},-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
FONT, SMALL, FIXED = qfont("Google Sans", 10), qfont("Google Sans", 8), qfont("Hack", 10)


def group(bg, bg_alt, fg, fg_dim, active, link, visited, neg, neutral, pos, focus=PURPLE):
    return {"BackgroundNormal": bg, "BackgroundAlternate": bg_alt, "ForegroundNormal": fg,
            "ForegroundInactive": fg_dim, "ForegroundActive": active, "ForegroundLink": link,
            "ForegroundVisited": visited, "ForegroundNegative": neg, "ForegroundNeutral": neutral,
            "ForegroundPositive": pos, "DecorationFocus": focus, "DecorationHover": focus}


def scheme(dark):
    if dark:
        fg, dim, visited = BONE, (162, 158, 149), (214, 150, 110)
        link, view_link = (212, 199, 249), PURPLE        # (a lighter one where the plain one is hard to read)
        neg, neutral, pos = (240, 112, 102), AMBER, (120, 190, 130)
        view, view_alt = INK, (28, 29, 34)
        window, window_alt = (31, 32, 37), (36, 37, 42)
        button, button_on = (41, 42, 48), (120, 89, 184)
        # selected items: light words on purple
        selection = group((115, 83, 178), (115, 83, 178), WHITE, WHITE, WHITE, (234, 226, 255), (244, 228, 220),
                          (255, 220, 216), (255, 226, 170), (200, 245, 205))
        comp_fg, comp_dim, comp = BONE, (162, 158, 149), (16, 17, 20)
        wm_active, wm_inactive, wm_fg_inactive = (31, 32, 37), (26, 27, 32), (120, 117, 110)
        icons = "kirkus"            # Breeze Dark, with the bird as the start icon
    else:
        fg, dim, visited = INK, (95, 91, 82), (130, 80, 50)
        link = view_link = (129, 41, 241)
        neg, neutral, pos = (176, 48, 38), (140, 86, 10), (40, 110, 45)
        view, view_alt = (250, 248, 243), BONE
        window, window_alt = BONE, (236, 231, 220)
        button, button_on = (236, 231, 220), (179, 146, 236)
        # dark words on a lighter purple
        selection = group((183, 151, 243), (183, 151, 243), BLACK, BLACK, BLACK, (60, 10, 130), (60, 40, 20),
                          (120, 20, 10), INK, (20, 70, 30))
        comp_fg, comp_dim, comp = BONE, (162, 158, 149), INK
        wm_active, wm_inactive, wm_fg_inactive = (236, 231, 220), BONE, (120, 117, 110)
        icons = "kirkus-light"      # Breeze, with the bird as the start icon
    common = dict(fg=fg, fg_dim=dim, active=PURPLE, visited=visited, neg=neg, neutral=neutral, pos=pos)
    groups = {
        "Colors:View": group(view, view_alt, link=view_link, **common),
        "Colors:Window": group(window, window_alt, link=link, **common),
        "Colors:Header": group(window, window_alt, link=link, **common),
        "Colors:Header][Inactive": group(window, window_alt, link=link, **common),
        "Colors:Button": group(button, button_on, link=link, **common),      # (button_on: one that's switched on)
        "Colors:Tooltip": group(window, window_alt, link=link, **common),
        "Colors:Complementary": group(comp, (28, 29, 34), comp_fg, comp_dim, PURPLE, PURPLE,
                                      (214, 150, 110), (232, 98, 90), AMBER, (120, 190, 130)),
        "Colors:Selection": selection,
        "WM": {"activeBackground": wm_active, "activeBlend": wm_active, "activeForeground": fg,
               "inactiveBackground": wm_inactive, "inactiveBlend": wm_inactive,
               "inactiveForeground": wm_fg_inactive},
    }
    effects = ("[ColorEffects:Disabled]\nColor=56,56,56\nColorAmount=0\nColorEffect=0\n"
               "ContrastAmount=0.65\nContrastEffect=1\nIntensityAmount=0.1\nIntensityEffect=2\n\n"
               "[ColorEffects:Inactive]\nChangeSelectionColor=true\nColor=112,111,110\n"
               "ColorAmount=0.025\nColorEffect=2\nContrastAmount=0.1\nContrastEffect=2\n"
               "Enable=false\nIntensityAmount=0\nIntensityEffect=0\n\n")
    body = ""
    for name, keys in groups.items():
        body += f"[{name}]\n" + "".join(f"{k}={','.join(map(str, v))}\n" for k, v in sorted(keys.items())) + "\n"
    return effects + body, icons


for dark, file, name in ((True, "KirkusDark", "kirki"), (False, "KirkusLight", "kirki Light")):
    colours, _ = scheme(dark)
    p = os.path.join(INST, "usr/share/color-schemes", file + ".colors")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "w").write(colours + f"[General]\nColorScheme={file}\nName={name}\nshadeSortColumn=true\n\n"
                       "[KDE]\ncontrast=4\n")
    print("wrote", os.path.relpath(p, ROOT))

# ---- the default for every account: /etc/xdg/kdeglobals, keeping its other sections ----
p = os.path.join(INST, "etc/xdg/kdeglobals")
old = open(p).read() if os.path.exists(p) else ""
start = "# ---- kirki colours: written by branding/tools/make-color-schemes.py ----\n"
end = "# ---- end of kirki colours ----\n"
old = re.sub(re.escape(start) + r".*?" + re.escape(end), "", old, flags=re.S).rstrip("\n")
colours, icons = scheme(True)
colours = colours.replace("[WM]\n", f"[WM]\nactiveFont={FONT}\n")
block = (start + f"[General]\nColorScheme=KirkusDark\nfixed={FIXED}\nfont={FONT}\nmenuFont={FONT}\n"
         f"smallestReadableFont={SMALL}\ntoolBarFont={FONT}\n\n[Icons]\nTheme={icons}\n\n" + colours
         + "[KDE]\ncontrast=4\nwidgetStyle=Breeze\n" + end)
open(p, "w").write((old + "\n\n" if old else "") + block)
print("wrote", os.path.relpath(p, ROOT))

# ---- Konsole: the kirki colours for the terminal, as everyone's default profile ----
ANSI = [  # normal, intense
    ((46, 47, 53), (98, 96, 92)),        # black
    ((232, 98, 90), (240, 128, 118)),    # red
    ((138, 190, 120), (162, 210, 142)),  # green
    (AMBER, (247, 196, 110)),            # yellow
    ((108, 156, 212), (140, 180, 230)),  # blue
    ((196, 128, 196), (216, 156, 216)),  # magenta
    ((96, 184, 176), (130, 206, 198)),   # cyan
    ((200, 196, 188), BONE),             # white
]
faint = lambda c: tuple(round(v * 0.6 + INK[i] * 0.4) for i, v in enumerate(c))
rgb = lambda c: ",".join(map(str, c))
out = []
def entry(name, normal, intense):
    out.append(f"[{name}]\nColor={rgb(normal)}\n\n[{name}Intense]\nColor={rgb(intense)}\n\n"
               f"[{name}Faint]\nColor={rgb(faint(normal))}\n\n")
entry("Background", INK, INK)
entry("Foreground", BONE, (255, 252, 245))
for i, (n, it) in enumerate(ANSI):
    entry(f"Color{i}", n, it)
p = os.path.join(INST, "usr/share/konsole/kirkus.colorscheme")
os.makedirs(os.path.dirname(p), exist_ok=True)
open(p, "w").write("".join(out) + "[General]\nBlur=false\nColorRandomization=false\n"
                   "Description=kirki\nOpacity=1\nWallpaper=\n")
print("wrote", os.path.relpath(p, ROOT))
p = os.path.join(INST, "usr/share/konsole/kirkus.profile")
open(p, "w").write("[Appearance]\nColorScheme=kirkus\n\n[General]\nName=kirki\nParent=FALLBACK/\n")
print("wrote", os.path.relpath(p, ROOT))
p = os.path.join(INST, "etc/xdg/konsolerc")
open(p, "w").write("# kirki: the kirki profile (kirki colours) is Konsole's default. Pick another in\n"
                   "# Konsole → Settings → Manage Profiles; your choice goes in ~/.config/konsolerc.\n"
                   "[Desktop Entry]\n"
                   "DefaultProfile=kirkus.profile\n"
                   "\n"
                   "# Konsole's first start would otherwise note down \"no color scheme\" for the account, and be light in a\n"
                   "# dark desktop (it's meant to clean up settings from before 2022, which new accounts don't have)\n"
                   "[General]\n"
                   "ConfigVersion=1\n")
print("wrote", os.path.relpath(p, ROOT))
