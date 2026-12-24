#!/usr/bin/env zsh
# Functions for both the interactive shell (sourced by ~/.zshrc) and lazygit,
# which sources this file before every shell command it runs. Keep it cheap, and
# use functions: aliases do not expand in lazygit's non-interactive shell.

# Link .zed settings from the main frame clone into the current worktree.
function link-worktree-zed() {
  local source_settings="$HOME/frame/.zed/settings.json"
  local target_settings="$PWD/.zed/settings.json"

  if [[ ! -f "$source_settings" ]]; then
    print "Error: $source_settings does not exist" >&2
    return 1
  fi

  if [[ -e "$target_settings" && ! -L "$target_settings" ]]; then
    print "Error: $target_settings already exists and is not a symlink" >&2
    return 1
  fi

  mkdir -p "${target_settings:h}"
  ln -sfn "$source_settings" "$target_settings"
  print "Linked $target_settings -> $source_settings"
}

# A function, not an alias, so lazygit's prompt has it too.
function pn() {
  pnpm "$@"
}

# Find parents leaking zombie children, the usual cause of "fork failed:
# resource temporarily unavailable": macOS counts zombies against the per-user
# process limit. Read-only.
function zombie-processes() {
  local total limit zcount count ppid cmd
  total=$(ps -u "$(id -u)" -o pid= | wc -l | tr -d ' ')
  limit=$(sysctl -n kern.maxprocperuid 2>/dev/null || print -r -- '?')
  zcount=$(ps -ax -o stat= | awk '$1 ~ /Z/' | wc -l | tr -d ' ')

  print -r -- "processes: ${total}/${limit}    zombies: ${zcount}"

  if (( zcount == 0 )); then
    print -r -- "no zombies"
    return 0
  fi

  print -r --
  printf '%6s  %-8s  %s\n' COUNT PPID PARENT
  ps -ax -o stat=,ppid= \
    | awk '$1 ~ /Z/ { c[$2]++ } END { for (p in c) printf "%d %s\n", c[p], p }' \
    | sort -rn \
    | while read -r count ppid; do
        cmd=$(ps -p "$ppid" -o command= 2>/dev/null)
        [[ -n "$cmd" ]] || cmd='<already exited>'
        printf '%6s  %-8s  %s\n' "$count" "$ppid" "${cmd:0:110}"
      done

  print -r --
  print -r -- "to reclaim: kill -TERM <PPID>   (zombies are reaped on reparent)"
}
