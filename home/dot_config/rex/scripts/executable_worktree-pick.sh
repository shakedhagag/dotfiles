#!/bin/sh
# fzf worktree picker, run in a Rex float by `worktree_picker` in ../init.lua.
#
#   ● 🤖 branch  [label]  !+12 -3  ↑4 ↓2 ✗  ⇡1  2h  last commit subject
#   │ │          │        │        │        │   └ age of the last commit
#   │ │          │        │        │        └ ahead/behind its upstream
#   │ │          │        │        └ ahead/behind the default branch, ✗ = would conflict
#   │ │          │        └ uncommitted: + staged ! modified ? untracked, lines +/-
#   │ │          └ session label, when renamed away from the branch
#   │ └ worktrunk marker (agent status)
#   └ ● a worktree session is open, ○ not yet; choosing it creates one
#
# A branch name that matches nothing creates the worktree with `wt`.
set -eu

pause() { printf '\n%s\n[press enter]' "$1"; read -r _; exit 1; }

rows() {
  sessions=$(rex do worktrees cwd="$PWD" --json) || return 1
  status='{"items":[]}'
  [ "${1:-}" = rich ] && status=$(wt list --format=json 2>/dev/null) || :
  jq -nr --argjson rex "$sessions" --argjson wt "$status" '
    def spaces($n): [range([$n, 0] | max)] | map(" ") | add // "";
    def c($code): if . == "" then "" else "\u001b[\($code)m\(.)\u001b[0m" end;
    def cell($text; $code): {t: $text, c: ($text | c($code))};
    def age: (now - fromdateiso8601) as $s
      | if $s < 3600 then "\($s / 60 | floor)m"
        elif $s < 86400 then "\($s / 3600 | floor)h"
        elif $s < 604800 then "\($s / 86400 | floor)d"
        elif $s < 2678400 then "\($s / 604800 | floor)w"
        else "\($s / 2592000 | floor)mo" end;
    def join_cells: map(select(.t != "")) | {t: (map(.t) | join(" ")), c: (map(.c) | join(" "))};

    ($wt.items | map({key: .worktree.path, value: .}) | from_entries) as $st
    | ($wt.items | length > 0) as $rich
    | [ $rex.worktrees[]
        | . as $w
        | ($st[.path] // {}) as $s
        | (.branch // (.path | split("/") | last)) as $name
        | ($s.worktree.changes // {}) as $ch
        | ($s.default_branch // {}) as $db
        | ($s.upstream // {}) as $up
        | { order: ($wt.items | map(.worktree.path) | index($w.path) // 0),
            path: .path,
            cells: [
              # An emoji marker is one character but two cells wide.
              (if .session_id then cell("●"; "32") else cell("○"; "2") end
                | .t = "    "
                | .c += " " + ($s.marker // "  ")),
              cell((if .detached then "(detached) " else "" end) + $name;
                   if $s.worktree.main then "1" else "0" end),
              cell(if .label and .label != $name then "[" + .label + "]" else "" end; "36"),
              ([ cell(([ if $ch.staged then "+" else empty end,
                         if $ch.modified or $ch.renamed then "!" else empty end,
                         if $ch.deleted then "✘" else empty end,
                         if $ch.untracked then "?" else empty end,
                         if $ch.conflicted then "=" else empty end ] | join("")); "33"),
                 cell(if ($ch.diff.added // 0) > 0 then "+\($ch.diff.added)" else "" end; "32"),
                 cell(if ($ch.diff.deleted // 0) > 0 then "-\($ch.diff.deleted)" else "" end; "31")
               ] | join_cells),
              ([ cell(if ($db.ahead // 0) > 0 then "↑\($db.ahead)" else "" end; "32"),
                 cell(if ($db.behind // 0) > 0 then "↓\($db.behind)" else "" end; "31"),
                 cell(if $db.merge_conflicts then "✗" else "" end; "1;31")
               ] | join_cells),
              (if $s.upstream == null and $s.branch and ($s.worktree.main | not) and $rich
               then cell("local"; "2")
               else [ cell(if ($up.ahead // 0) > 0 then "⇡\($up.ahead)" else "" end; "32"),
                      cell(if ($up.behind // 0) > 0 then "⇣\($up.behind)" else "" end; "31")
                    ] | join_cells end),
              cell($s.head.committed_at // "" | if . == "" then "" else age end; "2"),
              cell($s.head.subject // ""; "2")
            ] }
      ]
    | sort_by(.order)
    | ([{t: "    "}, {t: "branch"}, {t: "session"}, {t: "changes"}, {t: "main"},
        {t: "remote"}, {t: "age"}, {t: "commit"}]
       | map(.c = (.t | ltrimstr("    ") | c("2;4")))) as $head
    | ([$head] + map(.cells)) as $table
    | ($table[0] | length) as $n
    | [range($n) as $i | [$table[1:][] | .[$i].t | length] | max] as $data
    | [range($n) as $i | if $data[$i] == 0 then 0 else ([$data[$i], ($table[0][$i].t | length)] | max) end] as $width
    | def line: [range($n) as $i | select($width[$i] > 0 or $i == 0)
                 | .[$i] as $x
                 | if $i == $n - 1 then $x.c
                   else $x.c + spaces($width[$i] - ($x.t | length)) end]
                | join("  ");
      ($table[0] | line),
      (.[] | (.cells | line) + "\t" + .path)
  '
}

case "${1:-}" in
  --rows) rows "${2:-}"; exit ;;
esac

first=$(rows) || pause "Not inside a Git repository: $PWD"

preview='git -C {2} -c color.status=always status --short --branch | head -25
echo
git -C {2} log --color=always -n 20 \
  --format="%C(yellow)%h%C(reset) %s %C(dim)%ar, %an%C(reset)"'

out=$(printf '%s\n' "$first" |
  fzf --ansi --print-query --delimiter '\t' --with-nth 1 --header-lines 1 \
      --prompt 'worktree> ' --reverse \
      --header 'enter: open  ·  new name: create with wt  ·  ctrl-/: preview' \
      --bind "start:reload-sync(sh '$0' --rows rich)" \
      --preview "$preview" --preview-window 'down,45%,border-top' \
      --bind 'ctrl-/:toggle-preview') || true

query=$(printf '%s\n' "$out" | sed -n 1p)
path=$(printf '%s\n' "$out" | sed -n 2p | cut -f2)

if [ -z "$path" ] && [ -n "$query" ]; then
  wt switch --create "$query" --no-cd || pause "wt switch --create failed"
  path=$(rex do worktrees cwd="$PWD" --json | jq -r --arg b "$query" '.worktrees[] | select(.branch == $b) | .path')
  [ -n "$path" ] || pause "Created $query but could not find its worktree"
fi
[ -n "$path" ] || exit 0

rex do worktree_open path="$path" >/dev/null || pause "rex do worktree_open failed"
