# ssh-tab-colors — give each SSH server its own tab color and title.
#
# Wraps `ssh`: before connecting it tints the terminal background from a hash of
# the server name, so the same server always gets the same color with nothing to
# maintain. When ssh exits (or you press Ctrl+C), the normal background comes back.
#
# Uses the standard escape code for the background color (OSC 11 / OSC 111).
# Rex shows the running program as the tab name, so there is no title to set.
# Only turned on in Rex (and Ghostty), where those are known to work.

[[ ${(L)TERM_PROGRAM} == (rex|ghostty) ]] || return 0

typeset -ga _stc_colors=(
  "#352222"  # brick
  "#352d1e"  # amber
  "#35261e"  # burnt orange
  "#2d2222"  # rosewood
  "#352c1e"  # golden brown
  "#2d1e1e"  # dark cherry
  "#352d24"  # copper
  "#351e1e"  # deep red
  "#1e2535"  # slate blue
  "#1e2d2d"  # deep teal
  "#261e35"  # plum
  "#1e3526"  # forest
)
# Same hues, pale, for when macOS (and so Rex) is in light mode.
typeset -ga _stc_colors_light=(
  "#f5e1e1" "#f5ecd9" "#f5e5d9" "#f0e1e1" "#f5ebd9" "#f0dada"
  "#f5ece3" "#f5d9d9" "#d9e1f5" "#d9f0f0" "#e6d9f5" "#d9f5e3"
)

_stc_hash() {
  local s=$1 h=0 i c
  for (( i = 1; i <= ${#s}; i++ )); do
    c=${s[i]}
    (( h = (h * 31 + #c) % 65536 ))
  done
  print -r -- $h
}

ssh() {
  local host="" skip=false arg
  for arg in "$@"; do
    if $skip; then skip=false; continue; fi
    case $arg in
      # an option that takes a value, alone or last in a group (-i key, -vi key)
      -[a-zA-Z]#[BbcDEeFIiJLlmOoPpQRSWw]) skip=true ;;
      -*) ;;
      *@*) host=${arg#*@}; break ;;
      *)   host=$arg; break ;;
    esac
  done

  if [[ -n $host ]]; then
    local short=${host%%.*}
    local idx=$(( $(_stc_hash "$short") % ${#_stc_colors} + 1 ))
    local -a colors=( "${_stc_colors[@]}" )
    [[ $(defaults read -g AppleInterfaceStyle 2>/dev/null) == Dark ]] || colors=( "${_stc_colors_light[@]}" )
    # To the terminal itself, never into ssh's output (which may be a pipe or a file).
    printf '\e]11;%s\a' "${colors[idx]}" 2>/dev/null >/dev/tty
    typeset -g _stc_tinted=1
  fi

  # `always` runs even when ssh is stopped with Ctrl+C.
  { command ssh "$@" } always { _stc_reset }
}

# Back to the theme's own background.
_stc_reset() {
  [[ -n $_stc_tinted ]] || return 0
  printf '\e]111\a' 2>/dev/null >/dev/tty
  unset _stc_tinted
}
# Safety net: if anything still left the tab tinted, fix it at the next prompt.
autoload -Uz add-zsh-hook
add-zsh-hook precmd _stc_reset
