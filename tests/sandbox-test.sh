#!/usr/bin/env bash
# Runs `make install` against a throwaway home folder and checks the result,
# so changes can be tried without touching the real ~/.zshrc and friends.
#
# Homebrew is shared by the whole Mac, so the Brewfile packages really get
# installed (they are needed for the shell checks). Set NO_BREW=1 to skip that.
#
# Also checks that every command `upall` runs still accepts the flags it uses,
# for each tool installed on this Mac (an upall step broke once over a flag
# that a tool had dropped).

set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SANDBOX="$(mktemp -d "${TMPDIR:-/tmp}/mac-terminal-setup-test.XXXXXX")"
FAKE_HOME="$SANDBOX/home"
mkdir -p "$FAKE_HOME"
REAL_HOME="$HOME"
pass=0; fail=0

check() {  # check "description" command...
  local what=$1; shift
  if "$@" >/dev/null 2>&1; then printf '  \e[32mPASS\e[0m %s\n' "$what"; pass=$((pass+1))
  else printf '  \e[31mFAIL\e[0m %s\n' "$what"; fail=$((fail+1)); fi
}
in_home() { HOME="$FAKE_HOME" "$@"; }
# Run zsh code in an interactive shell inside the sandbox, as if in a Rex tab.
zsh_in_home() { HOME="$FAKE_HOME" TERM_PROGRAM=rex zsh -i -c "$1"; }

install_args=()
[[ ${NO_BREW:-0} == 1 ]] && install_args+=(--no-brew)
command -v brew >/dev/null && export HOMEBREW_CACHE="$(brew --cache)"   # reuse downloads

echo "Sandbox home: $FAKE_HOME"

# ---- Pretend this Mac has the old Ghostty / Oh My Zsh setup
mkdir -p "$FAKE_HOME/.oh-my-zsh/custom/plugins/zsh-autosuggestions" \
         "$FAKE_HOME/.oh-my-zsh/custom/themes/powerlevel10k" \
         "$FAKE_HOME/.cache/p10k-dump" "$FAKE_HOME/.ssh"
echo 'echo old zshrc; export OLD_SETUP=1' > "$FAKE_HOME/.zshrc"
echo '# p10k settings' > "$FAKE_HOME/.p10k.zsh"
echo '# old' > "$FAKE_HOME/.ghostty-ssh-colors.zsh"
touch "$FAKE_HOME/.zcompdump-mac-5.9"
echo 'Host example' > "$FAKE_HOME/.ssh/config"
echo 'alias mine=1' > "$FAKE_HOME/.oh-my-zsh/custom/my-aliases.zsh"
cp "$REAL_HOME/.zprofile" "$FAKE_HOME/.zprofile" 2>/dev/null || true

echo; echo "== First install (over the old setup)"
in_home "$REPO/scripts/install.sh" ${install_args[@]+"${install_args[@]}"} > "$SANDBOX/install1.log" 2>&1
check "make install succeeds" test $? -eq 0 || true
tail -3 "$SANDBOX/install1.log" | sed 's/^/     /'
check "~/.zshrc links to the repo"            test "$(readlink "$FAKE_HOME/.zshrc")" = "$REPO/zsh/zshrc"
check "starship.toml links to the repo"       test "$(readlink "$FAKE_HOME/.config/starship.toml")" = "$REPO/starship.toml"
check "old ~/.zshrc kept in a backup"         grep -rq 'old zshrc' "$FAKE_HOME/.local/state/mac-terminal-setup/backups"
check "Oh My Zsh removed"                     test ! -e "$FAKE_HOME/.oh-my-zsh"
check "own Oh My Zsh files kept in a backup"  grep -rq 'alias mine' "$FAKE_HOME/.local/state/mac-terminal-setup/backups"
check "p10k settings moved to backup"         test ! -e "$FAKE_HOME/.p10k.zsh"
check "old Ghostty ssh colors file removed"   test ! -e "$FAKE_HOME/.ghostty-ssh-colors.zsh"
check "old completion cache removed"          test ! -e "$FAKE_HOME/.zcompdump-mac-5.9"
check "p10k cache removed"                    test ! -e "$FAKE_HOME/.cache/p10k-dump"
check "existing ssh config kept"              grep -q 'Host example' "$FAKE_HOME/.ssh/config"
check "git push.autoSetupRemote set"          test "$(in_home git config --global push.autoSetupRemote)" = true

