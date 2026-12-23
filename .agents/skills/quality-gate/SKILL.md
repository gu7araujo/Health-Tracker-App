---
name: quality-gate
description: Run HealthTracker's quality gate (scripts/quality), act on its result, and ship a PR. Use when checking whether a task is done, when a gate or CI check is red (format, lint, fitness, tests, unused code, coverage), when finding the least-covered files, when raising coverage thresholds or touching the lint baseline, or when pushing a branch or watching a PR's CI.
---

# Quality gate

`scripts/quality` runs every gate once and prints a table; exit 0 means all passed. Thresholds live in `scripts/quality-thresholds.env`, per-file floor exceptions in `scripts/coverage-exceptions.txt`, usage in `scripts/quality --help`. The per-file floor fails on a `stale exception` (a listed file now at or above `FILE_FLOOR`): delete that line from the exceptions file.

## 1. Run it

`scripts/bootstrap` (once per clone and per new worktree) installs the git hooks and the pinned tools (`scripts/tool-versions.env`) into `build/tools/bin`, and checks tool versions; the gate looks for its tools there first.

```bash
scripts/quality --fast   # iterate: format, lint, fitness, unit tests, unused code, Domain/Data unit line + region coverage (~2 min)
scripts/quality --full   # done: everything in --fast, plus UI and intents UI tests, app coverage, per-file floor (~8 min)
```

It tests on `--simulator <udid>` when given; otherwise it reuses or clones a simulator named `HT-<branch>`, so parallel worktrees stay isolated, and shuts that clone down when it exits unless it was already booted. `--full` also runs `HealthTrackerIntentsUITests`, which needs a runtime at least the iPhone simulator SDK's version (its `AppIntentsTesting` fails to load on an older one): on an older simulator it uses a second clone, `HT-<branch>-ios27` (re-cloned when its runtime falls below that), shut down the same way; with no iPhone on such a runtime the `Intents UI tests` row is `n/a` and the gate prints the fix, `xcodebuild -downloadPlatform iOS`. An exported `SIMULATOR_ID` is ignored on purpose. Delete both clones when the branch is done: `xcrun simctl delete "HT-<branch with / replaced by ->"` and `xcrun simctl delete "HT-<branch with / replaced by ->-ios27"`.

`--full` runs on one Mac take turns, whatever worktree they run in: a second one prints `Lock: waiting for <branch>` and starts when the first exits, so a waiting run is working (`scripts/quality --help` describes the lock). Stop a stuck or unwanted gate with `scripts/quality --stop` in its worktree, never `kill`: it ends the run and its `xcodebuild`, shuts down the simulators the run booted and releases the lock.

**In a cloud session** (a Linux container: no `xcrun`, Xcode MCP disconnected), run the gate on CI instead: [`CLOUD.md`](CLOUD.md), whose **Done when** replaces the one below.

**Done when:** `scripts/quality --full` exits 0; for a change touching only docs or agent config (the paths under `paths-ignore` in `.github/workflows/ci.yml`), when `scripts/quality --fast` exits 0. Paste the table it prints into the final report and PR. Before opening any other PR, run it as `CI=true scripts/quality --full`: only `CI=true` turns compiler warnings into errors, as CI does, so a warning that passes locally fails the PR's CI run. It also makes `scripts/doctor` exit 1 before any gate on a missing or mismatched pinned tool or Xcode: run `scripts/bootstrap` first and fix what its `doctor` reports.

## 2. Read the result

`build/quality.json` holds one entry per gate; list the red ones:

```bash
jq -r '.gates[] | select(.passed | not) | "\(.name): \(.value) (needs \(.comparator) \(.threshold))"' build/quality.json
```

A `null` value (`n/a` in the table) means the metric could not be measured: the build failed or a test bundle crashed. Under the table, the gate prints each failed test as `<row>: <Suite>/<test>(): <first failure message>`, and for an `n/a` test row its run's last `error:` line; read `build/xcodebuild.log` for the rest. A UI or intents bundle whose only failures are its test runner's own (a `System Failures` case such as `…-Runner encountered an error: Failed to establish communication with the test runner`) is run once more first, printed as `<row>: reran once after: <error>` (on CI also a warning annotation; a rerun that passed is still a flake to own, per rule 6), with the first attempt kept as `build/<UI|Intents>.attempt1.xcresult`; past 15 min of tests it is not rerun (`<row>: not rerun: …`), so a runner slow enough to be that late keeps its table. A bundle with a failing test case, or no result (a build failure), is never rerun as a whole; instead xcodebuild retries each failed UI or intents test case once (`-retry-tests-on-failure -test-iterations 2`, never unit tests). A case that passes on its retry counts as passed and is printed as `<row>: passed on retry: <Suite>/<test>(): <first failure message>`, on CI also as a warning annotation and under "Passed on retry" in the step summary: a flake to own, per rule 6. Each UI and intents test case has 180 s (`UI_TEST_ALLOWANCE` in `scripts/quality`): past it xcodebuild fails that case, without a retry, and moves on, so one hang shows as one failed test rather than eating the CI step (in the async intents tests a killed runner can stall xcodebuild's restart instead: `HealthTrackerIntentsUITests/AGENTS.md`). An xcodebuild that still goes silent (after an allowance stop it can print nothing until the CI step's timeout) is stopped after 300 s without output (`SILENCE_LIMIT`), and its bundle fails with `<row>: <Suite>/<test>(): hung: xcodebuild printed nothing for 300 s, so the gate stopped it`, naming the last test that started; it is not rerun, and the later bundles still run. A region row alone at `n/a` means the unit run left no `Coverage.profdata` or app binary at the section 4 paths, or `llvm-cov` failed.

