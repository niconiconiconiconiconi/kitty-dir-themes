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
