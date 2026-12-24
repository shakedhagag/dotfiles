# LazyGit return contract

Several doors into the same tool. Each door owns its lifecycle; the shared
contract is: **opening LazyGit must return you to your editor state**
(open file under cursor, restore cwd).

| Door | Opener | Return mechanism |
| ---- | ------ | ---------------- |
| nvim float | `<Leader>gg` (`<Leader>gG` file log) via `Snacks.lazygit` (`plugin/42_lazygit.lua`) | Neovim's own `$NVIM` server + generated `lazygit-nvim-remote.yml` overlay via `$LG_CONFIG_FILE`; its edit script calls `Config.lazygit_edit()` over `--remote-expr` (hide float, `:drop` in the editor window). Snacks theming off so the shared theme wins |
| shell | `lg()` in `home/dot_zshrc` | chdir-on-exit via `$LAZYGIT_NEW_DIR_FILE` |
| Herdr popup | `prefix+alt+g` | popup sizing in `home/dot_config/herdr/config.toml` |
| Zed task | `space g g` | Zed task reveal; `home/dot_config/lazygit/zed.yml` |
| VS Code, Cursor | `space g g` opens the `lazygit` terminal profile in an editor tab | `home/dot_config/lazygit/{vscode,cursor}.yml`: `e` opens the file in that window |
| Rex float | `ctrl+alt+g` (`home/dot_config/rex/init.lua`) | the float closes on quit |

The tool itself (`home/dot_config/lazygit/config.yml`: the PR custom
command, branch-type prompts, delta renderers) is shared by every door.
Change the contract (what "return" means) once, here; change a door's
mechanics in its own file. Do not unify the doors — each context's access is
the value.
