#!/usr/bin/env bash
# Every Swift Testing test under HealthTrackerTests/ asserts something (Tests rule: a test that would
# still pass when every function under test returned nothing tests nothing; ub-mode skill).
#
# A test is a function marked `@Test` (on its line, after other attributes, or on the lines above it). Its
# body, from the `{` after `func` to the matching `}`, must hold one of `#expect(`, `#require(`,
# `Issue.record(`, `withKnownIssue` or `confirmation`. `#expect(true)` and `#expect(Bool(true))`, with or
# without a message, don't count: they pass whatever the code does. Comments and strings (one-line and
# multi-line) are skipped when looking for `@Test`, `func`, braces and assertions. A test that asserts only
# through a helper function needs one assertion in its own body too. A test whose function name or body end
# the scan can't find is a violation, so a parsing gap fails closed instead of skipping the test.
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

# tests <file>: "<line>\t<function>\t<asserts: 1|0|?>" for every @Test function in <file>, in one awk pass
# ("?": the scan couldn't find the function's name or the end of its body).
tests() {
  awk '
    # strip(s): s without comments and string contents ("..." becomes ""). Block comments and
    # multi-line """ strings carry over to the next line through `mode` (0 code, 2 /* */, 3 """).
    function strip(s,   out, i, n, c) {
      out = ""; n = length(s)
      for (i = 1; i <= n; i++) {
        c = substr(s, i, 1)
        if (mode == 3) { if (substr(s, i, 3) == "\"\"\"") { mode = 0; out = out "\"\""; i += 2 }; continue }
        if (mode == 2) { if (substr(s, i, 2) == "*/") { mode = 0; i++ }; continue }
        if (mode == 1) { if (c == "\\") i++; else if (c == "\"") { mode = 0; out = out "\"\"" }; continue }
        if (substr(s, i, 2) == "//") break
        if (substr(s, i, 2) == "/*") { mode = 2; i++; continue }
        if (substr(s, i, 3) == "\"\"\"") { mode = 3; i += 2; continue }
        if (c == "\"") { mode = 1; continue }
        out = out c
      }
      if (mode == 1) mode = 0
      return out
    }
    function assertion(s) { return s ~ /#expect\(|#require\(|Issue\.record\(|withKnownIssue|confirmation[[:space:]]*[({]/ }
    {
      line = strip($0)
      if (!inbody && !seeking && line ~ /(^|[^A-Za-z0-9_])@Test([^A-Za-z0-9_]|$)/) {
        if (pending) print pending "\t(unnamed)\t?"
        pending = NR
      }
      if (pending && match(line, /(^|[^A-Za-z0-9_])func[[:space:]]+(`[^`]+`|[A-Za-z_][A-Za-z0-9_]*)/)) {
        name = substr(line, RSTART, RLENGTH); sub(/^.*func[[:space:]]+/, "", name)
        start = NR; pending = 0; seeking = 1; depth = 0; asserts = 0
      }
      if (seeking || inbody) {
        probe = line
        gsub(/#expect\([[:space:]]*(true|Bool\(true\))[[:space:]]*(,[^)]*)?\)/, "", probe)
        if (assertion(probe)) asserts = 1
        opens = gsub(/\{/, "{", line); closes = gsub(/\}/, "}", line)
        if (seeking && opens > 0) { seeking = 0; inbody = 1 }
        if (inbody) {
          depth += opens - closes
          if (depth <= 0) { print start "\t" name "\t" asserts; inbody = 0 }
        }
      }
    }
    END {
      if (seeking || inbody) print start "\t" name "\t?"
      if (pending) print pending "\t(unnamed)\t?"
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
  found="$(tests "$REPO/$path")"
  while IFS=$'\t' read -r line name asserts; do
    [ -n "$name" ] || continue
    if [ "$asserts" = "?" ]; then
      report "$path:$line: $name: can't find this test's function name or the end of its body; check its braces, or fix scripts/fitness/tests-assert.sh"
      continue
    fi
    seen+="$path:$name"$'\t'"$asserts"$'\n'
    [ "$asserts" = 1 ] && continue
    grep -qxF "$path:$name" <<<"$excepted_ids" && continue
    report "$path:$line: $name asserts nothing; add a #expect or #require on what its caller would see"
  done <<<"$found"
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
