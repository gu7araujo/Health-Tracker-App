#!/usr/bin/env bash
# Every Swift Testing test under HealthTrackerTests/ asserts something (Tests rule: a test that would
# still pass when every function under test returned nothing tests nothing; ub-mode skill).
#
# A test is a function marked `@Test` (on its line or the lines above it). Its body, from the `{` after
# `func` to the matching `}`, must hold one of `#expect(`, `#require(`, `Issue.record(`, `withKnownIssue`
# or `confirmation`. `#expect(true)` and `#expect(Bool(true))` don't count: they pass whatever the code
# does. Braces inside "..." strings on one line are ignored; a test that asserts only through a helper
# function needs one assertion in its own body too.
#
# Skipped: entries in scripts/fitness/tests-assert-exceptions.txt, one `<repo-relative path>:<function>`
# per line, then a # comment. A stale entry (the test asserts now, or no longer exists) is a violation,
# so the list only shrinks.
#
# Usage: tests-assert.sh [repo-root]
# Prints one line per violation; exits 1 if any.
set -euo pipefail

REPO="${1:-$(cd "$(dirname "$0")/../.." && pwd)}"
EXCEPTIONS=scripts/fitness/tests-assert-exceptions.txt
violations=0

report() {
  printf 'tests-assert: %s\n' "$1"
  violations=$((violations + 1))
}

# tests <file>: "<line>\t<function>\t<asserts: 1|0>" for every @Test function in <file>, in one awk pass.
tests() {
  awk '
    function strip(s) { gsub(/"([^"\\]|\\.)*"/, "\"\"", s); sub(/\/\/.*/, "", s); return s }
    !inbody && /^[[:space:]]*@Test([^A-Za-z0-9_]|$)/ { pending = 1 }
    !inbody && pending && match($0, /func[[:space:]]+[A-Za-z_][A-Za-z0-9_]*/) {
      name = substr($0, RSTART, RLENGTH); sub(/^func[[:space:]]+/, "", name)
      start = NR; pending = 0; seeking = 1; depth = 0; asserts = 0
    }
    seeking || inbody {
      line = strip($0)
      if (line ~ /#expect\(|#require\(|Issue\.record\(|withKnownIssue|confirmation[[:space:]]*[({]/) {
        probe = line
        gsub(/#expect\([[:space:]]*(true|Bool\(true\))[[:space:]]*\)/, "", probe)
        if (probe ~ /#expect\(|#require\(|Issue\.record\(|withKnownIssue|confirmation[[:space:]]*[({]/) asserts = 1
      }
      opens = gsub(/\{/, "{", line); closes = gsub(/\}/, "}", line)
      if (seeking && opens > 0) { seeking = 0; inbody = 1 }
      if (inbody) {
        depth += opens - closes
        if (depth <= 0) { print start "\t" name "\t" asserts; inbody = 0 }
      }
    }
  ' "$1"
}

# "<line>\t<path:function>" for every exception entry.
excepted=""
if [ -f "$REPO/$EXCEPTIONS" ]; then
  excepted="$(awk '{ sub(/#.*/, ""); gsub(/^[[:space:]]+|[[:space:]]+$/, "") } $0 != "" { print NR "\t" $0 }' "$REPO/$EXCEPTIONS")"
fi
excepted_ids="$(cut -f2 <<<"$excepted")"

# "<path:function>\t<asserts>" for every test, to check the exceptions against.
seen=""
files="$(cd "$REPO" && if [ -d HealthTrackerTests ]; then find HealthTrackerTests -name '*.swift'; fi | LC_ALL=C sort)"
while IFS= read -r path; do
  [ -n "$path" ] || continue
  while IFS=$'\t' read -r line name asserts; do
    [ -n "$name" ] || continue
    seen+="$path:$name"$'\t'"$asserts"$'\n'
    [ "$asserts" = 1 ] && continue
    grep -qxF "$path:$name" <<<"$excepted_ids" && continue
    report "$path:$line: $name asserts nothing; add a #expect or #require on what its caller would see"
  done < <(tests "$REPO/$path")
done <<<"$files"

while IFS=$'\t' read -r line id; do
  [ -n "$id" ] || continue
  state="$(awk -F'\t' -v id="$id" '$1 == id { print $2; exit }' <<<"$seen")"
  if [ -z "$state" ]; then
    report "$EXCEPTIONS:$line: stale exception $id (no such test; remove the entry)"
  elif [ "$state" = 1 ]; then
    report "$EXCEPTIONS:$line: stale exception $id (it asserts now; remove the entry)"
  fi
done <<<"$excepted"

[ "$violations" -eq 0 ]
