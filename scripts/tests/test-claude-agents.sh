#!/usr/bin/env bash
# Tests the subagents in .claude/agents: each one names its tools (an agent without a `tools` line
# inherits every tool), the reviewer gets exactly Read, Grep, Glob and the "skip style" brief, and
# the reviewing skill routes its Claude passes to the reviewer.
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

for agent in "$AGENTS"/*.md; do
  [ -f "$agent" ] || continue
  grep -qE '^tools: *[^ ]' <<<"$(frontmatter "$agent")" ||
    fail "$(basename "$agent") should list its tools, or it inherits every tool"
done

if [ -f "$REVIEWER" ]; then
  header="$(frontmatter "$REVIEWER")"
  grep -qx 'name: reviewer' <<<"$header" || fail "reviewer.md should be named reviewer"
  grep -qx 'tools: Read, Grep, Glob' <<<"$header" || fail "reviewer.md tools should be exactly Read, Grep, Glob"
  grep -qE '^(disallowedTools|permissionMode|mcpServers|hooks):' <<<"$header" &&
    fail "reviewer.md should not widen its tools or permissions"
  grep -q 'skip style' "$REVIEWER" || fail "reviewer.md should say \"skip style\""
fi

grep -q 'subagent_type: "reviewer"' "$ROOT/.agents/skills/reviewing/SKILL.md" ||
  fail "the reviewing skill should route Claude passes to the reviewer agent"

[ "$failures" -eq 0 ]
