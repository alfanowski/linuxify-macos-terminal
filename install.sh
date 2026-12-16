#!/bin/zsh
# Install linuxify-macos-terminal. Idempotent: re-run it after every `git pull`.
#
#   ./install.sh [--no-gnu] [--no-profile]
#
#   1. GNU ls and grep from Homebrew (coreutils, grep), for Linux-style colors.
#   2. A managed block in ~/.zshrc that sources zsh/linuxify.zsh from this checkout.
#   3. The calibrated "Graphite" Terminal.app profile, set as the default.
set -euo pipefail

repo=${0:A:h}
zshrc=${LINUXIFY_ZSHRC:-${ZDOTDIR:-$HOME}/.zshrc}   # LINUXIFY_ZSHRC: used by the tests
readonly BEGIN='# >>> linuxify-macos-terminal >>>' END='# <<< linuxify-macos-terminal <<<'

step() { print -P "%B%F{cyan}==>%f%b $1"; }
note() { print -P "    $1"; }
warn() { print -P "%B%F{yellow}warning:%f%b $1" >&2; }
die()  { print -P "%B%F{red}error:%f%b $1" >&2; exit 1; }

gnu=1 profile=1
for arg in "$@"; do
  case $arg in
    --no-gnu)     gnu=0 ;;
    --no-profile) profile=0 ;;
    -h|--help)    sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *)            die "unknown option: $arg (see --help)" ;;
  esac
done

[[ $(uname -s) == Darwin ]] || die "this project targets macOS Terminal.app"
[[ -r $repo/zsh/linuxify.zsh ]] || die "run this script from a full checkout of the repository"

# 1 ── GNU tools ──────────────────────────────────────────────────────────────
if (( gnu )); then
  step "GNU ls and grep"
  if (( $+commands[brew] )); then
    for formula in coreutils grep; do
      if brew list --formula $formula >/dev/null 2>&1; then
        note "$formula: already installed"
      else
        brew install --quiet $formula
      fi
    done
  else
    warn "Homebrew not found: ls and grep stay BSD (type colors only, no per-extension colors)."
    note "Install Homebrew (https://brew.sh) and re-run to get the GNU tools."
  fi
fi

# 2 ── zsh layer ──────────────────────────────────────────────────────────────
step "zsh: managed block in ${zshrc/#$HOME/~}"
[[ -e $zshrc ]] || : > $zshrc
zshrc=${zshrc:A}        # a symlinked .zshrc (dotfile managers) is edited through the link
source_line="[[ -r ${(q)repo}/zsh/linuxify.zsh ]] && source ${(q)repo}/zsh/linuxify.zsh"
current=$(<$zshrc)
# Everything outside our markers, untouched; then our block, always last so the prompt
# it sets is not overridden by anything sourced earlier.
others=$(awk -v b="$BEGIN" -v e="$END" '$0==b{skip=1; next} $0==e{skip=0; next} !skip' $zshrc)
block="$BEGIN"$'\n'"$source_line"$'\n'"$END"
desired=${others:+$others$'\n\n'}$block      # $(...) already dropped trailing newlines
if [[ $current == $desired ]]; then
  note "already up to date"
else
  backup="$zshrc.linuxify-backup.$(date +%Y%m%d-%H%M%S)"
  cp -p $zshrc $backup
  # Atomic replace: write a sibling temp file, check it, then rename over the original.
  tmp="$zshrc.linuxify-tmp.$$"
  print -r -- "$desired" > $tmp
  chmod "$(stat -f %Lp $zshrc)" $tmp
  zsh -n $tmp || { rm -f $tmp; die "the updated .zshrc would fail a syntax check; nothing changed"; }
  mv -f $tmp $zshrc
  note "updated (backup: ${backup/#$HOME/~})"
fi

# 3 ── Terminal profile ───────────────────────────────────────────────────────
if (( profile )); then
  step "Terminal.app: Graphite profile"
  "$repo/terminal/install-profile.sh" | sed 's/^/    /'
fi

step "Done. Open a new Terminal window (Cmd+N); windows already open keep their old settings."
