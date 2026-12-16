# linuxify.zsh: make zsh in macOS Terminal.app look and behave like a Linux terminal.
# https://github.com/alfanowski/linuxify-macos-terminal (MIT). Sourced from ~/.zshrc.
# zsh built-ins and git only; GNU ls/grep from Homebrew are used when installed.
#
#   ╭──(user)-[~/projects/api]-[main ✚1 ●1]-[took 3s]-[✘ 1]
#   ╰─❯
#
# Kali-style organisation (every fact in its own bracketed segment on the frame) with a
# rounded frame and a ❯ arrow. Segments appear only when they carry information; a
# venv adds (name)─ in front, ssh adds @host, root turns the user red and ❯ into #.
#
# Color carries meaning, nothing is decorative. Colors are ANSI slots, so they follow
# the Terminal profile palette (terminal/graphite.py):
#   cyan    where you are; the current directory in bold
#   magenta git branch and the prompt arrow
#   yellow  needs attention: git changes, slow commands
#   red     failure (exit code, arrow) and root
#
# Security: repository-controlled text (branch names) and the path are %-escaped and
# reach the prompt only through parameter expansion of $_linuxify_ps1, which zsh never
# re-evaluates: a branch named '$(cmd)' is printed, not executed.
#
# Environment: LINUXIFY_NO_GNU=1 keeps the system (BSD) ls and grep even when the GNU
# ones are installed. All internal names are prefixed _linuxify_.

[[ -o interactive ]] || return 0

# ── native tools, colored and behaving like a GNU/Linux userland ───────────────
# Only color and Linux-equivalent behavior are added; `ls` is GNU ls when available.

# File-type colors follow GNU coreutils' defaults, with these deliberate deviations:
# * "badge" types (setuid, setgid, sticky, world-writable dirs) use dark text on a colored
#   cell: GNU's white-on-red / blue-on-green measured below 2:1 on this pastel palette,
#   dark text keeps every badge >= 4:1;
# * no black cell behind pipes and devices (it renders as a gray box on this background);
# * broken symlinks are red *underlined*, so they don't read as archives (bold red).
typeset -g _linuxify_ls_overrides='pi=33:bd=01;33:cd=01;33:or=01;04;31:mi=01;04;31:su=30;41:sg=30;43:tw=30;42:ow=30;46:st=30;44'

