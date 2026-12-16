#!/usr/bin/env bash
# No new comment or attribute that silences the compiler or a linter in the app and test sources
# (ub-mode skill, Type System Discipline; root AGENTS.md Quality Gates: adding one is the user's call).
#
# Silencers, counted per .swift file under every HealthTracker*/ source folder (not the .xcodeproj):
#   - anywhere on a line, comments included: swiftlint:disable (also :next, :this, :previous),
#     swiftformat:disable, periphery:ignore (also :all), each with the rule names that follow it, so
#     `swiftlint:disable:next force_cast` and `swiftlint:disable all` are different silencers and adding a
#     rule to an allowed line is a new one;
#   - in code, outside // comments and "..." strings: nonisolated(unsafe), @unchecked Sendable, @preconcurrency.
#
# Allowed: scripts/fitness/compiler-silencers-exceptions.txt, one `<repo-relative path> <count> <silencer>`
# per line, then a # comment with the reason. A file may hold up to <count> of that silencer. More is a
# violation, and so is fewer (lower the count) or none (remove the entry), so the list only shrinks.
#
# Usage: compiler-silencers.sh [repo-root]
# Prints one line per violation; exits 1 if any.
set -euo pipefail

REPO="${1:-$(cd "$(dirname "$0")/../.." && pwd)}"
EXCEPTIONS=scripts/fitness/compiler-silencers-exceptions.txt
violations=0

report() {
  printf 'compiler-silencers: %s\n' "$1"
  violations=$((violations + 1))
}

# silencers <file>: "<line>\t<silencer>" for each silencer in <file>, in one awk pass.
silencers() {
  awk '
    {
      line = $0
      while (match(line, /(swiftlint:disable|swiftformat:disable|periphery:ignore)(:[A-Za-z]+)?([[:space:]]+[A-Za-z_][A-Za-z0-9_,]*)*/)) {
        found = substr(line, RSTART, RLENGTH); gsub(/[[:space:]]+/, " ", found)
        print NR "\t" found; line = substr(line, RSTART + RLENGTH)
      }
      code = $0
      gsub(/"([^"\\]|\\.)*"/, "\"\"", code); sub(/\/\/.*/, "", code)
      while (match(code, /nonisolated\(unsafe\)|@unchecked[[:space:]]+Sendable|@preconcurrency/)) {
        found = substr(code, RSTART, RLENGTH); gsub(/[[:space:]]+/, " ", found)
        print NR "\t" found; code = substr(code, RSTART + RLENGTH)
      }
    }
  ' "$1"
}

# "<line>\t<path>\t<count>\t<silencer>" for every exception entry.
excepted=""
if [ -f "$REPO/$EXCEPTIONS" ]; then
  excepted="$(awk '{ sub(/#.*/, ""); gsub(/^[[:space:]]+|[[:space:]]+$/, "") } $0 != "" {
    path = $1; count = $2; $1 = ""; $2 = ""; sub(/^[[:space:]]+/, ""); print NR "\t" path "\t" count "\t" $0 }' "$REPO/$EXCEPTIONS")"
fi

# allowed <path> <silencer>: the entry's count, or 0.
allowed() {
  awk -F'\t' -v path="$1" -v kind="$2" '$2 == path && $4 == kind { print $3; found = 1; exit } END { if (!found) print 0 }' <<<"$excepted"
}

# sources: every .swift file under each HealthTracker*/ source folder, run from the repo root. A function,
# not inline in $( ): bash 3.2 (macOS) misparses a case pattern or a quote in a comment inside $( ).
sources() {
  local dir
  for dir in HealthTracker*/; do
    dir="${dir%/}"
    if [[ "$dir" == *.xcodeproj ]]; then continue; fi
    if [ -d "$dir" ]; then find "$dir" -name '*.swift'; fi
  done
}

# "<path>\t<silencer>\t<count>" for every file and silencer it holds.
counts=""
files="$(cd "$REPO" && sources | LC_ALL=C sort)"
while IFS= read -r path; do
  [ -n "$path" ] || continue
  found="$(silencers "$REPO/$path")"
  [ -n "$found" ] || continue
  while IFS= read -r kind; do
    lines="$(awk -F'\t' -v kind="$kind" '$2 == kind { printf "%s%s", sep, $1; sep = "," }' <<<"$found")"
    count="$(awk -F'\t' -v kind="$kind" '$2 == kind { n++ } END { print n }' <<<"$found")"
    counts+="$path"$'\t'"$kind"$'\t'"$count"$'\n'
    limit="$(allowed "$path" "$kind")"
    if [ "$count" -gt "$limit" ]; then
      report "$path:$lines: $count $kind, $limit allowed; fix the code it silences, or ask the user to add it to $EXCEPTIONS"
    fi
  done < <(cut -f2 <<<"$found" | LC_ALL=C sort -u)
done <<<"$files"

while IFS=$'\t' read -r line path limit kind; do
  [ -n "$path" ] || continue
  count="$(awk -F'\t' -v path="$path" -v kind="$kind" '$1 == path && $2 == kind { print $3; exit }' <<<"$counts")"
  if [ -z "$count" ]; then
    report "$EXCEPTIONS:$line: stale exception $path $kind (none left; remove the entry)"
  elif [ "$count" -lt "$limit" ]; then
    report "$EXCEPTIONS:$line: stale exception $path $kind (only $count left; lower the count to $count)"
  fi
done <<<"$excepted"

[ "$violations" -eq 0 ]
