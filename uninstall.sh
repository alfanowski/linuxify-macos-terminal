#!/bin/zsh
# Uninstall linuxify-macos-terminal: removes the managed block from ~/.zshrc, restores
# Terminal's stock "Basic" profile as default and deletes "Graphite". Homebrew packages
# are left alone (other tools may use them); the command to remove them is printed.
set -euo pipefail

zshrc=${LINUXIFY_ZSHRC:-${ZDOTDIR:-$HOME}/.zshrc}   # LINUXIFY_ZSHRC: used by the tests
readonly BEGIN='# >>> linuxify-macos-terminal >>>' END='# <<< linuxify-macos-terminal <<<'

step() { print -P "%B%F{cyan}==>%f%b $1"; }
note() { print -P "    $1"; }

step "zsh: managed block in ${zshrc/#$HOME/~}"
if [[ -f $zshrc ]] && grep -qxF -- "$BEGIN" $zshrc; then
  zshrc=${zshrc:A}      # edit through a symlink, never replace it
  backup="$zshrc.linuxify-backup.$(date +%Y%m%d-%H%M%S)"
  cp -p $zshrc $backup
  # Drop the block and the blank lines the installer put before it; atomic replace.
  tmp="$zshrc.linuxify-tmp.$$"
  awk -v b="$BEGIN" -v e="$END" '$0==b{skip=1; next} $0==e{skip=0; next} !skip' $backup \
    | awk '{ lines[NR] = $0 } END { n = NR; while (n > 0 && lines[n] == "") n--; for (i = 1; i <= n; i++) print lines[i] }' > $tmp
  chmod "$(stat -f %Lp $backup)" $tmp
  mv -f $tmp $zshrc
  note "removed (backup: ${backup/#$HOME/~})"
else
  note "not present"
fi

[[ -n ${LINUXIFY_ZSHRC-} ]] && exit 0   # test mode: .zshrc only, leave Terminal alone

step "Terminal.app: restore the Basic profile"
osascript <<'OSA'
tell application "Terminal"
  set default settings to settings set "Basic"
  set startup settings to settings set "Basic"
  if exists settings set "Graphite" then delete settings set "Graphite"
end tell
OSA
defaults delete com.apple.Terminal ShowLineMarks 2>/dev/null || true
note "Basic is the default again; Graphite deleted"

step "Done. Open a new Terminal window to see the stock setup."
note "GNU tools were left installed. To remove them as well: brew uninstall coreutils grep"
