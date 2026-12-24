# Worktree flow

Two ways to create a worktree, depending on whether you start from a shell or agent, or from Herdr:

1. **Create from shell or agent** via `wt switch -c <branch>`.
   Lands in `~/worktrees/<repo>/<branch-slug>/<repo>` and runs `pre-start` hooks from `home/dot_config/worktrunk/config.toml` to link `.env.local` files, link `AGENTS.local.md`, run `pnpm i`, and generate `mkcert` certificates via `pnpm setup:certs`.
2. **Create from Herdr** via `prefix+shift+g` or `herdr worktree create --branch <name>`.
   Lands in the same `~/worktrees/<repo>/<branch-slug>` tree and registers as a Herdr workspace. Run `wt hook pre-start` inside the new checkout to run the bootstrap hooks.

To open an existing worktree, use `ctrl+alt+w` in Rex. In Herdr, use `prefix+shift+o`, or `<Leader>gw` from nvim (`home/dot_config/nvim/lua/config/host.lua` focuses the existing workspace via `open_workspace_id` instead of opening a duplicate).

Helpers:

- `link-worktree-env` (`home/dot_local/bin/executable_link-worktree-env`, the worktrunk `pre-start` hook) symlinks `.env.local` files from the main worktree.
- `link-worktree-zed` (`home/dot_config/zsh/lazygit-functions.zsh`, run by hand) symlinks `~/frame/.zed/settings.json` into the worktree.

Caveats:

- Creating a worktree via `wt switch -c`, lazygit, or raw `git worktree add` bypasses Herdr registration. Open it via `prefix+shift+o` or `<Leader>gw` to register the workspace.
- Pre-existing checkouts under `~/frame/.worktrees/` are unaffected; `worktree-path` and `[worktrees].directory` only decide where new ones land.
- Starship shortens `~/worktrees/frame` to `wt` in `home/dot_config/starship.toml`.
