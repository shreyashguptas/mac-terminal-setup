#!/usr/bin/env bash
# mac-terminal-setup installer — run it with `make install`.
#
# Safe to run as often as you like. On a new Mac it sets everything up; on a Mac
# that already has it, it brings the Mac in line with the repo: new things get
# installed, things removed from the repo get removed from the Mac, and files
# left behind by older versions of this setup (Ghostty, Oh My Zsh, Powerlevel10k)
# are cleaned up.
#
# Options:
#   --from-upall   called by `upall`: skip upgrades (upall does those next) and the tips
#   --no-brew      skip Homebrew entirely (used by the sandbox test)

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
STATE="$HOME/.local/state/mac-terminal-setup"
BACKUPS="$STATE/backups/$(date +%Y%m%d-%H%M%S)"
FROM_UPALL=false
USE_BREW=true

for arg in "$@"; do
  case $arg in
    --from-upall) FROM_UPALL=true ;;
    --no-brew)    USE_BREW=false ;;
    -h|--help)    sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option: $arg (try --help)" >&2; exit 2 ;;
  esac
done

bold=$'\e[1m'; blue=$'\e[34m'; green=$'\e[32m'; yellow=$'\e[33m'; red=$'\e[31m'; off=$'\e[0m'
step() { printf '\n%s%s==> %s%s\n' "$bold" "$blue" "$1" "$off"; }
ok()   { printf '  %s✓%s %s\n' "$green" "$off" "$1"; }
note() { printf '  %s!%s %s\n' "$yellow" "$off" "$1"; }
die()  { printf '%s%sError:%s %s\n' "$bold" "$red" "$off" "$1" >&2; exit 1; }

# Move a file or folder into this run's backup folder instead of deleting it.
backup() {
  mkdir -p "$BACKUPS"
  mv "$1" "$BACKUPS/$(basename "$1")"
  note "moved old $(basename "$1") to $BACKUPS"
}

[[ $(uname -s) == Darwin ]] || die "this setup is for macOS."
[[ $EUID -ne 0 ]] || die "don't run this with sudo; run it as yourself."
case $REPO in
  */.claude/worktrees/*)
    note "running from a temporary Claude worktree ($REPO)."
    note "~/.zshrc will point here until you run make install from the main repo folder." ;;
esac
mkdir -p "$STATE"

# ---------------------------------------------------------------- Homebrew
if $USE_BREW; then
  step "Homebrew"
  if ! command -v brew >/dev/null 2>&1; then
    for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
      [[ -x $b ]] && eval "$("$b" shellenv bash)" && break
    done
  fi
  if ! command -v brew >/dev/null 2>&1; then
    note "Homebrew isn't installed; installing it (it will ask for your Mac password)"
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
      [[ -x $b ]] && eval "$("$b" shellenv bash)" && break
    done
    command -v brew >/dev/null 2>&1 || die "Homebrew install didn't finish. Re-run make install."
  fi
  ok "Homebrew $(brew --version | head -1 | awk '{print $2}')"

  # Login shells get Homebrew on PATH from ~/.zprofile.
  touch "$HOME/.zprofile"
  if ! grep -q 'brew shellenv' "$HOME/.zprofile"; then
    printf '\neval "$(%s shellenv zsh)"\n' "$(command -v brew)" >> "$HOME/.zprofile"
    ok "added Homebrew to ~/.zprofile"
  fi

  step "Packages from the Brewfile"
  # From upall, only install what's missing: upall's `brew upgrade` does the upgrading.
  $FROM_UPALL && export HOMEBREW_BUNDLE_NO_UPGRADE=1
  brew bundle --file="$REPO/Brewfile" | grep -v '^Using ' || true
  brew bundle check --file="$REPO/Brewfile" >/dev/null || die "some Brewfile packages failed to install (see above)."
  ok "all Brewfile packages installed"

  # Uninstall what an earlier version of the Brewfile installed and this one dropped.
  brew bundle list --file="$REPO/Brewfile" --formula --cask 2>/dev/null | sort > "$STATE/brew.new"
  if [[ -f $STATE/brew.txt ]]; then
    while read -r pkg; do
      [[ -z $pkg ]] && continue
      if brew list "$pkg" >/dev/null 2>&1; then
        if brew uninstall "$pkg" >/dev/null 2>&1; then
          ok "uninstalled $pkg (no longer in the Brewfile)"
        else
          note "kept $pkg: removed from the Brewfile, but something else still needs it"
        fi
      fi
    done < <(comm -23 "$STATE/brew.txt" "$STATE/brew.new")
  fi
  mv "$STATE/brew.new" "$STATE/brew.txt"
fi

# ---------------------------------------------------------------- Config files
step "Config files"
# repo file → where it goes on the Mac
links=(
  "zsh/zshrc:$HOME/.zshrc"
  "starship.toml:$HOME/.config/starship.toml"
)

: > "$STATE/links.new"
for pair in "${links[@]}"; do
  src="$REPO/${pair%%:*}"; dest="${pair#*:}"
  [[ -e $src ]] || die "missing repo file $src"
  mkdir -p "$(dirname "$dest")"
  if [[ -L $dest ]]; then
    rm "$dest"                       # an old link (maybe to an old repo folder)
  elif [[ -e $dest ]]; then
    backup "$dest"                   # a real file someone wrote; keep a copy
  fi
  ln -s "$src" "$dest"
  echo "$dest" >> "$STATE/links.new"
  ok "${dest/#$HOME/~} → ${src/#$HOME/~}"
done
# Links an earlier version made that this version doesn't.
if [[ -f $STATE/links.txt ]]; then
  while read -r old; do
    grep -qxF "$old" "$STATE/links.new" && continue
    [[ -L $old ]] && rm "$old" && ok "removed old link ${old/#$HOME/~}"
  done < "$STATE/links.txt"
fi
mv "$STATE/links.new" "$STATE/links.txt"

[[ -e $HOME/.zshrc.local ]] || note "for lines that should stay on this Mac only, create ~/.zshrc.local"
# Installers (bun, uv, conda init, ...) append to ~/.zshrc, which is the repo's file.
if [[ -d $REPO/.git || -f $REPO/.git ]] && ! git -C "$REPO" diff --quiet -- zsh/zshrc 2>/dev/null; then
  note "zsh/zshrc has changes not saved in git (an installer may have added lines):"
  git -C "$REPO" diff --stat -- zsh/zshrc | sed 's/^/      /'
  note "move lines that are only for this Mac to ~/.zshrc.local, or commit them"
fi

# ---------------------------------------------------------------- Leftovers
step "Leftovers from the old Ghostty / Oh My Zsh setup"
cleaned=false
# Moved, not deleted: ~/.oh-my-zsh/custom may hold your own files.
for f in "$HOME/.oh-my-zsh" "$HOME/.p10k.zsh"; do
  [[ -e $f ]] && { backup "$f"; cleaned=true; }
done
for f in "$HOME/.ghostty-ssh-colors.zsh" "$HOME"/.zcompdump* "$HOME"/.cache/p10k-* \
         "$HOME"/.cache/gitstatus; do
  [[ -e $f || -L $f ]] && { rm -rf "$f"; ok "removed ${f/#$HOME/~}"; cleaned=true; }
done
if $USE_BREW; then
  # Homebrew apps the old setup installed. Add one to the Brewfile to keep it.
  for cask in ghostty font-jetbrains-mono-nerd-font; do
    grep -qE "^cask \"$cask\"" "$REPO/Brewfile" && continue
    brew list --cask "$cask" >/dev/null 2>&1 || continue
    # --force: also works when the app was already dragged to the Trash.
    if brew uninstall --cask --force "$cask" >/dev/null 2>&1; then
      ok "uninstalled $cask (installed by the old setup)"; cleaned=true
    else
      note "couldn't uninstall $cask; run: brew uninstall --cask --force $cask"
    fi
  done
  # A completion link into a deleted app makes compinit print an error in every new shell.
  for f in "$(brew --prefix)"/share/zsh/site-functions/*; do
    [[ -L $f && ! -e $f ]] && { rm "$f"; ok "removed broken completion link ${f##*/}"; cleaned=true; }
  done
