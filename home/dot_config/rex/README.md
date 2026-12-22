# Rex

`init.lua` holds keys and actions; [`KEYMAP.md`](KEYMAP.md) lists every key.
Font, theme and Remote Control are app
settings (`defaults read com.superlogical.rex`) and are set like this:

```sh
# Font: the same as VS Code's `editor.fontFamily`, so Neovim and VS Code match.
defaults write com.superlogical.rex Workspace.terminalFontName -string "OpenMono Nerd"
defaults write com.superlogical.rex Workspace.terminalFontPointSize -float 14.5
defaults write com.superlogical.rex Workspace.terminalFallbackFontNames -array "IoskeleyMonoTerm Nerd Font" "GeistMono Nerd Font Mono"
# Line height (Ghostty adjust-cell-height = 17%): set in Settings > Terminal.
# Option sends Alt (Ghostty macos-option-as-alt = true), so Neovim gets <M-j>/<M-k>
# (mini.move) instead of ∆/˚. Also: command palette > "Change Option Key Behavior".
defaults write com.superlogical.rex Workspace.terminalOptionKeyBehavior -string actsAsAlt
```

Theme: import `~/.config/ghostty/themes/solarized-osaka-vivid` (a Ghostty theme
file generated from Neovim's colors by `scripts/gen-themes.lua`) in
Settings and pick it as the dark theme. Re-import after regenerating it.

- **Remote Control** (Settings > Rex Server) must be on. `rex do worktree_open`
  switches the app's session from the CLI, which the app refuses otherwise.
- **Notifications**: Rex itself sends macOS notifications when a program
  (Claude Code included) reports blocked, done or error through the Program
  Status Protocol. Choose which states notify in its Settings. No script needed.
- **Theme**: `themes/Atom One Dark` is Ghostty's theme with the `#282c34`
  background from `ghostty/config`. Import it once:
  `rex -C <client> do client.theme.import path="$HOME/.config/rex/themes/Atom One Dark"`
  (or "Import Theme File" in the command palette), then pick it as the dark theme.
