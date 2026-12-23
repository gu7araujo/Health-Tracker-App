#!/usr/bin/env bash
# Fitness test for .github/workflows: every Summary step runs under if: always() and calls
# scripts/ci/summary.sh unconditionally, so a run that stops before build/quality.json is
# written still gets summary.sh's "no report" summary instead of a blank one. Also: lint job
# wiring, the test job's PR filter and MODE, the changes and ci-gate jobs, NUL-safe xargs, weekly/ci
# test-step parity, the results upload on a red or retried run, the weekly failure and retry issue,
# the simulator runtime step, step and job timeouts, action pinning, valid YAML, the Claude review's
# pull_request-only trigger and skips (draft, fork, claude[bot], dependabot[bot]) on every one of
# its jobs, its one granted tool, the gh commands it denies, its claude_args' --setting-sources
# user and --max-turns, its PR files step, CLAUDE.md copies, prompt and outcome step, read from the
# review job's parsed steps, the review step and no other running the action, the @claude job's
# owner check and checkout credentials and turn cap, both Claude jobs' timeout-minutes, the review
# job's PR-keyed concurrency group and no workflow-level one, no other job in claude.yml, and no
# other workflow running the action or passing a job secrets.
# Usage: test-ci-workflows.sh [workflows dir]  (default: .github/workflows, which also runs the
# checks on scripts/tests/fixtures/ci-workflows to prove they still catch what they are for).
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORKFLOWS="${1:-$ROOT/.github/workflows}"
# shellcheck disable=SC2016 # the literal workflow line; $GITHUB_STEP_SUMMARY must not expand
EXPECTED='run: scripts/ci/summary.sh build/quality.json >>"$GITHUB_STEP_SUMMARY"'
failures=0

fail() {
  printf '  FAIL: %s\n' "$1"
  failures=$((failures + 1))
}
# strip_root: drops the literal "$ROOT/" prefix from each line, so a checkout path holding sed or
# glob metacharacters still prints repo-relative paths.
strip_root() { while IFS= read -r line; do printf '%s\n' "${line#"$ROOT/"}"; done; }

for workflow in "$WORKFLOWS"/*.yml; do
  name="$(basename "$workflow")"
  # Most checks below read lines, not YAML: GitHub rejects a file that does not parse, and a stray
  # quote in a single-quoted value parses wrong without breaking any line (#62).
  ruby -ryaml -e 'Psych.parse_file(ARGV[0])' "$workflow" || fail "$name is not valid YAML"
  # The Summary step's lines, from "- name: Summary" up to the next step.
  step="$(awk '
    /^ *- name: Summary *$/ { found = 1; print; next }
    found && /^ *- / { exit }
    found { print }
  ' "$workflow")"
  if [ -z "$step" ]; then
    grep -q 'summary.sh' "$workflow" && fail "$name calls summary.sh outside a Summary step"
    continue
  fi
  grep -qE '^ *if: always\(\) *$' <<<"$step" || fail "$name: Summary step is not if: always()"
  sed 's/^ *//; s/ *$//' <<<"$step" | grep -qxF -- "$EXPECTED" ||
    fail "$name: Summary step does not call summary.sh unconditionally:"$'\n'"$step"
done

# The Linux lint job runs the fitness checks, and on PRs the warn-only persisted-shape guard
# against the merge commit's first parent (the PR base): checkout fetch-depth 2 brings that parent
# (persist-credentials: false leaves no token for a later `git fetch`).
CI="$WORKFLOWS/ci.yml"
lint="$(awk '/^  lint:/ { found = 1; next } found && /^  [a-z]/ { exit } found { print }' "$CI")"
grep -qE '^ *fetch-depth: 2 *$' <<<"$lint" || fail "ci.yml lint job: checkout needs fetch-depth: 2 for the merge commit's parent"
grep -qE '^ *run: scripts/fitness/run *$' <<<"$lint" || fail "ci.yml lint job: no 'run: scripts/fitness/run' step"
guard="$(awk '/^ *- name: Persisted shape *$/ { found = 1; next } found && /^ *- / { exit } found { print }' <<<"$lint")"
grep -qE "^ *if: github.event_name == 'pull_request' *\$" <<<"$guard" ||
  fail "ci.yml lint job: 'Persisted shape' step must run on pull_request only"
grep -qE '^ *run: scripts/fitness/persisted-shape-guard.sh HEAD\^1 *$' <<<"$guard" ||
  fail "ci.yml lint job: 'Persisted shape' step must run the guard against HEAD^1 (the PR base)"

# Every action is pinned by full commit SHA, with its version in a comment (Dependabot bumps both).
while IFS= read -r line; do
  fail "action not pinned by SHA with a '# v...' comment: $line"
done < <(grep -HnE '^[^#]*uses: ' "$WORKFLOWS"/*.yml |
  grep -vE 'uses: [^@ ]+@[0-9a-f]{40} # v[0-9][^ ]* *$' | strip_root)

# File lists piped to xargs are NUL-separated, so a filename with spaces stays one argument.
while IFS= read -r line; do
  fail "pipe a NUL-separated list (grep -Z ... | xargs -0): $line"
done < <(grep -HnE '\| *xargs' "$WORKFLOWS"/*.yml |
  grep -vE 'grep -[A-Za-z]*Z[A-Za-z]* .*\| *xargs -0 ' | strip_root)
# Every xargs takes -0, also when the pipe is split across lines. Quoted strings, comments and
# step names are not commands.
while IFS= read -r line; do
  fail "xargs needs -0 for a NUL-separated list: $line"
done < <(awk '{
  code = $0
  gsub(/"[^"]*"|'\''[^'\'']*'\''/, "", code)
  sub(/(^|[ \t])#.*/, "", code)
  if (code ~ /^ *(- )?name:/) next
  gsub(/xargs -0( |$)/, "", code)
  if (code ~ /(^|[^[:alnum:]_-])xargs([^[:alnum:]_-]|$)/) print FILENAME ":" FNR ":" $0
}' "$WORKFLOWS"/*.yml | strip_root)

# Draft PRs run the macOS test job too, so marking a PR ready needs no run of its own: no
# ready_for_review trigger (it would cancel the draft's run and re-run it). Dependabot PRs skip test.
test_job="$(awk '/^  test:/ { found = 1; next } found && /^  [a-z]/ { exit } found { print }' "$CI")"
test_if="$(awk '/^    if:/ { found = 1; print; next } found && /^      / { print; next } found { exit }' <<<"$test_job")"
grep -q 'draft' <<<"$test_job" && fail "ci.yml test job: draft PRs run test too; drop the draft condition"
grep -qF "github.actor != 'dependabot[bot]'" <<<"$test_if" || fail "ci.yml test job: Dependabot PRs must skip test"
grep -qE '^[^#]*ready_for_review' "$CI" && fail "ci.yml: no ready_for_review trigger; the draft's run already checked the commit"

# Every PR runs CI, so the required ci-gate check always reports: a docs-only PR runs only the
# changes job, which skips lint and test. Pushes to main still skip docs-only changes outright.
on_block="$(awk '/^on:/ { found = 1; next } found && /^[^ ]/ { exit } found { print }' "$CI")"
trigger() { awk -v t="  $1:" '$0 == t { found = 1; next } found && /^  [a-z]/ { exit } found { print }' <<<"$on_block"; }
grep -q 'paths-ignore' <<<"$(trigger pull_request)" &&
  fail "ci.yml: the pull_request trigger takes no paths-ignore; the changes job decides what runs"
grep -qE '^    paths-ignore: ' <<<"$(trigger push)" ||
  fail "ci.yml: the push trigger needs paths-ignore (scripts/ci/docs-only.sh mirrors it)"
# Rename detection would list only a rename's new path: code moved to a .md would read as docs-only.
changes="$(awk '/^  changes:/ { found = 1; next } found && /^  [a-z]/ { exit } found { print }' "$CI")"
grep -qF 'git diff --no-renames --name-only -z HEAD^1 HEAD | scripts/ci/docs-only.sh' <<<"$changes" ||
  fail "ci.yml changes job: must pipe 'git diff --no-renames --name-only -z HEAD^1 HEAD' to scripts/ci/docs-only.sh"
