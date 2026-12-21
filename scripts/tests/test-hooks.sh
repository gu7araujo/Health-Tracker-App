#!/usr/bin/env bash
# Tests for .githooks/pre-commit and .githooks/pre-push, run against throwaway
# git repos. Set TEST_TMPDIR to choose where they are created.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
FIXTURES="$ROOT/scripts/tests/fixtures/hooks"
WORK="$(mktemp -d "${TEST_TMPDIR:-${TMPDIR:-/tmp}}/test-hooks.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
# CLAUDECODE too: run from a Claude Code session, the hook would refuse the QUALITY_CMD seam below.
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE SKIP_QUALITY QUALITY_CMD CLAUDECODE

# A repo with one commit on main (made before the hooks were enabled),
# the hooks and the tools-path helper they source copied in, and a bare "origin" remote.
new_repo() {
  local dir="$WORK/$1"
  git init -q -b main "$dir"
  cd "$dir" || exit 1
  git config user.name "Hook Test"
  git config user.email "hooks@example.com"
  git config commit.gpgsign false
  cp -R "$ROOT/.githooks" .githooks
  mkdir -p scripts/lib && cp "$ROOT/scripts/lib/tools-path.sh" scripts/lib/
  git add .githooks scripts
  git commit -q --allow-empty -m init
  git config core.hooksPath .githooks
  git init -q --bare "$WORK/$1.git"
  git remote add origin "$WORK/$1.git"
}

# An executable script at $1 that touches $2 and exits with $3.
stub() {
  printf '#!/usr/bin/env bash\ntouch "%s"\nexit %s\n' "$2" "$3" > "$1"
  chmod +x "$1"
}

# Puts a uname first on PATH that reports the kernel name $1, so a test picks the host the hook sees.
fake_uname() {
  mkdir -p "$WORK/bin-$1"
  printf '#!/usr/bin/env bash\necho %s\n' "$1" > "$WORK/bin-$1/uname"
  chmod +x "$WORK/bin-$1/uname"
  PATH="$WORK/bin-$1:$PATH"
}

test_commit_on_main_is_refused() {
  new_repo main-commit
  echo hi > notes.txt && git add notes.txt
  local out
  if out="$(git commit -m msg 2>&1)"; then echo "commit on main succeeded"; return 1; fi
  [[ "$out" == *"branch first: git switch -c <type>/<name>"* ]] || { echo "missing message: $out"; return 1; }
}

test_commit_formats_staged_swift_and_restages_it() {
  new_repo format
  git switch -q -c feat/format
  mkdir Sources && cp "$FIXTURES/Unformatted.swift.fixture" Sources/Greeter.swift
  git add Sources/Greeter.swift
  git commit -q -m add || { echo "commit failed"; return 1; }
  diff <(git show HEAD:Sources/Greeter.swift) "$FIXTURES/Formatted.swift.fixture" || return 1
  [ -z "$(git status --porcelain)" ] || { echo "dirty tree: $(git status --porcelain)"; return 1; }
}

test_commit_with_partially_staged_swift_is_refused() {
  new_repo partial
  git switch -q -c feat/partial
  cp "$FIXTURES/Formatted.swift.fixture" Greeter.swift && git add Greeter.swift
  echo "// unstaged edit" >> Greeter.swift
  local out
  if out="$(git commit -m add 2>&1)"; then echo "commit succeeded and swallowed unstaged hunks"; return 1; fi
  [[ "$out" == *"unstaged changes"* ]] || { echo "missing message: $out"; return 1; }
  [ "$(git diff --name-only)" = "Greeter.swift" ] || { echo "unstaged edit was staged"; return 1; }
}

test_commit_with_lint_violation_is_refused() {
  new_repo lint
  git switch -q -c feat/lint
  cp "$FIXTURES/LintViolation.swift.fixture" Caster.swift && git add Caster.swift
  local out
  if out="$(git commit -m add 2>&1)"; then echo "commit succeeded"; return 1; fi
  [[ "$out" == *force_cast* ]] || { echo "violation not reported: $out"; return 1; }
}

test_commit_without_swift_files_skips_the_tools() {
  new_repo no-swift
  git switch -q -c feat/docs
  mkdir bin
  stub bin/swiftformat "$WORK/tool-ran" 1
  stub bin/swiftlint "$WORK/tool-ran" 1
  echo hi > notes.txt && git add notes.txt
  PATH="$PWD/bin:$PATH" git commit -q -m docs || { echo "commit failed"; return 1; }
  [ ! -e "$WORK/tool-ran" ] || { echo "swiftformat/swiftlint ran"; return 1; }
}

