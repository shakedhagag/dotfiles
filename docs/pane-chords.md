# Pane-navigation chords: which layer owns what

Five layers each navigate "panes" with their own chord family. The seam is
chord-avoidance: never bind a chord one of the other layers already claims.
When changing any row, check the others.

| Layer | Chords | Source |
| ----- | ------ | ------ |
| Herdr (multiplexer panes) | `ctrl+h/j/k/l` (via `vim-herdr-navigation`), `prefix+h/j/k/l`, direct `ctrl+alt+h/j/k/l`, `prefix+a` last pane | `home/dot_config/herdr/config.toml` `[keys]` |
| Rex (panes) | `ctrl+h/j/k/l`, passed on to nvim when it is focused; `ctrl+alt+h/j/k/l` always moves between Rex panes | `home/dot_config/rex/init.lua` |
| Ghostty (splits) | `super+h/l` goto split | `home/dot_config/ghostty/config` |
| nvim (windows, then the host's panes at the edge) | `<C-h/j/k/l>` in Normal and Terminal modes (`Config.Splits.navigate`), `<M-h/j/k/l>` in insert/cmd | `plugin/20_keymaps.lua`, `plugin/22_splits.lua`, `plugin/30_mini.lua` |
| Zed (panes) | `ctrl-h/j/k/l` ActivatePane* | `home/dot_config/zed/keymap.json` |

Standing surrenders (do not reclaim without updating all sides):
- `ctrl-h/j/k/l` walks Neovim splits first in both Normal and Terminal modes
  and crosses into the adjacent Herdr pane at a split edge; `ctrl+alt+h/j/k/l`
  always jumps Herdr panes directly. `super+h/l` belongs to Ghostty splits.

## Hyper (Super+Ctrl+Alt+Shift)

Super has no legacy encoding, so Ghostty, kitty and Rex send raw CSI-u for the
six Hyper chords nvim maps: `Hyper+6/7/8/9` resize, `Hyper+\` next diagnostic,
`Hyper+p` next hunk. When adding one, add it in all three
(`ghostty/config`, `kitty/kitty.conf`, `rex/init.lua`).

Decode rule (verified via Insert-mode `Ctrl-V`): nvim drops the Shift bit —
Shift folds into case for letters (map uppercase `H('P')`) and vanishes for
the rest (map `H('\\')`, digits as-is). The `H()` helper in
`plugin/20_keymaps.lua` already encodes this; map the decoded form.
