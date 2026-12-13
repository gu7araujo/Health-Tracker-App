#!/usr/bin/env bash
# scripts/fitness/localization-parity.sh: every *.strings file has the same key set in en and pt-BR,
# and each key's pt-BR value takes the same format arguments as its en value.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT/scripts/fitness/localization-parity.sh"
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

# strings_file <repo> <locale> <file> <content>
strings_file() {
  mkdir -p "$1/HealthTracker/Resources/$2.lproj"
  printf '%s\n' "$4" >"$1/HealthTracker/Resources/$2.lproj/$3"
}

# Must pass: identical key sets despite different values, order, spacing and comments.
strings_file "$TMP/pass" en Localizable.strings '/* Titles */
"app_title" = "Track your health";
// "commented_out" = "ignored";
"quoted \"key\"" = "Quote";
/* A block comment
   "inside_comment" = "ignored"; */
  "indented"="Spaces vary";'
strings_file "$TMP/pass" pt-BR Localizable.strings '"indented" = "Espaços";
"quoted \"key\"" = "Aspas";
"app_title" = "Acompanhe sua saúde";'
strings_file "$TMP/pass" en AppShortcuts.strings '"shortcut" = "Log water";'
strings_file "$TMP/pass" pt-BR AppShortcuts.strings '"shortcut" = "Registrar água";'
out="$("$SCRIPT" "$TMP/pass")"
code=$?
[ "$code" -eq 0 ] || fail "matching key sets should exit 0 (got $code): $out"
[ -z "$out" ] || fail "matching key sets should print nothing, got: $out"

# Must fail: a key missing on each side (one written without a value), and a file missing from each locale.
strings_file "$TMP/fail" en Localizable.strings '"shared" = "Shared";
"only_en" = "English only";
"bare_key";'
strings_file "$TMP/fail" pt-BR Localizable.strings '"shared" = "Compartilhado";
"only_pt" = "Só português";'
strings_file "$TMP/fail" en AppShortcuts.strings '"shortcut" = "Log water";'
strings_file "$TMP/fail" pt-BR Extra.strings '"extra" = "Extra";'
out="$("$SCRIPT" "$TMP/fail")"
code=$?
[ "$code" -eq 1 ] || fail "mismatched key sets should exit 1 (got $code)"
expect "$out" 'localization-parity: HealthTracker/Resources/pt-BR.lproj/Localizable.strings: missing key "only_en" (present in en.lproj)'
expect "$out" 'localization-parity: HealthTracker/Resources/en.lproj/Localizable.strings: missing key "only_pt" (present in pt-BR.lproj)'
expect "$out" 'localization-parity: HealthTracker/Resources/pt-BR.lproj/Localizable.strings: missing key "bare_key" (present in en.lproj)'
expect "$out" 'localization-parity: HealthTracker/Resources/pt-BR.lproj/AppShortcuts.strings: missing file (present in en.lproj)'
expect "$out" 'localization-parity: HealthTracker/Resources/en.lproj/Extra.strings: missing file (present in pt-BR.lproj)'
[ "$(wc -l <<<"$out" | tr -d ' ')" -eq 5 ] || fail "expected exactly 5 violations, got:"$'\n'"$out"

# Must pass: the same placeholders per argument, however the translation places them; literal "%"
# text ("% o" too: the space flag is a documented limit); values spanning lines.
strings_file "$TMP/fmt-pass" en Localizable.strings '"hours_minutes" = "%dh%dm";
"reordered" = "%1$@ on %2$ld";
"precision" = "%.1f L";
"literal_percent" = "30% and 100%% sure, 50% off";
"key %@" = "Logged: %@.";
"range" = "Aim for 30%-50% of calories";
"percent_space" = "%d% of goal";
"multi_line" = "Line one
Line two";'
strings_file "$TMP/fmt-pass" pt-BR Localizable.strings '"hours_minutes" = "%dh%dmin";
"reordered" = "em %2$ld, %1$@";
"precision" = "%.2f L";
"literal_percent" = "30% e 100%% certo, 50% de desconto";
"key %@" = "Registrado: %@.";
"range" = "Busque de 30% a 50% das calorias";
"percent_space" = "%d% da meta";
"multi_line" = "Linha um
Linha dois";'
out="$("$SCRIPT" "$TMP/fmt-pass")"
code=$?
[ "$code" -eq 0 ] || fail "matching placeholders should exit 0 (got $code): $out"
[ -z "$out" ] || fail "matching placeholders should print nothing, got: $out"

