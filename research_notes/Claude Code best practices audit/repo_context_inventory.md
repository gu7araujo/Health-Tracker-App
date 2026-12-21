# Repo agent-context inventory: Health-Tracker-App vs the Claude Code best-practices guide

Scope: how `/home/user/Health-Tracker-App` gives context and instructions to Claude Code (and other agents), measured on 2026-12-21 at commit `c3f0edf`. All "sources" below are repo-relative file paths (read directly with `wc`, `ls`, `grep`, `cat`) or the guide at https://code.claude.com/docs/en/best-practices (fetched the same day). Nothing in the repo was changed.

## Q1. Memory files: CLAUDE.md vs AGENTS.md, how they load, sizes, contents, emphasis

### Takeaway
There is no `CLAUDE.md` anywhere in the repo. All memory lives in 10 `AGENTS.md` files (root + 9 nested, 6,482 words in total). Claude Code reads the root `AGENTS.md` natively because no `CLAUDE.md` exists. Nested files load when the Read tool opens a file under them, and a custom hook points to them on Bash reads and first edits. The root file is 103 lines, under the guide's 200-line ceiling. Much of it is workflow procedure and routing tables rather than the short "commands / conventions / gotchas" shape the guide shows.

### Cited Findings
**Loading mechanism**
- `find . -name CLAUDE.md` returns nothing. The only memory files are `AGENTS.md` (10 files) plus `.agents/skills/quality-gate/CLOUD.md` (16 lines, 376 words, a skill reference, not a memory file). — repo listing
- The guide says: "If your repo already has an `AGENTS.md`, Claude reads it until you add a `CLAUDE.md` or `CLAUDE.local.md`. To have Claude read both, import `AGENTS.md` into the file you add." — [Guide](https://code.claude.com/docs/en/best-practices)
- No `@path` imports appear in any `AGENTS.md` (`grep '@…\.md'` finds no matches). — repo grep
- Root `AGENTS.md` describes the loading itself: "Claude Code loads it on the first Read there, and a hook names it on a first edit or Bash read; read it yourself when you plan a change or review from a diff." — `AGENTS.md` (Repo Map)
- The hook is `.claude/hooks/layer-docs.sh` (PreToolUse on Edit|Write|MultiEdit|Xcode writes and on Bash). Its header explains why it exists: "Claude Code loads a nested AGENTS.md only when the Read tool opens a file under it, so an agent that reads code through Bash never sees it." On a first edit it names the layer doc and the skill to call, for example `Skill("swiftui-specialist")` for Presentation. (Observed live in this session: a Bash read of `scripts/` produced "Reading scripts: its rules are in scripts/AGENTS.md".) — `.claude/hooks/layer-docs.sh`, `.claude/settings.json`
- CI review works around the missing `CLAUDE.md`. `.github/workflows/claude-code-review.yml` copies every `*/AGENTS.md` to a sibling `CLAUDE.md`, and copies `scripts/AGENTS.md` into `.github/CLAUDE.md` and `.githooks/CLAUDE.md`, because "The code-review plugin checks CLAUDE.md files only … and this repo keeps its rules in AGENTS.md (#62)". The prompt says "the root AGENTS.md stands in for the root CLAUDE.md". — `.github/workflows/claude-code-review.yml` lines 53–78

**Sizes (lines / words)**

| File | Lines | Words |
|---|---|---|
| `AGENTS.md` (root, loaded every session) | 103 | 1,323 |
| `HealthTracker/Domain/AGENTS.md` | 43 | 471 |
| `HealthTracker/Data/AGENTS.md` | 56 | 675 |
| `HealthTracker/Presentation/AGENTS.md` | 81 | 731 |
| `HealthTracker/Presentation/Intents/AGENTS.md` | 34 | 480 |
| `HealthTrackerTests/AGENTS.md` | 46 | 514 |
| `HealthTrackerUITests/AGENTS.md` | 41 | 1,009 (lines are very long paragraphs) |
| `HealthTrackerIntentsUITests/AGENTS.md` | 12 | 376 |
| `scripts/AGENTS.md` | 33 | 577 |
| `docs/decisions/AGENTS.md` | 39 | 326 |
| **Total** | **488** | **6,482** |

- The guide on length: "The memory guide recommends staying under 200 [lines]". — [Guide](https://code.claude.com/docs/en/best-practices)

**What the root AGENTS.md contains** (sections, in order) — `AGENTS.md`
1. A one-paragraph project summary ("SwiftUI and Swift 6 … Clean Architecture, with Domain, Data and Presentation layers").
2. **Repo Map**: a 9-row table mapping directories to nested `AGENTS.md` files, plus 2 file pointers.
3. **Workflow**: a 6-step loop. It opens with `Skill("tdd")` ("Follow it always"), plans with `Skill("ub-mode")`, then red, green, `simplify`, `scripts/quality --fast`, a fresh-context review via the `reviewing` skill, and `scripts/quality --full`. It adds a 5-item **Definition of done** (red evidence, gate table, en+pt-BR scenario, visual proof, review passes), "Aim for near-total coverage", and three "tight change" style rules (Think first / Simplest thing that works / Surgical).
4. **Delegating**: orchestrator role, `parallel-agents` skill, "at most two build or test", and an end-of-turn status format (Goal/Done/Next/Needs you).
5. **Building and Validating**: a table by harness (main session = Xcode MCP; subagent = `scripts/quality`; cloud = CI). It also covers the `PBXFileSystemSynchronizedRootGroup` gotcha and "Edit files with Edit or Write: the hooks run on those".
6. **Skill and tool routing**: an 8-row "when → call" table (unslop before first reply, swift-concurrency on Sendable diagnostics, app-copy, device-interaction, DocumentationSearch, XcodeRefreshCodeIssuesInFile, LSP, RunCodeSnippet).
7. **Quality Gates**: `scripts/quality` as the one gate, and lowering thresholds/baselines/silencers is "the user's call".
8. **Data Migrations**: a pointer to `Data/AGENTS.md`.
9. **Committing**: bootstrap, branch-first, the public-repo trust boundary (which accounts' text is instructions), `gh`, PRs ready for review, issues, retro.

Against the guide's include-list ("exact test, typecheck, and lint commands… places where the code is misleading… decisions that aren't in the repo… anything you've had to correct twice"): the commands (`scripts/quality --fast|--full`, `scripts/bootstrap`) and non-obvious decisions (trust boundary, user merges, threshold changes are the user's call, PBX sync gotcha) are present. There is no explicit "run one test" command in the root; that lives in the `cli-test` skill and the README. — `AGENTS.md`; [Guide](https://code.claude.com/docs/en/best-practices)

**What the nested files contain**
- `HealthTracker/Domain/AGENTS.md`: the full health-status algorithm (calling itself "its single source of truth"), with thresholds such as "water ≥ 1.8L; total workout ≥ 30 min". It also has 4 `<rule_N>` blocks: PARSE, DON'T VALIDATE; TOLERANT DECODE AT THE ENTITY; DOMAIN OWNS NO FRAMEWORKS (enforced by SwiftLint `domain_no_ui_frameworks`); DOMAIN TESTS.
- `HealthTracker/Presentation/AGENTS.md`: the data-flow diagram `View → ViewModel → Use Case → Repository → DataSource`, the two `MainViewModel` initializer signatures in a code block, a localization key-prefix table, a Periphery/iOS 27 `@State` gotcha, and 3 rules (STATELESS SECTION VIEWS, RULE OF THREE, PRESENTATION TESTS).
- `HealthTrackerUITests/AGENTS.md`: 6 rules with dense gotchas, e.g. "XCUITest can lose a launch that succeeded", an "Activation point invalid…" calendar-strip workaround, `MainActor.assumeIsolated` + `nonisolated(unsafe)` for `setUpWithError`, and 20-run flake checks.
- `scripts/AGENTS.md`: a script map and a threat model. `docs/decisions/AGENTS.md`: the decision-record protocol (see Q5).
- Several rules cite their mechanical enforcement: SwiftLint custom rules (`ui_tests_no_sleep`, `no_hardcoded_locale`, `presentation_no_data_layer`…) and fitness scripts (`localization-parity.sh`, `accessibility-ids.sh`). The README maps each lint rule back to the AGENTS.md rule it enforces. — `README.md` lines 206–256

**Emphasis**
- `IMPORTANT`, `MUST` and `CRITICAL` appear 0 times across all 10 `AGENTS.md` files and all `SKILL.md` files. — repo grep
- Bold is heavy: the root has 48 `**` markers (24 bold spans); the nested files have 8–26 markers each. Nested rules use ALL-CAPS headings inside XML-style `<rule_N>` tags (e.g. "**WAIT, NEVER SLEEP**", "**PARSE, DON'T VALIDATE**"). "never" appears 2× in root and 6× each in Presentation and UITests; "always" appears 1× in root ("Follow it always: call `Skill("tdd")` first"). — repo grep
- The guide says: "Add IMPORTANT or ALL CAPS to instructions Claude keeps missing" is advice that is now gone. "Current ones follow a plainly worded line, and piling on emphasis mostly makes Claude over-apply the rule." — [Guide](https://code.claude.com/docs/en/best-practices)

**Inferable-from-code / architecture content**
- The guide lists "Describe your architecture and file layout in `CLAUDE.md`" as advice that is now gone: "Claude reads the repo itself. Only write down what isn't in there." — [Guide](https://code.claude.com/docs/en/best-practices)
- Candidates in this repo: the root's "Clean Architecture, with Domain, Data and Presentation layers" sentence and the Repo Map's parenthetical descriptions; Presentation's data-flow diagram and the verbatim `MainViewModel` init signatures; Domain's status-rule description, which restates logic present in `DayData.status`. Mitigating factor: the Repo Map's main job is routing to nested docs, which the loading mechanism needs, not describing layout. — `AGENTS.md`, `HealthTracker/Presentation/AGENTS.md`, `HealthTracker/Domain/AGENTS.md`

**Duplication across agent docs** (count of `AGENTS.md`/`SKILL.md`/`CLOUD.md` files containing the phrase)
- `scripts/quality --full`: 10 files; `red → green`: 8; `Data Migrations`: 8; "is the user's call": 7; `paths-ignore`: 5; `unslop`: 5; `RenderPreview`: 4. Most are short cross-references, not copied paragraphs. — repo grep
- The swiftui-specialist requirement is stated in 3 places: root routing (via layer docs), `Presentation/AGENTS.md`, and enforced by `skill-required.sh` / `layer-docs.sh`. — `HealthTracker/Presentation/AGENTS.md`, `.claude/hooks/skill-required.sh`

**Freshness**
- 9 commits have touched the root `AGENTS.md`. The latest is `40cf5cf` (#301, ub-mode planning + test-assert fitness), and the repo HEAD is #322 (2026-12-21), so the docs are actively maintained. `HealthTracker/Data/AGENTS.md` and `Presentation/AGENTS.md` have working-tree mtimes from today. — `git log -- AGENTS.md`

### Inferences
- The `AGENTS.md`-only choice is deliberate and cross-tool (Codex, T3 Code read the same files; see Q6). Per the guide it works without a `CLAUDE.md`. Adding a `CLAUDE.md` containing `@AGENTS.md` would be the guide-sanctioned way to load both, and might let the CI copy-to-CLAUDE.md step be simplified. Whether the code-review plugin would follow imports is unverified.
- The root is short by line count (103), but its content leans toward mandatory process: a 6-step workflow, a 5-item definition of done, and an 8-row skill-routing table with "call X first" rules. That is the "every line takes attention on every task" cost the guide warns about. Small tasks (a one-line doc fix) still read "Follow it always: call `Skill("tdd")` first". There is also a mild tension between "Simplest thing that works … nothing speculative" and "Aim for near-total coverage: every public function, file and edge case earns a test".
- No shouting keywords, but ALL-CAPS rule titles plus heavy bold amount to emphasis by another name. Many of these rules are already enforced by SwiftLint and fitness scripts, which matches the guide's "turn it into a hook or deny rule" advice. The caps may now be redundant.
- The nested UITests and Data files hold the guide's most valued content type: misleading code and gotchas learned the hard way.

### Gaps
- I didn't verify at runtime which nested `AGENTS.md` files Claude Code actually loaded (no `/context` run). The loading claims come from the repo's own docs and hook comments plus the guide.
- I didn't verify line by line whether the Domain status-rule text still matches the Swift implementation (Swift source was out of scope).

## Q2. Skills: inventory, provenance, sizes, descriptions, invocation control

### Takeaway
31 skills are exposed to Claude Code via `.claude/skills/`. 30 are symlinks into `.agents/skills/` (shared with other agents) and 1 is Claude-only (`cleanup-worktrees`). Provenance is tracked per skill in `.agents/skill-sources.json`: 15 repo-written, 6 Xcode-exported, 7 from mattpocock/skills via the skills CLI, 3 copied/adapted. Descriptions are consistently trigger-focused ("Use when…"). 3 skills use `disable-model-invocation: true`. Heavy Apple reference material sits behind short SKILL.md files (progressive disclosure). The always-loaded description text totals about 10.3k characters.

### Cited Findings
- `.claude/skills/` holds 30 relative symlinks `-> ../../.agents/skills/<name>` plus one real directory, `cleanup-worktrees` (described in skill-sources.json as "Claude Code only, no .agents copy"). — `ls -la .claude/skills`, `.agents/skill-sources.json`
- Provenance (`.agents/skill-sources.json`, fields origin/source/upstream/base/edits):
  - **repo (15)**: agent-docs-placement, app-copy, babysit-pr, cleanup-worktrees, cli-build, cli-test, file-pr, issue-tracking, managing-skills, mock-sim-data, parallel-agents, quality-gate, retro, reviewing, visual-proof.
  - **xcode (6, `xcrun agent skills export`)**: app-intents-specialist, app-intents-whats-new-27, device-interaction, swiftui-specialist, swiftui-whats-new-27, xctrace. Local edits are logged, e.g. "description cut to trigger categories".
  - **skills-cli (7, mattpocock/skills)**: claude-handoff, diagnosing-bugs, grilling, handoff, tdd, wait-what, writing-for-agents.
  - **copy (3)**: pr-post-audit (akitaonrails/my-skills@1aba042), ub-mode (unclebob/ub-mode@3da62bf), unslop (cursor/plugins@3dbd22f).
- `skills-lock.json` (version 2) pins the 7 skills-CLI skills. Some entries have no `commit` (handoff, tdd, wait-what, writing-for-agents) and two have an empty `computedHash` (tdd, wait-what), so their pins are incomplete. — `skills-lock.json`
- `disable-model-invocation: true` is set on 3 skills: `claude-handoff`, `handoff` and `wait-what`. They don't appear in the model-visible skill list. — `.agents/skills/*/SKILL.md` frontmatter grep
- The guide on this: "For a workflow with side effects… add `disable-model-invocation: true`. Claude then can't start the skill on its own". — [Guide](https://code.claude.com/docs/en/best-practices)
- Largest SKILL.md bodies: device-interaction 198 lines / 2,044 words; quality-gate 166 / 2,773 (+CLOUD.md, 3,149 words with references); ub-mode 143 / 1,277; diagnosing-bugs 140 / 1,640; writing-for-agents 82 / 1,886. Smallest: wait-what 7 / 64; handoff 18 / 156; cli-build 20 / 168. — `wc` on each `SKILL.md`
- Large reference sets behind small entry files: swiftui-specialist has a 19-line SKILL.md but 22,580 words across 10 files; app-intents-whats-new-27 has 37 lines but 16,943 words across 15 files; app-intents-specialist 15,553 words across 15 files; swiftui-whats-new-27 6,979 words across 8 files; xctrace 3,490 words across 3 files. — `find -L .claude/skills/<name> -name '*.md' | xargs wc -w`
- The guide on why skills suit this: "it sees the name and description in every session, but only reads the full file when the task calls for it", and "The CLAUDE.md rule applies to skills too: only write down what Claude can't find on its own." — [Guide](https://code.claude.com/docs/en/best-practices)
- Descriptions are trigger-focused, e.g. reviewing: "Use at Workflow step 5, whenever a change is ready for review, when briefing a review subagent…"; cli-build: "the fallback once an Xcode MCP build call has returned an error you can quote". The total frontmatter `description` text across the 31 SKILL.md files is about 10,322 characters. — frontmatter extraction
- Skills are tied to deterministic enforcement. `.claude/hooks/skill-required.sh` refuses edits to `Presentation/Views/*.swift` until `swiftui-specialist` is loaded, to `HealthTrackerTests/*.swift` until `swift-testing-expert` is loaded, and to anything under `.agents/skills`/`.claude/skills`/`skill-sources.json`/`skills-lock.json` (or `npx skills add…`) until `managing-skills` is loaded. Load state is recorded by `skill-loaded.sh` (PostToolUse on Skill). — `.claude/hooks/skill-required.sh`, `.claude/settings.json`
- Meta-skills govern the docs themselves: `agent-docs-placement` ("Decide where an instruction for agents belongs… root AGENTS.md, a directory's AGENTS.md, a skill, a lint rule or check, the README, or nowhere"), `writing-for-agents`, `managing-skills`, `retro` (proposes doc / lint-rule changes after merged PRs). — `.agents/skills/*/SKILL.md`

### Inferences
- Provenance tracking (skill-sources.json with upstream, base and edits) is unusually thorough and makes upstream updates auditable. Incomplete lock entries are a small hygiene gap.
- The Apple reference skills follow progressive disclosure well. The two biggest procedural skills (quality-gate, device-interaction) are the candidates for splitting into references if trimming is wanted.
- About 10k characters (roughly 2.5k tokens) of descriptions load every session, on top of the 1,323-word root. That's modest, but 31 skills is a lot of routing surface, and several descriptions overlap (cli-build/cli-test vs quality-gate; swiftui-specialist vs swiftui-whats-new-27; handoff vs claude-handoff).
- Side-effecting procedures such as babysit-pr, file-pr, cleanup-worktrees (deletes worktrees, simulators and DerivedData) and issue-tracking are model-invocable. The guide suggests `disable-model-invocation` for workflows with side effects. Whether that's desirable here depends on the repo's autonomous-agent design.

### Gaps
- I didn't measure the actual token cost of the skill listing in a live `/context` session.

## Q3. Subagents

### Takeaway
There are no custom subagent definitions (`.claude/agents/` does not exist). Subagent use is fully procedural, driven by the `parallel-agents` and `reviewing` skills with briefs written at call time. Review is always done by fresh-context subagents, as the guide recommends. Read-only reviewer limits and cheaper models aren't enforced through agent definitions.

### Cited Findings
- `ls .claude/agents` gives "No such file or directory". — repo listing
- Root `AGENTS.md` Workflow step 5: "Review the diff in a fresh-context subagent, never in the session that wrote it: `reviewing` skill." Delegating: the main session is "the orchestrator", with "at most two build or test" subagents at once. — `AGENTS.md`
- `reviewing` skill: risk tiers. Docs gets `code-review` at low. Standard gets a Specialist pass, then `code-review` at high, then Codex. High adds `code-review` at xhigh and `security-review`. "Claude passes… each in a subagent with fresh context (the Agent tool), briefed as a cold start". Up to 3 convergence rounds, then "stop and rethink the approach with the user". The skill also defines a "pass contract" (scope, criteria, format). — `.agents/skills/reviewing/SKILL.md`
- `parallel-agents` skill: hand a subagent "any step it needs back only as a conclusion: a broad search, a long log, a review pass, an independent slice". Brief "as a cold start: the goal, the files, the constraints, its done-criterion, and the shape of the report". It defines implementer report fields (`scenario_tests`, `red_evidence`, `green_evidence`, `scenario`, `visual_proof`, `skills_loaded`) and has a harness-routing table with Claude Code CLI vs T3 Code columns. — `.agents/skills/parallel-agents/SKILL.md`
- The guide: "A fresh reviewer does help, because it hasn't seen your reasoning". It suggests a `.claude/agents/reviewer.md` with only `tools: Read, Grep, Glob` ("that limit is enforced by Claude Code rather than requested in a prompt") and `model: haiku` for simple jobs. It warns that subagent cost "is mostly tokens… a fresh subagent first has to gather context… it can end up slower". — [Guide](https://code.claude.com/docs/en/best-practices)

### Inferences
- The fresh-context review practice matches the guide. The repo could codify its review passes as `.claude/agents/*.md` with tool restrictions (read-only) and, for docs-tier passes, a cheaper model, instead of relying on prompt text.
- The Standard and High tiers run 3–5 reviewer passes per round, up to 3 rounds. That is a significant token cost the guide flags. It's a deliberate quality trade-off worth reviewing for small diffs.

### Gaps
- I couldn't measure actual subagent token usage (no `/usage` data available here).

## Q4. MCP, plugins, settings, hooks

### Takeaway
There is one project MCP server (`xcode`, via `xcrun mcpbridge`). Three plugins are enabled, including `swift-lsp`, which is a code-intelligence plugin of the kind the guide recommends. `.claude/settings.json` carries 15 deny rules, 14 allow rules and 11 hook registrations across 6 events, including a Stop hook. Deterministic enforcement is the repo's strongest guide-aligned area.

### Cited Findings
- `.mcp.json` declares one server, `xcode`, with command `xcrun`. `.codex/config.toml` declares the same server (`args = ["mcpbridge"]`). `settings.json` has `"enabledMcpjsonServers": ["xcode"]` and allows `mcp__xcode`. In this Linux cloud session the server failed with "Executable not found in $PATH: xcrun", which the root AGENTS.md anticipates with its "Cloud session (Linux, no Xcode)" row. — `.mcp.json`, `.codex/config.toml`, `.claude/settings.json`
- `enabledPlugins`: `swift-lsp@claude-plugins-official: true`, `swift-concurrency@swift-concurrency-agent-skill: true`, `swift-testing-expert@swift-testing-agent-skill: true`, `swiftui-expert@swiftui-expert-skill: false`, `swift-api-design-guidelines@swift-api-design-guidelines-skill: false`. `scripts/cloud-setup` installs the third-party plugins for cloud sessions. — `.claude/settings.json`, `scripts/AGENTS.md`
- The guide: "if you work in a typed language, a code intelligence plugin lets Claude jump straight to a definition"; and "Each connected server adds its tool names and instructions to the context, so it's worth turning off the ones you don't need". — [Guide](https://code.claude.com/docs/en/best-practices)
- Deny rules (15): `--no-verify`/`-n`, `git -c core.hooksPath`, pushes to main, force pushes, `git reset --hard`, `sudo`, `gh pr merge`. Allow rules (14): swiftlint, swiftformat, xcbeautify, `scripts/quality*`, `scripts/tests/run*`, `scripts/doctor*`, `scripts/bootstrap*`, `scripts/fitness/*`, `xcrun simctl`, read-only `gh pr/run` views, `mcp__xcode`. — `.claude/settings.json`
- Hooks (10 executable scripts + `lib.sh` in `.claude/hooks/`), registered on: SessionStart (`bootstrap-check.sh`: prints "run scripts/bootstrap" when pinned tools are missing); Stop (`gate-reminder.sh`); PreToolUse on edits (`layer-docs.sh`, `skill-required.sh`); PreToolUse on Bash (`layer-docs.sh`, `xcodebuild-runner.sh`, `swift-bash-edits.sh`, `swift-bash-writes.sh`, `skill-required.sh`); PostToolUse (`format-swift.sh` on edits, `concurrency-skill.sh` on build/test, `swift-bash-writes.sh`, `skill-loaded.sh` on Skill); PostToolUseFailure (`concurrency-skill.sh`, `swift-bash-writes.sh`). — `.claude/settings.json`
- `gate-reminder.sh` (Stop) blocks the stop "once per session and gate run" when a changed `.swift` file is newer than the last green `build/quality.json`. It is silent without `xcrun` (cloud). — `.claude/hooks/gate-reminder.sh`
- The guide recommends exactly this: a Stop hook for the check, a PostToolUse formatter on Edit|Write, and PreToolUse blocks for protected operations. It also says "keep the enforced set small… If you ever find yourself at forty of them, most are probably preferences" and "if you have hooks for things that are only preferences, delete them". — [Guide](https://code.claude.com/docs/en/best-practices)
- Git-level enforcement backs this up: `.githooks` refuse commits and pushes to main and run `scripts/quality --fast` before pushes. — `AGENTS.md` Committing, `README.md` lines 266–285

### Inferences
- The repo moves many "never" rules out of prose into deny rules, hooks and git hooks, which is the guide's central recommendation. About 25 enforcement points sit below the guide's "forty" warning threshold.
- Two hooks enforce process rather than safety: `skill-required.sh` (must load a skill before editing) and the `layer-docs.sh` reminders. The guide would class mandatory skill-loading as closer to preference. The repo treats it as zero-exception.
- `gate-reminder.sh` only fires once per gate run and is a reminder, not a hard loop. That's a softer version of the guide's Stop-hook example, chosen to avoid long gate runs repeating.

### Gaps
- I didn't read the hook scripts' full bodies beyond their headers (layer-docs, gate-reminder, skill-required and bootstrap-check were read in part).

## Q5. docs/decisions and README: how decisions are recorded for agents

### Takeaway
`docs/decisions/` is a lightweight ADR system with an agent-facing protocol: read the existing records before researching, and write one when a question settles. There are 5 records so far. The README (385 lines) is explicitly the human guide and points agents to `AGENTS.md` and the skills.

### Cited Findings
- `docs/decisions/` holds `0001-gherkin-specs.md`, `0002-gherkin-in-briefs-and-prs.md`, `0003-quality-gate-and-ci.md`, `0004-test-quality-and-dead-code-tools.md`, `0005-ub-mode-and-quality-tools.md` and `AGENTS.md`. — repo listing
- `docs/decisions/AGENTS.md`: "Before researching such a question… list this directory and read every record on the same topic". If a record exists and no "Revisit when" condition has happened, "answer from it and cite its file". The template has Status (Proposed until the user decides), Date, Question, Background, Decision, Why, Alternatives considered, Revisit when. "After it merges, edit only its Status line." — `docs/decisions/AGENTS.md`
- The root Repo Map routes to it: "`docs/decisions/` (settled questions: read before researching one or writing a record)". — `AGENTS.md`
- README line 5: "This README is the human guide to building, testing and the quality gate. AI agents get the same rules from AGENTS.md and the skills in `.agents/skills/`." It has a "Working with AI agents" section (lines 333–347) that explains the deny rules, the format hook, and PR and CI flow for humans. — `README.md`
- The guide's include-list covers "Decisions that aren't in the repo". — [Guide](https://code.claude.com/docs/en/best-practices)

### Inferences
- The decision records put "decisions that aren't in the repo" into the repo without loading them every session, which is a good fit with the guide. The "Revisit when" field guards against staleness.
- The README and AGENTS.md split audiences cleanly. The README duplicates some agent facts (deny-rule list, done definition) for humans, which is intentional.

### Gaps
- I didn't read the content of the 5 records.

## Q6. Other agent tools sharing these docs (.codex/, t3.json)

### Takeaway
The setup is built to be multi-agent. `AGENTS.md` and `.agents/skills/` are tool-neutral and shared by Claude Code, Codex and T3 Code. `.claude/` holds only Claude-specific glue (symlinks, settings, hooks).

### Cited Findings
- `.codex/config.toml`: `approval_policy = "on-request"`, `approvals_reviewer = "auto_review"`, `sandbox_mode = "workspace-write"`, and the same `xcode` MCP server. — `.codex/config.toml`
- `t3.json` (T3 Code): one script, "Bootstrap" → `scripts/bootstrap`, `runOnWorktreeCreate: true`. — `t3.json`
- The `reviewing` skill uses Codex as a review pass (`codex review -c model_reasoning_effort="xhigh" --uncommitted`, or a T3 `delegate_task` to a Codex model). The `parallel-agents` skill has a T3 Code column ("Under T3 Code (`CLAUDE_CODE_ENTRYPOINT=t3-code`), its column overrides any other tool a skill names"). — `.agents/skills/reviewing/SKILL.md`, `.agents/skills/parallel-agents/SKILL.md`
- CI `paths-ignore` treats `**/*.md`, `.agents/**`, `.claude/skills/**`, `.codex/**` and `t3.json` as docs/agent config. — `.github/workflows/ci.yml` line 17
- The guide says AGENTS.md is read when there is no CLAUDE.md, and the shared-file pattern is to import AGENTS.md into CLAUDE.md. — [Guide](https://code.claude.com/docs/en/best-practices)

### Inferences
- Keeping `AGENTS.md` as the single source and symlinking skills avoids duplicate memory files across tools. This is a well-done part of the setup. The cost is Claude-specific workarounds: the layer-docs hook for nested loading and the CI CLAUDE.md copies.

### Gaps
- None material.

## Cross-cutting observations (over-specification, contradictions, bloat, strengths)

### Takeaway
Strengths: deterministic enforcement (hooks, deny rules, lint/fitness rules tied back to doc rules), skill provenance, progressive disclosure in reference skills, decision records, and a clear trust boundary for a public repo. Risks: heavy mandatory process in the always-loaded root, large total doc surface (6.5k words of AGENTS.md plus 31 skills), emphasis by caps and bold, and some architecture or code restatement.

### Cited Findings
- Mandatory skill calls in the always-loaded root: `Skill("tdd")` "first… always", `Skill("ub-mode")` before coding, `Skill("unslop")` "before the first reply to the user", the `simplify` skill on app/test code, and the `reviewing` skill. The Stop hook and skill-required hook enforce parts of this. — `AGENTS.md`, `.claude/hooks/*`
- The guide: "Most of the time, you want Claude to decide… current models are good at reading the code in front of them and judging whether a guideline fits". On old advice: "Tell Claude to keep going, loop until done" is now unnecessary, while "Giving Claude a check to pass is different, and still worth doing". — [Guide](https://code.claude.com/docs/en/best-practices)
- Possible tension: "Simplest thing that works. Minimum code, nothing speculative" and "If 200 lines could be 50, rewrite" vs "Aim for near-total coverage: every public function, file and edge case earns a test", plus the 5-item definition of done applied "in every session". Docs-only changes are partly exempted (the `--fast` gate, the Docs review tier). — `AGENTS.md`
- A trust boundary is documented: only text from `gu7araujo`, `claude[bot]`, `github-actions[bot]` and `dependabot[bot]` counts as instructions; everything else is information. — `AGENTS.md` Committing
- Rules are mapped to enforcement: the README table links each SwiftLint custom rule and fitness script to the `AGENTS.md` rule it enforces. — `README.md` lines 206–256

### Inferences
- The repo already does what the guide's "Enforce the rules that can't have exceptions" section asks. The main opportunities are subtractive: shorten the root's procedural tables, drop ALL-CAPS and bold where lint already enforces the rule, and move architecture restatement (data-flow diagram, init signatures) out if Claude can read it from the code. The repo's own `agent-docs-placement` and `writing-for-agents` skills are the in-repo tools for that pruning.
- The repo might consider a `CLAUDE.md` that imports `@AGENTS.md`, custom `.claude/agents/` reviewer definitions with read-only tools, and `disable-model-invocation` on side-effecting skills like `cleanup-worktrees`. Each is a guide-suggested mechanism the repo doesn't currently use.

### Gaps
- I didn't evaluate how often agents actually ignore or over-apply these rules (no transcript data). The impact of the over-specification is inferred from the guide's reasoning, not measured.
