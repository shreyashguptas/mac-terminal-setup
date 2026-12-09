# upall — one command that brings this Mac fully up to date:
#   1. pulls the latest version of this repo and re-runs `make install`
#   2. updates every package manager it finds, and everything each one installed
#   3. lists macOS updates (installing those can restart the Mac, so it only lists them)
# A step that fails doesn't stop the others; failures are listed at the end.
#
# Adding a package manager: add one `_upall_step` line below, guarded by
# `(( $+commands[tool] ))` so Macs without it skip it. If upall finds a manager it
# doesn't know yet, it says so at the end.

upall() {
  emulate -L zsh
  local -a failed unknown notes
  local repo=$MAC_TERMINAL_SETUP_DIR

  # Run one step: print a header, run the command, remember the name if it fails.
  _upall_step() {
    local name=$1; shift
    print -P "\n%F{cyan}%B==> $name%b%f"
    eval "$*" || failed+=("$name")
  }
  # True when the command comes from Homebrew (then `brew upgrade` already updates it).
  _upall_from_brew() {
    [[ -n $HOMEBREW_PREFIX && ${commands[$1]:A} == $HOMEBREW_PREFIX/* ]]
  }

  # ----- 1. This setup itself -----
  if [[ -d $repo/.git || -f $repo/.git ]]; then
    local branch=$(git -C $repo symbolic-ref --short -q HEAD)
    if [[ $branch == main ]] && git -C $repo diff --quiet && git -C $repo diff --cached --quiet; then
      _upall_step "mac-terminal-setup: get latest" 'git -C "$repo" pull --ff-only --quiet'
    else
      notes+=("mac-terminal-setup wasn't updated from GitHub: it's on branch '${branch:-none}' or has unsaved edits in $repo")
      print -P "\n%F{yellow}==> ${notes[-1]}%f"
    fi
  fi
  _upall_step "mac-terminal-setup: make install" '"$repo/scripts/install.sh" --from-upall'

  # ----- 2. Package managers -----
  (( $+commands[brew] )) && _upall_step "Homebrew: apps and tools" \
    'brew update && brew upgrade --greedy && brew cleanup'
  (( $+commands[mas] )) && _upall_step "Mac App Store apps" 'mas upgrade'
  (( $+commands[npm] )) && _upall_step "npm and global npm packages" \
    'npm install -g npm@latest && npm update -g'
  (( $+commands[pnpm] )) && _upall_step "pnpm global packages" 'pnpm update -g --latest'
  (( $+commands[bun] )) && ! _upall_from_brew bun && _upall_step "Bun" 'bun upgrade'
  (( $+commands[deno] )) && ! _upall_from_brew deno && _upall_step "Deno" 'deno upgrade'
  if (( $+commands[uv] )); then
    # Only the standalone uv installer can self-update (it leaves a receipt file).
    [[ -f ${XDG_CONFIG_HOME:-$HOME/.config}/uv/uv-receipt.json ]] && _upall_step "uv" 'uv self update'
    _upall_step "uv tools" 'uv tool upgrade --all'
  fi
  (( $+commands[pipx] )) && _upall_step "pipx apps" 'pipx upgrade-all'
  (( $+commands[rustup] )) && _upall_step "Rust toolchains" 'rustup update'
  (( $+commands[cargo-install-update] )) && _upall_step "Cargo apps" 'cargo install-update -a'
  (( $+commands[gh] )) && _upall_step "GitHub CLI extensions" 'gh extension upgrade --all'
  (( $+commands[claude] )) && ! _upall_from_brew claude && _upall_step "Claude Code" 'claude update'
  if (( $+commands[mise] )); then
    # Only the standalone mise (in ~/.local/bin) can self-update.
    [[ ${commands[mise]:A} == $HOME/.local/* ]] && _upall_step "mise" 'mise self-update --yes'
    _upall_step "mise tools" 'mise upgrade'
  fi
  (( $+commands[conda] )) && _upall_step "Conda" \
    'conda update -n base -y conda && conda update -n base --all -y'

  # ----- 3. macOS -----
  _upall_step "macOS updates (listed only; install them in System Settings)" 'softwareupdate --list'

  # Package managers upall can't update yet, so they don't get missed silently.
  local tool
  for tool in port nix asdf volta fnm pyenv rbenv sdk; do
    (( $+commands[$tool] || $+functions[$tool] )) && unknown+=($tool)
  done
  [[ -s ${NVM_DIR:-$HOME/.nvm}/nvm.sh ]] && unknown+=(nvm)

  unfunction _upall_step _upall_from_brew
  local n
  for n in $notes; do print -P "\n%F{yellow}Note:%f $n"; done
  if (( ${#unknown} )); then
    print -P "\n%F{yellow}Not updated (upall doesn't know these yet):%f ${(j:, :)unknown}"
    print    "Add a line for each to zsh/upall.zsh in $repo."
  fi
  if (( ${#failed} )); then
    print -P "\n%F{red}%BFailed:%b%f ${(j:, :)failed}"
    print    "Everything else finished. Scroll up to the failed step to see why."
    return 1
  fi
  print -P "\n%F{green}%BEverything is up to date.%b%f Open a new tab to load any setup changes."
}