echo; echo "== The new shell"
errs=$(zsh_in_home 'exit' 2>&1 >/dev/null)
check "starts with no errors or warnings"     test -z "$errs"
[[ -n $errs ]] && printf '%s\n' "$errs" | sed 's/^/     /'
check "old zshrc no longer runs"              zsh_in_home '[[ -z $OLD_SETUP ]]'
check "repo folder found"                     zsh_in_home "[[ \$MAC_TERMINAL_SETUP_DIR == '$REPO' ]]"
check "upall is installed"                    zsh_in_home '(( $+functions[upall] ))'
check "keys cheat sheet is installed"         zsh_in_home '(( $+functions[keys] ))'
check "history suggestions loaded"            zsh_in_home '(( $+functions[_zsh_autosuggest_start] ))'
check "command coloring loaded"               zsh_in_home '(( $+functions[_zsh_highlight] ))'
check "Up arrow searches history"             zsh_in_home '[[ $(bindkey "^[[A") == *history-substring-search-up ]]'
check "Starship prompt active"                zsh_in_home '[[ $PROMPT == *starship* ]]'
check "SSH tab colors on in Rex"              zsh_in_home '(( $+functions[ssh] ))'
check "SSH tab colors off elsewhere"          env HOME="$FAKE_HOME" TERM_PROGRAM=Apple_Terminal zsh -i -c '(( ! $+functions[ssh] ))'
check "pnpm global folder on PATH"            zsh_in_home '[[ ${path[(r)$PNPM_HOME/bin]} ]]'
check "real ls / cat / grep not replaced"     zsh_in_home '[[ $(whence -w cat) == "cat: command" && $(whence -w ls) == "ls: command" ]]'
check "~/.zshrc.local is loaded"              bash -c "echo 'export LOCAL_OK=1' > '$FAKE_HOME/.zshrc.local'; HOME='$FAKE_HOME' zsh -i -c '[[ \$LOCAL_OK == 1 ]]'"
rm -f "$FAKE_HOME/.zshrc.local"
prompt=$(HOME="$FAKE_HOME" zsh -i -c 'cd "'"$REPO"'" && starship prompt' 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g; s/%{//g; s/%}//g')
check "prompt shows the git branch"           grep -q "$(git -C "$REPO" branch --show-current)" <<<"$prompt"
printf '     prompt: %s\n' "$(tr '\n' ' ' <<<"$prompt")"

check "ssh colors never go into ssh output"  bash -c "! HOME='$FAKE_HOME' TERM_PROGRAM=rex zsh -i -c 'ssh -G example.com' 2>/dev/null </dev/null | od -An -c | grep -q '033'"
check "ssh: -B/-P values aren't taken as host" zsh_in_home 'functions ssh | grep -q "BbcDEeFIiJLlmOoPpQRSWw"'
mkdir -p "$FAKE_HOME/.local/share/zsh/site-functions"
echo '#compdef footool' > "$FAKE_HOME/.local/share/zsh/site-functions/_footool"
check "new Tab completions show up right away"  zsh_in_home '(( $+_comps[footool] ))'
rm -f "$FAKE_HOME/.local/share/zsh/site-functions/_footool"

echo; echo "== Running make install again"
backups_before=$(ls "$FAKE_HOME/.local/state/mac-terminal-setup/backups" | wc -l)
in_home "$REPO/scripts/install.sh" ${install_args[@]+"${install_args[@]}"} > "$SANDBOX/install2.log" 2>&1
check "second run succeeds"                   test $? -eq 0
check "second run backs nothing up"           test "$(ls "$FAKE_HOME/.local/state/mac-terminal-setup/backups" | wc -l)" -eq "$backups_before"
# A link an older version made, that the current version no longer lists:
ln -s "$REPO/README.md" "$FAKE_HOME/.old-thing"
echo "$FAKE_HOME/.old-thing" >> "$FAKE_HOME/.local/state/mac-terminal-setup/links.txt"
in_home "$REPO/scripts/install.sh" ${install_args[@]+"${install_args[@]}"} > "$SANDBOX/install3.log" 2>&1
check "links dropped from the repo get removed" test ! -L "$FAKE_HOME/.old-thing"
# The folder was moved or renamed: links get re-pointed.
ln -sfn /nonexistent/zshrc "$FAKE_HOME/.zshrc"
in_home "$REPO/scripts/install.sh" ${install_args[@]+"${install_args[@]}"} > "$SANDBOX/install4.log" 2>&1
check "stale link from a moved folder is fixed" test "$(readlink "$FAKE_HOME/.zshrc")" = "$REPO/zsh/zshrc"

echo; echo "== Old-setup Homebrew leftovers (stand-in brew, nothing real is uninstalled)"
LEFT="$SANDBOX/leftovers"; mkdir -p "$LEFT/bin" "$LEFT/home" "$LEFT/prefix/share/zsh/site-functions"
SF="$LEFT/prefix/share/zsh/site-functions"
ln -s /nonexistent/Ghostty.app/_ghostty "$SF/_ghostty"      # link into a deleted app
echo '#compdef keepme' > "$LEFT/keepme"; ln -s "$LEFT/keepme" "$SF/_keepme"
touch "$LEFT/installed-ghostty" "$LEFT/installed-font-jetbrains-mono-nerd-font" "$LEFT/installed-btop"
cat > "$LEFT/bin/brew" <<EOF
#!/bin/sh
echo "brew \$*" >> "$LEFT/calls.log"
case "\$*" in
  --version) echo "Homebrew 9.9.9" ;;
  --prefix)  echo "$LEFT/prefix" ;;
  "list --cask "*) exec test -e "$LEFT/installed-\$3" ;;
  "uninstall --cask --force "*) rm -f "$LEFT/installed-\$4" ;;
