#!/usr/bin/env bash
# Tests the subagents in .claude/agents, subfolders included: each one names its tools (an agent
# without a `tools` line inherits every tool) and only one is named reviewer; the reviewer has one
# tools line, exactly Read, Grep, Glob, no frontmatter field outside an allowlist, and the "skip
# style" brief; and the reviewing skill routes its Claude passes to the reviewer.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
AGENTS="$ROOT/.claude/agents"
REVIEWER="$AGENTS/reviewer.md"
failures=0

fail() {
  printf '  FAIL: %s\n' "$1"
  failures=$((failures + 1))
}

# frontmatter <file> -> the lines between the opening and closing `---`
frontmatter() {
  awk 'NR == 1 && $0 == "---" { inside = 1; next } inside && $0 == "---" { exit } inside { print }' "$1"
}

[ -f "$REVIEWER" ] || fail ".claude/agents/reviewer.md should exist"

reviewers=0
while IFS= read -r -d '' agent; do
  header="$(frontmatter "$agent")"
  grep -qE '^tools: *[^ ]' <<<"$header" ||
    fail "$(basename "$agent") should list its tools, or it inherits every tool"
  # The Agent tool picks a subagent by its name, so a copy still named reviewer could answer for it.
  grep -qx 'name: reviewer' <<<"$header" && reviewers=$((reviewers + 1))
done < <(find "$AGENTS" -name '*.md' -print0 2>/dev/null)
[ "$reviewers" -eq 1 ] || fail "exactly one agent should be named reviewer (found $reviewers)"

if [ -f "$REVIEWER" ]; then
  header="$(frontmatter "$REVIEWER")"
  grep -qx 'name: reviewer' <<<"$header" || fail "reviewer.md should be named reviewer"
  grep -qx 'tools: Read, Grep, Glob' <<<"$header" || fail "reviewer.md tools should be exactly Read, Grep, Glob"
  [ "$(grep -c '^tools:' <<<"$header")" -eq 1 ] || fail "reviewer.md should have one tools line"
  # An allowlist: other fields (permissionMode, mcpServers, hooks, memory, which adds Write and
  # Edit) can widen what the reviewer does, and a field Claude Code adds later might too.
  extra="$(grep -vE '^(name|description|tools|model|effort|color|maxTurns):' <<<"$header")"
  [ -z "$extra" ] || fail "reviewer.md frontmatter has fields outside the allowlist: $extra"
  grep -q 'skip style' "$REVIEWER" || fail "reviewer.md should say \"skip style\""
fi

grep -q 'subagent_type: "reviewer"' "$ROOT/.agents/skills/reviewing/SKILL.md" ||
  fail "the reviewing skill should route Claude passes to the reviewer agent"

[ "$failures" -eq 0 ]
