# Kitty Dir Theme Zsh Design

## Goal

Make the existing zsh-based Kitty directory theme switcher reliable for normal Kitty shells while using `kitten themes --reload-in=parent`.

## Scope

This design covers the current zsh workflow only.

In scope:
- Sourceable zsh script behavior
- Config parsing and path matching
- Per-shell theme caching to avoid unnecessary reloads
- Documentation updates
- Lightweight verification for matching behavior

Out of scope:
- Bash support
- `tmux`-specific handling
- Fallback to `--reload-in=all`
- Broader window-targeting heuristics beyond `--reload-in=parent`

## Current State

The project currently contains:
- A single zsh script in `dir-themes.sh`
- A sample config in `dir-themes.conf`
- Minimal setup documentation in `readme.md`

The current script already reads a config file, chooses the longest matching directory prefix, and caches the most recently applied theme. It currently applies themes with `--reload-in=all`, which is broader than desired for this pass.

## Desired Behavior

When sourced from `~/.zshrc`, the script should:

1. Return immediately unless the shell is running inside Kitty.
2. Return immediately when the config file does not exist.
3. Read `dir-themes.conf` line-by-line.
4. Ignore blank lines and full-line comments.
5. Split each remaining line on the first `=`.
6. Trim surrounding whitespace from both the path key and the theme value.
7. Expand a leading `~` in configured paths to `$HOME`.
8. Treat `default = Theme Name` as the fallback theme.
9. Choose the theme whose configured path is the longest prefix match for `$PWD`.
10. Fall back to the configured default only when no directory mapping matches.
11. Skip the Kitty command entirely when the chosen theme is empty.
12. Skip the Kitty command when the chosen theme matches `_kitty_current_theme`.
13. Apply the chosen theme with `kitten themes --reload-in=parent`.
14. Run once when the script is sourced and again on every `cd` via a `chpwd` hook.

## Matching Rules

Prefix matching stays simple for this pass:
- Configured paths are matched against the start of `$PWD`.
- More specific paths win because the longest prefix match is selected.
- The config remains user-authored and human-readable, with no quoting required around theme names.

This design does not introduce path boundary enforcement beyond prefix length. The implementation should preserve the existing model unless a bug is found during test-first development.

## Failure Handling

- Missing config file: no-op.
- Running outside Kitty: no-op.
- Unknown or invalid theme name: suppress Kitty stderr so the prompt remains clean.
- Nested shells or terminal multiplexers: still attempt `--reload-in=parent` if the shell appears to be in Kitty; no additional branching is added in this pass.

## File Changes

- Modify `dir-themes.sh` to align behavior with the approved scope and switch to `--reload-in=parent`.
- Modify `dir-themes.conf` to keep the sample config aligned with the documented format.
- Modify `readme.md` so setup, behavior, and limitations reflect the zsh-only implementation.
- Add a lightweight shell test script under `tests/` to verify parsing and selection behavior without requiring a live Kitty UI.

## Verification Strategy

Automated verification should cover:
- Whitespace trimming around keys and values
- Comment and blank-line handling
- `default` fallback behavior
- `~` expansion
- Longest-prefix selection
- No-op behavior when the target theme is unchanged

Manual verification should cover:
- Sourcing the script in a Kitty shell
- Starting in a mapped directory
- Changing between two mapped directories
- Changing within the same mapped project and confirming no repeated reload

## Risks And Tradeoffs

- `--reload-in=parent` may still be imperfect in nested environments, but keeping it is an explicit project choice for this pass.
- A lightweight shell test harness improves confidence in matching logic, but it cannot fully validate Kitty window targeting.
- Keeping the implementation zsh-only avoids premature branching and keeps the work focused on the user’s immediate need.
