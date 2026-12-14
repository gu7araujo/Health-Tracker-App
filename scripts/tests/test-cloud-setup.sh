#!/usr/bin/env bash
# Tests scripts/cloud-setup: it adds each third-party marketplace, pinned to a full commit sha, and installs every plugin
# .claude/settings.json enables but swift-lsp, each plugin's marketplace is in its list, a failed
# claude call warns but still exits 0, and pasted into a longer setup script it leaves the rest of
# that script running.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
failures=0

fail() {
  printf '  FAIL: %s\n' "$1"
  failures=$((failures + 1))
}

# A fake claude on PATH: logs each call's arguments, and fails when they are exactly FAKE_CLAUDE_FAIL.
# Like the real one, it refuses `plugin install X@Y` unless marketplace Y was added. A marketplace's
# name is the `name` in its repo's .claude-plugin/marketplace.json, so the case below maps each repo
# to it; adding an unknown repo fails, so a new marketplace needs its line there. Nothing checks that
# line against the repo's real marketplace.json: copy the name from there, not from the plugin id.
# Only bash and this fake are on PATH, so it uses builtins: an added marketplace and an installed
# plugin each leave a marker file next to its log.
mkdir -p "$TMP/bin"
cat >"$TMP/bin/claude" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FAKE_CLAUDE_LOG"
[ -z "${FAKE_CLAUDE_FAIL:-}" ] || [ "$*" != "$FAKE_CLAUDE_FAIL" ] || exit 1
case "$*" in
  "plugin marketplace add "*)
    case "${4%%#*}" in
      AvdLee/Swift-Concurrency-Agent-Skill) name=swift-concurrency-agent-skill ;;
      AvdLee/Swift-Testing-Agent-Skill) name=swift-testing-agent-skill ;;
      *) echo "fake claude: add $4 to the marketplace map in test-cloud-setup.sh" >&2; exit 1 ;;
    esac
    : >"$FAKE_CLAUDE_LOG.marketplace.$name" ;;
  "plugin install "*@*)
    [ -e "$FAKE_CLAUDE_LOG.marketplace.${3#*@}" ] && : >"$FAKE_CLAUDE_LOG.installed.$3" ;;
esac
EOF
chmod +x "$TMP/bin/claude"
# A value exported in the developer's shell would fail calls in a run that sets none.
unset FAKE_CLAUDE_FAIL
ln -s "$BASH" "$TMP/bin/bash"

# run <log> [failing call]: runs the script from $TMP with the fake claude; prints stderr.
run() {
  { (cd "$TMP" && FAKE_CLAUDE_LOG="$1" FAKE_CLAUDE_FAIL="${2:-}" PATH="$TMP/bin" \
    "$BASH" "$ROOT/scripts/cloud-setup" >/dev/null); } 2>&1
}

# Happy path: both marketplaces by their GitHub repo and a pinned sha, then both plugins, exit 0, no warning.
# (Nothing on PATH but the fake claude and a bash, so a real claude is never run.)
err="$(run "$TMP/ok.log")"
code=$?
[ "$code" -eq 0 ] || fail "should exit 0, got $code"
[ -z "$err" ] || fail "should print no warning, got: $err"
for want in \
  "plugin install swift-concurrency@swift-concurrency-agent-skill" \
  "plugin install swift-testing-expert@swift-testing-agent-skill"; do
  grep -qxF "$want" "$TMP/ok.log" || fail "should run: claude $want"
done
# Each marketplace is pinned to a full commit sha (owner/repo#sha), so a cloud session runs the
# plugin code that was reviewed here, not whatever the third-party repo's default branch holds now.
for repo in AvdLee/Swift-Concurrency-Agent-Skill AvdLee/Swift-Testing-Agent-Skill; do
  grep -qE "^plugin marketplace add $repo#[0-9a-f]{40}$" "$TMP/ok.log" ||
    fail "should add $repo pinned to a full commit sha (owner/repo#<40-hex sha>)"
done
awk '$2 == "marketplace" && $4 !~ /#[0-9a-f]{40}$/ { bad = 1 } END { exit bad }' "$TMP/ok.log" ||
  fail "every marketplace add should be pinned to a full commit sha"
# An install needs its marketplace, so every add comes before the first install.
awk '$2 == "install" { seen = 1 } $2 == "marketplace" && seen { bad = 1 } END { exit bad }' "$TMP/ok.log" ||
  fail "should add every marketplace before installing a plugin"