test_commit_runs_the_pinned_tools_in_build_tools_bin_before_path() {
  new_repo pinned
  git switch -q -c feat/pinned
  mkdir -p bin build/tools/bin
  stub bin/swiftformat "$WORK/path-tool-ran" 1
  stub bin/swiftlint "$WORK/path-tool-ran" 1
  stub build/tools/bin/swiftformat "$WORK/pinned-swiftformat-ran" 0
  stub build/tools/bin/swiftlint "$WORK/pinned-swiftlint-ran" 0
  cp "$FIXTURES/Formatted.swift.fixture" Greeter.swift && git add Greeter.swift
  PATH="$PWD/bin:$PATH" git commit -q -m add || { echo "commit failed"; return 1; }
  [ ! -e "$WORK/path-tool-ran" ] || { echo "swiftformat/swiftlint from PATH ran"; return 1; }
  [ -e "$WORK/pinned-swiftformat-ran" ] || { echo "build/tools/bin/swiftformat not run"; return 1; }
  [ -e "$WORK/pinned-swiftlint-ran" ] || { echo "build/tools/bin/swiftlint not run"; return 1; }
}

test_commit_with_staged_swift_deletion_succeeds() {
  new_repo deletion
  git switch -q -c feat/delete
  cp "$FIXTURES/Formatted.swift.fixture" Greeter.swift && git add Greeter.swift
  git commit -q -m add || { echo "first commit failed"; return 1; }
  git rm -q Greeter.swift
  git commit -q -m delete || { echo "deletion commit failed"; return 1; }
}

test_commit_formats_a_renamed_and_edited_swift_file() {
  new_repo swift-rename
  git switch -q -c feat/rename
  cp "$FIXTURES/Formatted.swift.fixture" Greeter.swift && git add Greeter.swift
  git commit -q -m add || { echo "first commit failed"; return 1; }
  git mv Greeter.swift Welcomer.swift
  printf 'let   spaced=1\n' >> Welcomer.swift && git add Welcomer.swift
  [[ "$(git diff --cached --name-status)" == R* ]] || { echo "not staged as a rename: $(git diff --cached --name-status)"; return 1; }
  git commit -q -m rename || { echo "rename commit failed"; return 1; }
  [[ "$(git show HEAD:Welcomer.swift)" == *"let spaced = 1"* ]] ||
    { echo "renamed file not formatted: $(git show HEAD:Welcomer.swift)"; return 1; }
}

test_commit_runs_doctor_but_only_warns() {
  new_repo doctor
  git switch -q -c feat/doctor
  stub scripts/doctor "$WORK/doctor-ran" 1
  cp "$FIXTURES/Formatted.swift.fixture" Greeter.swift && git add Greeter.swift
  git commit -q -m add || { echo "commit failed"; return 1; }
  [ -e "$WORK/doctor-ran" ] || { echo "doctor not run"; return 1; }
}

test_commit_works_from_a_linked_worktree() {
  new_repo wt-main
  git worktree add -q -b feat/wt "$WORK/wt"
  cd "$WORK/wt" || return 1
  mkdir Sources && cp "$FIXTURES/Unformatted.swift.fixture" Sources/Greeter.swift
  git add Sources/Greeter.swift
  (cd Sources && git commit -q -m add) || { echo "commit failed"; return 1; }
  diff <(git show HEAD:Sources/Greeter.swift) "$FIXTURES/Formatted.swift.fixture" || return 1
}

test_push_to_main_is_refused() {
  new_repo push-main
  local out
  if out="$(QUALITY_CMD=true git push -q origin main 2>&1)"; then echo "push main succeeded"; return 1; fi
  [[ "$out" == *"refusing to push to main"* ]] || { echo "missing message: $out"; return 1; }
  git switch -q -c feat/sneaky
  if QUALITY_CMD=true git push -q origin feat/sneaky:main 2>/dev/null; then echo "push to main via refspec succeeded"; return 1; fi
  [ -z "$(git ls-remote origin refs/heads/main)" ] || { echo "main reached the remote"; return 1; }
}

test_deleting_main_is_refused() {
  new_repo delete-main
  git push -q --no-verify origin main || { echo "setup push failed"; return 1; }
  local out
  if out="$(QUALITY_CMD=true git push origin --delete main 2>&1)"; then echo "delete of main succeeded"; return 1; fi
  [[ "$out" == *"refusing to push to main"* ]] || { echo "missing message: $out"; return 1; }
  [ -n "$(git ls-remote origin refs/heads/main)" ] || { echo "main was deleted on the remote"; return 1; }
}

