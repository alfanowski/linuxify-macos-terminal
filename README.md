<div align="center">

# linuxify-macos-terminal

**macOS Terminal.app, with the look and the habits of a Linux terminal.**<br>
Calibrated colors, a Kali-style zsh prompt, GNU `ls` and `grep`, a `clear` that actually clears.

<a href="https://github.com/alfanowski/linuxify-macos-terminal/actions/workflows/test.yml"><img src="https://github.com/alfanowski/linuxify-macos-terminal/actions/workflows/test.yml/badge.svg" alt="test"></a>
<a href="https://github.com/alfanowski/linuxify-macos-terminal/releases"><img src="https://img.shields.io/github/v/release/alfanowski/linuxify-macos-terminal?label=release&color=7aa2f7" alt="Release"></a>
<a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="License: MIT"></a>
<img src="https://img.shields.io/badge/macOS-Terminal.app-1e1e1e.svg" alt="macOS Terminal.app">
<img src="https://img.shields.io/badge/shell-zsh-5fd7e0.svg" alt="zsh">

<sub>no prompt framework · one file sourced by your .zshrc · 50 tests · every color measured on screen</sub>

</div>

<table>
  <tr>
    <th>Stock Terminal.app</th>
    <th>With linuxify</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/before.png" alt="Stock Terminal.app: plain zsh prompt, uncolored ls, error indistinguishable from output"></td>
    <td><img src="docs/screenshots/after.png" alt="linuxify: framed prompt with git state and error segment, ls colored by file type and extension"></td>
  </tr>
</table>
<p align="center"><sub>Same window size, same commands. Screenshots use the opaque variant; the default is 75 % translucent.</sub></p>

---

## Same terminal, same commands, Linux behavior

Terminal.app is fine until you have used a Linux box: `ls` without colors, `grep` that only
highlights the match, `clear` that leaves everything in the scrollback, a stray `%` after
output without a newline, and themes that always look washed out. This project fixes all of
it without replacing your terminal, your shell or your commands: you keep typing `ls`,
`grep` and `clear`.

| **Measured, not eyeballed** | **Nothing new to learn** | **Tested and reversible** |
| :-- | :-- | :-- |
| Terminal decodes profile colors with a 1.8 gamma, which is why hand-made themes look pale. Every color here is re-encoded and verified on screen to 0/255 on grays. | Plain zsh and git, no framework. GNU tools are interactive aliases: scripts still get the system binaries. | 50 tests in CI, including a real-terminal check that hostile branch names cannot run code. One command uninstalls. |

## Install

```bash
git clone https://github.com/alfanowski/linuxify-macos-terminal.git ~/.linuxify
~/.linuxify/install.sh
```

Then open a new Terminal window (Cmd+N). Windows that are already open keep their settings.

The installer is idempotent: run it again after every `git pull`. It does three things, each
of which can be skipped:

