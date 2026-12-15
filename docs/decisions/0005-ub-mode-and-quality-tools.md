# 0005. Uncle Bob's ub-mode, and his CRAP, duplication and mutation tools

- **Status:** Proposed
- **Date:** 2026-12-14

## Question

On 2026-12-14 the user asked how Robert C. Martin's [ub-mode](https://github.com/unclebob/ub-mode) skill could be translated to HealthTracker: new skills, `AGENTS.md` and skill updates, and hook enforcement. ub-mode pairs a list of engineering principles with three of his tools: [crapper](https://github.com/unclebob/crapper) (CRAP score per function, under 10), [dryer](https://github.com/unclebob/dryer) (structural duplication, under 0.8) and [mutator](https://github.com/unclebob/mutator) (mutation testing). Which of its ideas does the repo already hold, which should it adopt, and should the tools join `scripts/quality`? Record 0004 skipped mutation testing and left C.R.A.P. unevaluated; this record reopens both.

## Background

ub-mode was read at `unclebob/ub-mode@3da62bf` (2026-11-02), the tools at `crapper@fdd0c01`, `dryer@ad371d4` and `mutator@264dc96` (2026-11-25 and 26). Each tool's README says it supports Swift. The session that wrote this record ran on Linux without Xcode, so only the parts below that need no Xcode were measured (**Trial so far**).

### Each idea against the repo

| ub-mode idea | Already in the repo | Outcome |
|---|---|---|
| Laziness Protocol: one decision in one place, smallest edit | Root **Simplest thing** and **Surgical**; `Domain/AGENTS.md` names one home for the status rule | Covered; `ub-mode` skill names the one-home rule |
| Foundational Thinking: data shape first | Root **Data Migrations** | Adapted: the skill puts the persisted shape before the first test |
| TDD | `tdd` skill, root Workflow | Covered; "don't write a bad test" points to `evidence-path.md` |
| Redesign From First Principles | Nothing | Adopted in the skill |
| Attack the Premise | `diagnosing-bugs` Phase 3 (regressions), `reviewing` section 4 (three rounds) | Adopted for any two failed fixes, in the skill |
| Subtract Before You Add | `simplify` after green | Adopted, limited to code the change touches (root **Surgical**) |
| Outcome-Oriented Execution | Root **Definition of done** | Covered |
| Build the Lever | `retro` turns a repeated catch into a check | Adopted in the skill |
| Model the Domain, Boundary and Type System Discipline | `Domain/AGENTS.md` and `Data/AGENTS.md` rules | Covered; "do not silence the compiler" is now enforced (below) |
| Make Operations Idempotent | Migrations guarded by a completion flag | Covered |
| Separate Before Serializing Shared State | Swift 6, `swift-concurrency` skill, `NSFileCoordinator` | Covered |
| Fix Root Causes, Sequence Work | `diagnosing-bugs`, `tdd` vertical slices | Covered |
| Test Behavior, Not Implementation | `tdd` **What a good test is** | Adopted the "would pass if everything returned nothing" test; enforced (below) |
| Crapper, Dryer, Mutator | SwiftLint complexity at 8, coverage minimums, Periphery; mutation skipped (0004) | Proposed trial (Decision) |
| Refactoring: pin, change, prove | `simplify` with tests guarding it | Covered |
| Keep a Log, Guard the Context Window | Definition of done report, `parallel-agents` | Covered |
| Worktree Cleanup | `cleanup-worktrees` | Covered |
| Commit and Push to the main line | Branch and PR; the user merges | Adapted: push the branch, never `main` |

### Two checks the principles call for

- **A test with no assertion** passes whatever the code returns. 441 `@Test` functions were scanned on 2026-12-14 (`scripts/fitness/tests-assert.sh`); 6 assert nothing, all logger smoke tests that 0004 already explained.
- **A silenced diagnostic** hides what the compiler or a linter found. The root `AGENTS.md` made a new `swiftlint:disable` or `periphery:ignore` the user's call, but nothing checked it. On 2026-12-14 the sources held 15 silencers in 12 files (`scripts/fitness/compiler-silencers.sh`).

### Trial so far