# Drift: the installed plugins are exactly the ones settings.json enables, except swift-lsp,
# which needs Xcode, so a cloud session goes without it.
installed="$(awk '$2 == "install" { print $3 }' "$TMP/ok.log" | sort)"
enabled="$(jq -r '.enabledPlugins | to_entries[] | select(.value == true) | .key
  | select(. != "swift-lsp@claude-plugins-official")' "$ROOT/.claude/settings.json" | sort)"
[ "$installed" = "$enabled" ] ||
  fail "installed plugins should match settings.json's enabled plugins but swift-lsp; installed: $installed; enabled: $enabled"

# A failed call warns and goes on, so the cloud session still starts (a non-zero setup script
# stops it). Each plugin fails in turn, so a loop that stops after its first failure is caught
# whatever the order: every other plugin is still installed.
for failed in $enabled; do
  err="$(run "$TMP/fail-$failed.log" "plugin install $failed")"
  code=$?
  [ "$code" -eq 0 ] || fail "a failed install of $failed should still exit 0, got $code"
  [[ "$err" == *"could not install plugin $failed"* ]] ||
    fail "a failed install should name the plugin in a warning, got: $err"
  for plugin in $enabled; do
    [ "$plugin" = "$failed" ] || [ -e "$TMP/fail-$failed.log.installed.$plugin" ] ||
      fail "a failed install of $failed should not stop installing $plugin"
  done
done

# A failed marketplace add warns the same way, the other adds still run, and every install still
# runs, once. The plugins from that marketplace then fail to install, as one whose marketplace is missing
# from marketplaces would. Each marketplace fails in turn, as each plugin does above.
repos="$(awk '$2 == "marketplace" { print $4 }' "$TMP/ok.log")"
for repo in $repos; do
  log="$TMP/fail-add-${repo//\//_}.log"
  err="$(run "$log" "plugin marketplace add $repo")"
  code=$?
  [ "$code" -eq 0 ] || fail "a failed add of $repo should still exit 0, got $code"
  [[ "$err" == *"could not add marketplace $repo"* ]] ||
    fail "a failed marketplace add should name the repo in a warning, got: $err"
  for other in $repos; do
    [ "$other" = "$repo" ] || grep -qxF "plugin marketplace add $other" "$log" ||
      fail "a failed add of $repo should not stop adding $other"
  done
  tried="$(awk '$2 == "install" { print $3 }' "$log" | sort)"
  [ "$tried" = "$enabled" ] ||
    fail "a failed add of $repo should still try each enabled plugin once; tried: $tried; enabled: $enabled"
  for plugin in $enabled; do
    if [ -e "$log.marketplace.${plugin#*@}" ]; then
      [ -e "$log.installed.$plugin" ] || fail "with $repo missing, $plugin should still install"
    else
      [[ "$err" == *"could not install plugin $plugin"* ]] ||
        fail "with $repo missing, $plugin should fail to install, got: $err"
    fi
  done
done

# Without claude on PATH (an empty dir, so no claude anywhere is found): the script's own warning, exit 0.
mkdir -p "$TMP/empty"
err="$({ (cd "$TMP" && PATH="$TMP/empty" "$BASH" "$ROOT/scripts/cloud-setup" >/dev/null); } 2>&1)"
code=$?
[ "$code" -eq 0 ] || fail "without claude should still exit 0, got $code"
[[ "$err" == *"claude is not on PATH"* ]] || fail "without claude should warn that it is not on PATH, got: $err"

# Pasted into a longer setup script, with and without claude: the lines after it still run and its
# shell options stay inside it; with claude it still installs. The child shell first clears
# this test's own set -uo pipefail, which an exported SHELLOPTS would carry into it.
run_pasted() {
  (cd "$TMP" && FAKE_CLAUDE_LOG="$TMP/paste.log" PATH="$1" "$BASH" -c \
    'set +uo pipefail; source "$1" 2>/dev/null >/dev/null; [[ $- == *u* ]] && echo "set -u leaked"
     shopt -qo pipefail && echo "pipefail leaked"; echo after' _ "$ROOT/scripts/cloud-setup")
}
for path in "$TMP/bin" "$TMP/empty"; do
  after="$(run_pasted "$path")"
  [ "$after" = "after" ] || fail "pasted with PATH=$path, it should let the rest of the setup script run, got: $after"
done
for plugin in $enabled; do
  [ -e "$TMP/paste.log.installed.$plugin" ] || fail "pasted, it should still install $plugin"
done

[ "$failures" -eq 0 ]
