#!/usr/bin/env zsh
# ~/.config/kitty/dir-themes.sh
#
# Automatically switch Kitty theme based on current directory.
#
# SETUP:
#   Add to ~/.zshrc:
#     source ~/.config/kitty/dir-themes.sh
#
# CONFIG:
#   Edit ~/.config/kitty/dir-themes.conf
#   Format:
#     ~/projects/myapp = Tokyo Night
#     ~/work           = Gruvbox Dark
#     default          = Dimmed Monokai

_KITTY_DIR_THEMES_CONF="${KITTY_CONFIG_DIRECTORY:-$HOME/.config/kitty}/dir-themes.conf"

_kitty_current_theme=""

_kitty_trim() {
  local s="$1"

  while [[ "$s" == [[:space:]]* ]]; do
    s="${s#?}"
  done

  while [[ "$s" == *[[:space:]] ]]; do
    s="${s%?}"
  done

  print -r -- "$s"
}

_kitty_expand_path() {
  local path="$1"
  print -r -- "${path/#\~/$HOME}"
}

_kitty_select_theme() {
  [[ "$TERM" == "xterm-kitty" ]] || return 0
  [[ -f "$_KITTY_DIR_THEMES_CONF" ]] || return 0

  local matched_theme=""
  local matched_len=0
  local default_theme=""
  local line path theme expanded

  while IFS= read -r line; do
    [[ -z "$line" || "$line" == \#* ]] && continue
    [[ "$line" == *"="* ]] || continue

    path="$(_kitty_trim "${line%%=*}")"
    theme="$(_kitty_trim "${line#*=}")"

    [[ -n "$theme" ]] || continue

    if [[ "$path" == "default" ]]; then
      default_theme="$theme"
      continue
    fi

    expanded="$(_kitty_expand_path "$path")"

    if [[ "$PWD" == "$expanded"* ]] && (( ${#expanded} > matched_len )); then
      matched_theme="$theme"
      matched_len=${#expanded}
    fi
  done < "$_KITTY_DIR_THEMES_CONF"

  print -r -- "${matched_theme:-$default_theme}"
}

_kitty_apply_theme() {
  local target_theme="$1"
  [[ -z "$target_theme" ]] && return 0
  [[ "$target_theme" == "$_kitty_current_theme" ]] && return 0

  kitten themes --reload-in=parent "$target_theme" 2>/dev/null
  _kitty_current_theme="$target_theme"
}

_kitty_theme_by_dir() {
  local target_theme
  target_theme="$(_kitty_select_theme)"
  _kitty_apply_theme "$target_theme"
}

autoload -Uz add-zsh-hook
add-zsh-hook chpwd _kitty_theme_by_dir
_kitty_theme_by_dir
