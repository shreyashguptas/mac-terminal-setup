# mac-terminal-setup

My Mac's terminal in one command: zsh for the [Rex](https://www.superlogical.com/rex) terminal, with a fast git-aware prompt, suggestions from history as you type, and `upall` to keep every package on the Mac up to date.

```bash
git clone https://github.com/shreyashguptas/mac-terminal-setup.git ~/Documents/Projects/mac-terminal-setup
cd ~/Documents/Projects/mac-terminal-setup
make install
```

Then open a new Rex tab. Run `make install` again any time: it brings the Mac in line with the repo.

## What you get

| | What it does | Comes from |
|---|---|---|
| Prompt | Folder, git branch, unsaved changes (`!2 ?1`), commits ahead/behind (`⇡1 ⇣2`); on the right, failed exit codes, slow-command timing and `user@host` over SSH | [Starship](https://starship.rs) |
| Suggestions | Gray text from your history as you type; **→** or **End** accepts it, **Option+→** accepts one word | [zsh-autosuggestions](https://github.com/zsh-users/zsh-autosuggestions) |
| History search | Type part of a command, press **↑** / **↓** to step through past commands containing it | [zsh-history-substring-search](https://github.com/zsh-users/zsh-history-substring-search) |
| Command colors | Green while a command exists, red for a typo | [zsh-syntax-highlighting](https://github.com/zsh-users/zsh-syntax-highlighting) |
| Tab completion | Menu with arrow keys, case-insensitive, extra completions for many tools | [zsh-completions](https://github.com/zsh-users/zsh-completions) + zsh |
| SSH tab colors | Each server gets its own background tint (same server, same color), back to normal when ssh exits | `zsh/ssh-tab-colors.zsh` |
| `upall` | Updates this setup and every package manager on the Mac | `zsh/upall.zsh` |
| `keys` | Prints the keyboard shortcuts | `zsh/zshrc` |

`ls`, `cat`, `grep`, `find` and `top` are the real macOS commands. Rex handles colors, fonts and light/dark mode itself, so there is no theme to configure here.

## upall

One command that updates everything:

1. pulls the latest version of this repo (when you're on `main` with no unsaved edits) and re-runs `make install`
2. updates every package manager it finds, and what each one installed: Homebrew (and its apps), Mac App Store (`mas`), npm, pnpm, Bun, Deno, uv, pipx, Rust, Cargo apps, GitHub CLI extensions, Claude Code, mise, Conda
3. lists macOS updates (it doesn't install them, because that can restart the Mac)

Each step that fails is listed at the end; the rest still run. If it finds a package manager it doesn't know yet (MacPorts, Nix, asdf, nvm, …), it says so. To support a new one, add one line to [zsh/upall.zsh](zsh/upall.zsh).

## How it's put together

```
Makefile               make install / make test / make update
Brewfile               Homebrew packages this setup needs
scripts/install.sh     what make install runs
zsh/zshrc              your ~/.zshrc (a link to this file)
zsh/upall.zsh          the upall command
zsh/ssh-tab-colors.zsh SSH tab colors
starship.toml          prompt settings (~/.config/starship.toml links here)
tests/sandbox-test.sh  make test
```

- **Edit the repo, not `~/.zshrc`.** `~/.zshrc` is a link to `zsh/zshrc`, so edits show up in the next new tab.
- **This-Mac-only lines** (secrets, work paths, lines an installer wants to add) go in `~/.zshrc.local`. It's loaded last and never touched.
- **Anything `make install` replaces is backed up** to `~/.local/state/mac-terminal-setup/backups/`.
- **Removing things:** delete a line from the Brewfile, or a link from `scripts/install.sh`, and the next `make install` removes it from the Mac too. It only ever removes things this repo added.

## Testing changes

```bash
make test
```

Runs `make install` against a throwaway home folder (your real files aren't touched), then checks the shell starts cleanly, every feature loads, a second run changes nothing, and every command `upall` uses still accepts its flags.

## What `make install` does

1. Installs Homebrew if it's missing, and the packages in the Brewfile
2. Links `~/.zshrc` and `~/.config/starship.toml` to the repo (backing up anything already there)
3. Cleans up the older Ghostty / Oh My Zsh / Powerlevel10k setup this repo used to install, including the Ghostty app and JetBrains Mono Nerd Font it installed with Homebrew (add `cask "ghostty"` to the Brewfile to keep Ghostty), and Tab-completion links left pointing at deleted apps
4. Sets up Rex: Tab completion for the `rex` command, and Rex's terminal type (`rex terminfo setup`)
5. Sets two git defaults: `push.autoSetupRemote` (so the prompt can show ahead/behind) and `fetch.prune`
6. Checks a new shell starts without errors and reports how fast
