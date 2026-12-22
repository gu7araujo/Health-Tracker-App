# 0006. Claude Code best practices for working with agents

- **Status:** Accepted
- **Date:** 2026-12-21

## Question

On 2026-12-21 the user asked how the repo's agent setup compares with Anthropic's [Claude Code best practices](https://code.claude.com/docs/en/best-practices): what is in place, what is missing, what to improve and what to keep. After reading the analysis below, the user accepted every suggested action and asked for them to be done as small pull requests, each from a fresh session.

## Background

### The guide

The guide was read on 2026-12-21, with the linked pages on [memory](https://code.claude.com/docs/en/memory), [skills](https://code.claude.com/docs/en/skills), [hooks](https://code.claude.com/docs/en/hooks-guide), [sub-agents](https://code.claude.com/docs/en/sub-agents), [permissions](https://code.claude.com/docs/en/permissions), [sandboxing](https://code.claude.com/docs/en/sandboxing) and [headless runs](https://code.claude.com/docs/en/headless). It sorts failed sessions into four causes: Claude lacked information, it had no way to check its work, it broke a rule that must never be broken, or it spent more than the task was worth. Each cause has a section: tell Claude what it can't see, give it a check to run, enforce the rules that can't have exceptions, and change a default.

Three lines from it set the bar for the verdicts below:

- Memory files: "Only write down what Claude can't find by reading the repo, or what it would otherwise spend time rediscovering every session", under 200 lines per file.
- Checks: the most useful line in a memory file is the command that runs the repo's check, and Claude should be asked for evidence, not "all tests pass".
- Enforcement: a rule with no exceptions goes in a hook, deny rule or managed setting, but "keep the enforced set small… If you ever find yourself at forty of them, most are probably preferences".

The older guide's "explore, plan, code" ritual and its failure-pattern list are gone, so the analysis doesn't mark the repo down for them.

### Analysis

The repo was read at `c3f0edf`. No build, gate run or live session measurement was made. Verdicts: **In place** (does what the guide says), **Partial** (does some of it), **Missing**, **Conflicts** (does what the guide advises against). "Deliberate" marks a row where the repo differs for a stated reason.

#### Telling Claude what it can't see

| # | Guide point | Repo at `c3f0edf` | Verdict | Action |
|---|---|---|---|---|
| 1 | Hold only what Claude can't derive; don't describe architecture | `Presentation/AGENTS.md` has a data-flow diagram and the `MainViewModel` init signatures; `Domain/AGENTS.md` restates the thresholds in `DayData.status` | Partial | Cut them; keep Domain text only where it explains what the code doesn't |
| 2 | Under 200 lines per memory file | Root 103 lines; nested files 12 to 81; 488 lines over 10 files | In place | Keep |
| 3 | Include how to confirm work, misleading spots, corrections made twice | Root names `scripts/quality` and `scripts/bootstrap` and the project-file gotchas; no single-test command | Partial | Add the single-test command |
| 4 | "Most of the time, you want Claude to decide" | Root: "Follow it always: call `Skill("tdd")` first", `ub-mode` before coding, five-item definition of done "in every session" | Conflicts | Scope `tdd` and `ub-mode` to production code; say which done items apply to docs-only work |
| 5 | Plain wording, no piled-on emphasis | No IMPORTANT or MUST; 24 bold spans in the root; ALL-CAPS `<rule_N>` titles in nested files on rules lint already enforces | Partial | Drop caps and bold on lint-enforced rules |
| 6 | No contradictions; audit with `/doctor prompt-audit` | "Simplest thing that works" beside "every public function, file and edge case earns a test"; no prompt audit in any procedure | Partial | Make the coverage line defer to the gate thresholds; add the audit to `retro` |
| 7 | `AGENTS.md` is read when no `CLAUDE.md` exists | No `CLAUDE.md`; 10 `AGENTS.md` files shared with Codex and T3 Code | In place, deliberate | Keep. Don't add `CLAUDE.local.md`, which stops `AGENTS.md` loading for that user |
| 8 | Scope rules to paths with `.claude/rules/` | Nested `AGENTS.md` plus `layer-docs.sh`, because nested files load only on Read | Partial, deliberate | Keep: serves all three agent tools |
| 9 | Record decisions not in the repo | `docs/decisions/` with **Revisit when** | In place | Keep |
| 10 | Procedures in skills | 31 skills; large references behind short `SKILL.md` files; provenance in `.agents/skill-sources.json` | In place | Keep. Complete `skills-lock.json`: four entries lack `commit`, two have an empty `computedHash` |
| 11 | `SKILL.md` under 500 lines | Largest: `device-interaction` 198, `quality-gate` 166 | In place | Keep |
| 12 | `disable-model-invocation` on workflows with side effects | Set on `handoff`, `claude-handoff`, `wait-what`; not on `cleanup-worktrees`, which deletes worktrees, simulators and DerivedData | Partial | Add the flag to `cleanup-worktrees`; keep PR and issue skills model-invocable |
| 13 | Prefer CLIs; a code-intelligence plugin for typed languages | `gh`; one MCP server (`xcode`); `swift-lsp` on | In place | Keep |

#### Giving Claude a check and asking for evidence

| # | Guide point | Repo at `c3f0edf` | Verdict | Action |
|---|---|---|---|---|
| 14 | A command that returns pass or fail | `scripts/quality` prints a gate table, writes `build/quality.json`, exits 0 only when all pass; thresholds only rise | In place | Keep |
| 15 | Ask for evidence | Definition of done, PR template, `parallel-agents` report fields | In place | Keep |
| 16 | A Stop hook that runs the check | `gate-reminder.sh` blocks once per gate run, reminds rather than runs | Partial, deliberate | Keep: `--full` takes 23 to 35 minutes; pre-push and CI enforce |
| 17 | Review by a session that didn't write the code | `reviewing` skill; `claude-code-review.yml` | In place | Keep |
| 18 | Review for correctness, "skip style" | Pass contract leaves style to the gate | In place | Check each brief says "skip style" |
| 19 | Subagents cost tokens; delegate for a fresh view, not a smarter answer | Standard tier: specialist, `code-review` high, Codex, up to three rounds | Partial | Measure, then decide |
| 20 | Spec written before a fresh implementing session | `ub-mode`, `grilling`, Gherkin (0001, 0002) | Partial | Keep |

#### Enforcing rules that can't have exceptions

| # | Guide point | Repo at `c3f0edf` | Verdict | Action |
|---|---|---|---|---|
| 21 | Hooks, deny rules, managed settings for zero-exception rules | 15 deny rules, git hooks, required `ci-gate` | In place | Keep |
| 22 | "Never" rules as deny rules | `SKIP_QUALITY=1` skips `.githooks/pre-push`; `QUALITY_CMD` replaces its gate; neither denied | Partial | Deny both and make the hook refuse them in agent sessions |
| 23 | Enforcing hooks are deterministic | All `type: command` | In place | Keep |
| 24 | `onFailure: "block"` on safety hooks | None; `[ ! -x "$hook" ] \|\| "$hook"` lets a missing script pass | Missing | Add it to the denying PreToolUse hooks |
| 25 | Formatter after edits, plus a scan for shell edits | `format-swift.sh`, `swift-bash-writes.sh`, `swift-bash-edits.sh`, 1,364 lines of hook tests | In place | Keep |
| 26 | Small enforced set; no hooks for preferences | About 26 points; `skill-required.sh` blocks View and test edits until a skill loads | Partial | Measure, then decide on the View and test gates |
| 27 | Sandbox for OS-level limits | None | Missing | Try it on the Mac with Xcode and simulators |
| 28 | Read-only reviewer in `.claude/agents/` | None; reviewers get every tool | Missing | Add `.claude/agents/reviewer.md` with `Read, Grep, Glob` |

#### Defaults, parallel work and unattended runs

| # | Guide point | Repo at `c3f0edf` | Verdict | Action |
|---|---|---|---|---|
| 29 | Allowlist routine commands | 14 allow rules | In place | Keep |
| 30 | Match effort to the task | `reviewing` sets effort per tier; no `max` | In place | Keep |
| 31 | One checkout per parallel session | `parallel-agents`, per-worktree bootstrap and simulator; `.claude/worktrees/` gitignored | In place | Keep |
| 32 | Cap unattended runs | `claude.yml` is owner-only with a read-only token, but has no `--max-turns` | Partial | Add `--max-turns` |
| 33 | Restrict scripted runs | `claude-code-review.yml`: `--setting-sources user`, `gh` reads denied, SHA-pinned actions | In place | Keep |

### Not measured

The always-loaded context (the root file plus about 10,300 characters of skill descriptions), which nested `AGENTS.md` files load in practice, the Bash hook chain's latency (about seven hook processes per Bash call), how often `skill-required.sh` and the Stop hook fire, and the review passes' token cost were counted from files or inferred, not observed. Rows 19 and 26 wait on those numbers.

## Decision

- **Keep** every row marked In place or deliberate. Four departures stay on purpose: the `AGENTS.md`-only layout shared with Codex and T3 Code, the soft Stop hook, the Xcode and Mac rules, and the public-repo trust boundary with its hardened CI workflows. A root `CLAUDE.md` importing `AGENTS.md` is not added: the memory page says nested `AGENTS.md` files stop loading once a `CLAUDE.md` exists, so test it with `/context all` first.
- **Adopted:** every other action in the tables, as the work packages below. Each is one small PR from a fresh session that names this record. Packages A to G need only Linux and CI. H to K need the user's Mac or the user's choice.

| Package | Change | Rows | PR |
|---|---|---|---|
| A | Deny `SKIP_QUALITY` and `QUALITY_CMD`; `.githooks/pre-push` refuses them in an agent session | 22 | gu7araujo/Health-Tracker-App#326 |
| B | `.claude/agents/reviewer.md` with read-only tools; `reviewing` routes Claude passes to it; briefs say "skip style" | 18, 28 | gu7araujo/Health-Tracker-App#328 |
| C | `onFailure: "block"` on the denying PreToolUse hooks; a missing denying hook fails closed | 24 | gu7araujo/Health-Tracker-App#329 |
| D | Root `AGENTS.md`: scope `tdd`, `ub-mode` and the definition of done; coverage line defers to thresholds; single-test command; less bold | 3, 4, 5, 6 | gu7araujo/Health-Tracker-App#327 |
| E | Nested `AGENTS.md`: cut architecture restatement and caps on lint-enforced rules | 1, 5 | gu7araujo/Health-Tracker-App#331 |
| F | `disable-model-invocation` on `cleanup-worktrees`; complete `skills-lock.json`; `/doctor prompt-audit` in `retro` | 6, 10, 12 | gu7araujo/Health-Tracker-App#332 |
| G | `--max-turns` in `.github/workflows/claude.yml` | 32 | gu7araujo/Health-Tracker-App#334 |
| H | Measure on the Mac: `/context all`, `/usage`, `/doctor prompt-audit`, Bash hook timing, nested-file loading | Not measured | Mac |
| I | Keep or soften the View and test gates in `skill-required.sh`, from H's numbers | 26 | user's call after H |
| J | Right-size the Standard review tier for small diffs, from H's numbers | 19 | user's call after H |
| K | Try the sandbox with Xcode, simulators and the MCP bridge | 27 | Mac |

The **PR** column is filled in on this record's own branch as each package's PR opens, before this record merges.

## Why

- The repo already does what the guide weighs most: one pass/fail gate, evidence in every report, "never" rules in hooks and deny rules, and a fresh reviewer. The open items are gaps in that same approach, not a different one.
- Packages A and B are the two places where the repo relies on a prompt for something it enforces in code elsewhere. A Bash deny rule isn't a security boundary (permissions page), so A also changes the hook itself.
- D and E cut always-loaded text the guide says costs attention on every task.
- I, J and K would remove or add enforcement without data. The guide treats a hook or extra review pass as a standing cost, so they wait for H's numbers.
- One small PR per package keeps each review inside one risk tier (`reviewing` skill), and a fresh session per package starts with only that package's context.

## Alternatives considered

- **One PR with every change.** Rejected: guardrail files (`.claude/settings.json`, `.githooks/`) sit in the High review tier and would pull the docs edits up with them.
- **A root `CLAUDE.md` with `@AGENTS.md`.** Deferred: it may stop the nested `AGENTS.md` files loading (row 7).
- **Move nested rules to `.claude/rules/` with `paths:`.** Rejected: Codex and T3 Code don't read that directory.
- **A Stop hook that runs `scripts/quality`.** Rejected: `--full` takes 23 to 35 minutes.

## Revisit when

- The best-practices page changes a recommendation a row above relies on.
- H's numbers show the always-loaded context over 5% of the window, or the Bash hook chain over one second per call.
- A nested `AGENTS.md` stops loading, or Claude Code starts reading `.claude/rules/` alongside `AGENTS.md` for the other tools.
