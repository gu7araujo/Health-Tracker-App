---
name: cli-test
description: Run HealthTracker's unit and/or UI tests with xcodebuild, the fallback once an Xcode MCP test call has returned an error you can quote. Use before any xcodebuild test run in a main session; workflow subagents and gates use scripts/quality or the Xcode MCP (parallel-agents skill).
---

# Run HealthTracker tests from the CLI

The fallback the runner table in root `AGENTS.md` (Building and Validating) allows: only after an Xcode MCP build or test call errors, quoting that error. A device or preview tool's error doesn't count. The one exception is recording a demo video (`visual-proof` skill). Pipe every command through `xcbeautify`.

## 1. Resolve a simulator id

Every `test` command needs a destination. List booted/available simulators and pick one on the app's deployment target. `HealthTrackerIntentsUITests` has a higher deployment target, so xcodebuild skips it on an older runtime ("Cannot test target…"), and its `AppIntentsTesting` needs a runtime at the SDK's version (`xcrun --sdk iphonesimulator --show-sdk-version`; an older one fails with "Symbol not found"): pick a simulator on that iOS to run it:
```bash
xcrun simctl list devices
```
Substitute its UDID for `<simulator-id>` below.

**When other agents may be testing in parallel** (`parallel-agents` skill), run on a simulator of your own:

```bash
xcrun simctl clone <shut-down-simulator-id> "HT-<branch-name>"   # prints the new UDID: your <simulator-id>
```

and append `-parallel-testing-enabled NO` to every `xcodebuild test` below. The scheme marks its test targets parallelizable, so by default a run spreads over clones from Xcode's shared pool, which another worktree's run tears down when it finishes. Isolated, two worktrees' full suites pass side by side, though with UI tests serialized each takes several times longer, so iterate on unit tests and run the full suite once at the end. Remove the simulator when the work is done: `xcrun simctl delete "HT-<branch-name>"`.

## 2. Run the tests

Scope the run to what you changed — unit tests are fast, UI tests are slow (each launches the app on the simulator).

```bash
# All tests
xcodebuild test -scheme HealthTracker -destination 'platform=iOS Simulator,id=<simulator-id>' | xcbeautify

# Unit tests only (fast)
xcodebuild test -scheme HealthTracker -destination 'platform=iOS Simulator,id=<simulator-id>' -only-testing:HealthTrackerTests | xcbeautify

# UI tests only (slow)
xcodebuild test -scheme HealthTracker -destination 'platform=iOS Simulator,id=<simulator-id>' -only-testing:HealthTrackerUITests | xcbeautify

# App Intents UI tests only (needs a simulator on the SDK's iOS version)
xcodebuild test -scheme HealthTracker -destination 'platform=iOS Simulator,id=<sdk-version-simulator-id>' -only-testing:HealthTrackerIntentsUITests | xcbeautify

# A single file or test
xcodebuild test -scheme HealthTracker -destination 'platform=iOS Simulator,id=<simulator-id>' -only-testing:HealthTrackerTests/DayDataTests | xcbeautify
xcodebuild test -scheme HealthTracker -destination 'platform=iOS Simulator,id=<simulator-id>' -only-testing:HealthTrackerUITests/CalendarUITests/testLaunchStateAndDataIsolatedPerDay | xcbeautify
```

**Done when:** the run reports `Test Succeeded` with zero failures. The bar for a task being done is `scripts/quality --full` exiting 0, or `--fast` for a change touching only docs or agent config (`paths-ignore` in `.github/workflows/ci.yml`; `quality-gate` skill).

## 3. Coverage report (when you need it)

`scripts/quality` measures coverage and gates it against the thresholds: `--fast` for unit-only Domain/Data coverage, `--full` for unit + UI. Each run leaves `build/Test.xcresult` behind; finding the least-covered files and their uncovered lines from it is in the `quality-gate` skill.