test_push_to_feature_runs_the_quality_command() {
  new_repo push-ok
  git switch -q -c feat/ok
  stub "$WORK/quality" "$WORK/quality-ran" 0
  QUALITY_CMD="$WORK/quality" git push -q origin feat/ok || { echo "push failed"; return 1; }
  [ -e "$WORK/quality-ran" ] || { echo "quality not run"; return 1; }
  [ -n "$(git ls-remote origin refs/heads/feat/ok)" ] || { echo "branch not pushed"; return 1; }
}

test_push_is_blocked_by_a_failing_quality_command() {
  new_repo push-red
  git switch -q -c feat/red
  stub "$WORK/quality" "$WORK/quality-ran" 1
  if QUALITY_CMD="$WORK/quality" git push -q origin feat/red 2>/dev/null; then echo "push succeeded"; return 1; fi
  [ -e "$WORK/quality-ran" ] || { echo "quality not run"; return 1; }
  [ -z "$(git ls-remote origin refs/heads/feat/red)" ] || { echo "branch reached the remote"; return 1; }
}

test_push_defaults_to_scripts_quality_fast_from_repo_root() {
  new_repo push-default
  fake_uname Darwin
  git switch -q -c feat/default
  mkdir -p scripts sub
  printf '#!/usr/bin/env bash\necho "$*" > "%s"\n' "$WORK/quality-args" > scripts/quality
  chmod +x scripts/quality
  (cd sub && git push -q origin feat/default) || { echo "push failed"; return 1; }
  [ "$(cat "$WORK/quality-args" 2>/dev/null)" = "--fast" ] || { echo "scripts/quality --fast not run"; return 1; }
}

test_push_off_macos_skips_the_default_gate_and_points_at_ci() {
  new_repo push-linux
  git switch -q -c feat/linux
  fake_uname Linux
  mkdir -p scripts
  stub scripts/quality "$WORK/quality-ran" 1
  local out
  out="$(git push -q origin feat/linux 2>&1)" || { echo "push failed: $out"; return 1; }
  [ ! -e "$WORK/quality-ran" ] || { echo "scripts/quality ran on Linux"; return 1; }
  [[ "$out" == *"Linux"*"skipping the quality gate"*"CLOUD.md"* ]] || { echo "missing warning: $out"; return 1; }
  [ -n "$(git ls-remote origin refs/heads/feat/linux)" ] || { echo "branch not pushed"; return 1; }
}

test_push_off_macos_of_a_branch_other_than_head_skips_the_gate() {
  new_repo push-linux-other
  git switch -q -c feat/b
  git commit -q --allow-empty -m "b only"
  git switch -q -c feat/a main
  fake_uname Linux
  local out
  out="$(git push -q origin feat/b 2>&1)" || { echo "push failed: $out"; return 1; }
  [[ "$out" == *"skipping the quality gate"* ]] || { echo "missing warning: $out"; return 1; }
  [ -n "$(git ls-remote origin refs/heads/feat/b)" ] || { echo "feat/b not pushed"; return 1; }
}

test_push_off_macos_still_runs_an_explicit_quality_command() {
  new_repo push-linux-cmd
  git switch -q -c feat/linux-cmd
  fake_uname Linux
  stub "$WORK/quality" "$WORK/quality-ran" 1
  if QUALITY_CMD="$WORK/quality" git push -q origin feat/linux-cmd 2>/dev/null; then echo "push succeeded"; return 1; fi
  [ -e "$WORK/quality-ran" ] || { echo "QUALITY_CMD not run on Linux"; return 1; }
}

test_push_that_only_deletes_a_branch_skips_the_quality_command() {
  new_repo push-delete
  git switch -q -c feat/x
  QUALITY_CMD=true git push -q origin feat/x || { echo "setup push failed"; return 1; }
  stub "$WORK/quality" "$WORK/quality-ran" 0
  mkdir -p scripts/fitness && stub scripts/fitness/persisted-shape-guard.sh "$WORK/guard-ran" 0
  QUALITY_CMD="$WORK/quality" git push -q origin --delete feat/x || { echo "delete push failed"; return 1; }
  [ ! -e "$WORK/quality-ran" ] || { echo "quality ran on a delete-only push"; return 1; }
  [ ! -e "$WORK/guard-ran" ] || { echo "persisted-shape guard ran on a delete-only push"; return 1; }
  [ -z "$(git ls-remote origin refs/heads/feat/x)" ] || { echo "branch not deleted"; return 1; }
}

