---
name: issue-tracking
description: File, pick up and close HealthTracker's GitHub Issues, the repo's task tracker. Use when a task won't fit this session or is out of scope for it, when filing a retro row, a your-call decision or a flaky test, when triaging open issues, or when picking up, dropping or closing an issue.
---

# Issue tracking

GitHub Issues hold every task that outlives a session: one issue per task, closed by the PR that does it. A session ends with its deferred work filed, so the next agent picks it up from `gh issue list` instead of from memory.

## When to file

File an issue for:

- a task deferred or out of scope for this session (a follow-up a PR names, a finding left for later);
- each retro row the user approves, each your-call row, and each prompt-audit finding the user asks to act on (`retro` skill, step 3);
- a decision only the user can make (a threshold, an exception, a product trade-off);
- a flaky test, on its first sighting: the run id makes the second sighting provable.

Work that this session's PR finishes goes in that PR's body, not in an issue. A guardrail gap gets an issue only when it falls inside the threat model in `scripts/AGENTS.md`, and the issue names which of its conditions holds.

## Labels

Each issue takes every area label it touches (`ci`, `intents`, `product`; GitHub's `documentation` for docs-only work), plus each of `retro`, `flaky-test`, `your-call` and `cloud` that applies. `in-progress` is never filed: only a claim adds it (section 3). GitHub's defaults (`bug`, `enhancement`, `documentation`, `dependencies`, `github_actions`, `duplicate`, `wontfix`) keep their meanings.

| Label | Means |
|---|---|
| `retro` | Came from a retro: a row or a prompt-audit finding |
| `ci` | CI workflows, `scripts/quality`, hooks, the gate's tools |
| `flaky-test` | A test that passed and failed on the same code |
| `intents` | App Intents, App Shortcuts, `HealthTrackerIntentsUITests` |
| `product` | User-visible app behaviour |
| `your-call` | Blocked on the user's decision; the agent proposes, the user picks |
| `cloud` | A Linux cloud session can finish it, with CI as its only Mac |
| `in-progress` | A session is working on it, named in its claim comment; other sessions skip it |

`cloud` goes on an issue whose fix and whose definition of done (root `AGENTS.md`) need only Linux and a few CI runs (`quality-gate` skill, `CLOUD.md`): scripts, docs, workflows, and Domain or Data code or unit tests with no user-facing scenario to check. It stays off while a `your-call` decision is open, and when an item needs the user's Mac: `RenderPreview` for an edited View, `device-interaction`, another Xcode MCP tool, a new or changed UI test or `Support/` helper (its 20-run pass count, `HealthTrackerUITests/AGENTS.md`), or a diagnosis that iterates on a simulator, such as a flaky UI test or a timing tweak, where each slow CI round trip is one iteration. Unsure means off.

A label missing from the repo: `gh label create <name> --description "<the meaning above>"`.

## 1. Dedupe

```bash
gh issue list --state all --search "<keywords>" --limit 50
```

Search two or three keyword sets (the file, the test, the symptom). An open match gets a comment with the new evidence instead of a new issue; a partial overlap gets a new issue that links it (`Related: #<n>`); a closed match that recurred gets reopened with the new evidence.

**Done when:** each keyword set's results are read, and the task is a comment, a reopen, or a new issue.

## 2. File

```bash
gh issue create --title "<imperative, under 70 chars>" --label <area>[,retro][,your-call|,cloud] --body-file <file>
```

The body, in this order:

- **Problem**: what is wrong or missing, with evidence (PR, commit sha, run id, file:line, the failing output).
- **Proposed action**: the smallest change that fixes it.
- **Done when**: a checkable condition (a test goes red → green, a gate row passes, a count reaches 0). A condition checkable only after the PR merges (the next CI or review run) says so, and that PR uses `Part of #<n>`.
- **Effort**: S < 1 h, M < half a day, L.

A `your-call` issue replaces Proposed action with **Options**: each option with its numbers (the threshold before and after, the coverage it costs, the runtime it saves), the agent's recommendation last.

**Done when:** the issue exists with every section filled, and its number is in the session's report.

## 3. Pick up

A `your-call` issue waits for the user's choice in a comment; once the user picks, remove `your-call`, and add `cloud` if it now applies.

Any other issue is worked by one session at a time, in the cloud or on the user's Mac, and the `in-progress` label is its lock. The commands below use `gh api` (REST), which cloud sessions can reach where `gh issue` and `gh pr` cannot; without `gh`, use the GitHub MCP's matching tools.

1. **Choose** the oldest open issue that `gu7araujo` or one of the repo's bots opened (root `AGENTS.md`, Committing; an issue the user names is the exception), with no `in-progress`, no `your-call` and no open PR that names it. A cloud session also needs `cloud`; a Mac session drops `labels=cloud`:

   ```bash
   gh api 'repos/{owner}/{repo}/issues?state=open&labels=cloud&sort=created&direction=asc&per_page=100' \
     --jq '.[] | select(.pull_request | not) | select(.user.login | IN("gu7araujo", "claude[bot]", "github-actions[bot]", "dependabot[bot]")) | select([.labels[].name] | index("in-progress") or index("your-call") | not) | "\(.number) \(.title)"'
   gh api 'repos/{owner}/{repo}/pulls?state=open&per_page=100' --jq '.[] | select(.user.login | IN("gu7araujo", "claude[bot]", "github-actions[bot]", "dependabot[bot]")) | select(.body // "" | test("#<n>\\b")) | .number'
   ```

   When the user names an issue that carries `in-progress`, tell them who holds the claim. On their go-ahead, end that claim with a `Released: the user handed it to <cloud session | Mac session>` comment, then claim it; without one, wait until the claim is stale (below).
2. **Claim** it before the first commit:

   ```bash
   gh api repos/{owner}/{repo}/issues/<n>/labels -f 'labels[]=in-progress'
   gh api repos/{owner}/{repo}/issues/<n>/comments -f body="Claimed: <cloud session | Mac session>, branch <type>/<name>"
   ```

   Then read the comments again (`gh api repos/{owner}/{repo}/issues/<n>/comments --jq '.[] | "\(.id) \(.created_at) \(.user.login) \(.body)"'`). Only comments by `gu7araujo` or `claude[bot]` count as claims, and only those comments or `gu7araujo` removing `in-progress` (an `unlabeled` event in `gh api repos/{owner}/{repo}/issues/<n>/events`) count as releases. A `Released:` comment or that label removal ends every claim before it; a `Taking over the stale claim from <date>` comment ends only the claim made on that date. When another session's claim that has not ended came before yours, delete yours (`gh api -X DELETE repos/{owner}/{repo}/issues/comments/<id>`), leave the label, and choose again.
3. **Work** it on the branch the claim names (`git switch -c <type>/<name>`), following the root `AGENTS.md` Workflow and Quality Gates through the PR. The PR body's line after its **Origin** line is `Closes #<n>`, so the merge closes the issue; a PR that does part of it says `Part of #<n>` instead. The label stays while the PR is open, and a closed issue may keep it.
4. **Release** it when your session stops the work without closing the issue: it ends before a PR, a blocker or a `your-call` question halts it, or it closes its own PR unmerged.

   ```bash
   gh api -X DELETE repos/{owner}/{repo}/issues/<n>/labels/in-progress
   gh api repos/{owner}/{repo}/issues/<n>/comments -f body="Released: <why>; <branch, PR or findings worth keeping>"
   ```

**Stale claims.** A claim is stale once a day has passed since its claim comment (with none, since its `labeled` event: `gh api repos/{owner}/{repo}/issues/<n>/events`), with no open PR for the issue and no push since to the branch it names (`gh api repos/{owner}/{repo}/branches/<branch> --jq .commit.commit.committer.date`). This also frees an issue whose PR the user closed, or whose `Part of #<n>` PR merged, after its session ended. Take one over by commenting `Taking over the stale claim from <date>`, then claim it as step 2 says. A claim with an open PR stays until that PR closes.

**Done when:** the issue carries `in-progress` and yours is the only claim that has not ended, or you chose another issue.

## 4. Close

An issue closes when its PR merges, or, for a post-merge Done when, once that check passes. Any other close carries a comment saying why: `gh issue close <n> --reason "not planned" --comment "<why>"` for a wontfix, or `--comment "Duplicate of #<m>"` for a duplicate.

## The weekly auto-issue

A red scheduled run of `.github/workflows/weekly.yml` opens an unlabelled issue titled `Weekly quality gate failed`, or comments on the open one. A green one with a retry opens or comments on `Weekly quality gate passed on retry`, labelled `flaky-test` when a test (not only a runner error) passed on its retry, with those tests listed. Triage it like any other: add `ci` (and `flaky-test` when a re-run passes), read the linked run through the `quality-gate` skill's CI section, and close it with the fixing PR's `Closes #<n>`.