On 2026-12-15 the user asked to try the three tools. Two runs needed no Xcode, on Linux, on `HealthTracker/` at `2c33821`. Both tools install `tree-sitter-language-pack` unpinned, and its 2.x release breaks them (no `download`); they ran with `tree-sitter-language-pack==1.29.0`.

- **dryer** (default threshold 0.82) reported 11 pairs. Three are worth one shared helper each: `DataMigration` `migrateMealItems` and `migrateWorkoutIntensities`, `MainViewModel` `deleteMeal` and `deleteWorkout`, and the `perform()` of `AddMealIntent` and `AddWorkoutIntent`. The other eight are enum `switch` tables and `Codable` bodies, alike by shape only: as a gate it would need a list of accepted pairs.
- **crapper `--no-coverage`** (complexity only) scored 242 functions. Two are over SwiftLint's warning of 8: `DayData.statusExplanation` (17) and `MainView.body` (9). Both are computed properties, which SwiftLint's `cyclomatic_complexity` doesn't measure, so the gate has never seen the most complex code in the app. crapper also counts `&&`, `||`, `??` and optional chaining, which SwiftLint doesn't.
- **Not run on Linux:** crapper with coverage and mutator both need the unit tests' coverage or `xcodebuild test`, so a Mac.

The same day all three ran on the Mac at `9864a74` (its `HealthTracker/` matches `2c33821`), after `scripts/quality --fast` passed 9 of 9 gates. The tools need Python 3.11 or later, and macOS ships 3.9, so Homebrew's `python@3.12` ran them.

- **dryer** found the same 11 pairs in 0.9 seconds.
- **crapper with coverage** scored 235 functions. Three score 30 or more, all at 0% coverage: `MainView.body` (90), `AddEditModal.navigationTitle` (30) and `CalendarStrip.loadPastWeeks` (30). 62 functions have no unit coverage, almost all in Presentation, which has no coverage minimum. `AddMealIntent.perform()` at 0% matches xccov's 0 of 7 lines, so crapper reads the coverage right. Domain and Data score low because the gate keeps them covered; `statusExplanation` scores 17 on complexity alone.
- **mutator** on `DayData.swift` ran 112 mutants in 94 minutes. Tests killed 108 (96.4%). Four survived, each a missing test:
  - line 104, `moving`: `< destination` to `<=`. No test moves an item to the offset equal to its own index.
  - lines 207 and 208, `filledCategoriesCount`: counting workouts, or mood, as 0. No test has a day where workouts or mood is one of exactly two categories, which decides `.incomplete`.
  - line 250, `meetsModerateCriteria`: `water < 1.8` to `<=`. No test puts water at exactly 1.8 L.

  Muter's 7 survivors in 0004 were all logger calls. mutator doesn't delete statements, so it skips those, and its four are in the status rule, which 100% line coverage hid.
- **mutator needed three fixes** on this project, made in a local copy:
  1. Fed the gate's xccov file, it marks 61 of the 112 sites uncovered: xccov has no per-line regions. The run used `--no-coverage`.
  2. It links `HealthTracker.icon` into its worker tree, and actool refuses a linked Icon Composer bundle. It copies `.xcassets` for that reason, not `.icon`.
  3. It links the source files, and Xcode's synchronized folders don't compile a linked file (`Cannot find type`). The copy patched it to copy the `HealthTracker*` folders.

## Decision

- **Adopted:** the `ub-mode` skill, an adapted copy of upstream that points each rule at the repo doc, skill or check that holds it, and holds the rules no doc had.
- **Adopted:** `scripts/fitness/tests-assert.sh` and `scripts/fitness/compiler-silencers.sh`, each with an exceptions list holding today's cases. Adding an entry is the user's call.
- **Proposed, for the user to decide:** a report-only trial of the three tools, outside the gate. Agents run them only when the user asks; pin each tool by commit and checksum, as `actionlint` is pinned in `ci.yml`, and `tree-sitter-language-pack` at 1.29.0 (**Trial so far**).
  1. **crapper** on the Mac after `scripts/quality --fast`, reading the gate's unit-test coverage: `mkdir -p target/coverage/swift && cp build/unit-coverage.json target/coverage/swift/xccov.json`, then `./crapper --use-existing-coverage HealthTracker` from the repo root. Compare its worst scores with SwiftLint's complexity warnings, then delete `target/`, which `.gitignore` doesn't cover.
  2. **dryer** on `HealthTracker/`. It needs no Xcode, so it could also run in the Linux `lint` job. Ran on 2026-12-15 (**Trial so far**).
  3. **mutator** on `HealthTracker/Domain/Entities/DayData.swift` only, with `../crapper` beside it, `--xcode-scheme HealthTracker`, a Simulator `--xcode-destination`, `--max-workers 1` and a `--test-command` that adds `-only-testing:HealthTrackerTests/DayDataTests`, and compare its survivors with Muter's in 0004 (7 survivors, all logger calls).

  If the trial finds what the gate misses, a later record decides thresholds and where each tool runs, with its version pinned in `scripts/tool-versions.env`.
