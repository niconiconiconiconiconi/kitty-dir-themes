# Kitty Dir Theme Zsh Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the existing zsh-only Kitty directory theme switcher reliable for normal Kitty shells while using `kitten themes --reload-in=parent`.

**Architecture:** Keep the project as a single sourceable zsh script plus a lightweight zsh test harness. Extract the script logic into small helpers for parsing, matching, and applying themes so the selection behavior can be exercised in tests without requiring a live Kitty UI. Update the sample config and README only after the behavior is covered by tests.

**Tech Stack:** zsh, shell scripting, `mktemp`, simple file-based test fixtures

---

## File Structure

- Modify [dir-themes.sh](/home/nicdiomaro/code/kitty-dir-theme/dir-themes.sh) to separate theme selection from theme application, preserve zsh hook registration, and switch to `--reload-in=parent`.
- Modify [dir-themes.conf](/home/nicdiomaro/code/kitty-dir-theme/dir-themes.conf) to provide a clean sample mapping that matches the documented config format.
- Modify [readme.md](/home/nicdiomaro/code/kitty-dir-theme/readme.md) to document zsh-only setup, current behavior, and the `--reload-in=parent` limitation.
- Create [tests/test-dir-themes.zsh](/home/nicdiomaro/code/kitty-dir-theme/tests/test-dir-themes.zsh) as a self-contained zsh test script that stubs `kitten`, writes temp configs, and validates behavior.

### Task 1: Add a failing zsh test harness for theme selection and application

**Files:**
- Create: `tests/test-dir-themes.zsh`
- Test: `tests/test-dir-themes.zsh`

- [ ] **Step 1: Write the failing test**

Create `tests/test-dir-themes.zsh` with the following content:

```zsh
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

run_case "/tmp/kitty-dir-theme/project" $'default = Dimmed Monokai\n/tmp/kitty-dir-theme = Tokyo Night' "Tokyo Night" 1 "--reload-in=parent Tokyo Night"

run_case "/tmp/kitty-dir-theme/project/frontend" $'default = Dimmed Monokai\n/tmp/kitty-dir-theme = Tokyo Night\n/tmp/kitty-dir-theme/project/frontend = Catppuccin Mocha' "Catppuccin Mocha" 1 "--reload-in=parent Catppuccin Mocha"

run_case "/tmp/no-match" $'# comment\n\n default = Dimmed Monokai ' "Dimmed Monokai" 1 "--reload-in=parent Dimmed Monokai"

run_case "$HOME/work/app" $'~/work = Gruvbox Dark\ndefault = Dimmed Monokai' "Gruvbox Dark" 1 "--reload-in=parent Gruvbox Dark"

print -- "PASS"
```

- [ ] **Step 2: Run test to verify it fails**

Run:

```bash
zsh tests/test-dir-themes.zsh
```

Expected: FAIL because the current implementation uses `--reload-in=all`, so the recorded `kitten` arguments do not match the expected `--reload-in=parent ...` call.

- [ ] **Step 3: Expand the failing test to cover no-op behavior for unchanged themes**

Update `tests/test-dir-themes.zsh` by appending this case before the final `print -- "PASS"`:

```zsh
local tmpdir
tmpdir=$(mktemp -d)
mkdir -p "$tmpdir/kitty" "$tmpdir/home/repo"
print -r -- $'$HOME/repo = Tokyo Night\ndefault = Dimmed Monokai' > "$tmpdir/kitty/dir-themes.conf"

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
```

- [ ] **Step 4: Run test to verify it still fails for the right reason**

Run:

```bash
zsh tests/test-dir-themes.zsh
```

Expected: FAIL on the `kitten call args` assertion, not on a syntax error. The unchanged-theme case should not be the first failure.

- [ ] **Step 5: Commit**

This workspace is currently not a git repository, so do not create a commit. Record that commit steps are intentionally skipped unless the project is moved into git first.

### Task 2: Make the script pass the tests with focused helpers

**Files:**
- Modify: `dir-themes.sh:19-101`
- Test: `tests/test-dir-themes.zsh`

- [ ] **Step 1: Write the minimal implementation changes**

Replace the body of `dir-themes.sh` with this version:

```zsh
#!/usr/bin/env zsh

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

  [[ -n "$target_theme" ]] || return 0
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
```

- [ ] **Step 2: Run test to verify it passes**

Run:

```bash
zsh tests/test-dir-themes.zsh
```

Expected: `PASS`

