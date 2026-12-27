# Read at login by Kirkshell. Restoring a snapshot from before an update can bring back an earlier
# Firefox; without this, Firefox would then refuse to open your profile ("You've launched an older
# version of Firefox") and offer to make a new, empty one.
export MOZ_ALLOW_DOWNGRADE=1
