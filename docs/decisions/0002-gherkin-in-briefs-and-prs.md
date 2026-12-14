# 0002. Gherkin scenarios in agent briefs and PR descriptions

- **Status:** Accepted
- **Date:** 2026-12-14

## Question

Record 0001 proposed writing a feature's Gherkin acceptance criteria in its GitHub issue. The user didn't want them in issues. Where should a feature's scenarios live instead? This record supersedes 0001.

## Background

Record 0001 covers what Gherkin is, how scenarios work as checkpoints for parallel agents, and why `.feature` files with a Gherkin runner were rejected. Those findings still hold. Only the place the scenarios live changed.

Three places were compared:

1. **The tests are the spec.** Each scenario is a Swift Testing test with Given/When/Then in its display name and the `Examples` table as `arguments`. The orchestrator writes failing suites first, and a checkpoint is a suite that passes.
2. **The agent brief.** The orchestrator writes the scenarios in each subagent's brief. Nothing is stored beyond the tests that come from them.
3. **The PR description.** A Scenarios section in the PR template records the spec each feature was built from.

## Decision

Use options 2 and 3 together:

- For a new feature, the session building it writes its scenarios in Gherkin before any code (`tdd` skill). Boundaries go in a `Scenario Outline` with an `Examples` table.
- Each subagent's brief carries the scenarios it owns. Each scenario is owned by one agent. An agent whose scenarios depend on another agent's work waits for that checkpoint.
- The implementer turns each scenario into a test named after it, and reports which test covers which scenario. Its checkpoint is done when every scenario it owns has a passing test.
- The feature's PR description has a Scenarios section with the same scenarios. When no subagent is used, the scenarios still go in the PR.

Existing tests stay as they are. An old test changes only when it's already being edited for another reason.

## Why

- Briefs with concrete scenarios leave agents less to guess, and the orchestrator checks a result by matching scenarios to passing tests (record 0001).
- The PR keeps the spec as history next to the change it describes. A PR describes one point in time, so its scenarios can't go stale the way a file in the repo can.
- Neither option adds a file, a tool or a second copy of a rule to the repository.
- The user prefers these places to GitHub issues.

## Alternatives considered

- **GitHub issues** (record 0001). Rejected by the user.
- **Tests as the spec** (option 1). The only option where the spec is the thing that checks the work, but the user chose to keep the scenarios in plain Gherkin. Tests still come from each scenario, so most of its benefit remains.

## Revisit when

- Two or three features have shipped this way: write a new record on whether the briefs and PRs got better.
- Someone other than the developer starts reading or approving specs.