# The UI and intents UI suites run on PRs that can change what --full checks (app-changes.sh), and
# on pushes to main and manual runs (every event but pull_request), so a flake there shows on
# main; other PRs run --fast. != 'false', so a missing or mistyped app output runs --full.
grep -qF 'git diff --no-renames --name-only -z HEAD^1 HEAD | scripts/ci/app-changes.sh' <<<"$changes" ||
  fail "ci.yml changes job: must pipe 'git diff --no-renames --name-only -z HEAD^1 HEAD' to scripts/ci/app-changes.sh"
grep -qE '^      app: \$\{\{ steps\.detect\.outputs\.app \}\} *$' <<<"$changes" ||
  fail "ci.yml changes job: needs the output app: \${{ steps.detect.outputs.app }}"
grep -qxF "      MODE: \${{ (github.event_name != 'pull_request' || needs.changes.outputs.app != 'false') && '--full' || '--fast' }}" <<<"$test_job" ||
  fail "ci.yml test job: MODE must be --full unless a pull_request's needs.changes.outputs.app is 'false'"
grep -qE '^    needs: changes *$' <<<"$lint" || fail "ci.yml lint job: needs: changes"
# != 'false': only an explicit docs-only answer skips them, never a missing or mistyped output.
grep -qxF "    if: needs.changes.outputs.code != 'false'" <<<"$lint" ||
  fail "ci.yml lint job: must run unless needs.changes.outputs.code == 'false'"
grep -qE '^    needs: \[changes, lint\] *$' <<<"$test_job" || fail "ci.yml test job: needs: [changes, lint]"
# Exact, so an && / || precedence slip cannot run test on docs-only PRs.
[ "$(tr -s ' \n' ' ' <<<"$test_if")" = " if: >- needs.changes.outputs.code != 'false' && (github.event_name != 'pull_request' || github.actor != 'dependabot[bot]') " ] ||
  fail "ci.yml test job: if: must be needs.changes.outputs.code != 'false' && (<the Dependabot filter>)"
# GitHub counts a skipped required job as passing, so the ruleset requires ci-gate alone: it always
# runs (if: always()) and needs every other job.
ci_gate="$(awk '/^  ci-gate:/ { found = 1; next } found && /^  [a-z]/ { exit } found { print }' "$CI")"
grep -qE '^    if: always\(\) *$' <<<"$ci_gate" || fail "ci.yml ci-gate job: needs if: always(), or a failed dependency skips it"
grep -qE '^    needs: \[changes, lint, test\] *$' <<<"$ci_gate" || fail "ci.yml ci-gate job: needs: [changes, lint, test]"
# It passes only on success or skipped: GitHub can report other results, such as abandoned for a
# test job cancelled while queued (#199). Runs the step reading the results with bash -e, GitHub's
# default shell for a step without shell:.
gate_run="$(ruby -ryaml -e '
  steps = %w[jobs ci-gate steps].reduce(YAML.safe_load(File.read(ARGV[0]), aliases: true)) { |node, k| node[k] if node.is_a?(Hash) }
  step = Array(steps).grep(Hash).find { |s| s["env"].is_a?(Hash) && s["env"]["RESULTS"] == "${{ join(needs.*.result, \x27 \x27) }}" }
  print step["run"].to_s if step
' "$CI")"
wrong=""
if [ -z "$gate_run" ]; then
  wrong=" no such step"
else
  for results in 'success success success' 'success skipped skipped' 'success success skipped'; do
    RESULTS="$results" bash -e -c "$gate_run" >/dev/null 2>&1 || wrong="$wrong '$results'"
  done
  for results in 'failure skipped skipped' 'success cancelled skipped' 'success success abandoned'; do
    ! RESULTS="$results" bash -e -c "$gate_run" >/dev/null 2>&1 || wrong="$wrong '$results'"
  done
fi
[ -z "$wrong" ] ||
  fail "ci.yml ci-gate job: a step with RESULTS: \${{ join(needs.*.result, ' ') }} must exit 0 only when every result is success or skipped (wrong on:$wrong)"

# test_steps <workflow>: the test job's steps, with the quality mode spelled --full (ci.yml's
# --full-only condition dropped), without blank lines (ci.yml's test job is not its last) and
# without weekly.yml's red-run notification.
test_steps() {
  awk '/^  test:/ { job = 1; next } job && /^  [a-z]/ { exit } job && /^    steps:/ { steps = 1; next } steps && NF { print }' "$1" |
    awk '/^ *- name: Notify on failure *$/ { skip = 1; next } skip && /^      - / { skip = 0 } !skip' |
    sed -E -e 's|scripts/quality "\$MODE"|scripts/quality --full|' -e "/^ *if: env.MODE == '--full'( +#.*)? *\$/d"
}
# The weekly run copies ci.yml's test job steps (see weekly.yml); they must not drift apart.
WEEKLY="$WORKFLOWS/weekly.yml"
drift="$(diff <(test_steps "$CI") <(test_steps "$WEEKLY"))" ||
  fail "weekly.yml's test steps drifted from ci.yml's (< ci.yml, > weekly.yml):"$'\n'"$drift"
[ -n "$(test_steps "$CI")" ] || fail "ci.yml: no test job steps found"

# A red scheduled run opens (or comments on) an issue, so it does not go unnoticed; so does a green one
# whose flake the retry absorbed (#141). A cancelled run reports neither.
notify="$(awk '/^ *- name: Notify on failure *$/ { found = 1; next } found && /^ *- / { exit } found { print }' "$WEEKLY")"
grep -qE "^ *if: \(failure\(\) \|\| steps.quality.outputs.retried == 'true'\) && !cancelled\(\) && github.event_name == 'schedule' *\$" <<<"$notify" ||
  fail "weekly.yml: needs a 'Notify on failure' step with if: (failure() || steps.quality.outputs.retried == 'true') && !cancelled() && github.event_name == 'schedule'"
grep -q 'gh issue create' <<<"$notify" || fail "weekly.yml: 'Notify on failure' should open an issue"
grep -q 'flaky-test' <<<"$notify" || fail "weekly.yml: 'Notify on failure' should label a retried run's issue flaky-test"
grep -qE '^ *issues: write *$' "$WEEKLY" || fail "weekly.yml: opening an issue needs 'issues: write'"
# The step's script, run on a stub gh that logs its calls. A red gate opens (or comments on) "failed",
# whatever else retried, as does a later step failing after a green gate without a retry; a green one
# with a retry "passed on retry", naming the retried tests from quality.json,
# labelled flaky-test only when a test passed on retry (a runner-error rerun alone is no flaky test).
notify_run="$(ruby -ryaml -e '
  steps = YAML.safe_load(File.read(ARGV[0]), aliases: true).dig("jobs", "test", "steps") || []
  print((steps.find { |s| s["name"] == "Notify on failure" } || {})["run"].to_s)
' "$WEEKLY")"
gh_stub="$(mktemp -d)"
mkdir "$gh_stub/build"
printf '%s\n' '#!/bin/sh' 'echo "$*" >>"$GH_CALLS"' \
  'case "$1 $2" in "issue list") echo "$OPEN" ;; "issue create") echo "https://github.com/o/r/issues/42" ;; esac' >"$gh_stub/gh"