test_push_with_nothing_to_update_skips_the_quality_command() {
  new_repo push-uptodate
  git switch -q -c feat/same
  QUALITY_CMD=true git push -q origin feat/same || { echo "setup push failed"; return 1; }
  stub "$WORK/quality" "$WORK/quality-ran" 0
  mkdir -p scripts/fitness && stub scripts/fitness/persisted-shape-guard.sh "$WORK/guard-ran" 0
  QUALITY_CMD="$WORK/quality" git push -q origin feat/same 2>/dev/null || { echo "up-to-date push failed"; return 1; }
  [ ! -e "$WORK/quality-ran" ] || { echo "quality ran on a push with nothing to update"; return 1; }
  [ ! -e "$WORK/guard-ran" ] || { echo "persisted-shape guard ran on a push with nothing to update"; return 1; }
}

test_push_of_a_branch_other_than_head_is_refused() {
  new_repo push-other
  git switch -q -c feat/b
  git commit -q --allow-empty -m "b only"
  git switch -q -c feat/a main
  stub "$WORK/quality" "$WORK/quality-ran" 0
  local out
  if out="$(QUALITY_CMD="$WORK/quality" git push origin feat/b 2>&1)"; then echo "push of feat/b from feat/a succeeded"; return 1; fi
  [[ "$out" == *"check it out first"*"SKIP_QUALITY=1"* ]] || { echo "missing message: $out"; return 1; }
  [ ! -e "$WORK/quality-ran" ] || { echo "quality ran on the checked-out tree"; return 1; }
  [ -z "$(git ls-remote origin refs/heads/feat/b)" ] || { echo "feat/b reached the remote"; return 1; }
}

# The agent can't take the SKIP_QUALITY half of that advice, so its session isn't given it.
test_push_of_a_branch_other_than_head_in_an_agent_session_suggests_only_checking_it_out() {
  new_repo push-other-agent
  fake_uname Darwin
  git switch -q -c feat/b
  git commit -q --allow-empty -m "b only"
  git switch -q -c feat/a main
  local out
  if out="$(CLAUDECODE=1 git push origin feat/b 2>&1)"; then echo "push of feat/b from feat/a succeeded"; return 1; fi
  [[ "$out" == *"check it out first."* ]] || { echo "missing message: $out"; return 1; }
  [[ "$out" != *SKIP_QUALITY* ]] || { echo "agent told to use SKIP_QUALITY: $out"; return 1; }
}

test_push_of_an_annotated_tag_on_head_runs_the_quality_command() {
  new_repo push-tag
  git switch -q -c feat/tag
  git tag -a v1 -m v1
  stub "$WORK/quality" "$WORK/quality-ran" 0
  local out
  out="$(QUALITY_CMD="$WORK/quality" git push origin v1 2>&1)" || { echo "tag push failed: $out"; return 1; }
  [ -e "$WORK/quality-ran" ] || { echo "quality not run"; return 1; }
}

test_skip_quality_pushes_a_branch_other_than_head() {
  new_repo push-other-skip
  git switch -q -c feat/b
  git commit -q --allow-empty -m "b only"
  git switch -q -c feat/a main
  SKIP_QUALITY=1 git push -q origin feat/b 2>/dev/null || { echo "SKIP_QUALITY push of feat/b failed"; return 1; }
  [ -n "$(git ls-remote origin refs/heads/feat/b)" ] || { echo "feat/b not pushed"; return 1; }
}

test_push_with_a_spaced_zero_source_still_runs_the_quality_command() {
  new_repo push-spaced
  git switch -q -c feat/spaced
  git commit -q --allow-empty -m "fix 0 bug"
  stub "$WORK/quality" "$WORK/quality-ran" 1
  if QUALITY_CMD="$WORK/quality" git push -q origin 'HEAD^{/fix 0 bug}:refs/heads/feat/sneak' 2>/dev/null; then
    echo "push succeeded"; return 1
  fi
  [ -e "$WORK/quality-ran" ] || { echo "quality not run for a source with a space"; return 1; }
}

test_push_to_main_from_a_spaced_source_is_refused() {
  new_repo push-main-spaced
  git switch -q -c feat/spaced
  git commit -q --allow-empty -m "init commit"
  local out
  if out="$(QUALITY_CMD=true git push origin 'HEAD^{/init commit}:refs/heads/main' 2>&1)"; then
    echo "push to main succeeded"; return 1
  fi
  [[ "$out" == *"refusing to push to main"* ]] || { echo "missing message: $out"; return 1; }
}

test_push_that_deletes_one_branch_and_updates_another_runs_the_quality_command() {
  new_repo push-delete-mixed
  git switch -q -c feat/old
  QUALITY_CMD=true git push -q origin feat/old || { echo "setup push failed"; return 1; }
  git switch -q -c feat/new
  stub "$WORK/quality" "$WORK/quality-ran" 0
  QUALITY_CMD="$WORK/quality" git push -q origin :feat/old feat/new || { echo "mixed push failed"; return 1; }
  [ -e "$WORK/quality-ran" ] || { echo "quality not run on a push that updates a branch"; return 1; }
}