| step | what it does | skip with |
|---|---|---|
| GNU tools | `brew install coreutils grep` if missing (needs [Homebrew](https://brew.sh); without it you get the BSD fallback) | `--no-gnu` |
| zsh | adds a marked block to `~/.zshrc` that sources `zsh/linuxify.zsh` from the checkout; backs up first, writes atomically, follows a symlinked `.zshrc` | n/a |
| Terminal | generates and imports the **Graphite** profile, makes it the default, verifies what Terminal stored | `--no-profile` |

Requirements: macOS with Terminal.app, zsh (the default shell), `python3` (the one from the
Xcode Command Line Tools is fine).

## What changes

| | stock | linuxify |
|---|---|---|
| Prompt | `user@host dir %` | framed, segmented, git-aware (below) |
| `ls` | no colors | GNU `ls`: types **and** 139 extensions, broken links flagged |
| `grep` | match only | GNU `grep`: file names, line numbers, separators |
| `clear` | old output stays in the scrollback | scrollback wiped, as on Linux |
| Output without trailing newline | reverse-video `%` | nothing |
| `diff`, `man`, Tab completion | monochrome | colored |
| Return key | a `[` mark appears in the margin | hidden (Cmd+↑/↓ still jump between commands) |
| Colors | calibrated for sRGB, shown 1.8-gamma | re-encoded, exact on screen |

<p align="center"><img src="docs/screenshots/tools.png" width="640" alt="GNU grep with colored file names and line numbers; ls -l with a symlink in cyan, an archive in red and a broken link underlined"></p>

## The prompt

```
╭──(user)-[~/projects/api]-[main ✚1 ●1 ?1 ↑1]-[took 3s]-[✘ 1]
╰─❯
```

Every fact has its own segment, and a segment appears only when it has something to say.

| segment | shows | when |
|---|---|---|
| `(user)` | who you are; `(user@host)` over SSH, red as root | always |
| `(venv)─` | the active Python virtualenv | a venv is active |
| `[~/projects/api]` | parent dirs, current dir in bold | always |
| `[main ✚1 ●1 ?1 ↑1]` | branch, staged, modified, untracked, ahead/behind (`✘` conflicts) | inside a git repo |
| `[took 3s]` | duration of the last command | it took 2 s or more |
| `[✘ 1]` | exit code; the `❯` arrow turns red too | it failed |

Colors carry meaning only: **cyan** where you are, **magenta** git and the arrow, **yellow**
needs attention, **red** failure. On a narrow window the prompt shortens itself instead of
wrapping. The reasoning and the numbers are in [`docs/design.md`](docs/design.md).

## Customize

| to | do |
|---|---|
| keep the system `ls` and `grep` | `export LINUXIFY_NO_GNU=1` before the linuxify block in `~/.zshrc` |
| get the exact stock background (no translucency) | `OPACITY = 1.0` in `terminal/graphite.py`, then `terminal/install-profile.sh` |
| change the palette or font | edit the constants at the top of `terminal/graphite.py`, then `terminal/install-profile.sh` |
| use the system `ls` once | `command ls` |

## Uninstall

```bash
~/.linuxify/uninstall.sh
```

It removes the block from `~/.zshrc` (with a backup), makes Terminal's stock **Basic**
profile the default again and deletes **Graphite**. Homebrew packages are left alone; the
command to remove them is printed.

## Tests

```bash
zsh tests/run.zsh                    # with GNU tools
LINUXIFY_NO_GNU=1 zsh tests/run.zsh  # BSD fallback
```

The suite is hermetic (temporary fixtures, `zsh -f`, never your own configuration) and covers
the prompt in every state, window-width degradation, `%` and hostile branch names, a real
pseudo-terminal injection check, the tool layer, the `.zshrc` installer (idempotence, file
mode, symlinks, exact uninstall) and the profile generator. CI runs both modes on macOS.

## FAQ

<details>
<summary><b>Why not Starship, oh-my-zsh or Powerlevel10k?</b></summary>

They are excellent, and they are frameworks. This is a single file of plain zsh with no
plugins, no external binaries for the prompt, and an 8 ms prompt inside a git repo
(0.08 ms outside one).
</details>

<details>
<summary><b>Why not just switch to iTerm2, Ghostty or WezTerm?</b></summary>

That is a fine answer if you want a different terminal. This project is for people who want
to keep the built-in one and simply have it behave.
</details>

<details>
<summary><b>Will this break my scripts?</b></summary>

No. Everything is guarded by `[[ -o interactive ]]`, and the GNU tools are aliases, which
scripts never see. A test asserts that a non-interactive shell still resolves the system
`ls`, `grep` and `clear`.
</details>

<details>
<summary><b>The background is not exactly the stock color.</b></summary>

With translucency the tone depends on what is behind the window: it averages the stock
`#1E1E1E` and varies within about ±8/255. Set `OPACITY = 1.0` for an exact match. See
[Background and translucency](docs/design.md#background-and-translucency).
</details>

<details>
<summary><b>Some flags of macOS <code>ls</code> are missing.</b></summary>

GNU `ls` has no `-@`, `-e` or `-O`. Use `command ls -@` for those, or set `LINUXIFY_NO_GNU=1`.
</details>

## License

[MIT](LICENSE)