chmod +x "$gh_stub/gh"
# notify_calls <gate outcome> <quality.json .retried> <open issue> [retried output]: the gh calls the
# step makes, one per line, after the issue search. The retried output defaults to true.
notify_calls() {
  printf '{"retried":%s}' "$2" >"$gh_stub/build/quality.json"
  : >"$gh_stub/calls"
  (cd "$gh_stub" && PATH="$gh_stub:$PATH" GH_CALLS="$gh_stub/calls" GATE="$1" OPEN="$3" RETRIED="${4-true}" RUN_URL=URL \
    bash -e -c "$notify_run" >/dev/null 2>&1)
  sed 1d "$gh_stub/calls"
}
[ "$(notify_calls failure '[]' '')" = 'issue create --title Weekly quality gate failed --body The scheduled `--full` run failed: URL' ] &&
  [ "$(notify_calls failure '["UI tests: passed on retry: T"]' 3)" = 'issue comment 3 --body Failed again: URL' ] &&
  [ "$(notify_calls success '["UI tests: passed on retry: T"]' '')" = $'issue create --title Weekly quality gate passed on retry --body The scheduled `--full` run passed on retry: URL\n\nUI tests: passed on retry: T\nissue edit 42 --add-label flaky-test' ] &&
  [ "$(notify_calls success '["UI tests: passed on retry: T"]' 7)" = $'issue comment 7 --body Passed on retry again: URL\n\nUI tests: passed on retry: T\nissue edit 7 --add-label flaky-test' ] &&
  [ "$(notify_calls success '[]' 7)" = 'issue comment 7 --body Passed on retry again: URL' ] &&
  [ "$(notify_calls success '[]' '' '')" = 'issue create --title Weekly quality gate failed --body The scheduled `--full` run failed: URL' ] ||
  fail "weekly.yml: 'Notify on failure' must open or comment on a 'failed' or 'passed on retry' issue, naming the retried tests and labelling flaky-test only a green run's test retry"
rm -rf "$gh_stub"
# A hung simulator must fail the Quality gate step, not time out the test job (ci.yml and
# weekly.yml): a job timeout is a cancel, so the if: failure() upload and notification steps
# would be skipped.
for workflow in "$CI" "$WEEKLY"; do
  job="$(awk '/^  test:/ { found = 1; next } found && /^  [a-z]/ { exit } found { print }' "$workflow")"
  gate="$(awk '/^ *- name: Quality gate *$/ { found = 1; next } found && /^ *- / { exit } found { print }' <<<"$job")"
  # A test that passed on its retry leaves the run green: its first attempt is the flake's only
  # evidence, so the results upload on that run too, read from the gate's retried output (#141).
  upload="$(awk '/^ *- name: Upload results *$/ { found = 1; next } found && /^ *- / { exit } found { print }' <<<"$job")"
  grep -qE '^ *id: quality *$' <<<"$gate" &&
    grep -qE "^ *if: failure\(\) \|\| steps.quality.outputs.retried == 'true' *\$" <<<"$upload" ||
    fail "$(basename "$workflow"): Upload results needs if: failure() || steps.quality.outputs.retried == 'true', on a Quality gate step with id: quality"
  gate_timeout="$(sed -nE 's/^ *timeout-minutes: ([0-9]+) *$/\1/p' <<<"$gate")"
  job_timeout="$(sed -nE 's/^    timeout-minutes: ([0-9]+) *$/\1/p' <<<"$job")"
  [ -n "$gate_timeout" ] && [ -n "$job_timeout" ] && [ "$gate_timeout" -lt "$job_timeout" ] ||
    fail "$(basename "$workflow"): the Quality gate step needs a timeout-minutes below the test job's ($job_timeout)"
  # --full runs HealthTrackerIntentsUITests, which needs a simulator runtime at the SDK's version
  # that the runner image can lack: a Simulator runtime step installs it right before the gate. Its
  # timeout plus the gate's stays below the job's, so either step can time out and the if: failure()
  # steps still run.
  runtime="$(awk '/^ *- name: Simulator runtime *$/ { found = 1; next } found && /^ *- / { exit } found { print }' <<<"$job")"
  before_gate="$(awk '/^ *- name: Quality gate *$/ { print prev; exit } /^      - / { prev = $0 }' <<<"$job")"
  [[ "$before_gate" =~ ^\ *-\ name:\ Simulator\ runtime\ *$ ]] &&
    grep -qE '^ *run: scripts/ci/install-simulator-runtime.sh *$' <<<"$runtime" ||
    fail "$(basename "$workflow"): the test job needs a 'Simulator runtime' step running scripts/ci/install-simulator-runtime.sh right before Quality gate"
  [ -n "$runtime" ] || continue
  runtime_timeout="$(sed -nE 's/^ *timeout-minutes: ([0-9]+) *$/\1/p' <<<"$runtime")"
  [ -n "$runtime_timeout" ] && [ -n "$gate_timeout" ] && [ -n "$job_timeout" ] &&
    [ $((runtime_timeout + gate_timeout)) -lt "$job_timeout" ] ||
    fail "$(basename "$workflow"): the Simulator runtime and Quality gate step timeouts (${runtime_timeout:-none} + ${gate_timeout:-none}) must sum below the test job's ($job_timeout)"
done
# --fast has no intents run: it skips the download.
runtime="$(awk '/^ *- name: Simulator runtime *$/ { found = 1; next } found && /^ *- / { exit } found { print }' "$CI")"
grep -qE "^ *if: env.MODE == '--full'( +#.*)? *\$" <<<"$runtime" ||
  fail "ci.yml: the Simulator runtime step must run only when MODE is --full (if: env.MODE == '--full')"

# The AI review costs per run: draft PRs skip it. Fork PRs get no secrets, so they skip it too.
# The @claude bot's and Dependabot's events skip it: the action refuses a bot actor without
# allowed_bots (#126, #174). Parsed, not grepped: the line on another job would not guard this one
# (#175), and every other job in the file needs it too: one could run the action or the secret by
# another spelling (#184).
ruby -ryaml -e '
  jobs = (YAML.safe_load(File.read(ARGV[0]), aliases: true) || {})["jobs"] || {}
  exit(jobs.key?("claude-review") && jobs.values.all? { |j| j.is_a?(Hash) && j["if"] == ARGV[1] })
' "$WORKFLOWS/claude-code-review.yml" \
  "github.event.pull_request.draft != true && github.event.pull_request.head.repo.full_name == github.repository && github.actor != 'claude[bot]' && github.actor != 'dependabot[bot]'" ||
  fail "claude-code-review.yml: a claude-review job, and every job in the file, must skip draft and fork PRs and the claude[bot] and dependabot[bot] actors"
# pull_request_target would hand the review's secrets to fork PRs, with only the if: between them and
# the fork (#184). YAML 1.1 reads the bare on: key as true.
ruby -ryaml -e '
  doc = YAML.safe_load(File.read(ARGV[0]), aliases: true) || {}
  exit(doc.fetch(true) { doc["on"] }.then { |on| on.is_a?(Hash) ? on.keys : Array(on) } == ["pull_request"])
' "$WORKFLOWS/claude-code-review.yml" ||
  fail "claude-code-review.yml: the workflow's only trigger must be pull_request (pull_request_target would hand secrets to fork PRs)"
# The claude-review job's steps are read from the parse tree, not from lines: a line search would
# also take another job's steps, a copy of them in a block scalar or a job-level key after steps:,
# and miss a quoted step name or a bare - step (#185, #192). A key repeated anywhere in the file,
# which a line search reads one way and YAML another, leaves no steps. Each step checked below is the
# job's only step of that name, so a decoy of the same name cannot stand in for it (#192).
# The plugin checks CLAUDE.md files only, and only those on a changed file's path; the repo keeps its
# rules in AGENTS.md: right before the review, a step copies each nested AGENTS.md to a CLAUDE.md
# beside it, and scripts/AGENTS.md into .github/ and .githooks/, which it also governs. Copies, since
# Glob and Grep skip symlinks; nested only, since the action resets the root CLAUDE.md to the base
# branch's (none), so the prompt names the root AGENTS.md instead. Exactly this step: shell: bash sets
# pipefail, so a failing git ls-files fails the step, and no if: or continue-on-error can skip it.
IFS= read -r -d '' COPY_STEP <<'EOF'
name: CLAUDE.md for the review
shell: bash
run: |
  git ls-files -z '*/AGENTS.md' | while IFS= read -r -d '' f; do cp "$f" "${f%AGENTS.md}CLAUDE.md"; done
  cp scripts/AGENTS.md .github/CLAUDE.md
  cp scripts/AGENTS.md .githooks/CLAUDE.md
EOF
# The agents read the PR from files, since the gh commands that print it are denied: a step before
# the review writes them with the job's token. Exactly this step, as for the copy step.
IFS= read -r -d '' PR_STEP <<'EOF'
name: PR files for the review
shell: bash
env:
  GH_TOKEN: ${{ github.token }}
  PR: ${{ github.event.pull_request.number }}
