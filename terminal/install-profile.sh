#!/bin/zsh
# Generate the Graphite profile and make it Terminal.app's default, replacing any previous
# "Graphite". Idempotent. Windows already open keep their own copy of their settings; new
# windows (Cmd+N) use the new profile.
#
# Terminal's import behavior is not something to rely on: re-importing an existing name
# sometimes yields "Graphite 1", sometimes nothing, and it always opens a window. So:
#   1. park the default on "Basic" and delete the old "Graphite" (safe state on failure);
#   2. import, which then creates "Graphite" under its own name;
#   3. close only the window(s) the import opened, found by diffing window ids;
#   4. make "Graphite" the default and verify what Terminal actually stored.
set -euo pipefail
here=${0:A:h}
[[ $(uname -s) == Darwin ]] || { print -u2 "install-profile: macOS only"; exit 1; }

python3 -I "$here/graphite.py" >/dev/null
plutil -lint -s "$here/Graphite.terminal"

# Ids of Terminal's windows, numeric only (panels and sheets report "missing value").
window_ids() { osascript -e 'tell application "Terminal" to return id of every window' 2>/dev/null | tr ',' '\n' | tr -d ' ' | grep -E '^[0-9]+$' | sort; }

# 1. safe state
osascript <<'OSA'
tell application "Terminal"
  set default settings to settings set "Basic"
  set startup settings to settings set "Basic"
  repeat with n in {"Graphite", "Graphite 1"}
    if exists settings set n then delete settings set n
  end repeat
end tell
OSA

# 2. import
before=$(window_ids)
open "$here/Graphite.terminal"
for _ in {1..40}; do
  [[ $(osascript -e 'tell application "Terminal" to return exists settings set "Graphite"') == true ]] && break
  sleep 0.25
done
[[ $(osascript -e 'tell application "Terminal" to return exists settings set "Graphite"') == true ]] \
  || { print -u2 "install-profile: Terminal did not import the profile (default left on Basic)"; exit 1; }

# 3. close the window the import opened: new id, and only once its login shell is idle
for _ in {1..40}; do
  new=(${(f)"$(comm -13 <(print -r -- $before) <(window_ids))"})
  (( ${#new} )) && break
  sleep 0.25
done
for id in $new; do
  for _ in {1..40}; do
    [[ $(osascript -e "tell application \"Terminal\" to return busy of selected tab of (first window whose id is $id)" 2>/dev/null) != true ]] && break
    sleep 0.25
  done
  osascript -e "tell application \"Terminal\" to close (first window whose id is $id) saving no" >/dev/null 2>&1 || true
done

# 4. default + verification
osascript <<'OSA'
tell application "Terminal"
  set default settings to settings set "Graphite"
  set startup settings to settings set "Graphite"
end tell
OSA

# Keep Terminal's automatic prompt marks (Cmd+Up/Down jumps between commands) but hide
# their indicator: it draws a stray "[" in the left margin of every line you hit Return on.
defaults write com.apple.Terminal ShowLineMarks -bool false

sleep 1   # let Terminal flush its preferences before reading them back
defaults export com.apple.Terminal - | python3 -I -c '
import plistlib, sys
prefs = plistlib.loads(sys.stdin.buffer.read())
assert prefs["Default Window Settings"] == "Graphite", "default profile not set"
assert prefs["Startup Window Settings"] == "Graphite", "startup profile not set"
d = prefs["Window Settings"]["Graphite"]
rgb = plistlib.loads(d["BackgroundColor"])["$objects"][1]["NSRGB"].decode().strip("\0").split()
assert len(rgb) == 4, "background alpha missing (was the color set through AppleScript?)"
assert not d.get("BackgroundSettingsForInactiveWindows"), "inactive windows would render opaque"
assert prefs.get("ShowLineMarks") is False, "line-mark indicator still visible"
blur, cols, rows = d["BackgroundBlur"], d["columnCount"], d["rowCount"]
print(f"Graphite installed: background {rgb[:3]} alpha {rgb[3]}, blur {blur}, {cols}x{rows}")
'