test_skip_quality_skips_the_gate_with_a_warning() {
  new_repo push-skip
  git switch -q -c feat/skip
  stub "$WORK/quality" "$WORK/quality-ran" 1
  local out
  out="$(SKIP_QUALITY=1 QUALITY_CMD="$WORK/quality" git push -q origin feat/skip 2>&1)" || { echo "push failed: $out"; return 1; }
  [ ! -e "$WORK/quality-ran" ] || { echo "quality ran"; return 1; }
  [[ "$out" == *"SKIP_QUALITY"*"CI re-runs the gate only on an open PR"*"not on docs-only changes"* ]] ||
    { echo "missing warning: $out"; return 1; }
  [[ "$out" != *"until CI exists"* ]] || { echo "warning says CI does not exist: $out"; return 1; }
}

# A Claude Code session (CLAUDECODE=1) may neither skip the gate nor swap in another command.
test_agent_session_push_refuses_skip_quality_and_quality_cmd() {
  new_repo push-agent
  git switch -q -c feat/agent
  stub "$WORK/quality" "$WORK/quality-ran" 0
  local out env
  for env in SKIP_QUALITY=1 QUALITY_CMD=true "QUALITY_CMD=$WORK/quality"; do
    if out="$(env CLAUDECODE=1 "$env" git push -q origin feat/agent 2>&1)"; then
      echo "agent push with $env succeeded"; return 1
    fi
    [[ "$out" == *"refusing ${env%%=*} in a Claude Code session"* ]] || { echo "missing message for $env: $out"; return 1; }
  done
  [ ! -e "$WORK/quality-ran" ] || { echo "QUALITY_CMD ran in an agent session"; return 1; }
  [ -z "$(git ls-remote origin refs/heads/feat/agent)" ] || { echo "branch reached the remote"; return 1; }
}

# A cloud agent (Linux, no Xcode) pushes with neither variable set: the gate is skipped with the CI pointer, not refused.
test_agent_session_push_from_linux_skips_the_gate_and_pushes() {
  new_repo push-agent-linux
  fake_uname Linux
  git switch -q -c feat/cloud
  local out
  out="$(CLAUDECODE=1 git push -q origin feat/cloud 2>&1)" || { echo "agent push from Linux failed: $out"; return 1; }
  [[ "$out" == *"Linux has no Xcode"*"dispatch CI on this branch"* ]] || { echo "missing CI pointer: $out"; return 1; }
  [ -n "$(git ls-remote origin refs/heads/feat/cloud)" ] || { echo "branch not pushed"; return 1; }
}

test_commit_with_staged_strings_runs_fitness_and_is_refused_on_violations() {
  new_repo fitness-red
  git switch -q -c feat/strings
  mkdir -p scripts/fitness
  printf '#!/usr/bin/env bash\ntouch "%s"\necho "localization-parity: missing key"\necho "1 violation(s)"\nexit 1\n' \
    "$WORK/fitness-ran" > scripts/fitness/run
  chmod +x scripts/fitness/run
  mkdir en.lproj && echo '"k" = "v";' > en.lproj/Localizable.strings && git add en.lproj
  local out
  if out="$(git commit -m strings 2>&1)"; then echo "commit succeeded despite fitness violations"; return 1; fi
  [ -e "$WORK/fitness-ran" ] || { echo "fitness not run"; return 1; }
  [[ "$out" == *"localization-parity: missing key"*"fitness"* ]] || { echo "violations not reported: $out"; return 1; }
}

test_commit_with_staged_swift_runs_fitness() {
  new_repo fitness-green
  git switch -q -c feat/fitness
  mkdir -p scripts/fitness && stub scripts/fitness/run "$WORK/fitness-ran" 0
  cp "$FIXTURES/Formatted.swift.fixture" Greeter.swift && git add Greeter.swift
  git commit -q -m add || { echo "commit failed"; return 1; }
  [ -e "$WORK/fitness-ran" ] || { echo "fitness not run"; return 1; }
}

test_commit_without_swift_or_strings_skips_fitness() {
  new_repo fitness-skip
  git switch -q -c feat/docs
  mkdir -p scripts/fitness && stub scripts/fitness/run "$WORK/fitness-ran" 1
  echo hi > notes.txt && git add notes.txt
  git commit -q -m docs || { echo "commit failed"; return 1; }
  [ ! -e "$WORK/fitness-ran" ] || { echo "fitness ran"; return 1; }
}

