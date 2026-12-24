#!/bin/sh
# Commit with headless Claude: claude-commit.sh <name of a file in ../prompts>
# No fallback on failure: a failed run may already have created some commits.
export GIT_EDITOR=true GIT_SEQUENCE_EDITOR=true GIT_PAGER=cat
exec claude -p --model haiku --effort low --no-session-persistence \
  --disable-slash-commands --tools 'Bash,Read' \
  --allowedTools 'Read' 'Bash(git *)' --permission-mode dontAsk \
  --strict-mcp-config --mcp-config '{"mcpServers":{}}' \
  <"$(dirname "$0")/../prompts/$1.md"
