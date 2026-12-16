#!/bin/zsh
# Test suite for linuxify-macos-terminal. Hermetic: fixtures live in a temp dir and every
# case runs `zsh -f -i`, i.e. without the user's own configuration.
#
#   zsh tests/run.zsh                    # GNU tools if installed, BSD otherwise
#   LINUXIFY_NO_GNU=1 zsh tests/run.zsh  # force the BSD fallback
emulate -L zsh
setopt err_return pipe_fail

readonly REPO=${0:A:h:h}
readonly LX=$REPO/zsh/linuxify.zsh
readonly TMP=$(mktemp -d "${TMPDIR:-/tmp}/linuxify-tests.XXXXXX")
trap 'rm -rf -- $TMP' EXIT

integer passed=0 failed=0
pass() { print -nP '%F{green}PASS%f  '; print -r -- $1; (( ++passed )); }   # names may contain %
fail() { print -nP '%F{red}FAIL%f  ';   print -r -- $1; [[ -n ${2-} ]] && print -r -- "      got: ${(q+)2}"; (( ++failed )); }

# expect <name> <actual> <expected substring> [<forbidden substring>]
expect() {
  if [[ $2 == *$3* && ( -z ${4-} || $2 != *$4* ) ]]; then pass $1; else fail $1 $2; fi
}

# render <dir> [<setup code>]: plain text of the prompt the user would see in <dir>
render() {
  zsh -f -i -c "COLUMNS=80; source ${(q)LX}; cd ${(q)1} || exit 9; ${2-}; _linuxify_precmd; print -rn -- \${(%)_linuxify_ps1}" 2>&1 \
    | sed $'s/\x1b\\[[0-9;]*m//g'
}