esac
exit 0
EOF
chmod +x "$LEFT/bin/brew"
HOME="$LEFT/home" PATH="$LEFT/bin:$PATH" "$REPO/scripts/install.sh" > "$SANDBOX/leftovers.log" 2>&1
check "install with old casks succeeds"       test $? -eq 0
check "old Ghostty cask uninstalled"          test ! -e "$LEFT/installed-ghostty"
check "old Nerd Font cask uninstalled"        test ! -e "$LEFT/installed-font-jetbrains-mono-nerd-font"
check "other casks left alone"                test -e "$LEFT/installed-btop"
check "broken completion link removed"        test ! -L "$SF/_ghostty"
check "working completion link kept"          test -L "$SF/_keepme"
HOME="$LEFT/home" PATH="$LEFT/bin:$PATH" "$REPO/scripts/install.sh" > "$SANDBOX/leftovers2.log" 2>&1
check "second run has nothing to clean up"    grep -q 'nothing to clean up' "$SANDBOX/leftovers2.log"

echo; echo "== upall's commands still accept their flags (tools on this Mac)"
has_flag() {  # has_flag tool "help command" flag
  command -v "$1" >/dev/null || return 0
  local out; out=$(eval "$2" 2>&1)
  grep -q -- "$3" <<<"$out"
}
check "brew upgrade --greedy"           has_flag brew   'brew upgrade --help' '--greedy'
check "npm update -g"                   has_flag npm    'npm help update' '\-g\|global'
check "pnpm update -g --latest"        has_flag pnpm   'pnpm update --help' '\-\-latest'
check "bun upgrade"                     has_flag bun    'bun upgrade --help' 'upgrade'
check "uv tool upgrade --all"           has_flag uv     'uv tool upgrade --help' '\-\-all'
check "rustup update"                   has_flag rustup 'rustup update --help' 'update'
check "gh extension upgrade --all"      has_flag gh     'gh extension upgrade --help' '\-\-all'
check "claude update"                   has_flag claude 'claude update --help' 'update'
check "pipx upgrade-all"                has_flag pipx   'pipx upgrade-all --help' 'upgrade-all'
check "mas upgrade"                     has_flag mas    'mas help upgrade' 'upgrade'
check "mise upgrade"                    has_flag mise   'mise upgrade --help' 'upgrade'
check "softwareupdate --list"           has_flag softwareupdate 'softwareupdate -h' '\-\-list'

echo; echo "== upall with stand-in tools (order, failure report, unknown managers)"
STUBS="$SANDBOX/stubs"; mkdir -p "$STUBS"
# git is a stand-in too, so this never pulls the real repo.
for t in brew npm pnpm uv rustup gh softwareupdate port git; do
  printf '#!/bin/sh\necho "%s $*" >> "%s/calls.log"\n' "$t" "$SANDBOX" > "$STUBS/$t"
done
printf '#!/bin/sh\necho "rustup $*" >> "%s/calls.log"; exit 1\n' "$SANDBOX" > "$STUBS/rustup"
chmod +x "$STUBS"/*
out=$(HOME="$FAKE_HOME" TERM_PROGRAM=rex PATH="$STUBS:/usr/bin:/bin:/usr/sbin:/sbin" \
      HOMEBREW_PREFIX=/nonexistent zsh -i -c 'path=('"$STUBS"' /usr/bin /bin /usr/sbin /sbin); rehash;
      upall' 2>&1)
code=$?
check "upall reports failure with a non-zero exit" test $code -ne 0
check "failing step is named at the end"   grep -q 'Failed:.*Rust toolchains' <<<"$out"
check "steps after the failure still ran"  grep -q 'gh extension upgrade --all' "$SANDBOX/calls.log"
check "brew upgrade ran"                   grep -q 'brew upgrade --greedy' "$SANDBOX/calls.log"
check "unknown manager (port) is reported" grep -q "doesn't know these yet).*port" <<<"$out"

echo
printf 'Passed %d, failed %d. Logs in %s\n' "$pass" "$fail" "$SANDBOX"
[[ $fail -eq 0 ]]
