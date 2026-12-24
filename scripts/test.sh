#!/bin/sh
# Run the regression suite: every scripts/test-*.lua, test-lazygit-create-pr.py,
# smoke.sh, then the stylua format check. Exits non-zero if anything fails or a filter matches no test.
#
#   sh scripts/test.sh                  # everything (~10 s)
#   sh scripts/test.sh host theme       # only test-host.lua and test-theme.lua
set -u
cd "$(dirname "$0")/.."

unset REX_SERVER REX_SESSION REX_BLOCK REX_BIN_DIR \
  HERDR_ENV HERDR_PANE_ID HERDR_WORKSPACE_ID HERDR_BIN_PATH
# Committing with explicit paths hands hooks an absolute GIT_INDEX_FILE. Left
# set, tests that build a throwaway repo write into the index being committed.
unset $(git rev-parse --local-env-vars)
# macOS TMPDIR lives under /var, a symlink to /private/var; tests compare
# resolved paths, so hand them the resolved one.
TMPDIR=$(cd "${TMPDIR:-/tmp}" && pwd -P)
export TMPDIR

limit() { if command -v timeout >/dev/null; then timeout 120 "$@"; else "$@"; fi; }

failed=0
ran=0
run() {
  name=$1
  shift
  ran=$((ran + 1))
  if out=$(limit "$@" 2>&1); then
    echo "ok    $name"
  else
    echo "FAIL  $name"
    echo "$out" | tail -n 20 | sed 's/^/      /'
    failed=1
  fi
}

selected() {
  [ -z "$filter" ] && return 0
  for want in $filter; do [ "$1" = "test-$want" ] || [ "$1" = "$want" ] && return 0; done
  return 1
}
filter="$*"

for file in scripts/test-*.lua; do
  name=$(basename "$file" .lua)
  selected "$name" || continue
  if head -n 3 "$file" | grep -q -- '-u NONE -l'; then
    run "$name" nvim --headless -u NONE -l "$file"
  else
    # Passing tests quit themselves; reaching `cquit` means the file threw
    # (headless Neovim would otherwise sit there until the timeout).
    run "$name" nvim --headless -n -i NONE -c "lua dofile('$file')" -c 'cquit 1'
  fi
done

if selected test-lazygit-create-pr; then
  run test-lazygit-create-pr python3 scripts/test-lazygit-create-pr.py
fi
if selected smoke; then
  run smoke sh scripts/smoke.sh
fi
# Mason installs stylua outside PATH.
stylua=$(command -v stylua || echo "$HOME/.local/share/nvim/mason/bin/stylua")
if selected stylua && [ -x "$stylua" ]; then
  run stylua "$stylua" --check scripts home/dot_config/nvim
fi

if [ "$ran" -eq 0 ]; then
  echo "no test matches: $filter" >&2
  exit 1
fi
exit $failed