run: |
  mkdir .review
  gh pr diff "$PR" --repo "$GITHUB_REPOSITORY" >.review/pr.diff
  gh pr view "$PR" --repo "$GITHUB_REPOSITORY" --json title,body,state,isDraft,comments,reviews,headRefOid >.review/pr.json
EOF
# The action logs a run's counts but hides the model's closing text, so a run that stopped early
# looked like one that passed (#62): right after the review, a step prints the result message's turn
# count, denial count, denied tools and closing text, and nothing else from the run (tool results can
# hold secrets on this public repo).
IFS= read -r -d '' OUTCOME_STEP <<'EOF'
name: Review outcome
if: always() && steps.claude-review.outputs.execution_file != ''
shell: bash
env:
  EXECUTION_FILE: ${{ steps.claude-review.outputs.execution_file }}
run: jq -r '.[] | select(.type == "result") | (.permission_denials // []) as $d | "turns=\(.num_turns) denials=\($d | length)", ($d | map(.tool_name + if .tool_name == "Bash" then "(\((.tool_input.command? | strings) // "" | [splits("\\s+") | select(length > 0)] | until(length == 0 or (.[0] | test("=") | not); .[1:]) | .[:((map(test("^[a-z][a-z0-9-]*$")) | indices(false)[0]) // length)] | .[:3] | join(" ")))" else "" end) | unique | select(length > 0) | "denied=\(join(","))"), (.result // "")' "$EXECUTION_FILE"
EOF
# The plugin's step 1 stops on a PR it judges trivial or automated, every PR here is written with
# Claude Code, and on a small diff the model skips step 4's agents: the prompt asks for every step,
# and an early stop it still makes posts its reason (#62).
read -r REVIEW_PROMPT <<'EOF'
/code-review:code-review --comment ${{ github.repository }}/pull/${{ github.event.pull_request.number }} Rules: the root AGENTS.md stands in for the root CLAUDE.md, which the action resets, and HealthTrackerUITests/CLAUDE.md also covers HealthTrackerIntentsUITests/. Run every step on every open PR, with the four agents of step 4 whatever the diff size: this workflow already excludes drafts and forks, and a PR written with Claude Code still needs the review. Stop early only when the PR is closed or Claude has already commented on it. If you stop before step 4 for any other reason, post a comment with gh pr comment that says why. The diff is in .review/pr.diff, and the title, body, state, draft flag (isDraft), comments, reviews and head commit SHA (headRefOid) are in .review/pr.json: tell each agent to read those files, since gh pr diff and gh pr view are denied.
EOF
# One parse prints, NUL-separated: whether the copy step sits right before the review, the PR files
# step before it, and the outcome step right after it (id: claude-review); whether the review step has
# background tasks off and the prompt above; whether the review step runs the action itself, not its
# base action, since the checks here find it by name (#196), and no other step or job in the file
# does, whose claude_args would go unchecked (#189), also through a YAML alias of the review step;
# then the review's claude_args, empty when it holds a line break the checks below would read one
# line at a time or a control character such as the NUL that separates these fields, and the outcome
# step's run.
# The action reads only the session's first result, and the review ran its agents in the background:
# the session ended at "I'll wait for their results" with nothing reviewed (#62, PR #107's run). The
# review step disables background tasks, so every agent runs and returns within the one result: only
# the step's env: reaches the process, and an unknown with: input is ignored.
{
  IFS= read -r -d '' copy_ok
  IFS= read -r -d '' pr_ok
  IFS= read -r -d '' outcome_ok
  IFS= read -r -d '' background_ok
  IFS= read -r -d '' prompt_ok
  IFS= read -r -d '' action_ok
  IFS= read -r -d '' review_args
  IFS= read -r -d '' outcome_run
} < <(ruby -ryaml -e '
  src = File.read(ARGV[0])
  copy, pr, outcome = ARGV[1, 3].map { |s| YAML.safe_load(s) }
  repeats = lambda do |node|
    keys = node.is_a?(Psych::Nodes::Mapping) ? node.children.each_slice(2).map { |k, _| k.respond_to?(:value) ? k.value : k } : []
    keys.uniq.size < keys.size || Array(node.children).any?(&repeats)
  end
  tree = Psych.parse(src) # false for a file with no document
  doc = YAML.safe_load(src, aliases: true) if tree && !repeats.(tree)
  dig = ->(node, *keys) { keys.reduce(node) { |n, k| n[k] if n.is_a?(Hash) } }
  jobs = dig.(doc, "jobs")
  jobs = {} unless jobs.is_a?(Hash)
  steps = dig.(jobs, "claude-review", "steps")
  steps = steps.is_a?(Array) ? steps.grep(Hash) : []
  only = ->(name) { (found = steps.select { |s| s["name"] == name }).size == 1 ? found[0] : nil }
  at = ->(step) { steps.index { |s| s.equal?(step) } }
  review = only.("Run Claude Code Review")
  i = at.(review)
  before = steps[i - 1] if i&.positive?
  after = steps[i + 1] if i
  pr_at = at.(only.(pr["name"]))
  runs_action = ->(node) { node["uses"].to_s.downcase.include?("anthropics/claude-code-action") }
  actions = jobs.values.grep(Hash).flat_map { |j| [j, *Array(j["steps"]).grep(Hash)] }.select(&runs_action)
  print [
    before.equal?(only.(copy["name"])) && before == copy,
    !i.nil? && !pr_at.nil? && pr_at < i && steps[pr_at] == pr,
    dig.(review, "id") == "claude-review" && after.equal?(only.(outcome["name"])) && after == outcome,
    dig.(review, "env", "CLAUDE_CODE_DISABLE_BACKGROUND_TASKS").to_s == "1",
    dig.(review, "with", "prompt") == ARGV[4],
    actions.size == 1 && actions[0].equal?(review) && review["uses"].to_s.match?(%r{\Aanthropics/claude-code-action@}i),
    dig.(review, "with", "claude_args").to_s.then { |a| a.match?(/[[:cntrl:]\u0085\u2028\u2029]/) ? "" : a },
    (after || {})["name"] == outcome["name"] ? after["run"].to_s : "",
  ].map { |v| "#{v}\0" }.join
' "$WORKFLOWS/claude-code-review.yml" "$COPY_STEP" "$PR_STEP" "$OUTCOME_STEP" "$REVIEW_PROMPT")
[ "$copy_ok" = true ] ||
  fail "claude-code-review.yml: a 'CLAUDE.md for the review' step must copy each nested AGENTS.md to CLAUDE.md right before the review"
[ "$pr_ok" = true ] ||
  fail "claude-code-review.yml: a 'PR files for the review' step before the review must write .review/pr.diff and .review/pr.json"
[ "$outcome_ok" = true ] ||
  fail "claude-code-review.yml: a 'Review outcome' step right after the review (id: claude-review) must print only the result's turns, denials, denied tools and text"
[ "$background_ok" = true ] ||
  fail "claude-code-review.yml: the review step needs env CLAUDE_CODE_DISABLE_BACKGROUND_TASKS: '1'"
[ "$prompt_ok" = true ] ||
  fail "claude-code-review.yml: the review prompt must name the root AGENTS.md and the UI test rules' reach, ask for every step on every open PR, and point at the .review files"
[ "$action_ok" = true ] ||
  fail "claude-code-review.yml: the claude-review job's 'Run Claude Code Review' step, and no other, must run anthropics/claude-code-action"
# The review's --allowedTools grants the inline-comment tool only (#62). Read, Grep and Glob already
# run inside the checkout without a grant, and a bare one would let a prompt-injected PR comment read
# outside it (the runner's environment, its token). The plugin grants its own gh commands, and each of
# those that takes --jq reads the environment ($ENV), and --repo reaches any host: --disallowedTools
# denies them, and a step writes the PR's diff, title, body and comments into the checkout (#62).
# --setting-sources user keeps the repo's .claude/settings.json allowlist out of the review (#90): the
# action loads every source by default, and that allowlist runs PR-branch scripts with the tokens set.
allowed="$(sed -nE 's/^(--setting-sources user )?(--max-turns [1-9][0-9]* )?--allowedTools "([^"]*)"( --disallowedTools "[^"]*")?$/\3/p' <<<"$review_args" | tr ',' '\n')"
denied="$(sed -nE 's/^.* --disallowedTools "([^"]*)"$/\1/p' <<<"$review_args" | tr ',' '\n')"
[[ "$review_args" == '--setting-sources user '* ]] ||
  fail "claude-code-review.yml: claude_args needs --setting-sources user, so the review loads no in-repo settings"
if [ -z "$allowed" ]; then
  fail "claude-code-review.yml: claude_args needs an --allowedTools list"
else
  while IFS= read -r tool; do
    [ "$tool" = mcp__github_inline_comment__create_inline_comment ] ||
      fail "claude-code-review.yml: --allowedTools grants $tool beyond the inline-comment tool"
  done <<<"$allowed"
  for tool in 'Bash(gh pr view:*)' 'Bash(gh pr diff:*)' 'Bash(gh pr list:*)' 'Bash(gh issue view:*)' 'Bash(gh issue list:*)' 'Bash(gh search:*)'; do
    grep -qxF -- "$tool" <<<"$denied" ||
      fail "claude-code-review.yml: --disallowedTools must deny $tool: --jq reads the runner's environment, --repo reaches any host"
  done
  # The review runs unattended on every same-repo PR push, reading PR content anyone can write: a turn
  # cap stops a main session that loops. The anchored format above leaves no room for a second one.
  [[ "$review_args" =~ ^(--setting-sources\ user\ )?--max-turns\ [1-9][0-9]*\ --allowedTools\  ]] ||
    fail "claude-code-review.yml: claude_args needs --max-turns N right before --allowedTools"
fi
# The outcome step's command, run on an execution file shaped like the action's (raw SDK messages, whose
# result carries a permission_denials array), prints the counts, the denied tools and the closing
# text. The count alone left #112's and #118's denials unexplained (#62): each denied tool prints
# once, a Bash one with up to three leading words of its command that look like a command or
# subcommand name: env assignments are skipped, and the first path, flag, token or $variable ends it.
# A non-string command prints as Bash() instead of failing the step before the closing text.
sample="$(mktemp)"
printf '%s' '[{"type":"system"},{"type":"result","num_turns":3,"permission_denials":[{"tool_name":"Read","tool_input":{"file_path":"/etc/hosts"}},{"tool_name":"Bash","tool_input":{"command":"TOKEN=x gh pr\nview 118"}},{"tool_name":"Bash","tool_input":{"command":"echo ghp_abc0123 | gh auth login"}},{"tool_name":"Bash","tool_input":{"command":"curl -u admin:hunter2 https://x"}},{"tool_name":"Bash","tool_input":{"command":"gh api $X"}},{"tool_name":"Bash","tool_input":{"command":5}},{"tool_name":"Read"}],"result":"Stopped: closed."}]' >"$sample"
[ -z "$outcome_run" ] || [ "$(EXECUTION_FILE="$sample" bash -c "$outcome_run" 2>&1)" = $'turns=3 denials=7\ndenied=Bash(),Bash(curl),Bash(echo),Bash(gh api),Bash(gh pr view),Read\nStopped: closed.' ] ||
  fail "claude-code-review.yml: the 'Review outcome' step must print 'turns=N denials=N', each denied tool and the closing text from the raw result message"
printf '%s' '[{"type":"result","num_turns":9,"permission_denials":[],"result":"No issues found."}]' >"$sample"
[ -z "$outcome_run" ] || [ "$(EXECUTION_FILE="$sample" bash -c "$outcome_run" 2>&1)" = $'turns=9 denials=0\nNo issues found.' ] ||
  fail "claude-code-review.yml: the 'Review outcome' step must print no denied= line when nothing was denied"
# A run that fails before its first API call (subtype success, is_error true, no usage, like PR #29's)
# keeps the error in result, and the action logs only is_error: the step prints that text too (#32).
printf '%s' '[{"type":"result","subtype":"success","is_error":true,"num_turns":1,"permission_denials":[],"result":"Invalid API key"}]' >"$sample"
[ -z "$outcome_run" ] || [ "$(EXECUTION_FILE="$sample" bash -c "$outcome_run" 2>&1)" = $'turns=1 denials=0\nInvalid API key' ] ||
  fail "claude-code-review.yml: the 'Review outcome' step must print a failed run's error text"
rm -f "$sample"

# The public repo's @claude job spends the owner's token: it answers only the owner. Parsed, so the
# owner clause must open the claude job's own if:, not any line in the file, and its group must close
# at the very end: a trailing || would run the job for anyone, and so would a ${{ }} inside the if:,
# which makes it a string template, always true (#185).
ruby -ryaml -e '
  job = %w[jobs claude].reduce(YAML.safe_load(File.read(ARGV[0]), aliases: true)) { |node, k| node[k] if node.is_a?(Hash) }
  job_if = job["if"] if job.is_a?(Hash)
  prefix = "github.actor == \x27gu7araujo\x27 && ("
  exit 1 unless job_if.is_a?(String) && job_if.start_with?(prefix) && !job_if.include?("${{")
  # Depth of the prefix group per token; quoted strings hold no parentheses.
  tokens = job_if.delete_prefix(prefix).rstrip.scan(/\x27(?:[^\x27]|\x27\x27)*\x27|[()]|[^\x27()]+|\x27/)
  depth = 1
  depths = tokens.map { |t| depth += { "(" => 1, ")" => -1 }.fetch(t, 0) }
  exit(depths.last == 0 && depths[0...-1].none?(&:zero?))
' "$WORKFLOWS/claude.yml" ||
  fail "claude.yml: the job must run only when github.actor is the owner"
# The checks above and below read the claude job only: a second job could run the action for any
# commenter (#191).
ruby -ryaml -e '
  doc = YAML.safe_load(File.read(ARGV[0]), aliases: true)
  exit(doc.is_a?(Hash) && doc["jobs"].is_a?(Hash) && doc["jobs"].keys == ["claude"])
' "$WORKFLOWS/claude.yml" ||
  fail "claude.yml: claude must be the file's only job"
# Only the two guarded workflows above may run the Claude action. Any other workflow, .yaml ones
# included, fails when a job or step runs it (any case or subpath, or the standalone base action) or
# a job passes secrets to a reusable workflow, which could run it with them (#189). A file that parses
# but will not load fails too, rather than going unchecked; a .yml that does not parse already failed
# above. Other routes to the token are #200.
if elsewhere="$(ruby -ryaml -rdate -e '
  runs_action = ->(n) { n["uses"].to_s.match?(%r{anthropics/claude-code-(base-)?action}i) }
  Dir.glob("*.{yml,yaml}", base: ARGV[0]).sort.each do |name|
    next if %w[claude.yml claude-code-review.yml].include?(name)
    begin
      doc = YAML.safe_load(File.read(File.join(ARGV[0], name)), aliases: true, permitted_classes: [Date, Time])
    rescue StandardError => e # Psych raises ArgumentError on scalars like 0x_
      puts "#{name}: could not be loaded to check for the Claude action (#{e.class})" unless e.is_a?(Psych::SyntaxError) && name.end_with?(".yml")
      next
    end
    jobs = doc["jobs"] if doc.is_a?(Hash)
    next unless jobs.is_a?(Hash)
    bad = jobs.values.grep(Hash).any? { |j| j.key?("secrets") || [j, *Array(j["steps"]).grep(Hash)].any?(&runs_action) }
    puts "#{name}: only claude.yml and claude-code-review.yml may run the Claude action or pass a job secrets" if bad
  end
' "$WORKFLOWS")"; then
  while IFS= read -r line; do
    [ -z "$line" ] || fail "$line"
  done <<<"$elsewhere"
else
  fail "the check for the Claude action in other workflows crashed:"$'\n'"$elsewhere"
fi
# The @claude job pushes with the Claude app token it sets in the remote URL. A checkout that persists
# GITHUB_TOKEN's auth header has git send that header first, so pushes run as github-actions[bot]
# (contents: read) and fail with 403; GITHUB_TOKEN's pushes would not trigger CI anyway.
ruby -ryaml -e '
  steps = %w[jobs claude steps].reduce(YAML.safe_load(File.read(ARGV[0]), aliases: true)) { |node, k| node[k] if node.is_a?(Hash) }
  steps = [] unless steps.is_a?(Array)
  checkouts = steps.grep(Hash).select { |s| s["uses"].to_s.downcase.start_with?("actions/checkout@") }
  exit(!checkouts.empty? && checkouts.all? { |s| (s["with"] || {})["persist-credentials"].to_s == "false" })
' "$WORKFLOWS/claude.yml" ||
  fail "claude.yml: the claude job needs a checkout, each with persist-credentials: false, or pushes run as github-actions[bot]"
# An unattended @claude run needs a turn cap: every step in the claude job running the action (or the
# base action) passes --max-turns N in its claude_args, so a run that loops stops instead of spending
# the owner's token. The action parses claude_args with shell-quote, where a #, a quote or a backslash
# before the cap can swallow it, and it may join its own flags onto the first line. So the first
# non-blank line must be exactly --max-turns N, and the text may name --max-turns only there (a later
# one wins) and hold no ${{ }}: GitHub expands one before the parse, so an issue title could add flags.
ruby -ryaml -e '
  steps = %w[jobs claude steps].reduce(YAML.safe_load(File.read(ARGV[0]), aliases: true)) { |node, k| node[k] if node.is_a?(Hash) }
  steps = [] unless steps.is_a?(Array)
  actions = steps.grep(Hash).select { |s| s["uses"].to_s.match?(%r{anthropics/claude-code-(base-)?action}i) }
  exit(actions.all? do |s|
    args = (s["with"].is_a?(Hash) ? s["with"]["claude_args"] : nil).to_s
    first = args.lines.reject { |l| l.strip.empty? }.first.to_s
    first.match?(/\A[ \t]*--max-turns[ \t]+[1-9][0-9]*[ \t]*\n?\z/) && args.scan("--max-turns").size == 1 && !args.include?("${{")
  end)
' "$WORKFLOWS/claude.yml" ||
  fail "claude.yml: every step running the Claude action needs --max-turns N alone on the first line of its claude_args, named nowhere else, and no \${{ }} there"
# A turn cap does not stop a hung tool call, such as a blocking Bash command: each Claude job needs a
# timeout-minutes below GitHub's 360-minute default. A file without the job already failed above.
for spec in claude.yml:claude claude-code-review.yml:claude-review; do
  ruby -ryaml -e '
    job = ["jobs", ARGV[1]].reduce(YAML.safe_load(File.read(ARGV[0]), aliases: true)) { |node, k| node[k] if node.is_a?(Hash) }
    exit(!job.is_a?(Hash) || job["timeout-minutes"].is_a?(Integer) && job["timeout-minutes"].between?(1, 359))
  ' "$WORKFLOWS/${spec%:*}" "${spec#*:}" ||
    fail "${spec%:*}: the ${spec#*:} job needs a timeout-minutes below GitHub's 360-minute default"
done

# Two pushes in quick succession would each start a full review before either comments, spending
# the token twice (#337): the review job's concurrency group, keyed on the PR alone (a commit in the
# key gives each push its own group), cancels the review of the commit a push replaces. Job-level
# only, so a run whose if: skips the job (a bot's push, a draft) cancels nothing. A file without the
# job already failed above.
ruby -ryaml -e '
  doc = YAML.safe_load(File.read(ARGV[0]), aliases: true)
  job = ["jobs", "claude-review"].reduce(doc) { |node, k| node[k] if node.is_a?(Hash) }
  group = job["concurrency"]["group"] if job.is_a?(Hash) && job["concurrency"].is_a?(Hash)
  exit(!job.is_a?(Hash) || !doc.key?("concurrency") && group.to_s.match?(/\Aclaude-review-\$\{\{ *github\.event\.pull_request\.number *\}\}\z/) && job["concurrency"]["cancel-in-progress"] == true)
' "$WORKFLOWS/claude-code-review.yml" ||
  fail "claude-code-review.yml: the claude-review job needs the concurrency group claude-review-\${{ github.event.pull_request.number }} with cancel-in-progress: true, and no workflow-level concurrency"

# The real workflows pass every check, which a check gone blind would too: the fixtures prove each
# check still catches what it is for, and pass/ that together they accept a clean set. Only on the
# default run, so the fixture runs do not recurse.
if [ $# -eq 0 ]; then
  FIXTURES="$ROOT/scripts/tests/fixtures/ci-workflows"
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  # fixture <dir> <n>: runs the checks on pass/ with that dir's files copied over it, so only the
  # checks the dir breaks fail, and asserts exactly n FAIL lines, each counted in the exit status;
  # must asserts on its output.
  fixture() {
    dir="$1"
    mkdir "$tmp/$dir"
    # Two calls: GNU cp refuses to overwrite a file it created in the same call (#124).
    cp "$FIXTURES"/pass/*.yml "$tmp/$dir/"
    cp "$FIXTURES/$dir"/*.y*ml "$tmp/$dir/"
    out="$("$0" "$tmp/$dir" 2>&1)"
    status=$?
    printed="$(grep -c '^  FAIL: ' <<<"$out")"
    counted="$(sed -nE 's/^([0-9]+) check\(s\) failed$/\1/p' <<<"$out")"
    [ "$printed" -eq "$2" ] && [ "${counted:-0}" -eq "$2" ] && { [ "$2" -ne 0 ] || [ "$status" -eq 0 ]; } ||
      fail "fixture $dir: expected $2 FAIL line(s), all counted; got exit $status:"$'\n'"$out"
  }
  must() { grep -qF -- "$1" <<<"$out" || fail "fixture $dir: expected '$1', got:"$'\n'"$out"; }
  # no_crash: a check fails with its FAIL line, not with a Ruby error.
  no_crash() { ! grep -qE 'Error|-e:[0-9]' <<<"$out" || fail "fixture $dir: a check crashed instead of failing:"$'\n'"$out"; }
  fixture pass 0
  fixture xargs 4
  XARGS="FAIL: xargs needs -0 for a NUL-separated list: $tmp/xargs"
  must "$XARGS/split-line.yml:8:"
  must "$XARGS/quoted-hash.yml:6:"
  must "$XARGS/second-xargs.yml:6:"
  must "FAIL: pipe a NUL-separated list (grep -Z ... | xargs -0): $tmp/xargs/producer.yml:6:"
  fixture timeouts 4
  must "ci.yml: the Quality gate step needs a timeout-minutes below the test job's (45)"
  must "weekly.yml: the Quality gate step needs a timeout-minutes below the test job's (30)"
  must "ci.yml: the Simulator runtime and Quality gate step timeouts (20 + 45) must sum below the test job's (45)"
  must "weekly.yml: the Simulator runtime and Quality gate step timeouts (20 + 45) must sum below the test job's (30)"
  fixture runtime 3
  must "ci.yml: the Simulator runtime step must run only when MODE is --full"
  must "ci.yml: the Simulator runtime and Quality gate step timeouts (30 + 45) must sum below the test job's (75)"
  must "weekly.yml: the Simulator runtime and Quality gate step timeouts (30 + 45) must sum below the test job's (75)"
  fixture runtime-order 2
  must "weekly.yml: the test job needs a 'Simulator runtime' step running scripts/ci/install-simulator-runtime.sh right before Quality gate"
  must "weekly.yml's test steps drifted from ci.yml's"
  fixture draft 3
  must "ci.yml test job: if: must be"
  must "ci.yml test job: draft PRs run test too; drop the draft condition"
  must "ci.yml: no ready_for_review trigger"
  fixture dependabot 2
  must "ci.yml test job: if: must be"
  must "ci.yml test job: Dependabot PRs must skip test"
  fixture upload 3
  must "FAIL: ci.yml: Upload results needs if: failure() || steps.quality.outputs.retried == 'true'"
  must "FAIL: weekly.yml: Upload results needs if: failure() || steps.quality.outputs.retried == 'true'"
  must "weekly.yml's test steps drifted from ci.yml's"
  fixture drift 1
  must "weekly.yml's test steps drifted from ci.yml's"
  fixture pinning 3
  PINNING="FAIL: action not pinned by SHA with a '# v...' comment: $tmp/pinning/unpinned.yml"
  must "$PINNING:6:"
  must "$PINNING:7:"
  must "$PINNING:8:"
  fixture summary 3
  must "FAIL: not-always.yml: Summary step is not if: always()"
  must "FAIL: conditional.yml: Summary step does not call summary.sh unconditionally"
  must "FAIL: outside.yml calls summary.sh outside a Summary step"
  fixture lint 4
  must "FAIL: ci.yml lint job: checkout needs fetch-depth: 2"
  must "FAIL: ci.yml lint job: no 'run: scripts/fitness/run' step"
  must "FAIL: ci.yml lint job: 'Persisted shape' step must run on pull_request only"
  must "FAIL: ci.yml lint job: 'Persisted shape' step must run the guard against HEAD^1"
  fixture notify 5
  must "FAIL: weekly.yml: needs a 'Notify on failure' step with if: (failure()"
  must "FAIL: weekly.yml: 'Notify on failure' should open an issue"
  must "FAIL: weekly.yml: 'Notify on failure' should label a retried run's issue flaky-test"
  must "FAIL: weekly.yml: 'Notify on failure' must open or comment on"
  must "FAIL: weekly.yml: opening an issue needs 'issues: write'"
  fixture triggers 2
  must "FAIL: ci.yml: the pull_request trigger takes no paths-ignore"
  must "FAIL: ci.yml: the push trigger needs paths-ignore"
  fixture renames 1
  must "FAIL: ci.yml changes job: must pipe 'git diff --no-renames"
  fixture mode 3
  must "FAIL: ci.yml changes job: must pipe 'git diff --no-renames --name-only -z HEAD^1 HEAD' to scripts/ci/app-changes.sh"
  must "FAIL: ci.yml changes job: needs the output app:"
  must "FAIL: ci.yml test job: MODE must be --full unless"
  fixture changes 4
  must "FAIL: ci.yml lint job: needs: changes"
  must "FAIL: ci.yml lint job: must run unless needs.changes.outputs.code == 'false'"
  must "FAIL: ci.yml test job: needs: [changes, lint]"
  must "FAIL: ci.yml test job: if: must be"
  fixture gate 3
  must "FAIL: ci.yml ci-gate job: needs if: always()"
  must "FAIL: ci.yml ci-gate job: needs: [changes, lint, test]"
  must "FAIL: ci.yml ci-gate job: a step with RESULTS: \${{ join(needs.*.result, ' ') }} must exit 0 only when every result is success or skipped (wrong on: 'success cancelled skipped' 'success success abandoned')"
  fixture gate-exit 1
  must "(wrong on: 'failure skipped skipped' 'success cancelled skipped' 'success success abandoned')"
  fixture gate-allow 1
  must "(wrong on: 'success success abandoned')"
  fixture gate-step 1
  must "(wrong on: no such step)"
  fixture claude 2
  must "FAIL: claude-code-review.yml: a claude-review job, and every job"
  must "FAIL: claude.yml: the job must"
  fixture review-bot 1
  must "FAIL: claude-code-review.yml: a claude-review job, and every job in the file, must skip draft and fork PRs and the claude[bot] and dependabot[bot] actors"
  fixture review-dependabot 1
  must "FAIL: claude-code-review.yml: a claude-review job, and every job in the file, must skip draft and fork PRs and the claude[bot] and dependabot[bot] actors"
  fixture review-decoy 1
  must "FAIL: claude-code-review.yml: a claude-review job, and every job in the file, must skip draft and fork PRs and the claude[bot] and dependabot[bot] actors"
  fixture review-second-job 2
  must "FAIL: claude-code-review.yml: a claude-review job, and every job in the file, must skip draft and fork PRs and the claude[bot] and dependabot[bot] actors"
  must "FAIL: claude-code-review.yml: the claude-review job's 'Run Claude Code Review' step, and no other, must run anthropics/claude-code-action"
  fixture review-reusable 1
  must "FAIL: claude-code-review.yml: a claude-review job, and every job in the file, must skip draft and fork PRs and the claude[bot] and dependabot[bot] actors"
  fixture review-renamed 9
  must "FAIL: claude-code-review.yml: a claude-review job, and every job in the file, must skip draft and fork PRs and the claude[bot] and dependabot[bot] actors"
  must "FAIL: claude-code-review.yml: a 'CLAUDE.md for the review' step must copy"
  must "FAIL: claude-code-review.yml: a 'PR files for the review' step before the review"
  must "FAIL: claude-code-review.yml: a 'Review outcome' step right after the review"
  must "FAIL: claude-code-review.yml: the review step needs env CLAUDE_CODE_DISABLE_BACKGROUND_TASKS: '1'"
  must "FAIL: claude-code-review.yml: the review prompt must name the root AGENTS.md"
  must "FAIL: claude-code-review.yml: claude_args needs --setting-sources user"
  no_crash
  fixture review-empty 10
  no_crash
  fixture review-target 1
  must "FAIL: claude-code-review.yml: the workflow's only trigger must be pull_request"
  fixture claude-decoy 2
  must "FAIL: claude.yml: the job must run only when github.actor is the owner"
  must "FAIL: claude.yml: claude must be the file's only job"
  fixture claude-or 1
  must "FAIL: claude.yml: the job must run only when github.actor is the owner"
  fixture claude-template 1
  must "FAIL: claude.yml: the job must run only when github.actor is the owner"
  fixture claude-scalar 2
  must "FAIL: claude.yml: the job must run only when github.actor is the owner"
  must "FAIL: claude.yml: the claude job needs a checkout, each with persist-credentials: false"
  no_crash
  # A decoy holding the right steps also holds the right prompt and claude_args, so those fail too
  # (#189); a repeated key also leaves no background setting or pinned action.
  for spec in review-steps-decoy:6 review-steps-scalar:6 review-steps-linebreak:6 review-steps-duplicate:8 review-steps-duplicate-key:8; do
    fixture "${spec%:*}" "${spec#*:}"
    must "FAIL: claude-code-review.yml: a 'CLAUDE.md for the review' step must copy"
    must "FAIL: claude-code-review.yml: a 'PR files for the review' step before the review"
    must "FAIL: claude-code-review.yml: a 'Review outcome' step right after the review"
    must "FAIL: claude-code-review.yml: the review prompt must name the root AGENTS.md"
    must "FAIL: claude-code-review.yml: claude_args needs an --allowedTools list"
    no_crash
  done
  fixture review-steps-nested 1
  must "FAIL: claude-code-review.yml: a 'PR files for the review' step before the review"
  no_crash
  fixture review-steps-after 1
  must "FAIL: claude-code-review.yml: a 'Review outcome' step right after the review"
  no_crash
  fixture review-steps-id 1
  must "FAIL: claude-code-review.yml: a 'Review outcome' step right after the review (id: claude-review)"
  no_crash
  for dir in review-steps-between review-steps-cut; do
    fixture "$dir" 1
    must "FAIL: claude-code-review.yml: a 'CLAUDE.md for the review' step must copy"
    no_crash
  done
  fixture review-steps-key-after 3
  must "FAIL: claude-code-review.yml: a 'CLAUDE.md for the review' step must copy"
  must "FAIL: claude-code-review.yml: a 'PR files for the review' step before the review"
  must "FAIL: claude-code-review.yml: a 'Review outcome' step right after the review"
  # The step right after the review is named Review outcome, so its cat run fails the three runs too.
  fixture review-steps-repeated 5
  must "FAIL: claude-code-review.yml: a 'CLAUDE.md for the review' step must copy"
  must "FAIL: claude-code-review.yml: a 'Review outcome' step right after the review"
  must "FAIL: claude-code-review.yml: the 'Review outcome' step must print 'turns=N denials=N'"
  fixture review-steps-bare-dash 1
  must "FAIL: claude-code-review.yml: a 'Review outcome' step right after the review"
  fixture review-action-decoy 1
  must "FAIL: claude-code-review.yml: the claude-review job's 'Run Claude Code Review' step, and no other, must run anthropics/claude-code-action"
  fixture review-action-alias 1
  must "FAIL: claude-code-review.yml: the claude-review job's 'Run Claude Code Review' step, and no other, must run anthropics/claude-code-action"
  for dir in review-uses review-uses-base; do
    fixture "$dir" 1
    must "FAIL: claude-code-review.yml: the claude-review job's 'Run Claude Code Review' step, and no other, must run anthropics/claude-code-action"
  done
  fixture review-args-multiline 2
  must "FAIL: claude-code-review.yml: claude_args needs an --allowedTools list"
  must "FAIL: claude-code-review.yml: claude_args needs --setting-sources user"
  fixture review-args-nul 2
  must "FAIL: claude-code-review.yml: claude_args needs an --allowedTools list"
  must "FAIL: claude-code-review.yml: claude_args needs --setting-sources user"
  fixture review-with-decoy 3
  must "FAIL: claude-code-review.yml: the review prompt must name the root AGENTS.md"
  must "FAIL: claude-code-review.yml: claude_args needs an --allowedTools list"
  must "FAIL: claude-code-review.yml: claude_args needs --setting-sources user"
  ELSEWHERE="only claude.yml and claude-code-review.yml may run the Claude action or pass a job secrets"
  fixture action-elsewhere 1
  must "FAIL: other.yaml: $ELSEWHERE"
  fixture base-action-elsewhere 1
  must "FAIL: other.yml: $ELSEWHERE"
  fixture secrets-elsewhere 1
  must "FAIL: other.yml: $ELSEWHERE"
  fixture load-symbol 1
  must "FAIL: other.yml: could not be loaded to check for the Claude action (Psych::DisallowedClass)"
  no_crash
  # Some runners' libyaml rejects this nesting at parse time, others crash the load: either way other.yml fails (#251).
  fixture load-deep 1
  grep -qE "FAIL: (other\.yml is not valid YAML|the check for the Claude action in other workflows crashed:)" <<<"$out" ||
    fail "fixture $dir: expected 'other.yml is not valid YAML' or 'the check ... crashed:', got:"$'\n'"$out"
  # Linux's Psych raises on 0x_ and macOS's reads it as a string: either way other.yml fails.
  fixture load-integer 1
  must "FAIL: other.yml: "
  fixture load-syntax-yaml 1
  must "FAIL: other.yaml: could not be loaded to check for the Claude action (Psych::SyntaxError)"
  fixture claude-second-job 1
  must "FAIL: claude.yml: claude must be the file's only job"
  fixture claude-checkout-case 1
  must "FAIL: claude.yml: the claude job needs a checkout, each with persist-credentials: false"
  fixture claude-checkout-scalar 0
  no_crash
  fixture claude-turns 1
  must "FAIL: claude.yml: every step running the Claude action needs --max-turns N"
  for dir in claude-turns-comment claude-turns-midword claude-turns-quote claude-turns-folded claude-turns-expression claude-turns-expression-after claude-turns-leading-comment claude-turns-trailing claude-turns-twice claude-turns-no-with claude-turns-zero; do
    fixture "$dir" 1
    must "FAIL: claude.yml: every step running the Claude action needs --max-turns N"
    no_crash
  done
  for spec in claude-timeout:claude.yml:claude review-timeout:claude-code-review.yml:claude-review; do
    IFS=: read -r dir file job <<<"$spec"
    fixture "$dir" 1
    must "FAIL: $file: the $job job needs a timeout-minutes below GitHub's 360-minute default"
    no_crash
  done
  fixture claude-credentials 1
  must "FAIL: claude.yml: the claude job needs a checkout, each with persist-credentials: false"
  fixture claude-no-checkout 1
  must "FAIL: claude.yml: the claude job needs a checkout, each with persist-credentials: false"
  fixture review-tools 2
  must "FAIL: claude-code-review.yml: --allowedTools grants Read beyond the inline-comment tool"
  must "FAIL: claude-code-review.yml: --allowedTools grants Edit beyond the inline-comment tool"
  fixture review-gh-jq 2
  must "FAIL: claude-code-review.yml: --disallowedTools must deny Bash(gh pr view:*)"
  must "FAIL: claude-code-review.yml: --disallowedTools must deny Bash(gh search:*)"
  fixture review-pr-files 1
  must "FAIL: claude-code-review.yml: a 'PR files for the review' step before the review"
  fixture review-args 2
  must "FAIL: claude-code-review.yml: claude_args needs an --allowedTools list"
  must "FAIL: claude-code-review.yml: claude_args needs --setting-sources user"
  fixture review-turns 1
  must "FAIL: claude-code-review.yml: claude_args needs --max-turns N right before --allowedTools"
  fixture review-settings 1
  must "FAIL: claude-code-review.yml: claude_args needs --setting-sources user"
  for dir in review-concurrency review-concurrency-keep review-concurrency-sha review-concurrency-string review-concurrency-workflow; do
    fixture "$dir" 1
    must "FAIL: claude-code-review.yml: the claude-review job needs the concurrency group claude-review-"
    no_crash
  done
  fixture review-settings-list 2
  must "FAIL: claude-code-review.yml: claude_args needs --setting-sources user"
  must "FAIL: claude-code-review.yml: claude_args needs an --allowedTools list"
  fixture review-copy 1
  must "FAIL: claude-code-review.yml: a 'CLAUDE.md for the review' step must copy"
  fixture review-copy-command 1
  must "FAIL: claude-code-review.yml: a 'CLAUDE.md for the review' step must copy"
  fixture review-prompt 1
  must "FAIL: claude-code-review.yml: the review prompt must name the root AGENTS.md"
  fixture review-outcome 1
  must "FAIL: claude-code-review.yml: a 'Review outcome' step right after the review"
  fixture review-denials 4
  must "FAIL: claude-code-review.yml: a 'Review outcome' step right after the review"
  must "FAIL: claude-code-review.yml: the 'Review outcome' step must print 'turns=N denials=N'"
  must "FAIL: claude-code-review.yml: the 'Review outcome' step must print no denied= line"
  must "FAIL: claude-code-review.yml: the 'Review outcome' step must print a failed run's error text"
  fixture review-denied-tools 2
  must "FAIL: claude-code-review.yml: a 'Review outcome' step right after the review"
  must "FAIL: claude-code-review.yml: the 'Review outcome' step must print 'turns=N denials=N', each denied tool"
  fixture review-background 1
  must "FAIL: claude-code-review.yml: the review step needs env CLAUDE_CODE_DISABLE_BACKGROUND_TASKS: '1'"
  fixture review-background-alias 0
  fixture review-background-with 1
  must "FAIL: claude-code-review.yml: the review step needs env CLAUDE_CODE_DISABLE_BACKGROUND_TASKS: '1'"
  fixture yaml 1
  must "FAIL: unquoted.yml is not valid YAML"
  # A checkout path with sed or glob metacharacters (| [ * \) still prints repo-relative paths, from
  # each check that prints file paths.
  odd="$tmp/a|b[*\\c"
  rel="scripts/tests/fixtures/ci-workflows/odd"
  mkdir -p "$odd/$rel"
  cp "$0" "$odd/scripts/tests/"
  cp "$FIXTURES/pinning/unpinned.yml" "$FIXTURES/xargs/producer.yml" "$FIXTURES/xargs/split-line.yml" "$FIXTURES/action-elsewhere/other.yaml" "$odd/$rel/"
  dir="odd (checkout at $odd)"
  out="$("$odd/scripts/tests/test-ci-workflows.sh" "$odd/$rel" 2>&1)"
  must "comment: $rel/unpinned.yml:6:"
  must "xargs -0): $rel/producer.yml:6:"
  must "NUL-separated list: $rel/split-line.yml:8:"
  must "FAIL: other.yaml: only claude.yml"
fi

[ "$failures" -eq 0 ] || { printf '%s check(s) failed\n' "$failures"; exit 1; }
