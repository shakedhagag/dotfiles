# Keymap parity: Zed ↔ nvim

These bindings are intentionally mirrored across editors. When changing one
side, update the other side and this file. (Snippets are deliberately NOT
unified — nvim is used as-is, Zed best-effort; that skip is a standing
decision, not an oversight.)

Every Zed binding below is in `home/dot_config/zed/keymap.json`.

For Neovim picker providers, Git diff/review shortcuts and regression commands,
see [Neovim pickers and UI shortcuts](nvim-pickers.md). The Snacks migration
changes Neovim's picker provider, not the corresponding Zed bindings.

| Zed | nvim | Notes |
| --- | ---- | ----- |
| `H` pane::ActivatePreviousItem | `H` previous buffer | nvim cycles buffers only; Zed is MRU items |
| `space space` tab_switcher::Toggle | `<Leader><Leader>` / `<Leader>fb` buffers | Snacks picker; `Ctrl-d` deletes a buffer |
| `space f b` tab_switcher::Toggle | `<Leader>fb` buffers | Snacks picker; second Zed chord, same target |
| `s s` pane::SplitDown | `ss` split | |
| `s v` pane::SplitAndMoveRight | `sv` split and move buffer right | nvim restores alt buffer; see `Config.Splits` |
| `s h` / `s l` MoveItemToPaneInDirection | `sh` / `sl` move buffer to split | nvim steps one slot via `wincmd h/l` swap |
| `g w` vim::HelixJumpToWord | `gw` MiniJump2d word start | |
| `g r r` editor::FindAllReferences | `grr` LSP references picker | Snacks picker; `mini.operators` leaves `grr` unmapped in `30_mini.lua` (`gr_` replaces line) |
| `g r a` editor::ToggleCodeActions | `gra` code action (also `<Leader>la`) | `timeoutlen` pause after `gr` (replace operator); `graq`/`grai` still work typed fast |
| `space m` / `space M` workspace::ToggleZoom | `<Leader>m` / `<Leader>M` zoom | nvim `mini.map` stays disabled to free `m` |
| `space m f` git::OpenModifiedFiles | `<Leader>mf` modified files | Snacks Git status picker, including untracked files |
| `space g r` git::Restore | `<Leader>gr` / `gHgh` restore hunk | also works on visual selection (`<Leader>gr` / `gH`) |
| `alt-tab` editor::AcceptNextWordEditPrediction | `<M-Tab>` accept inline completion word (also `<C-l>`) | same chord |
| `ctrl-h/j/k/l` workspace::ActivatePane* | `<C-h/j/k/l>` window nav (`Config.Splits.navigate`) | per-layer chords; see `docs/pane-chords.md` |
| `ctrl-alt-cmd-^&*(` ResizePane* | Hyper `6/7/8/9` resize window | different chord families |
| `ctrl-alt-cmd-\|` editor::GoToDiagnostic | Hyper `\` next diagnostic | different chord families |
| `ctrl-alt-cmd-shift-p` editor::GoToHunk | `Hyper+p` next hunk (also `[h`/`]h`) |
| `space =` vim::ResetPaneSizes | `<Leader>=` equalize windows | |
| `f7` / `f8` previous / next hunk | `[h` / `]h` MiniDiff hunks | different chords |
