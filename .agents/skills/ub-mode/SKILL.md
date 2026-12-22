---
name: ub-mode
description: >
  Plan a HealthTracker change before its first test with Uncle Bob's principles (ub-mode,
  adapted): data shape and domain model first, redesign rather than bolt on, attack the
  premise two failed fixes share, subtract before adding. Use when planning a feature, a new
  requirement on existing code or a refactor, after two failed fixes on one premise, or on /ub-mode.
---

# ub-mode

Every change follows three stages, in order. Most rules below already live in a repo doc or check; this skill names them in one place and holds the rest.

* First Make it Work: plan the shape, then the root `AGENTS.md` red → green loop.
* Then Make it Right: the `simplify` skill on the diff, the quality gate, review.
* Follow Practice: report, commit and hand off as the root `AGENTS.md` says.

# First Make it Work

## Laziness Protocol

* One decision lives in one place. `DayData.status` is the only home of the day rating and its thresholds; `HealthTracker/Domain/AGENTS.md` **Health Status** points there instead of restating them. A second copy of a threshold, a mapping or a string key drifts: call the one home instead.
* Ship the smallest edit that solves the problem: the root `AGENTS.md` **Simplest thing** and **Surgical** bullets.

## Foundational Thinking

* Get the data shape right before you write the logic. A field on `DayData`, `Meal`, `Workout` or `Mood` is saved in every user's file forever: settle its name, type and optionality first, and read the root **Data Migrations** policy before the first test.
* Do first whatever helps every later phase: the fixture, the `TestDataBuilder` helper, the mock knob.
* If a concurrent writer would matter, do not share state: give it its own value or an actor (`swift-concurrency:swift-concurrency`).

## TDD

The `tdd` skill. When an honest test is impractical (no seam reaches the behaviour), plan the evidence with its `evidence-path.md` instead of writing a test that cannot fail.

## Redesign From First Principles

* Do not bolt a new requirement onto the old design. Ask what you would have built if the requirement had been there from the start.
* Think that design through, then deliver it in pieces, each one a red → green cycle that leaves the app working.

## Attack the Premise

* When two fixes that rest on one premise fail the same gate (the same CI check, test or review finding), stop patching.
* Write the premise in one sentence, list the types and callers that depend on it, and test whether it is true.
* Change or drop the premise before you start a third fix. `diagnosing-bugs` Phase 3 does this for a regression; `reviewing` section 4 stops after three rounds.

## Subtract Before You Add

* Take complexity out of the code your change touches before you add to it: a branch that can no longer happen, a parameter every caller passes the same way.
* Code your change does not touch stays as it is: flag it, as the root **Surgical** bullet says.

## Outcome-Oriented Execution

* Aim at the end state you can check: the root **Definition of done**.
* A break in the middle is allowed when you planned it and can undo it, inside your branch. Every push still passes `scripts/quality --fast`.

## Build the Lever

* If the work is not obvious at a glance, or repeats across many files, build the tool that does it: a script, a fitness check, a SwiftLint rule.
* Do one unit by hand, then make the tool match that unit. A check that guards the repo afterwards goes through `agent-docs-placement` step 2.

## Architecture

### Model the Domain

* Put the domain in a structure that makes illegal states impossible: `RecordedDayData` cannot be empty (`Domain/AGENTS.md` rule_1); outcomes are exhaustive enums (`Data/AGENTS.md` rule_2).
* Define a new domain term in `Domain/AGENTS.md` beside the rule that uses it, in the words the code uses.
* If the code is already clear and local, leave it.

### Boundary Discipline

* Check the data where it enters: JSON, an App Intent parameter, a user's typed value. Inside, trust it (`Data/AGENTS.md` rule_1).
* Keep business logic in pure functions on Domain types, as `DayData.status` is, so a test needs no mock.

### Type System Discipline

* Make the illegal value impossible to write; parse outside data once, where it comes in (`Data/AGENTS.md` rule_3).
* Do not silence the compiler or the linters. `scripts/fitness/compiler-silencers.sh` fails each new `swiftlint:disable`, `swiftformat:disable`, `periphery:ignore`, `nonisolated(unsafe)`, `@unchecked Sendable` or `@preconcurrency`; adding one to its exceptions list is the user's call. So is weakening a setting that silences them: a rule in `.swiftlint.yml`, a regenerated `.swiftlint-baseline.json`, or a warning or concurrency setting in `project.pbxproj`.

### Make Operations Idempotent

* Running it twice, or running it after a crash halfway through, ends in the same state. A migration is guarded by its own completion flag and leaves a migrated file alone (`Data/AGENTS.md` **Data Migrations**); a save writes the whole container, never a delta.

### Separate Before Serializing Shared State

* If two callers do not need the same mutable thing, give each its own.
* If they do, allow one writer and enforce it in the structure: an actor, or `NSFileCoordinator` for the data file, never a convention.

# Then Make it Right

## Fix Root Causes

* The `diagnosing-bugs` skill: reproduce, fix the cause, keep the regression test.
* A guard that only hides the crash is not a fix: a `try?`, an empty default or a `catch` that returns nothing on a load or save loses a user's data quietly.

## Sequence work into verifiable units

* Finish one small unit and check it, then start the next: the `tdd` skill's vertical slices; across PRs, one PR per unit.

## Test Behavior, Not Implementation

* The test calls the code the way its user does and checks the result that user would see: the `tdd` skill's **What a good test is**.
* If the test would still pass when every function returned nothing, throw it out. `scripts/fitness/tests-assert.sh` fails a unit test with no assertion.

## Crapper

* Not adopted yet: `docs/decisions/0005-ub-mode-and-quality-tools.md` proposes a trial. Until it is decided, SwiftLint's `cyclomatic_complexity` (limits in `.swiftlint.yml`) and the coverage minimums stand in.
* A function you make more complex gets a test for each new branch, and one past the warning gets split.

## Dryer

* Not adopted yet: record 0005. Before you write a function, search for one that already does it, and call it (**Laziness Protocol**).

## Mutator

* Mutation tooling was skipped in `docs/decisions/0004-test-quality-and-dead-code-tools.md`; record 0005 proposes a trial. Until then, on a change to a core rule (`DayData.status`, a migration), break each condition you touched by hand, watch a test go red, and restore it.
* Delete dead code: Periphery runs in every `scripts/quality` run.

## Refactoring

* Pin what the code does with tests before you touch it.
* Change the structure.
* Prove the behavior did not change: the same tests, unedited, still pass.

# Practice

## Keep a Log

* The final report and the PR carry the decisions and their reasons: the root **Definition of done** and the `file-pr` skill.
* Long or delegated work ends each turn with **Goal**, **Done**, **Next**, **Needs you** (root **Delegating**).

## Guard the Context Window

* Keep the main thread small: the `parallel-agents` skill.

## Worktree Cleanup

* A session that reports to the user and worked in a worktree, or whose children did, ends its final reply with a **Needs you** (root **Delegating**) asking: "after merging, run `/cleanup-worktrees` in Claude Code from the main checkout", even when no status was otherwise due. It deletes, so only the user starts it.

## Commit and Push

* Commit often, in small ordered commits.
* Each commit says why, what changed, and how you proved it.
* Push to your branch and open a PR (`file-pr`). The user merges every PR.
