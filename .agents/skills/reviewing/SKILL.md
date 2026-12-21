---
name: reviewing
description: Review a HealthTracker diff before it ships - pick the passes its risk tier calls for (code-review level, Codex, security-review), brief each one, and converge the rounds. Use at Workflow step 5, whenever a change is ready for review, when briefing a review subagent, or when you are the subagent running a review pass.
---

# Reviewing

A diff is reviewed by **passes** (one reviewer, one run), chosen by its risk **tier**, in **rounds** that converge. The session that wrote the change never reviews it: a fresh context reads the diff the way the next maintainer will, without the author's assumptions filling the gaps.

## 1. Pick the tier

The tier is set by the riskiest path the diff touches. A diff of only files `scripts/ci/docs-only.sh` calls docs (CI's `paths-ignore`, minus `.claude/agents/`) is Docs, even under a High path.

| Tier | Diff touches | Passes |
|---|---|---|
| Docs | only docs or agent config (`docs-only.sh`) | `code-review` at `low` |
| Standard | app or test code | Specialist, `code-review` at `high`, then Codex |
| High | persisted types (`Domain/Entities/`, `Data/`), the frozen intent contract (`Presentation/Intents/`), `HealthTracker.entitlements`, `Info.plist`, and the guardrails (`.github/`, `.githooks/`, `scripts/`, `.claude/settings.json`, `.claude/hooks/`, `.claude/agents/`, `.swiftlint.yml`, `.periphery.yml`) | Standard with `code-review` at `xhigh`, plus `security-review` |

**Done when:** every path in `git diff --name-only origin/main...` (plus uncommitted files) is placed in a tier, and the highest one is named.

## 2. Run round 1

Run every pass of the tier.

- **Claude passes** (specialist, `code-review`, `security-review`): each in a fresh `reviewer` agent (`.claude/agents/reviewer.md`), started with the Agent tool's `subagent_type: "reviewer"`. Claude Code limits it to Read, Grep and Glob, because the diff can quote untrusted issue and PR text. It runs no commands, so commit the change, new files included (later rounds diff from that commit), then write the diff to a file, one plain command per Bash call (the worktree guard in `parallel-agents`):

  ```bash
  mkdir -p build/review
  git merge-base origin/main HEAD                                # <base>
  git diff <base> --output=build/review/review.diff             # committed and uncommitted changes
  git ls-files --others --exclude-standard                      # new files the diff leaves out
  ```

  Brief it cold with the diff's path, the new files to read whole, the tier, the pass and the [pass contract](#the-pass-contract) below. It runs no skills either: a `code-review` pass is a correctness brief that names the level and what it means (`low`: a few high-confidence findings; `high` and `xhigh`: many, some uncertain), with the same level as the Agent call's `effort`; a `security-review` pass is a security brief at `xhigh`. A harness that can't start the `reviewer` agent (Codex) runs the pass in a fresh subagent with the same brief, and the report says so.
- **Specialist pass** (Standard and High), before `code-review`: one `reviewer` per specialist skill the diff's paths call for, briefed with that skill's folder (repo skills in `.agents/skills/<name>/`; a plugin skill in the newest version folder of `find ~/.claude/plugins/cache -path '*/<skill>/SKILL.md'`, `<skill>` being the part after the colon), which it reads and reviews the diff against, citing the skill reference behind each finding. Paths to skills: `Presentation/` Views → `swiftui-specialist` (+ `swiftui-whats-new-27` for iOS 27 APIs); `Presentation/Intents/` → `app-intents-specialist` (+ `app-intents-whats-new-27`); `HealthTrackerTests/` → `swift-testing-expert:swift-testing-expert`; actors, `Sendable` or `Task` code → `swift-concurrency:swift-concurrency`.
- **Codex**: under T3 Code, a `delegate_task` to a Codex model, briefed like a Claude pass (`parallel-agents`, harness routing). Elsewhere it runs when `codex` is on the `PATH` (cloud sessions lack it: say so in the report):

  ```bash
  codex review -c model_reasoning_effort="xhigh" --base origin/main   # section 2 committed the change
  ```

  It takes no custom prompt alongside `--base`, so it reviews without the pass contract. It runs for minutes: give it a 600000 ms timeout.

**Done when:** each pass of the tier has returned its findings list, or is named in the report as unavailable.

## 3. Verify, then fix

Check each finding against the code before acting on it. A real one gets fixed (a bug fix starts with its regression test: call `Skill("tdd")`). A false positive is rejected with the reason, and stays rejected when a later pass reports it again. A guardrail gap outside the threat model in `scripts/AGENTS.md` is rejected the same way. A pre-existing problem becomes a GitHub issue (`issue-tracking` skill), so the PR stays on its own change.

**Done when:** every finding is fixed, rejected with a reason, or filed.

## 4. Converge

Later rounds re-review only the fixes: `code-review` at the tier's level, in a fresh `reviewer`. Write each round's diff as section 2 does, from the commit the previous round reviewed in place of `<base>`, and commit the fixes it reviews. Stop when a round returns "No issues". After three rounds that still produce findings, stop and rethink the approach with the user instead of starting a fourth.

**Done when:** a round returns "No issues", or the user has the three rounds' findings and the question of how to proceed.

## The pass contract

What every pass, Claude or Codex, is held to. Put it in each brief; follow it when you are the pass.

- **Scope:** review the diff; skip the root `AGENTS.md`'s main-session steps (`unslop`, the Workflow).
- **Criteria:** the conventions in the root `AGENTS.md`, plus the `<rule_N>` blocks and conventions in the `AGENTS.md` of each directory the diff touches. Read those first: they don't load on their own. A broken rule is a finding.
- **Report bugs and rule breaks, skip style.** Format, lint, unused code and the fitness checks belong to `scripts/quality`, which enforces them; leave those, `build/` and `.swiftlint-baseline.json` to it.
- **Mark pre-existing problems** (in lines the diff doesn't touch) as such.
- **Format:** open with the finding count, or "No issues"; cite `file:line` for every finding.
