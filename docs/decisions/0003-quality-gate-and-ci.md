# 0003. One quality gate, run locally and in CI

- **Status:** Accepted
- **Date:** 2026-12-14

## Question

How should HealthTracker stop bugs and let coding agents check their own work? In October 2026 the user asked for a plan covering high test coverage (90% or more), builds and tests on PRs and on merges to `main`, a block on commits to `main`, linters in git hooks or in the build, and quality gates both locally and remotely.

The decisions here date from 2026-10-20 to 2026-10-31 and shipped in PRs #12 to #55. This record was written later, because the original session transcripts and the plan file were gone. Its sources are excerpts of the plan quoted in a later session, a summary page published on 2026-10-31, the user's saved prompts and the PR descriptions. The choice of measurement tools (mutation testing, unused code, branch and region coverage) is in record 0004.

## Background

### The articles

None of the three is about a Swift app with coding agents, so the plan translated each idea:

1. [plainionist's article on X](https://x.com/plainionist/article/2065460998668972188), about a team of agents on an F# codebase.
2. [iOS Coffee Break, issue 59](https://www.ioscoffeebreak.com/issue/issue59), about GitHub Actions for iOS.
3. [Codeminer42's Rails playbook](https://blog.codeminer42.com/stop-reading-ai-code-start-measuring-it-a-rails-playbook/), about measuring AI-written code instead of reading every line.

| Idea | Source | What HealthTracker did |
|---|---|---|
| One command with a pass/fail table and an exit code | Codeminer42 | `scripts/quality`, whose exit code defines "done" |
| Coverage thresholds | Codeminer42 | Line coverage first, region coverage later (0004) |
| Complexity and size limits | Codeminer42 | SwiftLint limits with `--strict` |
| Dependency structure (Packwerk) | Codeminer42 | SwiftLint rules scoped by folder, since the app is a single target |
| Mutation testing | Codeminer42 | Tried and skipped (0004) |
| Architecture fitness functions: small tested scripts that check a design rule | plainionist | SwiftLint custom rules for one-file rules, `scripts/fitness/` for rules that span files |
| Written knowledge base | plainionist | The layer `AGENTS.md` files already existed. The plan added a Quality Gates section and the `quality-gate` skill |
| The implementer doesn't verify its own work | plainionist | Review in a separate context, plus an AI review on PRs |
| Retrospective that turns a catch into a doc, then a rule | plainionist | The `retro` skill |
| CI on PRs and `main`, pinned Xcode, timeouts | iOS Coffee Break | `ci.yml` and `weekly.yml`, with `xcbeautify` for the log |

plainionist's team relies on BDD/Gherkin acceptance specs. The plan didn't evaluate that idea. Records 0001 and 0002 did, in December.

### The project before

On 2026-10-20 there was no CI and there were no git hooks. `scripts/quality-gate.sh` checked one number, line coverage of at least 95%, and no agent doc mentioned it. The Xcode build phase ran `swiftformat` and `swiftlint --fix`, so a build could rewrite source files while an agent was editing them.

## Decision

`scripts/quality` is the one gate. The same checks run at four points, cheapest first:

| When | What runs |
|---|---|
| Build in Xcode | SwiftLint, which reports and never edits |
| `git commit` | Block on `main`, format, lint and fitness checks on staged files |
| `git push` | Block on `main`, then `scripts/quality --fast` |
| GitHub Actions | A Linux lint job, then the gate on macOS, plus a weekly `--full` run |

The choices inside it:

- **The user merges every PR.** The user removed auto-merge from the plan on 2026-10-21. Agents are denied `gh pr merge`.
- **Coverage.** The app has a line minimum. One shared minimum applies to each file, except views and the files in `scripts/coverage-exceptions.txt`. Domain and Data have separate minimums measured from unit tests alone. The numbers are in `scripts/quality-thresholds.env`. A new one takes the lower of the local and CI measurements, and lowering one is the user's call.
- **Existing violations.** PR #19 froze 12 SwiftLint violations in a baseline, so only new or worsened ones fail. Issue #52 tracks removing them.
- **Pinned tools.** Local runs and CI use the same versions, from `scripts/tool-versions.env`.
- **Retros** run once per finished feature or batch of PRs. A catch gets an automated check only if it happened again or cost more than about an hour.

## Why

- One command gives agents a definition of done they can run, and gives humans the same one.
- A rule that only exists in a doc depends on the agent following it. A check fails the build.
- UI tests run view code without asserting much, so combined coverage can look high while the rules go untested. That's why Domain and Data count unit tests only.
- A lint-only build phase keeps builds from changing files. One test run had silently changed `DayData.swift`.
- Hooks catch a failing test before it uses CI time.

The work also found problems the existing tests had missed:

- The first save could freeze the app while the notification service was slow, because the calls ran on the main thread. The blocked calls took 22 to 179 seconds (#51, #54).
- The unit-test host ran the app's real startup, which inflated Data coverage and made it vary between runs. After the fix every run gave the same figure, 96.44% (#50). It was 97.86% by 2026-10-30, after more tests (#45) and when the minimum was raised (#44).

The gate doesn't catch performance problems, security problems, visual regressions, concurrency bugs beyond Swift 6's checks, or a feature that shouldn't have been built. Human review covers intent and architecture.

## Alternatives considered

- **A flat 95% coverage minimum.** The user chose the split minimums "for now" and left a flat 95% open. The app minimum has since reached 95.0.
- **GitHub Pro for more CI minutes.** The user started on the free plan, about 200 macOS minutes a month, so early CI skipped draft PRs and ran `--fast` on `main`. The repository later became public, standard runners became free, and #41 dropped the draft limit.
- **lefthook or pre-commit for the git hooks.** Rejected: plain bash hooks add no dependency and were estimated at about 40 lines.
- **Caching DerivedData in CI.** Left out at first: the app has no Swift package dependencies, so there was little to gain.
- **Formatting during the build.** Rejected because it rewrites files mid-task and would hide format failures in CI.
- **A retro after every PR.** Tried, then changed to one per batch, because each retro produced PRs that called for another retro.

The options behind two of the user's choices on 2026-10-21 (hosting "C" and coverage "option a") are lost. The descriptions above come from what shipped.

## Revisit when

- The repository becomes private again, or GitHub starts charging for standard runners on public repositories.
- The app gains Swift package dependencies: measure a DerivedData cache, and check whether folder-scoped lint rules still cover the layers.
- The app splits into several targets or packages: the compiler could then enforce the layers.
- The git hooks need a feature that plain bash makes hard: look at lefthook again.
