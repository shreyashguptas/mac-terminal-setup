# Notes for coding agents

This repo is one person's Mac terminal setup for the Rex terminal: zsh, a Starship prompt, three zsh-users plugins from Homebrew, and the `upall` updater. `make install` is the only install path and must stay safe to re-run.

## Rules

- **Keep it minimal and fast.** No tools that replace `ls`, `cat`, `grep`, `find` or `top` (no eza, bat, fd, ripgrep aliases, fzf, etc.). Every startup addition costs time; `make install` prints the startup time, keep it under ~60 ms.
- **Only well-known open-source projects**, installed through the Brewfile.
- **`make install` must be idempotent.** A second run must change nothing. Anything it replaces gets backed up under `~/.local/state/mac-terminal-setup/backups/`, never deleted.
- **Removal is driven by state files** in `~/.local/state/mac-terminal-setup/` (`brew.txt`, `links.txt`). To stop managing something, remove it from the Brewfile or the `links` list; don't add one-off delete commands. Leftovers from older setups that predate the state files go in the "Leftovers" section of `scripts/install.sh`.
- **New package manager in `upall`:** add one `_upall_step` line in `zsh/upall.zsh`, guarded by `(( $+commands[tool] ))`, and add its flags to the "still accept their flags" checks in `tests/sandbox-test.sh`. Check the real flags with the tool's `--help` first; a dropped flag broke upall once.
- **`scripts/install.sh` runs under macOS's bash 3.2.** Empty arrays under `set -u` need `${arr[@]+"${arr[@]}"}`.
- **Test before saying it works:** run `make test` (uses a throwaway home folder). For anything visible, also look at it in a real Rex tab.
- Rex sets `TERM_PROGRAM=rex` and `REX_BIN_DIR`; it handles colors, fonts and light/dark itself, and ignores terminal title changes (OSC 2).