if [[ -z $LINUXIFY_NO_GNU ]] && (( $+commands[gls] && $+commands[gdircolors] )); then
  # GNU ls from Homebrew coreutils: also colors by extension, exactly like Linux
  # (images/video bold magenta, archives bold red, audio cyan, backups gray).
  # Interactive alias only: scripts keep running the system BSD ls.
  # GNU's default database, as on Ubuntu/Kali. gdircolors prints it only when $TERM matches
  # its list of color terminals or $COLORTERM is set (Terminal.app sets it; a CI runner with
  # TERM=dumb does not, and got 1 rule instead of 159). Pin a known terminal: whether to
  # color is still decided per command by `ls --color=auto` (stdout is a terminal).
  eval "$(TERM=xterm-256color gdircolors -b)"
  () {                                    # replace (not shadow) the overridden keys
    local -a db=(${(s.:.)LS_COLORS}) ov=(${(s.:.)_linuxify_ls_overrides})
    local pat="(${(j:|:)${(@)ov%%=*}})=*" # e.g. (pi|bd|...)=*; (@): per element, not joined
    db=(${db:#${~pat}})                   # ~: treat $pat as a pattern, not literal text
    export LS_COLORS=${(j.:.)db}:$_linuxify_ls_overrides
  }
  alias ls='gls --color=auto'             # you type `ls`; scripts still get the system ls
else
  # Fallback, BSD ls: types only (no extensions, no broken-link detection).
  #   dir link socket pipe exec block char setuid setgid sticky+o+w o+w
  export CLICOLOR=1 LSCOLORS=ExGxFxdxCxDxDxabadacag
  export LS_COLORS="di=01;34:ln=01;36:so=01;35:ex=01;32:$_linuxify_ls_overrides"
fi

if [[ -z $LINUXIFY_NO_GNU ]] && (( $+commands[ggrep] )); then
  # GNU grep from Homebrew: Linux output, i.e. match bold red, file name magenta,
  # line/byte numbers green, separators cyan (GNU's built-in GREP_COLORS defaults).
  # egrep/fgrep map to -E/-F: GNU's own egrep/fgrep print an obsolescence warning.
  alias grep='ggrep --color=auto'
  alias egrep='ggrep -E --color=auto'
  alias fgrep='ggrep -F --color=auto'
else
  alias grep='grep --color=auto'          # BSD grep: colors the match only
  alias egrep='grep -E --color=auto'
  alias fgrep='grep -F --color=auto'
fi
alias diff='diff --color=auto'

# clear: like ncurses >= 6 on Linux, also wipe the scrollback (ESC[3J). Terminal.app's
# stock `clear` only pushes the screen into scrollback, so the old output is still
# there when you scroll up.
unalias clear 2>/dev/null               # an alias would shadow the function (same policy as ls/grep)
function clear { command clear "$@" && print -n $'\e[3J'; }

# man pages: bold/underline rendered in color, as Kali's default zshrc does.
export LESS_TERMCAP_mb=$'\e[1;31m'      # blink     -> bold red
export LESS_TERMCAP_md=$'\e[1;36m'      # bold      -> bold cyan (headings, options)
export LESS_TERMCAP_me=$'\e[0m'
export LESS_TERMCAP_so=$'\e[01;33m'     # standout  -> bold yellow (status line, search hits)
export LESS_TERMCAP_se=$'\e[0m'
export LESS_TERMCAP_us=$'\e[1;32m'      # underline -> bold green (arguments)
export LESS_TERMCAP_ue=$'\e[0m'
export GROFF_NO_SGR=1                   # man emits the classic sequences the above recolor

# zsh: no reverse-video "%" marker when a command's output lacks a final newline;
# the prompt still starts on a fresh line (PROMPT_SP stays on).
PROMPT_EOL_MARK=''

# Completion listings colored like ls.
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}

export VIRTUAL_ENV_DISABLE_PROMPT=1      # the prompt renders the active venv itself

# ── prompt ──────────────────────────────────────────────────────────────────────
zmodload zsh/datetime
autoload -Uz add-zsh-hook
setopt prompt_subst

typeset -gA _linuxify_color=(
  frame 8         # ╭─ ╰─ connector (bright black)
  path  cyan
  git   magenta
  warn  yellow
  err   red
)
typeset -g  _linuxify_ps1='' _linuxify_branch='' _linuxify_git_st=''
typeset -gi _linuxify_t0_set=0 _linuxify_ran=0 _linuxify_started=0
typeset -gF _linuxify_t0=0

# Visible width (terminal cells) of a prompt string.
_linuxify_width() {
  emulate -L zsh; setopt extendedglob
  local plain=${(%)1}
  plain=${plain//$'\e'\[[0-9;]##m/}
  REPLY=${(m)#plain}
}

# Sets _linuxify_branch (raw, untrusted) and _linuxify_git_st (rendered counters) for $PWD;
# both empty outside a repository.
_linuxify_git() {
  emulate -L zsh
  _linuxify_branch='' _linuxify_git_st=''
  # Outside a repository, skip the fork: walk up looking for .git (a directory, or a file
  # in worktrees/submodules). Microseconds instead of ~7 ms of `git status`.
  if [[ -z ${GIT_DIR-} ]]; then
    local d=$PWD
    while [[ ! -e $d/.git ]]; do
      [[ $d == / ]] && return 0
      d=${d:h}
    done
  fi
  local out
  out=$(GIT_OPTIONAL_LOCKS=0 command git status --porcelain=v2 --branch 2>/dev/null) || return 0
  local head='' oid='' ab line
  local -i ahead=0 behind=0 staged=0 dirty=0 untracked=0 conflicts=0
  for line in ${(f)out}; do
    case $line in
      ('# branch.head '*) head=${line#\# branch.head } ;;
      ('# branch.oid '*)  oid=${line#\# branch.oid } ;;
      ('# branch.ab '*)   ab=${line#\# branch.ab }; ahead=${${ab%% *}#+}; behind=${${ab##* }#-} ;;
      ([12]' '*)          [[ ${line[3]} != . ]] && (( staged++ )); [[ ${line[4]} != . ]] && (( dirty++ )) ;;
      ('u '*)             (( conflicts++ )) ;;
      ('? '*)             (( untracked++ )) ;;
    esac
  done
  [[ $head == '(detached)' ]] && head=${oid[1,7]}
  local st=''
  (( conflicts )) && st+=" %F{$_linuxify_color[err]}✘$conflicts%f"
  (( staged ))    && st+=" %F{$_linuxify_color[warn]}✚$staged%f"
  (( dirty ))     && st+=" %F{$_linuxify_color[warn]}●$dirty%f"
  (( untracked )) && st+=" %F{$_linuxify_color[warn]}?$untracked%f"
  (( ahead ))     && st+=" %F{$_linuxify_color[warn]}↑$ahead%f"
  (( behind ))    && st+=" %F{$_linuxify_color[warn]}↓$behind%f"
  _linuxify_branch=$head _linuxify_git_st=$st
}

# REPLY = line 1. $1 identity segments (already wrapped, may be empty), $2 location,
# $3 branch (escaped), $4 git counters, $5 trailing segments.
_linuxify_compose() {
  local f=$_linuxify_color[frame]
  REPLY="%F{$f}╭──%f$1%F{$f}${1:+-}[%f$2%F{$f}]%f"   # no identity: ╭──[path]
  [[ -n $3 ]] && REPLY+="%F{$f}-[%f%B%F{$_linuxify_color[git]}$3%f%b$4%F{$f}]%f"
  REPLY+=$5
}

_linuxify_preexec() {
  _linuxify_t0=$EPOCHREALTIME _linuxify_t0_set=1 _linuxify_ran=1
  # no blank line on top of a fresh screen: `clear`, `reset`, or a line ending in one of them
  [[ ${${(z)2}[-1]} == (clear|reset) ]] && _linuxify_started=0
}

# Ctrl+L: clear the screen and redraw the prompt without its leading blank line.
_linuxify_clear_screen() {
  _linuxify_ps1=${_linuxify_ps1#$'\n'}
  zle .clear-screen
}
zle -N clear-screen _linuxify_clear_screen

_linuxify_precmd() {
  local -i ec=$?                       # must stay the first statement of the first precmd hook
  emulate -L zsh
  (( _linuxify_ran )) || ec=0            # bare Enter: don't re-report the previous failure
  _linuxify_ran=0

  local f=$_linuxify_color[frame]

  # identity: (venv)─(user[@host])
  local who='%B%n%b' ch='❯'
  (( EUID == 0 )) && who="%B%F{$_linuxify_color[err]}%n%f%b" ch='#'
  [[ -n $SSH_CONNECTION ]] && who+='%B@%m%b'
  local head="%F{$f}(%f$who%F{$f})%f"
  [[ -n $VIRTUAL_ENV ]] && head="%F{$f}(%f${${VIRTUAL_ENV:t}//\%/%%}%F{$f})─%f$head"

  # location: parents + bold current dir; long parent chains collapse to ~/…/a/b/
  local p=${PWD/#$HOME/\~} parent='' leaf
  if [[ $p == '~' || $p == / ]]; then
    leaf=$p
  else
    leaf=${p:t} parent=${p:h}
    [[ $parent != / ]] && parent+=/
    local -a parts=(${(s:/:)parent})
    if (( ${#parent} > 32 && ${#parts} > 3 )); then
      parent="${parts[1]}/…/${(j:/:)parts[-2,-1]}/"
      [[ $p == /* ]] && parent=/$parent
    fi
  fi
  parent=${parent//\%/%%} leaf=${leaf//\%/%%}
  local where="%F{$_linuxify_color[path]}$parent%B$leaf%b%f"

  # trailing segments: -[took 3s]-[✘ 1]
  local tail=''
  if (( _linuxify_t0_set )); then
    local -i s=$(( EPOCHREALTIME - _linuxify_t0 ))
    local took=''
    if   (( s >= 60 )); then took="took $(( s / 60 ))m$(( s % 60 ))s"
    elif (( s >= 2 ));  then took="took ${s}s"
    fi
    [[ -n $took ]] && tail+="%F{$f}-[%f%F{$_linuxify_color[warn]}$took%f%F{$f}]%f"
    _linuxify_t0_set=0
  fi
  (( ec )) && tail+="%F{$f}-[%f%B%F{$_linuxify_color[err]}✘ $ec%f%b%F{$f}]%f"

  _linuxify_git
  local branch=$_linuxify_branch
  local bshow=${branch//\%/%%}

  # Fit the window, degrading in this order: collapse the parents to …/, shorten the
  # branch (never below 8 chars), drop the identity segment. A single directory name
  # wider than the window still wraps: nothing sensible can be done about that.
  local -i limit=$(( COLUMNS - 2 ))
  local line
  _linuxify_compose "$head" "$where" "$bshow" "$_linuxify_git_st" "$tail"; line=$REPLY
  _linuxify_width "$line"
  if (( REPLY > limit )) && [[ -n $parent ]]; then
    where="%F{$_linuxify_color[path]}…/%B$leaf%b%f"
    _linuxify_compose "$head" "$where" "$bshow" "$_linuxify_git_st" "$tail"; line=$REPLY
    _linuxify_width "$line"
  fi
  if (( REPLY > limit )) && [[ -n $branch ]]; then
    local -i keep=$(( ${#branch} - (REPLY - limit) - 1 ))   # minus one cell for the ellipsis
    (( keep < 8 )) && keep=8
    if (( keep < ${#branch} )); then
      bshow="${${branch[1,keep]}//\%/%%}…"
      _linuxify_compose "$head" "$where" "$bshow" "$_linuxify_git_st" "$tail"; line=$REPLY
      _linuxify_width "$line"
    fi
  fi
  if (( REPLY > limit )); then
    _linuxify_compose '' "$where" "$bshow" "$_linuxify_git_st" "$tail"; line=$REPLY
  fi

  local nl=$'\n' arrow=$_linuxify_color[git]
  (( _linuxify_started )) || { nl='' _linuxify_started=1; }
  (( ec )) && arrow=$_linuxify_color[err]
  _linuxify_ps1="$nl$line"$'\n'"%F{$f}╰─%f%B%F{$arrow}$ch%f%b "
}

# First in the list so $? still holds the user's command status (Apple's
# update_terminal_cwd hook from /etc/zshrc_Apple_Terminal would overwrite it).
precmd_functions=(_linuxify_precmd ${precmd_functions:#_linuxify_precmd})
add-zsh-hook preexec _linuxify_preexec
PROMPT='${_linuxify_ps1}'
RPROMPT=''