A red `UI tests` or `Intents UI tests` row follows the flake policy in `HealthTrackerUITests/AGENTS.md` (rule 6).

The gate also prints details on stderr: format and lint violations with file and line, and `below floor: <path> <pct>%` for each file under the per-file floor.

## 3. Fix a red gate

Every gate turns green through code or tests:

- **Format**: run `swiftformat . --swift-version 6`.
- **Lint**: fix each reported violation (`swiftlint --fix` handles the autocorrectable ones). Every rule, its limits and its path scope live in the root `.swiftlint.yml`; test targets relax a few rules in their nested `.swiftlint.yml`.
  - A **custom rule** (`domain_no_ui_frameworks`, `presentation_no_data_layer`, ...) is an architecture rule: its message names the `AGENTS.md` rule it enforces. Read that rule and restructure the code to follow it.
  - A **metrics** violation (`closure_body_length`, `cyclomatic_complexity`, `function_body_length`, ...) means split the code: extract a SwiftUI subview, a helper, or a type.
  - `.swiftlint-baseline.json` freezes the pre-existing violations, matched by file, rule, line text and message, so editing a baselined closure or function can resurface its violation. Fix it then, and regenerate the baseline in the same commit, from the repo root (the `jq` keeps paths repo-relative):

    ```bash
    swiftlint lint --quiet --write-baseline .swiftlint-baseline.json
    tmp=$(mktemp) && jq --arg p "file://$PWD/" 'map(.violation.location.file |= ltrimstr($p))' .swiftlint-baseline.json > "$tmp" && mv "$tmp" .swiftlint-baseline.json
    ```