- [ ] **Step 3: Refactor the test to cover running outside Kitty without changing behavior**

Append this case before the final `print -- "PASS"` in `tests/test-dir-themes.zsh`:

```zsh
tmpdir=$(mktemp -d)
mkdir -p "$tmpdir/kitty" "$tmpdir/home/repo"
print -r -- $'$HOME/repo = Tokyo Night\ndefault = Dimmed Monokai' > "$tmpdir/kitty/dir-themes.conf"

export HOME="$tmpdir/home"
export KITTY_CONFIG_DIRECTORY="$tmpdir/kitty"
export TERM="screen-256color"

cd "$tmpdir/home/repo"
reset_state
_kitty_theme_by_dir

assert_eq "$_kitty_current_theme" "" "outside kitty leaves theme unchanged"
assert_call_count 0 "outside kitty does not call kitten"

rm -rf "$tmpdir"
```

- [ ] **Step 4: Run test to verify the new case fails first**

Run:

```bash
zsh tests/test-dir-themes.zsh
```

Expected: FAIL if the script still attempts to apply a theme outside Kitty. If it already passes, leave the implementation as-is and continue.

- [ ] **Step 5: Re-run the test suite after any minimal cleanup**

Run:

```bash
zsh tests/test-dir-themes.zsh
```

Expected: `PASS`

- [ ] **Step 6: Commit**

This workspace is currently not a git repository, so do not create a commit. Record that commit steps are intentionally skipped unless the project is moved into git first.

### Task 3: Align the sample config and README with the tested behavior

**Files:**
- Modify: `dir-themes.conf:1-15`
- Modify: `readme.md:1-19`
- Test: `tests/test-dir-themes.zsh`

- [ ] **Step 1: Write the documentation changes**

Update `dir-themes.conf` to this sample content:

```ini
# ~/.config/kitty/dir-themes.conf
#
# Map directories to Kitty theme names.
# Uses prefix matching; the longest matching path wins.
# Theme names must match exactly what `kitten themes` lists.
#
# Find available theme names by running:
#   kitten themes

~/code/myproject = Tokyo Night
~/code/myproject/frontend = Catppuccin Mocha
~/work = Gruvbox Dark

default = Dimmed Monokai
```

Update `readme.md` to this content:

```md
# Kitty Dir Themes

Automatically switch the Kitty terminal theme based on the current directory.

## Setup

```zsh
cp dir-themes.sh ~/.config/kitty/dir-themes.sh
cp dir-themes.conf ~/.config/kitty/dir-themes.conf
echo 'source ~/.config/kitty/dir-themes.sh' >> ~/.zshrc
```

## Config format

```ini
~/code/myproject = Tokyo Night
~/code/myproject/frontend = Catppuccin Mocha
~/work = Gruvbox Dark

default = Dimmed Monokai
```

- Longest prefix match wins.
- `~` expands to `$HOME`.
- The script only runs inside Kitty.
- The script skips repeated applies when the selected theme has not changed.
- Themes are applied with `kitten themes --reload-in=parent`.

## Limitations

- zsh only
- Nested shells or multiplexer setups may still depend on how Kitty resolves `parent`
- Theme names must match `kitten themes` exactly

## Verification

```zsh
zsh tests/test-dir-themes.zsh
```
```

- [ ] **Step 2: Run the automated test again to verify docs/config edits did not break behavior**

Run:

```bash
zsh tests/test-dir-themes.zsh
```

Expected: `PASS`

- [ ] **Step 3: Perform a manual smoke test in Kitty**

Run these commands from a real Kitty window after copying the files into `~/.config/kitty/` and sourcing the script from `~/.zshrc`:

```zsh
cd ~/code/myproject
cd ~/code/myproject/frontend
cd ~/code/myproject
cd ~
```

Expected:
- The theme changes when moving between configured projects.
- The more specific frontend mapping wins inside `~/code/myproject/frontend`.
- No visible reapply should occur when moving within the same mapped project.

- [ ] **Step 4: Commit**

This workspace is currently not a git repository, so do not create a commit. Record that commit steps are intentionally skipped unless the project is moved into git first.

## Self-Review

- Spec coverage: The tasks cover zsh-only behavior, config parsing, longest-prefix matching, default fallback, `~` expansion, per-shell theme caching, documentation updates, and `--reload-in=parent`.
- Placeholder scan: No `TODO`, `TBD`, or hand-wavy “handle edge cases” instructions remain.
- Type consistency: Test helper names and shell function names match the intended implementation in the script.