# A bash script at $1 that echoes an unassigned variable (ShellCheck SC2154). Written inline: a
# fixture with a shebang under scripts/ would be linted, and fail, in CI's ShellCheck step.
write_unassigned_variable_script() {
  printf '#!/usr/bin/env bash\necho "$%s"\n' never_assigned > "$1"
}

test_commit_with_shellcheck_violation_is_refused() {
  new_repo shellcheck-red
  git switch -q -c feat/shellcheck
  write_unassigned_variable_script scripts/broken.sh && git add scripts/broken.sh
  local out
  if out="$(git commit -m add 2>&1)"; then echo "commit succeeded"; return 1; fi
  [[ "$out" == *SC2154*"pre-commit: shellcheck failed"* ]] || { echo "violation not reported: $out"; return 1; }
}

test_commit_with_clean_shell_script_succeeds() {
  new_repo shellcheck-green
  git switch -q -c feat/shellcheck
  printf '#!/usr/bin/env bash\necho "hello"\n' > scripts/clean.sh && git add scripts/clean.sh
  local out
  out="$(git commit -m add 2>&1)" || { echo "commit failed: $out"; return 1; }
}

test_commit_lints_the_staged_shell_script_not_its_unstaged_fix() {
  new_repo shellcheck-staged
  git switch -q -c feat/shellcheck
  write_unassigned_variable_script scripts/broken.sh && git add scripts/broken.sh
  printf '#!/usr/bin/env bash\necho "fixed"\n' > scripts/broken.sh
  local out
  if out="$(git commit -m add 2>&1)"; then echo "commit succeeded on its unstaged fix"; return 1; fi
  [[ "$out" == *SC2154* ]] || { echo "violation not reported: $out"; return 1; }
}

test_commit_lints_a_renamed_and_edited_shell_script() {
  new_repo shellcheck-rename
  git switch -q -c feat/rename
  printf '#!/usr/bin/env bash\necho "hello"\necho "there"\necho "from a script long enough to stay a rename"\n' > scripts/a.sh
  git add scripts/a.sh && git commit -q -m add || { echo "first commit failed"; return 1; }
  git mv scripts/a.sh scripts/b.sh
  printf 'echo "$%s"\n' never_assigned >> scripts/b.sh && git add scripts/b.sh
  local out
  if out="$(git commit -m rename 2>&1)"; then echo "commit succeeded with a renamed script's finding"; return 1; fi
  [[ "$out" == *SC2154* ]] || { echo "violation not reported: $out"; return 1; }
}

test_commit_with_color_always_still_lints_a_clean_script() {
  new_repo shellcheck-color
  git switch -q -c feat/color
  git config color.ui always
  printf '#!/usr/bin/env bash\necho "hello"\n' > scripts/clean.sh && git add scripts/clean.sh
  local out
  out="$(git commit -m add 2>&1)" || { echo "commit failed: $out"; return 1; }
}

# CI has no ~/.shellcheckrc or SHELLCHECK_OPTS, so a personal one must not hide a finding.
test_commit_ignores_personal_shellcheck_config() {
  new_repo shellcheck-rc
  git switch -q -c feat/rc
  mkdir -p "$WORK/home" && echo 'disable=SC2154' > "$WORK/home/.shellcheckrc"
  write_unassigned_variable_script scripts/broken.sh && git add scripts/broken.sh
  local out
  if out="$(HOME="$WORK/home" SHELLCHECK_OPTS='--exclude=SC2154' git commit -m add 2>&1)"; then
    echo "commit succeeded with SC2154 disabled by personal config"; return 1
  fi
  [[ "$out" == *SC2154* ]] || { echo "violation not reported: $out"; return 1; }
}

test_commit_with_a_shell_script_but_no_shellcheck_is_refused() {
  if [ -x /usr/bin/shellcheck ] || [ -x /bin/shellcheck ]; then return 0; fi
  new_repo shellcheck-missing
  git switch -q -c feat/missing
  printf '#!/usr/bin/env bash\necho "hello"\n' > scripts/clean.sh && git add scripts/clean.sh
  local out
  if out="$(PATH="/usr/bin:/bin" git commit -m add 2>&1)"; then echo "commit succeeded without shellcheck"; return 1; fi
  [[ "$out" == *"shellcheck not installed; run scripts/bootstrap"* ]] || { echo "missing message: $out"; return 1; }
}

test_commit_skips_a_shell_script_outside_the_linted_dirs() {
  new_repo shellcheck-outside
  git switch -q -c feat/outside
  mkdir bin tools && stub bin/shellcheck "$WORK/shellcheck-ran" 1
  write_unassigned_variable_script tools/broken.sh && git add tools/broken.sh
  PATH="$PWD/bin:$PATH" git commit -q -m outside || { echo "commit failed"; return 1; }
  [ ! -e "$WORK/shellcheck-ran" ] || { echo "shellcheck ran outside scripts, .githooks and .claude/hooks"; return 1; }
}

