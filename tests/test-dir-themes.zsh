#!/usr/bin/env zsh

set -eu

SCRIPT_DIR=${0:A:h}
PROJECT_ROOT=${SCRIPT_DIR:h}

typeset -ga KITTEN_CALLS=()

kitten() {
  KITTEN_CALLS+=("$*")
  return 0
}

fail() {
  print -u2 -- "FAIL: $1"
  exit 1
}

assert_eq() {
  local actual="$1"
  local expected="$2"
  local label="$3"

  [[ "$actual" == "$expected" ]] || fail "$label: expected '$expected', got '$actual'"
}

assert_call_count() {
  local expected="$1"
  local label="$2"
  local actual="${#KITTEN_CALLS[@]}"

  [[ "$actual" -eq "$expected" ]] || fail "$label: expected $expected calls, got $actual"
}

reset_state() {
  KITTEN_CALLS=()
  _kitty_current_theme=""
  _KITTY_DIR_THEMES_CONF="${KITTY_CONFIG_DIRECTORY:-$HOME/.config/kitty}/dir-themes.conf"
}

run_case() {
  local pwd_path="$1"
  local conf_body="$2"
  local expected_theme="$3"
  local expected_calls="$4"
  local expected_last_call="$5"

  local tmpdir
  tmpdir=$(mktemp -d)
  mkdir -p "$tmpdir/kitty"
  print -r -- "$conf_body" > "$tmpdir/kitty/dir-themes.conf"

  export HOME="$tmpdir/home"
  mkdir -p "$HOME"
  export KITTY_CONFIG_DIRECTORY="$tmpdir/kitty"
  export TERM="xterm-kitty"

  pwd_path="${pwd_path/#\~/$HOME}"
  mkdir -p "$pwd_path"
  cd "$pwd_path"

  reset_state
  _kitty_theme_by_dir

  assert_eq "$_kitty_current_theme" "$expected_theme" "theme selected for $pwd_path"
  assert_call_count "$expected_calls" "kitten call count for $pwd_path"

  if [[ -n "$expected_last_call" ]]; then
    assert_eq "${KITTEN_CALLS[-1]}" "$expected_last_call" "kitten call args for $pwd_path"
  fi

  rm -rf "$tmpdir"
}

source "$PROJECT_ROOT/dir-themes.sh"

run_case "/tmp/kitty-dir-theme/project" $'default = Dimmed Monokai\n/tmp/kitty-dir-theme = Tokyo Night' "Tokyo Night" 1 "themes --reload-in=parent Tokyo Night"

run_case "/tmp/kitty-dir-theme/project/frontend" $'default = Dimmed Monokai\n/tmp/kitty-dir-theme = Tokyo Night\n/tmp/kitty-dir-theme/project/frontend = Catppuccin Mocha' "Catppuccin Mocha" 1 "themes --reload-in=parent Catppuccin Mocha"

run_case "/tmp/no-match" $'# comment\n\n default = Dimmed Monokai ' "Dimmed Monokai" 1 "themes --reload-in=parent Dimmed Monokai"

run_case "~/work/app" $'~/work = Gruvbox Dark\ndefault = Dimmed Monokai' "Gruvbox Dark" 1 "themes --reload-in=parent Gruvbox Dark"

local tmpdir
tmpdir=$(mktemp -d)
mkdir -p "$tmpdir/kitty" "$tmpdir/home/repo"
print -r -- $'~/repo = Tokyo Night\ndefault = Dimmed Monokai' > "$tmpdir/kitty/dir-themes.conf"

export HOME="$tmpdir/home"
export KITTY_CONFIG_DIRECTORY="$tmpdir/kitty"
export TERM="xterm-kitty"

cd "$HOME/repo"
reset_state
_kitty_theme_by_dir
_kitty_theme_by_dir

assert_eq "$_kitty_current_theme" "Tokyo Night" "theme cache after repeated call"
assert_call_count 1 "no duplicate kitten call for unchanged theme"

rm -rf "$tmpdir"

tmpdir=$(mktemp -d)
mkdir -p "$tmpdir/kitty" "$tmpdir/home/repo"
print -r -- $'~/repo = Tokyo Night\ndefault = Dimmed Monokai' > "$tmpdir/kitty/dir-themes.conf"

export HOME="$tmpdir/home"
export KITTY_CONFIG_DIRECTORY="$tmpdir/kitty"
export TERM="screen-256color"

cd "$tmpdir/home/repo"
reset_state
_kitty_theme_by_dir

assert_eq "$_kitty_current_theme" "" "outside kitty leaves theme unchanged"
assert_call_count 0 "outside kitty does not call kitten"

rm -rf "$tmpdir"

print -- "PASS"
