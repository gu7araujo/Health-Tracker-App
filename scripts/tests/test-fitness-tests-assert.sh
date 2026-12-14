#!/usr/bin/env bash
# scripts/fitness/tests-assert.sh: every @Test under HealthTrackerTests asserts something, unless excepted.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT/scripts/fitness/tests-assert.sh"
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
  printf '%s\n' "$2" >"$1/scripts/fitness/tests-assert-exceptions.txt"
}

ASSERTING='import Testing

struct MealTests {
    @Test func expects() {
        let json = "{ \"size\": 1 }"
        let open = "{"
        #expect(json.isEmpty == false)
    }

    @Test("A display name with { a brace")
    func requires() throws {
        let value = try #require(Int("3"))
        _ = value
    }

    @Test(arguments: [1, 2])
    func parameterized(_ value: Int) {
        if value > 0 {
            #expect(value > 0)
        }
    }

    @Test func recordsIssue() {
        Issue.record("reached")
    }

    @Test func knownIssue() {
        withKnownIssue {
            Issue.record("expected")
        }
    }

    @Test func confirms() async {
        await confirmation { confirm in
            confirm()
        }
    }

    // A helper that asserts is not a test.
    private func check(_ value: Int) {
        #expect(value == 1)
    }

    @Test func excepted() {
        _ = 1
    }
}'

# Must pass: every assertion form, a brace in a string, a parameterized test, and an excepted test.
R="$TMP/pass"
put "$R" HealthTrackerTests/Domain/MealTests.swift "$ASSERTING"
exceptions "$R" '# Header comment.

HealthTrackerTests/Domain/MealTests.swift:excepted  # smoke test'
out="$("$SCRIPT" "$R")"
code=$?
[ "$code" -eq 0 ] || fail "asserting tests should exit 0 (got $code): $out"
[ -z "$out" ] || fail "asserting tests should print nothing, got: $out"

# Must pass: a tree with no HealthTrackerTests and no exceptions file.
mkdir -p "$TMP/empty"
out="$("$SCRIPT" "$TMP/empty")"
code=$?
[ "$code" -eq 0 ] || fail "an empty tree should exit 0 (got $code): $out"

# Must fail: no assertion, a tautological #expect, an assertion only in the helper it calls,
# an assertion only in a comment or a string, and stale exceptions.
R="$TMP/fail"
put "$R" HealthTrackerTests/Data/LoggerTests.swift 'import Testing

struct LoggerTests {
    @Test func logs() {
        Logger().info("message")
    }

    @Test
    func alwaysTrue() {
        _ = Logger()
        #expect(true)
        #expect( Bool(true) )
    }

    @Test func viaHelper() {
        check(1)
    }

    @Test func commentAndString() {
        // #expect(value == 1)
        let text = "#expect(value == 1)"
        _ = text
    }

    @Test func asserts() {
        #expect(Logger().level == .info)
    }

    private func check(_ value: Int) {
        #expect(value == 1)
    }
}'
exceptions "$R" 'HealthTrackerTests/Data/LoggerTests.swift:asserts  # asserts now
HealthTrackerTests/Data/GoneTests.swift:removed  # no such test'
out="$("$SCRIPT" "$R")"
code=$?
[ "$code" -eq 1 ] || fail "a tree with violations should exit 1 (got $code)"
expect "$out" "tests-assert: HealthTrackerTests/Data/LoggerTests.swift:4: logs asserts nothing; add a #expect or #require on what its caller would see"
expect "$out" "tests-assert: HealthTrackerTests/Data/LoggerTests.swift:9: alwaysTrue asserts nothing; add a #expect or #require on what its caller would see"
expect "$out" "tests-assert: HealthTrackerTests/Data/LoggerTests.swift:15: viaHelper asserts nothing; add a #expect or #require on what its caller would see"
expect "$out" "tests-assert: HealthTrackerTests/Data/LoggerTests.swift:19: commentAndString asserts nothing; add a #expect or #require on what its caller would see"
expect "$out" "tests-assert: scripts/fitness/tests-assert-exceptions.txt:1: stale exception HealthTrackerTests/Data/LoggerTests.swift:asserts (it asserts now; remove the entry)"
expect "$out" "tests-assert: scripts/fitness/tests-assert-exceptions.txt:2: stale exception HealthTrackerTests/Data/GoneTests.swift:removed (no such test; remove the entry)"
[ "$(wc -l <<<"$out")" -eq 6 ] || fail "should print exactly 6 violations, got:"$'\n'"$out"

# Larger than a pipe buffer (scripts/AGENTS.md pitfall_1): a file past 64 KB is read whole.
R="$TMP/large"
{
  printf 'import Testing\n\nstruct BigTests {\n'
  for i in $(seq 1 1500); do
    printf '    @Test func case%d() {\n        #expect(%d == %d)\n    }\n' "$i" "$i" "$i"
  done
  printf '    @Test func last() {\n        _ = 0\n    }\n}\n'
} >"$TMP/big.swift"
mkdir -p "$R/HealthTrackerTests"
cp "$TMP/big.swift" "$R/HealthTrackerTests/BigTests.swift"
[ "$(wc -c <"$R/HealthTrackerTests/BigTests.swift")" -gt 65536 ] || fail "the large fixture should exceed 64 KB"
out="$("$SCRIPT" "$R")"
code=$?
[ "$code" -eq 1 ] || fail "the large file's last test should fail (got $code): $out"
if [ "$(wc -l <<<"$out")" -ne 1 ] || ! grep -q ': last asserts nothing' <<<"$out"; then
  fail "the large file should report only its last test, got:"$'\n'"$out"
fi

# The real repository passes.
out="$("$SCRIPT")"
code=$?
[ "$code" -eq 0 ] || fail "this repository should pass (got $code):"$'\n'"$out"

[ "$failures" -eq 0 ]
