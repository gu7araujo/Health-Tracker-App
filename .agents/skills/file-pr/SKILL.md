---
name: file-pr
description: File a concise HealthTracker pull request - title, description and merge risk a reviewer understands in one read. Use when opening a PR, when rewriting an existing PR's title or description, or when asked how risky a PR is to merge.
---

# File PR

Pushing, when to open the PR and watching its CI live in the `quality-gate` skill, section 6. This skill writes what the reviewer reads.

## 1. Check the branch

```bash
gh pr view --json url,state 2>/dev/null   # a PR for this branch already exists: edit it with `gh pr edit`
git fetch origin main && git diff --stat origin/main...HEAD
```

Read the diff against `origin/main` and compare it with the goal: every file traces to the request, and nothing the request needs is missing.

**Done when:** you know whether to create or edit, and the diff matches the goal.

## 2. Write the title

PR titles become the squash commit message, so follow the history's convention, `type(scope): summary` (`git log --oneline -15 origin/main`, `gh pr list --state merged -L 10`). Make the summary say why the change matters to a user or developer, in plain words:

BAD
> ❌ fix(data): decode Mood with decodeIfPresent

GOOD
> ✅ fix(data): stop losing a day's log when an old file has no mood

## 3. Write the description

Fill `.github/pull_request_template.md`; its comments say what each section holds.

Start the body with the **Origin** line, `Origin: <where the work started>; Machine: <where it ran>`.

- **Origin:** a Project (its name), a scheduled routine (its name: the `list_triggers` entry whose prompt opened this session), or a Claude Code session from Claude Desktop, from Duet, or local in a terminal.
- **Machine:** cloud on its environment, by name (`get_environment` returns it, such as `My app` or `Default`), or locally on the machine (the MacBook Air).

In a cloud session, `get_session` gives `origin` and `environment_id`, and `get_environment` gives the environment's name. A session with no `claude-code-remote` tools runs locally; a cloud session attached to the Mac through Remote Control names both. When a value is still unknown, ask the user.

> ✅ Origin: Claude Code session from Claude Desktop; Machine: Cloud, `My app` environment

Open **Summary** with the problem in a sentence or two, told from the user's original prompt, then the solution in a sentence. The implementation inventory goes after, only where a reviewer needs it:

BAD
> ❌ Changed `DayDataRepository.add(_:)` to resolve the date through `Calendar.current.startOfDay(for: selectedDate)` instead of `Date.now`. Added `selectedDate` to `AddWaterUseCase`, updated `WaterViewModel` and its mock.

GOOD
> ✅ Water logged while looking at yesterday landed on today. Now it lands on the day you're looking at.

Every number in the description or a commit message (a count, a score, a before and after) comes from a command you ran: name that command beside it, or label the number an estimate.

A new feature gets the Gherkin scenarios it was built from in **Scenarios**, each with the test that covers it (`tdd` skill).

A change a screen shows gets its captures in **Visual proof**: `visual-proof` skill.

Any step the user must take by hand after merging (a pasted script, a setting, a command on the Mac) goes in **After merge**, the template's last section, one step per line, and in your report. Leave `Nothing` there only when merging finishes the change.

Delete the template's comments and any line that does not apply.

**Done when:** the body opens with the **Origin** line, **After merge** lists every step left to the user or says `Nothing`, **Merge risk** holds the section 4 assessment, **Quality gate** holds the table from the last `scripts/quality` run, **How verified** carries the Definition of done evidence that applies, every number in the body names its command or is labeled an estimate, and a reviewer who never saw the conversation knows from the first two sentences what was wrong and what changed.

## 4. Assess merge risk

The user merges every PR, nightly ones included, and reads **Merge risk** first to decide how closely to look. Assess the diff against `origin/main` after review and the gate, since **Verification** rests on their evidence. Asked about someone else's PR, read its diff and body the same way and reply in this format.