- **Proposed after the trial, for the user to decide:** none of the three joins `scripts/quality`.
  - **mutator: worth it, on demand, for Domain.** It was the only tool that found what the gate misses: four untested cases in the status rule. A file takes over an hour, too slow for the gate. Run it when the status rule changes, once upstream fixes the three bugs above; until then it needs the local patch.
  - **crapper: not worth a pinned tool.** Its coverage half repeats xccov, and Presentation's 0% is the gate's known choice. Its one new fact is complexity inside computed properties (`statusExplanation`, `MainView.body`), and this record now holds it.
  - **dryer: not worth a pinned tool.** Three of its 11 pairs are worth a helper. Once those are merged, the other eight are shape-only noise that a gate would need an exceptions list for.
- **Decided by the user on 2026-12-15:** no tool joins `scripts/quality`, CI or `scripts/tool-versions.env`. The user keeps local clones of mutator and dryer in `~/Developer/`, beside the repo clone, and runs them against this codebase now and then. crapper sits beside them only because mutator imports it from `../crapper`.
  - Clones: `mutator` on a local branch `local/xcode-fixes` (`264dc96` plus the two worker fixes in **Trial so far**, reported upstream as [unclebob/mutator#60](https://github.com/unclebob/mutator/issues/60) and [#61](https://github.com/unclebob/mutator/issues/61)), `dryer` at `ad371d4`, `crapper` at `fdd0c01`. Each has a `.venv` on Homebrew's `python@3.12` with `tree-sitter-language-pack==1.29.0`.
  - dryer: `~/Developer/dryer/dryer HealthTracker` from the repo root.
  - mutator: `~/Developer/mutator/mutator` with the options in step 3 above plus `--no-coverage`, one file at a time.
  - Both write `.metrics/`, and mutator writes `target/`. `.gitignore` covers neither: delete them after a run.

## Why

- Most of ub-mode already had a home here. A copy of all of it would state each rule twice, and the two copies would drift.
- The rules with no home (redesign, attack the premise, subtract, build the lever) apply when planning, before the first test, which no existing skill covers.
- A rule a script can check belongs in a check (`agent-docs-placement` step 2). Both new checks are bash with fixture tests, like the other fitness checks, and run on Linux in the `lint` job.
- The tools are third-party code that would run on every gate. 0004 rejected Muter because it reported wrong results without an error. No one has run these tools on this codebase, so a trial should show their output is right here before anyone acts on it.

## Alternatives considered

- **Install ub-mode unchanged.** Rejected: it names tools the repo doesn't run, and tells agents to push to the main line, which the git hooks refuse.
- **Spread the principles across the existing skills with no `ub-mode` skill.** Rejected: the planning rules have no existing home, and the user asked for a skill.
- **Add the tools to `scripts/quality` now.** Rejected until the trial: no one has measured their results or run time here.
- **A Claude Code hook that refuses edits to the exception lists.** Not built: an agent may make such an edit when the user asks for it, and the check plus the PR's **Threshold or rule changes** section already make it visible.

## Revisit when

- Upstream mutator fixes unclebob/mutator#60 and #61: rebase or drop `local/xcode-fixes`.
- A bug ships in a function whose file passed the coverage minimum (0004's condition for C.R.A.P.).
- Upstream ub-mode changes: update the skill by the `managing-skills` three-way merge.