test_commit_without_shell_scripts_skips_shellcheck() {
  new_repo shellcheck-skip
  git switch -q -c feat/docs
  mkdir bin && stub bin/shellcheck "$WORK/shellcheck-ran" 1
  echo hi > notes.txt && git add notes.txt
  PATH="$PWD/bin:$PATH" git commit -q -m docs || { echo "commit failed"; return 1; }
  [ ! -e "$WORK/shellcheck-ran" ] || { echo "shellcheck ran"; return 1; }
}

test_commit_skips_a_staged_non_shell_file_under_scripts() {
  new_repo shellcheck-env
  git switch -q -c feat/env
  mkdir bin && stub bin/shellcheck "$WORK/shellcheck-ran" 1
  echo 'TOOL_VERSION=1.0' > scripts/notes.env && git add scripts/notes.env
  PATH="$PWD/bin:$PATH" git commit -q -m env || { echo "commit failed"; return 1; }
  [ ! -e "$WORK/shellcheck-ran" ] || { echo "shellcheck ran on a non-shell file"; return 1; }
}

# The hook lints what CI's lint job lints: the same shebang regex, at the same severity.
test_pre_commit_shellcheck_regex_matches_ci() {
  local regex step
  regex="$(sed -n "s/^shell_shebang='\(.*\)'\$/\1/p" "$ROOT/.githooks/pre-commit")"
  [ -n "$regex" ] || { echo "no shell_shebang='...' line in .githooks/pre-commit"; return 1; }
  grep -qF -- "--severity=warning" "$ROOT/.githooks/pre-commit" || { echo "pre-commit does not run --severity=warning"; return 1; }
  step="$(awk '/- name: ShellCheck$/ { getline; print; exit }' "$ROOT/.github/workflows/ci.yml")"
  [[ "$step" == *"'$regex'"* ]] || { echo "CI's ShellCheck step does not use $regex: $step"; return 1; }
  [[ "$step" == *"--severity=warning"* ]] || { echo "CI's ShellCheck step is not --severity=warning: $step"; return 1; }
}