Fill the template's **Merge risk** section in this format, with every category:

```
**Merge risk: <low|medium|high>**

**<Category>:** <verdict>
- <a gap that raises risk, linking the file or line>
```

A category with no gap is its verdict line alone.

Categories, verdicts, and what the low-risk verdict means:

- **Alignment (poor ⚠️ / decent 👀 / good ✅):** the diff does what the Summary and its issue say. Every behaviour assumption and drive-by change is named in the body.
- **Impact (large ⚠️ / medium 👀 / small ✅):** the scope is contained and away from sensitive paths.
  - Blast radius: what else the change reaches. A use case or `HealthStatus` rule change re-rates every past day; a `MainViewModel` change reaches every screen; a shared string key changes both locales.
  - Sensitive paths carry outsized risk at any diff size. Flag each one touched:
    - **Saved data:** the persisted JSON shape (the `Data/AGENTS.md` Data Migrations policy), `Data/Migration/`, and the load and save path in `Data/DataSources/`. A decode failure that falls back to empty data and is then saved wipes a user's log.
    - **Capabilities and permissions:** `HealthTracker.entitlements` (iCloud container, app group), `Info.plist`, notification authorization.
    - **The frozen intent contract** (`Presentation/Intents/AGENTS.md` rule_1): Siri and Shortcuts store intent names, `AppEnum` raw values and phrases.
    - **Guardrails:** the paths `reviewing` lists for the High tier under `.github/`, `.githooks/`, `scripts/`, `.claude/`, lint and Periphery config, and any loosened threshold or baseline.
    - **Dependencies:** a new package or a pinned-tool bump.
  - Call out anything that widens access, weakens validation or logs a user's health data.
- **Verification (poor ⚠️ / decent 👀 / good ✅):** the behaviour is proven by the root `AGENTS.md` Definition of done evidence.
  - A change a user sees or hears needs end-to-end proof: the scenario in `en` and `pt-BR` (UI test, AppIntentsTesting or `device-interaction`), and for a change a screen shows, the **Visual proof** section. A change that could slow a screen needs an `xctrace` before and after. Missing proof is ⚠️; a cloud session that could not run the simulator says so here.
  - A saved-data change needs a test that loads a file in the old shape.
  - Edge cases are tested or named as untested. When only a description covers one, read the code and link it.
- **Rollback cost (high ⚠️ / medium 👀 / low ✅):** a revert undoes the change. Reverting code is a two-way door. One-way doors: a migration that rewrites users' files or sets its `UserDefaults` flag, anything that deletes or overwrites saved days, a removed or renamed intent, `AppEnum` value or phrase, and anything that reaches users' iCloud copies on other devices.
- **Error detection (poor ⚠️ / decent 👀 / good ✅ / N/A ✅):** the app has no backend or crash reporting, so a failure surfaces only through a test or a user. A swallowed error is the risk to look for: a `catch` that returns an empty default, a `try?` on a load or save, a fallback that hides a decode failure. Each one in the diff is a gap unless a test pins it.

Score each verdict ⚠️ = 3, 👀 = 2, ✅ = 1. Weights: Impact 2, Verification 2, Rollback cost 1.5, Error detection 1, Alignment 1. Score = Σ(score × weight) / Σ(weights): low below 1.5, medium from 1.5 to below 2.25, high from 2.25. Keep the score and its arithmetic out of the PR.

**Done when:** every category has a verdict, every sensitive path the diff touches is named under Impact, and the overall level matches the score.

Adapted from the `merge-risk` skill in `warpdotdev/common-skills`.

## 5. Open it

Open it once the gate `quality-gate` section 6 names is green: push (`git push -u origin HEAD`, with that section's timeout), then `gh pr create --title ... --body-file ...` (or `gh pr edit`), ready for review. Continue at section 6 to watch CI.

**Done when:** `gh pr view --json title,body,isDraft` shows your title and body with `isDraft` false, and the user has the link.
