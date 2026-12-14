# 0004. Tools that measure the tests and find unused code

- **Status:** Accepted
- **Date:** 2026-12-14

## Question

Line coverage shows that a line ran, not that a test would notice it breaking. Which other measurements should `scripts/quality` (record 0003) include: mutation testing, branch coverage, region coverage or unused-code detection? What about C.R.A.P. scores?

The tools were tried on 2026-10-23, and the results shipped in PRs #22 and #23. This record was written later from surviving excerpts of the plan and from those PRs. The raw output is lost.

## Background

All figures were measured on this codebase on 2026-10-23, with Xcode 27.1 and Swift 6.4 on an Apple Silicon Mac.

### Mutation testing with Muter

A mutation tool breaks the code on purpose and checks that a test fails.

- Muter had made no release since 2023. Its `master` branch (`7f1f258`) inserted 0 mutants because of a regression from its PR 302.
- With that change reverted, it silently dropped 12 nested mutants in `DayData` and reported them as survivors.
- The score was 77% (67 of 86) as reported, and 90.5% (67 of 74) without those 12.
- The 7 real survivors were all untested logger calls. None was in the day-status rule, among the mutants Muter actually inserted.
- It needed its own scheme and a wrapper to kill `xcodebuild`, which hung after a Swift Testing failure.
- A run took 11 to 14 minutes locally. The estimate for CI was 25 to 35 macOS minutes.

### Unused code with Periphery 3.8.0

- It reported 33 findings: 21 were unused declarations (7 in production code, 14 in mocks), 10 were intentional and 2 were false positives.
- The false positives came from the iOS 27 `@State` macro, which hides a property used only through its `$` binding.
- The output was identical across rebuilds, and a scan took about 2 seconds on an existing build.

### Branch and region coverage with `llvm-cov`

- Swift 6.4 emits no branch data: `llvm-cov` reported 0 of 0 branches in all 36 files.
- Region coverage works, gives the same number on every run and takes under a second. A region is a piece of a line, such as the default in `water ?? 0`.
- It showed 4 `?? 0` defaults in `DayData` that no unit test reached and line coverage had counted as covered. Two of them turned out to be unreachable code (#23), which #46 removed.

### C.R.A.P. scores

C.R.A.P. combines a function's complexity with its coverage: `complexity² × (1 − coverage)³ + complexity`, usually flagged above 30. No record shows that the October work considered it. The gate checks the two inputs separately, with a complexity warning above 8 and the coverage minimums. That leaves a gap: a function of complexity 8 with no tests scores 72, and its file can still pass the per-file minimum if the rest is covered.

## Decision

| Tool | Decision |
|---|---|
| Periphery | Adopted in every `scripts/quality` run, with 0 findings allowed and no baseline file |
| Region coverage | Adopted as minimums for Domain and Data, measured from unit tests |
| Branch coverage | Skipped |
| Mutation testing (Muter) | Skipped |
| C.R.A.P. | Not evaluated, so nothing is decided |

Two related choices: tests don't assert logger calls, and the 21 unused declarations were deleted before the Periphery check went in. `periphery:ignore` comments cover the other 12 findings: two `MainView` properties and the two UI-test catalogs (#22).

## Why

- Unused declarations are what coding agents tend to leave behind, and the check costs about 2 seconds.
- Starting Periphery at 0 avoids a baseline file to maintain.
- Region coverage found gaps in the app's main rule that line coverage hid.
- Muter reported wrong results without any error. A wrong score is worse than no score, because people act on it.
- Muter's valid results pointed at logger calls only, which didn't justify maintaining a fork, a scheme and a wrapper.

Cost was also an argument against Muter in October, when CI had about 200 macOS minutes a month. The repository is now public and its runners are free, so only the tool's faults still count.

## Alternatives considered

- **Periphery with `--exclude-tests`,** which also lists production code that only tests call. Deferred: its 22 findings were too noisy for a gate.
- **Periphery with a baseline of the 33 findings.** Kept as a fallback and not needed.
- **A forked Muter.** Rejected as too much upkeep for what it found.
- **Breaking covered lines by hand.** Used in October when adding coverage tests: in `DataMigration.swift`, 11 of 11 deliberate breaks failed a test. It checks the same thing as mutation testing without a tool.

## Revisit when

- Muter publishes a release that inserts nested mutants correctly and supports the project's Xcode, or another maintained mutation tool supports Swift Testing.
- A Swift release makes `llvm-cov` report branches for Swift files.
- A bug ships in a complex function that its file's coverage hid: evaluate C.R.A.P. then.
- Periphery stops supporting the project's Xcode, or its false positives need more ignores than it finds unused code.