fi
$cleaned || ok "nothing to clean up"

# ---------------------------------------------------------------- Rex
step "Rex"
rex_bin="${REX_BIN_DIR:+$REX_BIN_DIR/rex}"
[[ -x ${rex_bin:-} ]] || rex_bin="/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
if [[ -x $rex_bin ]]; then
  ok "Rex $("$rex_bin" version 2>/dev/null | head -1 | awk '{print $2}')"
  comp_dir="$HOME/.local/share/zsh/site-functions"
  mkdir -p "$comp_dir"
  "$rex_bin" completion zsh > "$comp_dir/_rex.tmp" && mv "$comp_dir/_rex.tmp" "$comp_dir/_rex"
  ok "Tab completion for the rex command"
  # Rex's own terminal type, plus an ssh rule that falls back for servers that lack it.
  if "$rex_bin" terminfo setup >/dev/null 2>&1; then
    ok "Rex terminal type installed (rex terminfo setup)"
  else
    note "rex terminfo setup didn't finish; run it yourself to see why"
  fi
else
  note "Rex isn't installed. Get it from https://www.superlogical.com/rex, then run make install again."
fi

# ---------------------------------------------------------------- Git
step "Git settings"
git config --global push.autoSetupRemote true   # first push sets the upstream (prompt shows ⇡⇣)
git config --global fetch.prune true            # forget branches deleted on the remote
ok "push.autoSetupRemote, fetch.prune"

# ---------------------------------------------------------------- Check
step "Checking a new shell starts cleanly"
errors=$(zsh -i -c 'exit' 2>&1 >/dev/null || true)
if [[ -n $errors ]]; then
  printf '%s\n' "$errors" | sed 's/^/    /'
  die "zsh printed errors on startup (above)."
fi
start=$(perl -MTime::HiRes=time -e 'printf "%.0f", time*1000')
for _ in 1 2 3; do zsh -i -c 'exit' >/dev/null 2>&1 || true; done
end=$(perl -MTime::HiRes=time -e 'printf "%.0f", time*1000')
ok "new shell starts in about $(( (end - start) / 3 )) ms"

$FROM_UPALL && exit 0
printf '\n%s%sDone.%s Open a new Rex tab to use it. Type %skeys%s for shortcuts, %supall%s to update everything.\n' \
  "$bold" "$green" "$off" "$bold" "$off" "$bold" "$off"