- **Fitness**: `scripts/fitness/run` prints each violation as `<check>: <file>[:<line>]: <message>`:
  - `localization-parity`, `missing key "k"` / `missing file`: add that key (or `.strings` file) to the named locale, translated. `"k" placeholders "…" differ from en.lproj "…"`: give the named locale's value the same format arguments as `en` (each listed as `%<argument number>$<type>`; order in the text may differ).
  - `test-mirror`, `no HealthTrackerTests/**/<Name>Tests.swift`: write that test file for the Domain/Data type. `... is not a unique name`: put the test at the mirrored path the message names. `stale exception`: delete that line from `scripts/fitness/test-mirror-exceptions.txt`.
  - `notification-center-isolation`, `"<declaration>" is not nonisolated in a file that calls UNUserNotificationCenter`: declare that type or extension `nonisolated` (`HealthTracker/Data/AGENTS.md`, Notifications).
  - `tests-assert`, `<test> asserts nothing`: assert what the test's caller would see (`tdd` skill, **Anti-patterns**). `stale exception`: delete that line from `scripts/fitness/tests-assert-exceptions.txt`. `can't find this test's function name or the end of its body`: check that test's braces; if they're right, the script needs a fix.
  - `compiler-silencers`, `<n> <silencer>, <m> allowed`: fix the code the new silencer hides (the diagnostic it silences says what). For a false positive with no code fix (Periphery's `@State` case, `Presentation/AGENTS.md`), propose raising the count to the user. `stale exception`: lower the count, or delete the line, in `scripts/fitness/compiler-silencers-exceptions.txt`.
  - `accessibility-ids`, `"<id>" not declared in HealthTracker/Presentation/AccessibilityID.swift`: make the UI tests' `AccessibilityID` match the app's (rename or remove the stale ID, or add the identifier to the app).
- **Unit tests / UI tests**: the failures are in `build/xcodebuild.log`; reproduce one with the Xcode MCP `RunSomeTests` on that test (the `cli-test` skill's single-test command once an MCP test call has errored).
- **Unused code**: Periphery (`.periphery.yml`, strict, no baseline) scans the index of the gate's own test build and fails on any unused declaration. It prints each finding on stderr as `<file>:<line>:<col>: warning: <finding>` (e.g. `Unused function 'name()'`, `Assign-only property`).
  - Delete the declaration, with any mock member or test that only exercises it. A protocol requirement goes from the protocol, its conformers and its mock together.
  - Used only through something Periphery cannot see (a generated `$binding` of an iOS 27 `@State` property, reflection): put `// periphery:ignore - <reason>` on the line above it and call it out (end of this section).
  - `n/a`: the scan failed (no index store, bad `.periphery.yml`) or `periphery` is missing; a failed scan prints its output above the table. Run `scripts/bootstrap`: it installs the pinned binary into `build/tools/bin`, where `scripts/quality` looks first.
  - Re-scan alone with `periphery scan --skip-build --index-store-path build/DerivedData/Index.noindex/DataStore` (`.periphery.yml` supplies the rest). It reads the index of the last gate run, so it misses edits made since; the next `scripts/quality` run rebuilds it.
- **Coverage**: add tests for the least-covered files (section 4) until the measured value clears the threshold. Deleting covered dead code (Unused code) can drop a Domain/Data ratchet below its threshold: answer with tests for the code that remains.

`persisted-shape-guard: ... warning: persisted shape changed` (pre-push, or a PR annotation) never fails a gate: add a migration (`HealthTracker/Data/AGENTS.md`, Data Migrations), or say in the PR why the change needs none.

Lowering a threshold, adding an entry to `scripts/coverage-exceptions.txt` or a `scripts/fitness/*-exceptions.txt` list, adding a silencer (`swiftlint:disable`, `// periphery:ignore` or another that `compiler-silencers.sh` counts), or regenerating the lint baseline to absorb a new violation is the user's call. When one is genuinely warranted, make it a separate, explicit line in the report and PR description with the reason.

## 4. Find the least-covered files

After any run, `build/Test.xcresult` holds the coverage (`--fast`: unit tests only; `--full`: unit + UI + intents UI):

```bash
xcrun xccov view --report --json build/Test.xcresult | jq -r '.targets[]
  | select(.name == "HealthTracker.app") | .files | sort_by(.lineCoverage) | .[:10][]
  | "\(.lineCoverage * 100 | floor)%\t\(.executableLines - .coveredLines) uncovered\t\(.path | sub(".*/HealthTracker/"; "HealthTracker/"))"'
```

Then list a file's uncovered lines (execution count `0`; `*` is not executable):

```bash
xcrun xccov view --archive --file "$PWD/<repo-relative path>" build/Test.xcresult | grep -E ': 0$'
```

A red **region** row (`Domain unit region coverage`, `Data unit region coverage`) means some region never ran. Regions are finer than lines: they also catch a path inside a line that line coverage counts as covered, such as the default of `?? 0` or one side of `&&` / `?:`. List them from the unit run's profile (a `--full` run replaces it with the UI run's, so read it after `--fast`):

```bash
profdata=$(ls build/DerivedData/Build/ProfileData/*/Coverage.profdata)
binary=build/DerivedData/Build/Products/Debug-iphonesimulator/HealthTracker.app/HealthTracker.debug.dylib
xcrun llvm-cov report -instr-profile "$profdata" "$binary" "$PWD/HealthTracker/Domain" "$PWD/HealthTracker/Data"
xcrun llvm-cov show -show-line-counts-or-regions -instr-profile "$profdata" "$binary" "$PWD/<repo-relative path>" | grep -B1 -E '\| +0\||\^0'
```

`report` gives each file's `Missed Regions`. In `show`, a line with count `0` never ran at all, and a `^0` marker under a run line points at the column of the region inside it that never ran. Write a unit test that takes each path. A region no input can reach (a `?? 0` behind an earlier check that already returned) is dead code; report it to the user instead of testing it.

The Domain/Data ratchets count only unit tests, so cover `HealthTracker/Domain/` and `HealthTracker/Data/` with unit tests; UI tests don't move them.

## 5. Ratchet the baseline

After raising Domain or Data unit line or region coverage, lock the gain in:

```bash
scripts/quality --fast --update-baseline
```

It raises `DOMAIN_UNIT_MIN` / `DATA_UNIT_MIN` and `DOMAIN_REGION_UNIT_MIN` / `DATA_REGION_UNIT_MIN` in `scripts/quality-thresholds.env` to the measured value (rounded down to one decimal) and keeps any threshold the measurement doesn't beat. Commit the changed thresholds file with the tests that earned it.

A **new** threshold (a new gate, or a value set by hand) waits for one CI run: set it to the lower of the local and CI measurements, since CI's runner can measure less than a local run.

## 6. Push and ship a PR

The pre-push hook runs `scripts/quality --fast` (~2 min, past the Bash tool's 120 s default): run `git push` with a 600000 ms timeout.

Open every PR **ready for review** (`gh pr create`, no `--draft`); write its title and body with the `file-pr` skill. Every push to a PR runs CI and the `claude-review` bot, except an event by `claude[bot]` (the `@claude` bot's push, or its opening or readying the PR) or `dependabot[bot]`, which skips `claude-review`: a skipped check there means that commit went unreviewed, and a re-run skips again (the next push by neither bot reviews it). A green `claude-review` check can still mean it reviewed nothing: its `Review outcome` step prints the turn count and the model's closing text (`gh run view <run-id> --log | grep -A5 'Review outcome'`). Each event `claude-review` runs on (a push, `ready_for_review`, `reopened`) cancels the PR's running review (#337), so cancelled is normal on an older commit or beside a green or running run on the same one. When every `claude-review` run on the head commit is cancelled (a timeout, or a re-run of an older run), re-run it once; cancelled again, report it to the user with its `Review outcome` log.

- **A docs-only PR** (only `paths-ignore` files) runs just `changes`, `ci-gate` and `claude-review`. Open it once `--fast` is green (in a cloud session, `CLOUD.md`'s Done when), and stop with the link. One that changes `.claude/agents/` also runs `lint` and `test`: open it once `scripts/tests/run` passes too, then watch them as steps 1 to 3 below say. On red, reproduce the failing step with the command it ran (`scripts/tests/run` for `Script tests`, `CI=true scripts/quality --fast` for the gate), fix and push.
- **Any other PR** is opened only after a green local `CI=true scripts/quality --full` (section 1; in a cloud session, `CLOUD.md`'s Done when):
  1. Push and open the PR, then wait until `gh run list --commit "$(git rev-parse HEAD)"` shows the push's run; until then `gh pr checks` has nothing to watch.
  2. Watch the checks with the harness's PR watch (`parallel-agents`, harness routing); without one, `gh pr checks <n> --watch`.
  3. Green: stop there with the link. The user approves and merges every PR.
  4. Red: section 7.

## 7. CI

CI (`.github/workflows/ci.yml`, GitHub Actions) runs the same gate:

| Job | Runs on | What |
|---|---|---|
| `changes` | every PR | `scripts/ci/docs-only.sh` decides whether the PR touches more than docs or agent config; `scripts/ci/app-changes.sh` whether it touches the app, its tests, the project or `--full`'s own scripts and settings |
| `lint` (Linux) | every PR and push that does | format, lint, fitness, ShellCheck, actionlint |
| `test` (macOS) | those PRs, drafts included; not Dependabot's | `scripts/quality --full` (~23–35 min) when `app-changes.sh` matches, `--fast` (~10–14 min) otherwise |
| `ci-gate` | always | the check the ruleset requires; passes only when `changes`, `lint` and `test` each succeeded or were skipped |

Pushes to `main` and the weekly schedule run `--full` (~23–35 min), so a UI flake shows up on `main`: file it as a `flaky-test` issue (rule 6).

CI installs the pinned tools with `scripts/ci/install-tools.sh`, selects the pinned Xcode with `scripts/ci/select-xcode.sh` and, before a `--full` gate, installs the SDK's iOS simulator runtime with `scripts/ci/install-simulator-runtime.sh` (a red "Simulator runtime" step means the download failed or fetched an older runtime). A local pass only counts when `scripts/doctor` reports the same versions as `scripts/tool-versions.env`.

Read a red run:

```bash
gh pr checks <n>                  # which job is red: changes, lint (Linux) or test (macOS); ci-gate mirrors them
gh run view <run-id> --log-failed # the failing step's log
```

The run's job summary shows the same gate table as `build/quality.json`. When `test` fails, or a test passed on its retry, or a UI bundle reran after a runner error, the run uploads `build/*.xcresult` and `build/xcodebuild.log` as artifact `xcresult-<run-id>`:

```bash
gh run download <run-id> -n xcresult-<run-id> -D build/ci
```

Run the section 4 `xccov` commands on `build/ci/Test.xcresult`.

A red run on `main` (push or weekly): reproduce on `main` with `scripts/quality --full`, then fix it on a branch through a PR, or report it to the user.

A red `test` on a PR (every push runs it, drafts included; `--full` takes ~23–35 min, `--fast` ~10–14 min). Read each red run before the next push:

1. Reproduce locally with `CI=true scripts/quality --full`.
2. Reproduced: fix the gate as in section 3 until `--full` is green, push, and watch the new run (section 6).
3. Stop and report to the user (run link, failing step, suspected cause) when the failure does not reproduce locally (runner image, missing pinned Xcode or tool, a test flaky only on the runner), or when a run is red again after a fix that was green locally.

**Done when:** `gh pr checks <n>` shows every check green, or the user has the report from step 3.
