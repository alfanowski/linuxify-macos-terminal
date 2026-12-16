# Design notes

Every decision below was made against a measurement on a real screen, not a guess. Numbers
come from macOS 27.2.1, Terminal 2.15, zsh 5.9, an Apple Silicon Mac in dark mode. Pixel values
were sampled from window captures; contrast ratios are WCAG 2.x.

- [Terminal decodes profile colors with a 1.8 gamma](#terminal-decodes-profile-colors-with-a-18-gamma)
- [Background and translucency](#background-and-translucency)
- [Palette](#palette)
- [ls colors](#ls-colors)
- [Prompt](#prompt)
- [Linux behavior for stock commands](#linux-behavior-for-stock-commands)
- [Security](#security)
- [Performance](#performance)
- [Terminal.app quirks the installer works around](#terminalapp-quirks-the-installer-works-around)

## Terminal decodes profile colors with a 1.8 gamma

Terminal stores profile colors as archived `NSColor` objects in the calibrated RGB space
(`NSColorSpace = 1`). It decodes those components with a **1.8 gamma**, not with the sRGB
curve every color picker and hex code assumes. Writing a hex value verbatim therefore renders
noticeably lighter than intended:

| | stored component | shown on screen |
|---|---|---|
| stock "Basic" profile, dark mode | (system color) | `#1E1E1E`, 30 |
| `#1E1E1E` written verbatim | 30/255 = 0.1176 | `#282828`, **40** |
| prediction of the 1.8-gamma model | | 40.0 |
| `#1E1E1E` re-encoded (this project) | 0.0895 | `#1E1E1E`, **30** |

This is what makes hand-written Terminal themes look washed out. `graphite.py` converts each
channel from sRGB to linear light and raises it to 1/1.8. After the fix every gray, the
foreground and the background match their targets **exactly** (0/255 error). The 16 ANSI
colors match within **5/255** per channel; the residue comes from the slightly different RGB
primaries and is below a just-noticeable difference.

## Background and translucency

The background is the stock dark-mode color, `#1E1E1E`, with 75 % opacity and maximum blur.
Terminal composites `shown = α·background + (1 − α)·desktop`, so a translucent window can only
match the stock tone *on average*. Measured on an Aerial wallpaper:

| opacity | shown (median) | range |
|---|---|---|
| 100 % | 30 | 29–31 |
| 90 % | 32 | 29–36 |
| **75 %** (default) | **35** | 28–43 |

Rejected: darkening the base to compensate (`#030303` at 65 % averages 30 over a bright
desktop). Over dark windows, and for every inactive window, it renders practically black.
Maximum blur keeps the animated wallpaper from shifting the tone while it moves. To get the
stock tone everywhere, set `OPACITY = 1.0` in `terminal/graphite.py` and re-run the installer.

## Palette

Hues follow Tokyo Night, tuned for a neutral background. Cyan was moved from hue 202° to
184° so that it sits **37°** from blue (221°), as far apart as GNOME's Tango pair: in `ls`,
directories (blue) and symlinks (cyan) are told apart at a glance. Contrast is reported on the
mean background and on the lightest backdrop measured at 75 % opacity (`#303030`):

| # | slot | color | on `#1E1E1E` | on `#303030` |
|---|---|---|---|---|
| 0 | black | `#3c3c3c` | 1.5 | 1.2 |
| 1 | red | `#f7768e` | 6.3 | 5.0 |
| 2 | green | `#9ece6a` | 9.1 | 7.2 |
| 3 | yellow | `#e0af68` | 8.3 | 6.6 |
| 4 | blue | `#7aa2f7` | 6.6 | 5.2 |
| 5 | magenta | `#bb9af7` | 7.2 | 5.7 |
| 6 | cyan | `#5fd7e0` | 9.8 | 7.7 |
| 7 | white | `#c8c8c8` | 10.0 | 7.9 |
| 8 | bright black | `#8c8c8c` | 5.0 | 3.9 |
| 9 | bright red | `#ff899d` | 7.4 | 5.9 |
| 10 | bright green | `#9fe044` | 10.5 | 8.3 |
| 11 | bright yellow | `#faba4a` | 9.7 | 7.7 |
| 12 | bright blue | `#8db0ff` | 7.8 | 6.2 |
| 13 | bright magenta | `#c7a9ff` | 8.4 | 6.6 |
| 14 | bright cyan | `#86e6ef` | 11.6 | 9.2 |
| 15 | bright white | `#ededed` | 14.2 | 11.3 |
| | foreground | `#dcdcdc` | 12.2 | 9.6 |

Every text color clears 4.5:1 even on the worst backdrop. Bright black, used for secondary
text and the prompt frame, was raised from `#6b6b6b` (3.1:1) to `#8c8c8c`. ANSI black is a
background color by convention; it was lifted from `#161616` to `#3c3c3c` so that programs
printing "black" text on the default background remain readable. Bold uses heavier glyphs,
not brighter colors (`UseBrightBold = false`), as on most Linux terminals.

## ls colors

With Homebrew's GNU coreutils, `ls` is GNU `ls` and uses GNU's own default color database
(`gdircolors -p`), the one Ubuntu and Kali ship: 139 per-extension rules (images and video
bold magenta, archives bold red, audio cyan, backups gray) plus file types. Four deviations:

| key | GNU default | here | why |
|---|---|---|---|
| `su` `sg` `tw` `ow` `st` | white on red, blue on green, … | dark text on a colored cell | GNU's pairs measured below 2:1 on this pastel palette; dark text keeps every badge ≥ 4:1 |
| `pi` `bd` `cd` | black cell behind the name | no cell | a black cell renders as a gray box on this background |
| `or` `mi` | bold red | bold red **underlined** | a broken link would otherwise read as an archive |

The overridden keys **replace** GNU's entries instead of being appended after them, so
`LS_COLORS` contains each key exactly once (a test asserts it). The same string colors zsh's
completion listings. Without GNU coreutils (or with `LINUXIFY_NO_GNU=1`) the system `ls` gets
the same type colors through `LSCOLORS`; BSD `ls` cannot color by extension or detect broken
links.

## Prompt

```
╭──(user)-[~/projects/api]-[main ✚1 ●1 ?1 ↑1]-[took 3s]-[✘ 1]
╰─❯
```

- **Organization from Kali:** each fact is its own bracketed segment on the frame. A segment
  exists only when it says something: git outside a repository, `took` for commands under
  two seconds, `✘` after success are all absent.
- **Frame and arrow:** rounded `╭──`/`╰─❯`. The arrow turns red after a failure, so the state
  of the last command is readable without looking at the right edge.
- **Color is semantic:** cyan where you are, magenta git and the arrow, yellow needs
  attention, red failure. They are ANSI slots, so a different profile palette recolors the
  prompt consistently.
- **Identity:** `(user)` locally, `(user@host)` over SSH, a red user and `#` as root, and a
  `(venv)─` prefix when a Python virtualenv is active.
- **It does not wrap.** When the first line is wider than the window, the prompt degrades
  in a fixed order: collapse the parent directories to `…/`, shorten the branch (never below
  8 characters), drop the identity segment. A single directory name wider than the window
  is the one case nothing can fix.
- **Rhythm:** a blank line before each prompt, except the first one and right after `clear`,
  `reset`, a command line ending in either, or Ctrl+L.
- **A bare Enter** does not repeat the previous error.

## Linux behavior for stock commands

| | macOS default | here |
|---|---|---|
| `clear` | pushes the screen into the scrollback: 49 lines are still there when you scroll up | also sends `ESC[3J`, like ncurses ≥ 6 on Linux: only the visible screen remains (measured 25 lines = the window) |
| output without a final newline | zsh prints a reverse-video `%` marker | no marker; the prompt still starts on a fresh line |
| `grep` | BSD grep colors the match only | GNU grep: file names magenta, line numbers green, separators cyan |
| `diff` | monochrome | `--color=auto` |
| `man` | bold and underline only | colored headings, options and arguments, as Kali's default `.zshrc` does |
| Return key | Terminal draws a `[` mark in the margin of every line | mark indicator hidden; Cmd+↑/↓ still jump between commands |

`ls`, `grep`, `egrep` and `fgrep` are interactive aliases: you keep typing `ls` and `grep`,
scripts and non-interactive shells keep the system binaries (a test asserts it).

## Security

Branch names are controlled by whoever made the repository. In a prompt built with
`PROMPT_SUBST`, a branch named `$(cmd)` can be executed simply by `cd`-ing into the repo. Here
the prompt text is built in a `precmd` hook, `%`-escaped, and stored in `$_linuxify_ps1`;
`PROMPT` is the literal `${_linuxify_ps1}`. zsh never re-evaluates the result of a parameter
expansion, so the branch is printed and not run. The test suite checks this both by rendering
and in a real pseudo-terminal with `PROMPT_SUBST` on.

`git status` runs with `GIT_OPTIONAL_LOCKS=0`, so a prompt drawn while another git command is
running never takes `index.lock` and never makes that command fail.

## Performance

| | cost |
|---|---|
| prompt inside a git repository | 8.2 ms (one `git status --porcelain=v2 --branch`) |
| prompt outside a repository | 0.08 ms (a `.git` walk replaces the fork, which cost 6.7 ms) |
| sourcing `linuxify.zsh` at shell startup | 8.3 ms (one `gdircolors` call) |

## Terminal.app quirks the installer works around

- **The scripting bridge drops alpha.** `set background color` through AppleScript silently
  discards transparency. Colors are only ever written by importing a generated `.terminal`
  file, and the installer reads back what Terminal stored.
- **Re-importing is unpredictable.** Importing a profile whose name exists sometimes creates
  "Graphite 1", sometimes nothing, and always opens a window. The installer parks the
  default on "Basic", deletes the old profile, imports, and closes only the window whose id
  appeared during the import; a failure leaves "Basic" as the safe default.
- **Separate inactive-window settings** make a translucent profile render opaque in its base
  color when the window loses focus. They are disabled.
