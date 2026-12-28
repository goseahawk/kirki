#!/bin/bash
# The checks that need no Mac and no Arch Linux: is every script, setting and picture in order, and do Kirkshell's
# own tests that run anywhere pass? The Follow kirkus workflow runs it before it publishes anything.
set -uo pipefail
cd "$(dirname "$0")/.."
bad=0
wrong() { echo "WRONG: $*"; bad=1; }

if git grep -nIE '^(<<<<<<<|>>>>>>>) ' -- . ':!kirkshell/source' ':!overlay/installed/usr/share/kirkshell'; then wrong "clashes left in these files"; fi
if git grep -nIE '^(<<<<<<<|>>>>>>>) (kirki|kirkus)$'; then wrong "clashes left in these files"; fi
while IFS= read -r -d '' f; do
  [[ -f $f && ! -L $f ]] || continue
  IFS= read -r first < "$f" 2>/dev/null || true
  case $first in
    '#!'*python*) python3 -c 'import ast,sys; ast.parse(open(sys.argv[1]).read())' "$f" || wrong "$f" ;;
    '#!'*bash*)   bash -n "$f" || wrong "$f" ;;
    '#!'*/sh*)    sh -n "$f" || wrong "$f" ;;
  esac
  case $f in
    *.py)   python3 -c 'import ast,sys; ast.parse(open(sys.argv[1]).read())' "$f" || wrong "$f" ;;
    *.json) python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$f" || wrong "$f" ;;
    *.svg|*.policy) python3 -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' "$f" || wrong "$f" ;;
  esac
done < <(git ls-files -z --cached --others --exclude-standard) 2>/dev/null

# what the image can't do without
grep -q '^HOOKS="base asahi ' image/setup.sh || wrong "image/setup.sh: the asahi hook has to come first after base"
if grep -nE '^[^#]*(efibootmgr|grub-install)' apply-to-installed.sh; then wrong "apply-to-installed.sh touches the Mac's boot settings"; fi

for t in words docs lineicons start titlebars login-screen wallpaper icons; do
  out=$(bash "kirkshell/source/tests/$t-test.sh" 2>&1) || { echo "$out" | tail -20; wrong "Kirkshell's $t test"; }
done
(( bad == 0 )) && echo "All checks passed."
exit $bad
