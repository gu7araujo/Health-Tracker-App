# 0005. Uncle Bob's ub-mode, and his CRAP, duplication and mutation tools

- **Status:** Proposed
- **Date:** 2026-12-14

## Question

On 2026-12-14 the user asked how Robert C. Martin's [ub-mode](https://github.com/unclebob/ub-mode) skill could be translated to HealthTracker: new skills, `AGENTS.md` and skill updates, and hook enforcement. ub-mode pairs a list of engineering principles with three of his tools: [crapper](https://github.com/unclebob/crapper) (CRAP score per function, under 10), [dryer](https://github.com/unclebob/dryer) (structural duplication, under 0.8) and [mutator](https://github.com/unclebob/mutator) (mutation testing). Which of its ideas does the repo already hold, which should it adopt, and should the tools join `scripts/quality`? Record 0004 skipped mutation testing and left C.R.A.P. unevaluated; this record reopens both.

## Background

ub-mode was read at `unclebob/ub-mode@3da62bf` (2026-11-02), the tools at `crapper@fdd0c01`, `dryer@ad371d4` and `mutator@264dc96` (2026-11-25 and 26). Each tool's README says it supports Swift. Nothing below was measured on this codebase: the session that wrote this record ran on Linux without Xcode.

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

## Decision

- **Adopted:** the `ub-mode` skill, an adapted copy of upstream that points each rule at the repo doc, skill or check that holds it, and holds the rules no doc had.
- **Adopted:** `scripts/fitness/tests-assert.sh` and `scripts/fitness/compiler-silencers.sh`, each with an exceptions list holding today's cases. Adding an entry is the user's call.
- **Proposed, for the user to decide:** a report-only trial of the three tools, outside the gate. Until the user accepts this record, no agent downloads, builds or runs them; when the trial runs, pin each tool by commit and checksum, as `actionlint` is pinned in `ci.yml`.
  1. **crapper** on the Mac after `scripts/quality --fast`, reading the gate's unit-test coverage: `mkdir -p target/coverage/swift && cp build/unit-coverage.json target/coverage/swift/xccov.json`, then `./crapper --use-existing-coverage HealthTracker` from the repo root. Compare its worst scores with SwiftLint's complexity warnings, then delete `target/`, which `.gitignore` doesn't cover.
  2. **dryer** on `HealthTracker/`. It needs no Xcode, so it could also run in the Linux `lint` job.
  3. **mutator** on `HealthTracker/Domain/Entities/DayData.swift` only, and compare its survivors with Muter's in 0004 (7 survivors, all logger calls).

  If the trial finds what the gate misses, a later record decides thresholds and where each tool runs, with its version pinned in `scripts/tool-versions.env`.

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

- The trial above has run: write the record that adopts or rejects each tool.
- A bug ships in a function whose file passed the coverage minimum (0004's condition for C.R.A.P.).
- Upstream ub-mode changes: update the skill by the `managing-skills` three-way merge.