# The real scripts/fitness checks, AccessibilityID files and matching en/pt-BR Localizable.strings,
# committed on branch $2.
new_fitness_repo() {
  new_repo "$1"
  git switch -q -c "$2"
  mkdir -p scripts HealthTracker/Resources/en.lproj HealthTracker/Resources/pt-BR.lproj \
    HealthTracker/Presentation HealthTrackerUITests/Support
  cp -R "$ROOT/scripts/fitness" scripts/fitness
  cp "$ROOT/HealthTracker/Presentation/AccessibilityID.swift" HealthTracker/Presentation/
  cp "$ROOT/HealthTrackerUITests/Support/AccessibilityID.swift" HealthTrackerUITests/Support/
  # Keep only the exception entries for files this repo has, or every other entry reads as stale.
  local list entry path
  for list in scripts/fitness/*-exceptions.txt; do
    while IFS= read -r entry; do
      path="${entry%%[ :#]*}"
      if [ -n "$path" ] && [ -f "$path" ]; then printf '%s\n' "$entry"; fi
    done <"$ROOT/$list" >"$list"
  done
  echo '"a" = "A";' > HealthTracker/Resources/en.lproj/Localizable.strings
  echo '"a" = "A";' > HealthTracker/Resources/pt-BR.lproj/Localizable.strings
  git add scripts HealthTracker HealthTrackerUITests
  git commit -q --no-verify -m fitness
}

test_commit_checks_fitness_on_the_staged_source_not_its_unstaged_test() {
  new_fitness_repo "fitness staged source" feat/source
  mkdir -p HealthTracker/Domain/UseCases HealthTrackerTests/Domain/UseCases
  cp "$FIXTURES/Formatted.swift.fixture" HealthTracker/Domain/UseCases/X.swift
  cp "$FIXTURES/Formatted.swift.fixture" HealthTrackerTests/Domain/UseCases/XTests.swift
  git add HealthTracker/Domain/UseCases/X.swift
  local out
  if out="$(git commit -m source 2>&1)"; then echo "commit succeeded without its staged test"; return 1; fi
  [[ "$out" == *"test-mirror: HealthTracker/Domain/UseCases/X.swift"*"fitness checks failed"* ]] ||
    { echo "violation not reported: $out"; return 1; }
}

test_commit_ignores_an_intent_to_add_test() {
  new_fitness_repo "fitness intent to add" feat/ita
  mkdir -p HealthTracker/Domain/UseCases HealthTrackerTests/Domain/UseCases
  cp "$FIXTURES/Formatted.swift.fixture" HealthTracker/Domain/UseCases/Zed.swift
  cp "$FIXTURES/Formatted.swift.fixture" HealthTrackerTests/Domain/UseCases/ZedTests.swift
  git add HealthTracker/Domain/UseCases/Zed.swift
  git add -N HealthTrackerTests/Domain/UseCases/ZedTests.swift
  local out
  if out="$(git commit -m source 2>&1)"; then echo "commit succeeded with only an intent-to-add test"; return 1; fi
  [[ "$out" == *"test-mirror: HealthTracker/Domain/UseCases/Zed.swift"* ]] ||
    { echo "violation not reported: $out"; return 1; }
}

test_commit_checks_fitness_on_the_staged_strings_not_unstaged_ones() {
  new_fitness_repo "fitness staged strings" feat/strings
  echo '"b" = "B";' >> HealthTracker/Resources/en.lproj/Localizable.strings
  echo '"b" = "B";' >> HealthTracker/Resources/pt-BR.lproj/Localizable.strings
  git add HealthTracker/Resources/en.lproj
  local out
  if out="$(git commit -m strings 2>&1)"; then echo "commit succeeded without its staged pt-BR key"; return 1; fi
  [[ "$out" == *"pt-BR.lproj/Localizable.strings: missing key \"b\""*"fitness checks failed"* ]] ||
    { echo "violation not reported: $out"; return 1; }
}

test_commit_passes_fitness_when_both_sides_are_staged_from_a_linked_worktree() {
  new_fitness_repo "fitness staged both" feat/both-main
  git worktree add -q -b feat/both "$WORK/fitness wt"
  cd "$WORK/fitness wt" || return 1
  mkdir -p HealthTracker/Domain/UseCases HealthTrackerTests/Domain/UseCases
  cp "$FIXTURES/Formatted.swift.fixture" HealthTracker/Domain/UseCases/X.swift
  cp "$FIXTURES/Formatted.swift.fixture" HealthTrackerTests/Domain/UseCases/XTests.swift
  echo '"b" = "B";' >> HealthTracker/Resources/en.lproj/Localizable.strings
  echo '"b" = "B";' >> HealthTracker/Resources/pt-BR.lproj/Localizable.strings
  git add HealthTracker HealthTrackerTests
  git commit -q -m both || { echo "commit failed"; return 1; }
}

test_push_runs_the_persisted_shape_guard_against_origin_main_but_never_blocks() {
  new_repo push-guard
  git switch -q -c feat/guard
  mkdir -p scripts/fitness
  printf '#!/usr/bin/env bash\necho "$*" > "%s"\necho "persisted-shape-guard: X.swift: warning: w"\nexit 1\n' \
    "$WORK/guard-args" > scripts/fitness/persisted-shape-guard.sh
  chmod +x scripts/fitness/persisted-shape-guard.sh
  stub "$WORK/quality" "$WORK/quality-ran" 0
  local out
  out="$(QUALITY_CMD="$WORK/quality" git push -q origin feat/guard 2>&1)" || { echo "push failed: $out"; return 1; }
  [ "$(cat "$WORK/guard-args" 2>/dev/null)" = "origin/main" ] || { echo "guard not run against origin/main"; return 1; }
  [[ "$out" == *"warning: w"* ]] || { echo "guard warning not shown: $out"; return 1; }
  [ -e "$WORK/quality-ran" ] || { echo "quality not run after the guard"; return 1; }
}

test_push_without_origin_main_still_succeeds_with_the_real_guard() {
  new_repo push-no-main
  git switch -q -c feat/no-main
  mkdir -p scripts/fitness && cp "$ROOT/scripts/fitness/persisted-shape-guard.sh" scripts/fitness/
  local out
  out="$(QUALITY_CMD=true git push -q origin feat/no-main 2>&1)" || { echo "push failed: $out"; return 1; }
  [[ "$out" == *"persisted-shape-guard: note: base ref 'origin/main' not found; skipping"* ]] ||
    { echo "missing note: $out"; return 1; }
}

failures=0
for test in $(declare -F | awk '{ print $3 }' | grep '^test_'); do
  rm -f "$WORK"/*-ran "$WORK/quality-args" "$WORK/guard-args"
  if output="$("$test" 2>&1)"; then
    printf '✓ %s\n' "$test"
  else
    printf '✗ %s\n%s\n' "$test" "$output"
    failures=$((failures + 1))
  fi
done

if [ "$failures" -gt 0 ]; then
  printf '\n%d hook test(s) failed.\n' "$failures"
  exit 1
fi
printf '\nAll hook tests passed.\n'
