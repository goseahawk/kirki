#!/bin/bash
# In kirki, this is what "kirkshell update" and "kirkshell uninstall" run: Kirkshell comes with kirki
# (/usr/share/kirkshell, for every account), so its new versions come with kirki's updates.
own=$HOME/.local/share/kirkshell      # a copy of your own, from Kirkshell's installer
case ${1:-} in
  --uninstall)
    if [ -f "$own/install.sh" ]; then exec bash "$own/install.sh" "$@"; fi
    echo "Kirkshell is kirki's desktop, so it can't be removed on its own." ;;
  *)
    # Files a removed copy of your own took with it, for Kirkshell Settings (tmpfiles.d/kirkshell.conf)
    if [ ! -e /usr/local/lib/kirkshell/kirkshell-admin ] || [ ! -e /usr/share/polkit-1/actions/org.kirkshell.admin.policy ]; then
      sudo systemd-tmpfiles --create kirkshell.conf && echo "Put back the parts of Kirkshell that were missing."
    fi
    echo "Kirkshell comes with kirki, and is updated with it: open System Update, or run"
    echo "    sudo kirk-update"
    echo "To try Kirkshell's newest version before kirki has it, use its own installer:"
    echo "    https://github.com/goseahawk/Kirkshell" ;;
esac
