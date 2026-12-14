# 0001. Gherkin specs and agent checkpoints

- **Status:** Superseded by 0002
- **Date:** 2026-12-14

## Question

Robert C. Martin (Uncle Bob) describes writing specs in Gherkin, "with work checkpoints for the agents to work in parallel and check the results". Should HealthTracker do the same, and what would it gain?

## Background

Gherkin writes behaviour as scenarios. `Given` sets up the state, `When` is the action and `Then` is the result a test can check. A `Scenario Outline` with an `Examples` table runs one scenario over many rows, which suits boundary values. Tools such as Cucumber execute `.feature` files directly by binding each step to code.

The day-status rule in `HealthTracker/Domain/AGENTS.md` is the clearest candidate in this app. Written in Gherkin it looks like this:

```gherkin
Feature: Day status

  Scenario: Any large meal makes the day poor
    Given a day with a large meal
    And 2.0 L of water
    And mood "good"
    Then the day status is "poor"

  Scenario Outline: Water thresholds
    Given a day with mood "good"
    And <liters> L of water
    Then the day status is "<status>"

    Examples:
      | liters | status   |
      | 0.9    | poor     |
      | 1.0    | moderate |
      | 1.7    | moderate |
```

An `Examples` table maps onto a Swift Testing parameterized test (`@Test(arguments:)`), one case per row.

For parallel agents, the scenarios become checkpoints. Each agent gets a set of scenarios, and its work is done when each one has a passing test. Independent sets run at the same time, and a set that depends on another waits for it. For a new feature it could look like this:

| Checkpoint | Agent | Done when |
|---|---|---|
| 1. Domain | A | the domain scenarios pass as unit tests |
| 1. Data | B | the persistence scenarios pass and old JSON files still load |
| 2. Presentation | C, after checkpoint 1 | the ViewModel scenarios pass in `en` and `pt-BR` |
| 3. End to end | D, after checkpoint 2 | the UI-test scenarios pass and `scripts/quality --full` exits 0 |

The orchestrating session then checks whether the named scenarios pass, instead of reading every line each agent wrote.

### What the project already has

- `HealthTrackerTests/Domain/Entities/DayDataTests.swift` names its tests like scenarios: "Three or more medium meals trigger poor status", "Optimal status with exactly 30 minutes of workout", "Missing water is poor even when every other category meets optimal".
- The status rule in `HealthTracker/Domain/AGENTS.md` lists each tier with its thresholds.
- The root `AGENTS.md` workflow is red then green: a failing test comes before the code.
- The `parallel-agents` skill and the definition of done already give each implementer a report to fill in.

## Decision

Write acceptance criteria in Gherkin form (Given, When, Then, with `Examples` tables for boundaries) in the GitHub issue or agent brief for a new feature, before any code. Each scenario becomes one Swift Testing test whose display name matches the scenario name. An agent's checkpoint is the list of scenarios it owns.

Keep no `.feature` files in the repository and add no Gherkin runner.

Try this on the next feature, then revisit.

## Why

Executable Gherkin was rejected for three reasons:

1. It adds a third copy of each rule. The status thresholds would live in `Domain/AGENTS.md`, a `.feature` file and the Swift tests, and a threshold change would need all three edited.
2. Swift's Gherkin runners are small projects. One would be another pinned dependency in a setup built on Swift Testing, coverage gates and the current Xcode, and could break on an Xcode upgrade.
3. Gherkin's main audience is non-developers (product owners, QA, clients) who read and agree on behaviour. This app has one developer.

Gherkin-style acceptance criteria were kept because:

1. A brief with concrete scenarios leaves an agent less to guess than a one-line feature request, and its first task becomes turning each scenario into a failing test.
2. Checking parallel agents' results becomes a check that every scenario has a passing test, which also catches scenarios an agent skipped.
3. Writing an `Examples` table forces the boundary cases (exactly 1.0 L, exactly 30 minutes) to be decided before the code exists.

## Alternatives considered

- **Executable `.feature` files with a Swift Gherkin runner.** Rejected for the reasons above.
- **`.feature` files as documentation only, with no runner.** Rejected: nothing keeps them in step with the tests.
- **No change.** Viable, since the test names already read as scenarios, but it gives up the clearer agent briefs.

## Revisit when

- The next feature built with Gherkin acceptance criteria has merged: write a new record on whether the agents' output improved.
- Someone other than the developer starts reading or approving specs.
- A Gherkin runner for Swift Testing becomes well maintained.
