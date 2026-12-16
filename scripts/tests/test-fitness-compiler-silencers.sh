#!/usr/bin/env bash
# scripts/fitness/compiler-silencers.sh: no new silencer in the app and test sources, beyond the allowed counts.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT/scripts/fitness/compiler-silencers.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
failures=0

fail() {
  printf '  FAIL: %s\n' "$1"
  failures=$((failures + 1))
}

# expect <output> <line>: the output must contain <line> as a whole line.
expect() {
  grep -qxF -- "$2" <<<"$1" || fail "missing line '$2' in:"$'\n'"$1"
}

# put <repo> <path> <content>
put() {
  mkdir -p "$(dirname "$1/$2")"
  printf '%s\n' "$3" >"$1/$2"
}

# exceptions <repo> <content>
exceptions() {
  mkdir -p "$1/scripts/fitness"
  printf '%s\n' "$2" >"$1/scripts/fitness/compiler-silencers-exceptions.txt"
}

ROOT_VIEW='struct MainView {
    // swiftlint:disable:next presentation_no_data_layer
    let repository = HealthDataRepository()
    // periphery:ignore - used only via $binding
    @State private var date = Date()
    // swiftlint:disable:next presentation_no_data_layer
    let service = NotificationService()
}'

MOCK='final class MockLogger: LoggerProtocol, @unchecked   Sendable {
    // A comment may name nonisolated(unsafe), @unchecked Sendable or @preconcurrency.
    let note = "a string may too: nonisolated(unsafe) @preconcurrency"
}'

# Must pass: silencers within their allowed counts, code markers in comments and strings ignored,
# and files outside the source trees (build output) skipped.
R="$TMP/pass"
put "$R" HealthTracker/Presentation/Views/MainView.swift "$ROOT_VIEW"
put "$R" HealthTrackerTests/Mocks/MockLogger.swift "$MOCK"
put "$R" HealthTracker/Domain/Entities/Meal.swift 'struct Meal {
    let size: Int
}'
put "$R" build/Generated/Output.swift '// swiftlint:disable all
nonisolated(unsafe) var shared = 0'
exceptions "$R" '# Header comment.

HealthTracker/Presentation/Views/MainView.swift 2 swiftlint:disable:next   presentation_no_data_layer  # composition root
HealthTracker/Presentation/Views/MainView.swift   1   periphery:ignore
HealthTrackerTests/Mocks/MockLogger.swift 1 @unchecked Sendable  # spy'
out="$("$SCRIPT" "$R")"
code=$?
[ "$code" -eq 0 ] || fail "allowed silencers should exit 0 (got $code): $out"
[ -z "$out" ] || fail "allowed silencers should print nothing, got: $out"

# Must pass: a tree with no sources and no exceptions file.
mkdir -p "$TMP/empty"
out="$("$SCRIPT" "$TMP/empty")"
code=$?
[ "$code" -eq 0 ] || fail "an empty tree should exit 0 (got $code): $out"