# width_le <name> <prompt text> <max cells>: first prompt line fits the budget
width_le() {
  local line=${${(f)2}[(r)╭*]}; integer w=${(m)#line}
  if (( w <= $3 )); then pass "$1 ($w <= $3 cells)"; else fail "$1 ($w > $3 cells)" $line; fi
}

# ── fixtures ────────────────────────────────────────────────────────────────
g() { git -c user.name=test -c user.email=test@example.invalid -c init.defaultBranch=main "$@" >/dev/null 2>&1; }
mkrepo() { g init $1 && g -C $1 commit --allow-empty -m init; }
cd $TMP
mkrepo clean
g init --bare remote.git && g clone remote.git dirty && g -C dirty checkout -b feature/terminal-glow
print a > dirty/app.py; print b > dirty/README.md; g -C dirty add . && g -C dirty commit -m one && g -C dirty push -u origin feature/terminal-glow
print c > dirty/config.toml; g -C dirty add config.toml && g -C dirty commit -m two
print x >> dirty/app.py; print y > dirty/notes.md; print z >> dirty/README.md; g -C dirty add README.md
mkrepo detached && g -C detached checkout --detach
mkrepo hostile && g -C hostile checkout -b 'pwn$(id>PWNED)%F{red}'
mkrepo longbranch && g -C longbranch checkout -b feature/an-extremely-long-branch-name-for-testing
mkdir -p '100%done' clean/sub/deeper
g -C clean worktree add $TMP/worktree -b wt-branch
host=$(hostname -s)

print -P "%Bprompt%b"
o=$(render ~ '_linuxify_ran=0');                expect "home, first prompt is exact"         "$o" $'╭──('$USER$')-[~]\n╰─❯ '
[[ $o != $'\n'* ]] && pass "first prompt has no leading blank line" || fail "first prompt has no leading blank line" "$o"
o=$(render ~ '_linuxify_started=1');            expect "later prompts get a blank line"      "$o" $'\n╭──'
o=$(render ~ '_linuxify_ran=1; (exit 3)');      expect "failed command: error segment"      "$o" '-[✘ 3]'
o=$(render ~ '_linuxify_ran=0; (exit 3)');      expect "bare Enter: no stale error"         "$o" "╭──($USER)-[~]" '✘'
o=$(render $TMP/clean);                         expect "clean repo: branch segment only"    "$o" '-[main]'
o=$(render $TMP/dirty);                         expect "dirty repo: staged/dirty/untracked/ahead" "$o" '-[feature/terminal-glow ✚1 ●1 ?1 ↑1]'
o=$(render $TMP/clean/sub/deeper);              expect "subdirectory of a repo: branch found" "$o" '-[main]'
o=$(render $TMP/worktree);                      expect "git worktree (.git is a file)"      "$o" '-[wt-branch]'
o=$(render $TMP/100%done);                      expect "outside any repo: no git segment"   "$o" '100%done]' '-[main'
o=$(render $TMP/detached);                      expect "detached HEAD: short hash"          "$o" "-[$(git -C $TMP/detached rev-parse --short=7 HEAD)]"
o=$(render $TMP/100%done);                      expect "'%' in a path is literal"           "$o" '100%done]'
o=$(render $TMP/longbranch 'COLUMNS=60');       expect "narrow window: branch shortened"    "$o" '…]'
width_le "60 columns: line fits" "$o" 58
o=$(render $TMP/longbranch 'COLUMNS=40');       width_le "40 columns: line fits" "$o" 38
# Width where the line fits only without "(user)": with it, the shortest form is
# ╭──(user)-[…/longbranch]-[feature/…] = ${#USER} + 32 cells; without it, 30.
integer cols=$(( ${#USER} + 32 ))
o=$(render $TMP/longbranch "COLUMNS=$cols");    expect "identity is dropped last, when nothing else fits" "$o" '╭──[…/longbranch]-[feature/…]' "($USER)"
width_le "  ...and the line then fits" "$o" $(( cols - 2 ))
o=$(render $TMP/dirty '_linuxify_ran=1; _linuxify_t0=$(( EPOCHREALTIME - 75 )); _linuxify_t0_set=1; (exit 2)')
expect "duration and error together"            "$o" '-[took 1m15s]-[✘ 2]'
width_le "every segment at 80 columns"          "$o" 78
o=$(render ~ '_linuxify_t0=$(( EPOCHREALTIME - 3.2 )); _linuxify_t0_set=1'); expect "slow command: duration" "$o" '-[took 3s]'
o=$(render ~ '_linuxify_t0=$(( EPOCHREALTIME - 0.5 )); _linuxify_t0_set=1'); expect "fast command: no duration" "$o" '╭──' 'took'
o=$(render ~ 'VIRTUAL_ENV=/x/proj/.venv');      expect "virtualenv prefix segment"          "$o" "╭──(.venv)─($USER)-[~]"
o=$(render ~ 'SSH_CONNECTION="1 2 3 4"');       expect "ssh: user@host"                     "$o" "($USER@$host)"
o=$(render /);                                  expect "filesystem root"                    "$o" '-[/]'
o=$(render /usr/local);                         expect "absolute path"                      "$o" '-[/usr/local]'

print -P "\n%Bsecurity%b"
o=$(render $TMP/hostile);                       expect "hostile branch name rendered literally" "$o" 'pwn$(id>PWNED)%F{red}'
rm -f $TMP/hostile/PWNED
( cd $TMP/hostile && print 'exit' | script -q /dev/null zsh -f -i -c "source ${(q)LX}; _linuxify_precmd; print -rP -- \$PROMPT" >/dev/null 2>&1 ) || true
[[ ! -e $TMP/hostile/PWNED ]] && pass "real pty with PROMPT_SUBST: branch name not executed" \
                              || fail "real pty with PROMPT_SUBST: branch name EXECUTED"

print -P "\n%Btools%b"
tools() { zsh -f -i -c "source ${(q)LX}; $1" 2>&1; }
o=$(tools 'print -rn -- ${(q)PROMPT_EOL_MARK}');      expect "no '%' marker after output without newline" "$o" "''"
o=$(tools 'whence -w clear');                          expect "clear is a function"                 "$o" 'clear: function'
o=$(tools 'alias clear="echo x"; source '${(q)LX}'; whence -w clear'); expect "clear wins over an existing alias" "$o" 'clear: function'
o=$(TERM=xterm-256color tools 'clear' | od -An -c | tr -d ' \n'); expect "clear also wipes scrollback (ESC[3J)" "$o" '033[3J'
o=$(tools 'print -r -- ${(j: :)${(s.:.)LS_COLORS}}')
for kv in 'or=01;04;31' 'su=30;41' 'ow=30;46' 'tw=30;42'; do expect "LS_COLORS has $kv" "$o" $kv; done
o=$(tools 'local -a e=(${(s.:.)LS_COLORS}); print ${#e} ${#${(u)e%%=*}}')
[[ ${o%% *} == ${o##* } ]] && pass "LS_COLORS has no duplicate keys ($o)" || fail "LS_COLORS has no duplicate keys" "$o"
if [[ -z ${LINUXIFY_NO_GNU-} ]] && (( $+commands[gls] && $+commands[ggrep] )); then
  o=$(tools 'whence -v ls grep egrep')
  expect "ls is GNU ls"   "$o" "ls is an alias for gls --color=auto"
  expect "grep is GNU grep" "$o" "grep is an alias for ggrep --color=auto"
  expect "egrep maps to grep -E" "$o" "egrep is an alias for ggrep -E --color=auto"
  o=$(tools 'print -r -- $LS_COLORS'); expect "per-extension colors present" "$o" '*.tar=01;31'
  o=$(env -u TERM zsh -f -i -c "source ${(q)LX}; print -r -- \$LS_COLORS" 2>&1); expect "per-extension colors even with TERM unset" "$o" '*.tar=01;31'
else
  o=$(LINUXIFY_NO_GNU=1 tools 'whence -w ls; print -r -- $CLICOLOR $LSCOLORS')
  expect "BSD fallback: ls untouched, CLICOLOR on" "$o" $'ls: command\n1 ExGxFxdxCxDxDxabadacag'
fi
o=$(zsh -f -c "source ${(q)LX}; whence -w ls grep clear" 2>&1)
expect "non-interactive shells are untouched" "$o" $'ls: command\ngrep: command\nclear: command'

print -P "\n%Binstaller (.zshrc block)%b"
rc=$TMP/home/.zshrc; mkdir -p $TMP/home $TMP/dotfiles
inst() { LINUXIFY_ZSHRC=$1 $REPO/install.sh --no-gnu --no-profile >/dev/null 2>&1; }
print -r -- 'export KEEP=1' > $rc; chmod 640 $rc
inst $rc && inst $rc
o=$(<$rc)
expect "block appended, user lines kept"        "$o" $'export KEEP=1\n\n# >>> linuxify-macos-terminal >>>'
# (@) keeps a single match an array, so ${#...} counts elements, not characters
(( ${#${(@M)${(f)o}:#'# >>> linuxify-macos-terminal >>>'}} == 1 )) && pass "re-running is idempotent (one block)" || fail "re-running is idempotent" "$o"
[[ $(stat -f %Lp $rc) == 640 ]] && pass "file mode preserved (640)" || fail "file mode preserved" "$(stat -f %Lp $rc)"
print -r -- 'export KEEP=1' > $TMP/dotfiles/zshrc; ln -sf $TMP/dotfiles/zshrc $TMP/home/.zshrc.link
inst $TMP/home/.zshrc.link
[[ -L $TMP/home/.zshrc.link ]] && pass "symlinked .zshrc stays a symlink" || fail "symlinked .zshrc stays a symlink"
expect "symlink target receives the block" "$(<$TMP/dotfiles/zshrc)" '# <<< linuxify-macos-terminal <<<'
LINUXIFY_ZSHRC=$rc $REPO/uninstall.sh >/dev/null 2>&1
[[ "$(<$rc)" == 'export KEEP=1' ]] && pass "uninstall restores the original contents exactly" || fail "uninstall restores the original contents exactly" "$(<$rc)"

print -P "\n%BTerminal profile%b"
python3 -I $REPO/terminal/graphite.py >/dev/null && pass "graphite.py generates the profile" || fail "graphite.py generates the profile"
plutil -lint -s $REPO/terminal/Graphite.terminal && pass "Graphite.terminal is a valid plist" || fail "Graphite.terminal is a valid plist"
o=$(python3 -I -c "
import sys; sys.path.insert(0, '$REPO/terminal'); import graphite, plistlib
rgba = lambda b: plistlib.loads(b)['\$objects'][1]['NSRGB'].decode().strip(chr(0))
p = graphite.profile()
print(rgba(p['BackgroundColor']), '|', rgba(graphite.color('#ffffff')), '|', rgba(graphite.color('#000000')))")
# #1E1E1E re-encoded for Terminal's 1.8 gamma is 0.0895, not 30/255 = 0.1176
expect "background re-encoded for gamma 1.8, alpha kept" "$o" '0.089511 0.089511 0.089511 0.7500'
expect "white and black are fixed points"               "$o" '| 1.000000 1.000000 1.000000 | 0.000000 0.000000 0.000000'

print -P "\n%B$passed passed%b, %B$failed failed%b"
(( failed == 0 ))