# Must fail: a dropped argument, a changed type, swapped positions, every argument dropped, a changed
# length (%d to %ld), a changed argument after a newline, a tab or an escaped newline, and a bare key.
strings_file "$TMP/fmt-fail" en Localizable.strings '"hours_minutes" = "%dh%dm";
"label" = "Size: %@";
"reordered" = "%1$@ on %2$ld";
"same" = "%d";
"dropped_all" = "%@ L";
"width" = "%d steps";
"multi_line_drop" = "Total:
%d of %@";
"tab" = "a'$'\t''%@ b %d";
"escaped_newline" = "a\
%d";
"bare_at_end"'
strings_file "$TMP/fmt-fail" pt-BR Localizable.strings '"hours_minutes" = "%dh";
"label" = "Porção: %d";
"reordered" = "%2$@ em %1$ld";
"same" = "%d";
"dropped_all" = "L";
"width" = "%ld passos";
"multi_line_drop" = "Total:
%@";
"tab" = "a'$'\t''%@";
"escaped_newline" = "a\
%@";'
out="$("$SCRIPT" "$TMP/fmt-fail")"
code=$?
[ "$code" -eq 1 ] || fail "mismatched placeholders should exit 1 (got $code)"
expect "$out" 'localization-parity: HealthTracker/Resources/pt-BR.lproj/Localizable.strings: "hours_minutes" placeholders "%1$d" differ from en.lproj "%1$d %2$d"'
expect "$out" 'localization-parity: HealthTracker/Resources/pt-BR.lproj/Localizable.strings: "label" placeholders "%1$d" differ from en.lproj "%1$@"'
expect "$out" 'localization-parity: HealthTracker/Resources/pt-BR.lproj/Localizable.strings: "reordered" placeholders "%1$ld %2$@" differ from en.lproj "%1$@ %2$ld"'
expect "$out" 'localization-parity: HealthTracker/Resources/pt-BR.lproj/Localizable.strings: "dropped_all" placeholders "" differ from en.lproj "%1$@"'
expect "$out" 'localization-parity: HealthTracker/Resources/pt-BR.lproj/Localizable.strings: "width" placeholders "%1$ld" differ from en.lproj "%1$d"'
expect "$out" 'localization-parity: HealthTracker/Resources/pt-BR.lproj/Localizable.strings: "escaped_newline" placeholders "%1$@" differ from en.lproj "%1$d"'
expect "$out" 'localization-parity: HealthTracker/Resources/pt-BR.lproj/Localizable.strings: "multi_line_drop" placeholders "%1$@" differ from en.lproj "%1$d %2$@"'
expect "$out" 'localization-parity: HealthTracker/Resources/pt-BR.lproj/Localizable.strings: "tab" placeholders "%1$@" differ from en.lproj "%1$@ %2$d"'
expect "$out" 'localization-parity: HealthTracker/Resources/pt-BR.lproj/Localizable.strings: missing key "bare_at_end" (present in en.lproj)'
[ "$(wc -l <<<"$out" | tr -d ' ')" -eq 9 ] || fail "expected exactly 9 violations, got:"$'\n'"$out"

# Must pass: a file that ends inside an unterminated value names no bare key.
strings_file "$TMP/unterminated" en Localizable.strings '"a" = "x";
"b" = "unterminated'
strings_file "$TMP/unterminated" pt-BR Localizable.strings '"a" = "x";'
out="$("$SCRIPT" "$TMP/unterminated")"
code=$?
[ "$code" -eq 0 ] || fail "an unterminated value should not count as a bare key (got $code): $out"

[ "$failures" -eq 0 ]