# Must fail: each silencer kind with no entry, one past its count, a rule added to an allowed line, a
# source folder added later (any HealthTracker*/ folder), and stale entries.
R="$TMP/fail"
put "$R" HealthTracker/Presentation/Views/MainView.swift "$ROOT_VIEW"
put "$R" HealthTracker/Presentation/Views/RootView.swift '// swiftlint:disable:next presentation_no_data_layer force_unwrapping
let repository = HealthDataRepository()!'
put "$R" HealthTracker/Data/Store.swift '// swiftformat:disable all
@preconcurrency import UserNotifications
final class Store: @unchecked Sendable {
    nonisolated(unsafe) static var shared = Store()
    /* swiftlint:disable force_unwrapping */
}'
put "$R" HealthTrackerUITests/Support/Catalog.swift '// periphery:ignore:all - catalog'
put "$R" HealthTrackerIntentsUITests/Steps.swift '// swiftlint:disable:this force_cast'
put "$R" HealthTrackerWidget/Entry.swift 'nonisolated(unsafe) var cache = 0'
exceptions "$R" 'HealthTracker/Presentation/Views/MainView.swift 1 swiftlint:disable:next presentation_no_data_layer  # one too few
HealthTracker/Presentation/Views/MainView.swift 2 periphery:ignore  # one too many
HealthTracker/Presentation/Views/RootView.swift 1 swiftlint:disable:next presentation_no_data_layer  # rule added since
HealthTracker/Domain/Gone.swift 1 @preconcurrency  # no such silencer'
out="$("$SCRIPT" "$R")"
code=$?
[ "$code" -eq 1 ] || fail "a tree with violations should exit 1 (got $code)"
hint="fix the code it silences, or ask the user to add it to scripts/fitness/compiler-silencers-exceptions.txt"
expect "$out" "compiler-silencers: HealthTracker/Data/Store.swift:2: 1 @preconcurrency, 0 allowed; $hint"
expect "$out" "compiler-silencers: HealthTracker/Data/Store.swift:3: 1 @unchecked Sendable, 0 allowed; $hint"
expect "$out" "compiler-silencers: HealthTracker/Data/Store.swift:4: 1 nonisolated(unsafe), 0 allowed; $hint"
expect "$out" "compiler-silencers: HealthTracker/Data/Store.swift:1: 1 swiftformat:disable all, 0 allowed; $hint"
expect "$out" "compiler-silencers: HealthTracker/Data/Store.swift:5: 1 swiftlint:disable force_unwrapping, 0 allowed; $hint"
expect "$out" "compiler-silencers: HealthTracker/Presentation/Views/MainView.swift:2,6: 2 swiftlint:disable:next presentation_no_data_layer, 1 allowed; $hint"
expect "$out" "compiler-silencers: HealthTracker/Presentation/Views/RootView.swift:1: 1 swiftlint:disable:next presentation_no_data_layer force_unwrapping, 0 allowed; $hint"
expect "$out" "compiler-silencers: HealthTrackerUITests/Support/Catalog.swift:1: 1 periphery:ignore:all, 0 allowed; $hint"
expect "$out" "compiler-silencers: HealthTrackerIntentsUITests/Steps.swift:1: 1 swiftlint:disable:this force_cast, 0 allowed; $hint"
expect "$out" "compiler-silencers: HealthTrackerWidget/Entry.swift:1: 1 nonisolated(unsafe), 0 allowed; $hint"
expect "$out" "compiler-silencers: scripts/fitness/compiler-silencers-exceptions.txt:2: stale exception HealthTracker/Presentation/Views/MainView.swift periphery:ignore (only 1 left; lower the count to 1)"
expect "$out" "compiler-silencers: scripts/fitness/compiler-silencers-exceptions.txt:3: stale exception HealthTracker/Presentation/Views/RootView.swift swiftlint:disable:next presentation_no_data_layer (none left; remove the entry)"
expect "$out" "compiler-silencers: scripts/fitness/compiler-silencers-exceptions.txt:4: stale exception HealthTracker/Domain/Gone.swift @preconcurrency (none left; remove the entry)"
[ "$(wc -l <<<"$out")" -eq 13 ] || fail "should print exactly 13 violations, got:"$'\n'"$out"

# Larger than a pipe buffer (scripts/AGENTS.md pitfall_1): a file past 64 KB is read whole.
R="$TMP/large"
{
  for i in $(seq 1 3000); do printf 'let value%d = "padding padding padding"\n' "$i"; done
  printf 'nonisolated(unsafe) var last = 0\n'
} >"$TMP/big.swift"
mkdir -p "$R/HealthTracker"
cp "$TMP/big.swift" "$R/HealthTracker/Big.swift"
[ "$(wc -c <"$R/HealthTracker/Big.swift")" -gt 65536 ] || fail "the large fixture should exceed 64 KB"
out="$("$SCRIPT" "$R")"
code=$?
[ "$code" -eq 1 ] || fail "the large file's last line should fail (got $code): $out"
expect "$out" "compiler-silencers: HealthTracker/Big.swift:3001: 1 nonisolated(unsafe), 0 allowed; $hint"

# The real repository passes.
out="$("$SCRIPT")"
code=$?
[ "$code" -eq 0 ] || fail "this repository should pass (got $code):"$'\n'"$out"

[ "$failures" -eq 0 ]
