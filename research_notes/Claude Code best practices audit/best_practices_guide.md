# Claude Code best practices guide (and linked official pages): checklist of recommendations

Sources fetched 2026-12-21 as raw markdown (`https://code.claude.com/docs/en/<page>.md`). Primary: [best-practices](https://code.claude.com/docs/en/best-practices). Linked pages: [memory](https://code.claude.com/docs/en/memory), [skills](https://code.claude.com/docs/en/skills), [hooks-guide](https://code.claude.com/docs/en/hooks-guide), [sub-agents](https://code.claude.com/docs/en/sub-agents), [features-overview](https://code.claude.com/docs/en/features-overview), [permissions](https://code.claude.com/docs/en/permissions), [sandboxing](https://code.claude.com/docs/en/sandboxing), [mcp](https://code.claude.com/docs/en/mcp), [plugins](https://code.claude.com/docs/en/plugins), [headless](https://code.claude.com/docs/en/headless), [common-workflows](https://code.claude.com/docs/en/common-workflows), [worktrees](https://code.claude.com/docs/en/worktrees).

**Important for the report writer:** the current best-practices page is organized differently from older versions of the guide. It no longer has sections titled "Explore, plan, code", "Communicate effectively", or a "Common failure patterns" list naming "kitchen-sink session", "over-correcting", "over-specified CLAUDE.md", "trust-then-verify gap" or "infinite exploration". A grep of all 13 downloaded pages found none of those terms. The current page's sections are: Deterministic and non-deterministic instructions; Tell Claude what it can't see; Give Claude a check to run; Enforce the rules that can't have exceptions; Change a default; Steer the session; Let Claude run without you; What you can stop doing. Its four "why a session went wrong" diagnoses and its "What you can stop doing" table now play the role of the failure-pattern list. Items below quote the current text; do not attribute the old section names to the current guide.

## Q1. What are all the recommendations on the best-practices page, section by section?

### Takeaway
The current guide boils down to: tell Claude only what it can't see (short CLAUDE.md, path-scoped rules, skills for procedures, CLIs/MCP for other systems); give it a pass/fail check to run and ask for evidence; enforce zero-exception rules with hooks, deny rules or managed settings rather than prose; change defaults (permission mode, effort, model, subagents, context) only when a task costs too much; steer early; and before running unattended, define done, a check, a scope, a cap and a human sign-off.

### Cited Findings — numbered checklist (all from [best-practices](https://code.claude.com/docs/en/best-practices) unless another URL is given)

**Intro: when setup matters**
1. Defaults usually work: "your first plain prompt in a fresh session already does the right thing". Setup pays off when "your project has knowledge, rules, or constraints that Claude can't see from the code alone" (a deploy process in someone's head, a file that must never be read, a check that must pass, a budget).
2. Four diagnoses of a bad session, each mapped to a section: missing information → *Tell Claude what it can't see*; "said it was done and it wasn't quite… no way to check its own work" → *Give Claude a check to run*; "did something that must never happen… or skipped a step that must always happen. A prompt alone can't guarantee either" → *Enforce the rules*; "took more time, tokens, or permission prompts than the task was worth" → *Change a default*.

**Deterministic and non-deterministic instructions**
3. Know which kind each instruction is. Non-deterministic: prompt, CLAUDE.md, skill ("no *guarantee* that it'll follow"). Deterministic: hook, deny rule, managed setting ("Claude Code applies this every time").
4. Table of both forms per concern. What to do: prompt/CLAUDE.md/skills vs hooks and user-only skills. What it can touch: auto mode classifier vs deny rules, strict sandbox, managed settings. When it's done: request for evidence, `/goal`, `/code-review` vs tests, typecheck, a `Stop` hook, CI. Spend: effort level vs `--max-turns`/`--max-budget-usd`/spend limit. Last word: Claude's summary vs branch protection, a person who approves the merge.
5. "Most of the time, you want Claude to decide." Almost every guideline has exceptions, and Claude with the code in front of it "is usually better placed to make that call than a rule you wrote in advance."
6. Use the deterministic kind for project-specific rules you don't want left to judgment (examples: "Never edit the generated client in `src/gen/`", "Always run the license-header script after creating a file").
7. Tip: "If you keep adding emphasis to a `CLAUDE.md` line and Claude still misses it, that's a sign the line belongs in a hook. The reverse holds too: if you have hooks for things that are only preferences, delete them and let Claude decide."

**Tell Claude what it can't see**
8. "Only write down what Claude can't find by reading the repo, or what it would otherwise spend time rediscovering every session." Claude already finds layout, conventions, test framework.
9. Test before writing anything down: "1. Could it find this by reading the code? 2. Would it actually go and look? If both are yes, leave it out."
10. *Write a specific prompt*: name the file, describe the symptom, say what "fixed" looks like; state a preference between two reasonable approaches up front. Example: "write a failing test that reproduces it, then fix it"; "follow the pattern in HotDogWidget.php… no new libraries".
11. Hand over material instead of describing it: `@path` files, pasted screenshots, piped command output (`cat error.log | claude -p ...`).
12. `think step by step`/`be thorough` are "ordinary prompt text rather than keywords"; effort level is the real control.
13. Say `be ambitious` when you want the fuller version (edge cases, natural follow-on), because Claude "tends to read a request conservatively".
14. Vague exploratory prompts are fine when exploring; the trade-off is more correction.
15. *Brainstorm with Claude first*: ask Claude to interview you ("Interview me until you could write the spec, then write it to SPEC.md"); then "start a fresh session to build from it, so the build begins with a clean context and a written definition of done". SPEC.md is also what the reviewer checks against.
16. *Keep CLAUDE.md short*: it loads every session, so "every line in it takes a little of Claude's attention on *every* task". Include only: how to confirm work (exact test, typecheck, lint commands; how to run one test file); places the code is misleading; decisions not in the repo; "Anything you've had to correct twice already". Example file is ~10 lines (Commands / Conventions / Gotchas).
17. Verify loading with `/context all` (look under **Memory files**).
18. Put only the *command* in CLAUDE.md; to have it run and send Claude back on failure, use a `Stop` hook.
19. Tools: `/init` to start ("the work is mostly removing lines"); memory guide "recommends staying under 200"; `/doctor` suggests cuts; `/doctor prompt-audit` flags instructions written for older models, dead file references, contradictions.
20. Personal preferences go in `CLAUDE.local.md`, added to `.gitignore`.
21. AGENTS.md: "If your repo already has an `AGENTS.md`, Claude reads it until you add a `CLAUDE.md` or `CLAUDE.local.md`. To have Claude read both, import `AGENTS.md` into the file you add."
22. "If Claude keeps ignoring a line that *is* in `CLAUDE.md`, adding IMPORTANT probably won't fix it": the file is too long or the line is a no-exceptions rule for a hook.
23. *Scope rules to one part of the codebase*: put them in `.claude/rules/` with a `paths:` filter so they load only when Claude works there.
24. *Put team procedures in skills* (`.claude/skills/<name>/SKILL.md`): release process, incident runbook, doc style. Skills are lighter on context: only name+description load each session; full file loads when needed.
25. "The `CLAUDE.md` rule applies to skills too: only write down what Claude can't find on its own."
26. For workflows with side effects (e.g. cutting a release) add `disable-model-invocation: true` so only the user can start it with `/release`.
27. *Connect the tools Claude needs*: prefer a CLI (e.g. `gh`); point Claude at `--help` for an unfamiliar CLI. Use MCP for systems without a CLI; each server adds tool names and instructions to context, so turn off unneeded ones in `/mcp`.
28. For typed languages, install a code intelligence plugin so Claude jumps to definitions.

**Give Claude a check to run**
29. "Give Claude something it can run that comes back pass or fail." Without it, "you [are] the test suite". Examples: a test file, a build's exit code, a linter, a fixture-diff script, a browser screenshot next to the mockup.
30. "If your repo already has one of these, the single most useful line in your `CLAUDE.md` is the command that runs it."
31. Strictness ladder: in the prompt ("keep going until they pass"); as a `/goal` (separate model checks each turn; matters for long background runs); as a `Stop` hook (exit 2 sends Claude back; harness-enforced, with a block cap); by someone who didn't write the code (`/code-review` in a fresh subagent).
32. "Whichever option you use, ask Claude for *evidence*: the command it ran and its output, or the screenshot. 'All tests pass' on its own tells you very little."
33. After "done", `/verify` has Claude build and run the app and look at the result, catching what tests and typechecks miss.
34. *Review against your spec*: write the review prompt yourself, e.g. "use a subagent to review the… diff against SPEC.md… report gaps that affect correctness and skip style".
35. "Don't drop the `skip style` part… A reviewer that's asked to find problems will always find *something*. If you fix every finding, you end up with extra abstraction layers and tests for cases that can't happen."
36. *Enforce the check with a Stop hook*: example `"command": "pnpm tsc --noEmit 1>&2 || exit 2"`; stderr goes back to Claude. After 8 consecutive blocks with no tool call, Claude Code overrides (cap via `CLAUDE_CODE_STOP_HOOK_BLOCK_CAP`).

**Enforce the rules that can't have exceptions**
37. "For a rule you don't want left to Claude's judgment, use a hook, a deny rule, or a managed setting. `CLAUDE.md` is for guidelines, and Claude is allowed to decide a guideline doesn't apply." Examples to move out of CLAUDE.md: `Never read .env`, `Always run the formatter after editing`, `Don't touch the migrations folder`.
38. Hooks can be command, HTTP POST, MCP tool call, or `prompt`/`agent`. "A `prompt` or `agent` hook asks *another model* to decide, so it isn't deterministic either. To enforce a rule, use a `command`, `http`, or `mcp_tool` hook."
39. On `PreToolUse` etc., add `onFailure: "block"` so a crashed or timed-out hook also stops the action (e.g. a secrets scanner).
40. Formatter as `PostToolUse` hook on `Edit|Write`; to also cover files changed via `sed -i`, add a hook that scans the working tree.
41. Protected paths via `PreToolUse` exit 2, plus an `Edit(./migrations/**)` deny rule for some shell commands.
42. "Don't overdo it… a hook is for a rule with *zero* exceptions, and `Prefer named exports` has plenty, so that one stays in `CLAUDE.md`."
43. *Permission rules and the sandbox*: `deny` rules "hold in every permission mode, including auto and `bypassPermissions`" — the `.env` rule belongs there. Example uses `allow`, `ask` (`git push *`), `deny` (`Read(./.env)`, `Read(./secrets/**)`).
44. Know the edges: Read rules apply to some Bash commands (`cat .env`) but not to a script that opens the file; a `WebFetch` deny doesn't stop `curl` unless the sandbox is on.
45. Turn on the sandbox (`/sandbox`) for OS-level filesystem/network limits; strict mode turns off retry-outside-sandbox.
46. Warning: auto mode is a classifier that "can be wrong… so your 'never' rules belong in deny rules or hooks."
47. *Choose who a rule applies to*: `.claude/settings.local.json` and `~/.claude/settings.json` are personal; `.claude/settings.json` and its hooks are the repo's (deny applies at once; allow and hooks after workspace trust); managed settings are the org's.
48. "Whatever the scope, keep the enforced set small. Every hook and deny rule will occasionally fire when it shouldn't, and someone has to maintain each one. If you ever find yourself at forty of them, most are probably preferences that Claude could have weighed on its own."

**Change a default**
49. Leave defaults alone "until a task costs more time, tokens, or interruptions than it should"; then run `/usage`.
50. Defaults: auto mode; Opus 5.5 at medium effort; Claude decides on subagents; auto-compaction.
51. *Permission mode*: manual mode leads to rubber-stamping after ~10 prompts; `bypassPermissions` "only makes sense in a disposable container"; auto mode in between, blocking `curl | bash`, prod deploys/migrations, force pushes, data exfiltration, content-driven actions. After 3 blocks in a row (or 20 total) it falls back to asking.
52. Saying "don't push until I've reviewed" is a block signal for the classifier but can be lost on compaction, "so anything that matters belongs in a deny rule."
53. For routine actions the classifier keeps stopping, add `autoMode.allow`/`environment` entries (plain English; `/auto-mode-setup` drafts them). Keep `"$defaults"` in every list; `autoMode` must be in `~/.claude/settings.json` (project `autoMode` is ignored).
54. In manual mode, `/fewer-permission-prompts` builds a read-only allowlist in `.claude/settings.json`.
55. *Model and effort*: medium is plenty for scoped feature work; raise to `high`/`xhigh` for bugs in unfamiliar code, flaky tests, schema changes; lower for quick iteration; `max` only for hard unattended problems (otherwise overthinks); `ultrathink` for one turn. Sonnet costs less on routine work; Haiku fits simple subagent jobs.
56. *Know what subagents cost*: they pay off for parallel independent work, keeping long output out of the main thread, "a reviewer that hasn't seen how the code was written", and fewer tools (read-only reviewer). Cost: tokens, and sometimes time (fresh subagent re-gathers context). "Same model (or a smaller one) on the same task… not a smarter answer."
57. To spend less: `model: haiku` for simple subagents; ask for short summaries; give a custom `.claude/agents/` reviewer only `tools: Read, Grep, Glob` (enforced, not requested). Example reviewer: compare against spec, "report only the gaps that affect correctness. Skip style."
58. *Keep cost and context down*: `/clear` between unrelated tasks (name with `/clear <name>`); `/compact` with a focus; watch background work (`/loop`, goals, subagents keep sending requests). Prompt cache ~1h on subscription, 5 min on API/subagents.

**Steer the session**
59. "Watch the first minute, press `Esc` the moment Claude drifts, and after two failed corrections run `/clear` and write a better prompt instead of a third."
60. `/rewind` (or double-Esc) rolls back code/conversation; makes it "low-risk to try the bolder approach first". Checkpoints don't cover Bash-only edits; they work alongside git.
61. `/btw` for side questions; `/rename` + `claude --resume <name>` for multi-day work.

**Let Claude run without you**
62. Five questions before an unattended run: (1) does it know what done looks like (goal, spec, failing test); (2) can it check its own work (tests, Stop hook, review step); (3) what can it touch (permission rules, `dontAsk`, sandbox, worktree, the one branch it may push); (4) what stops it (`--max-turns`, `--max-budget-usd`, spend limit); (5) where does the result go and who signs off (PR/comment/summary, "then a person approving the merge").
63. Scripts: `claude -p`; `--bare` to skip repo hooks/skills/MCP/CLAUDE.md (but then hooks passed via `--settings` don't run); `--append-system-prompt`, `--mcp-config`, `--settings`; `--allowedTools` + `--permission-mode dontAsk`; `--output-format json`. "Try it on three files first… then run the rest."
64. Schedules: `/loop` (don't leave one going in a long conversation); `/schedule` cloud tasks. "Before you leave a cloud scheduled task running, protect `main` with a GitHub branch rule the task can't bypass. And watch the first few runs."
65. *Run sessions in parallel*: give each its own checkout (`claude -w <name>`, desktop Worktree option, cloud sessions). Use `.worktreeinclude` for small gitignored files (`.env`); "For dependencies, keep the install command in `CLAUDE.md` so Claude can run it in a new checkout."
66. `claude -p --worktree` runs must be cleaned up manually (`git worktree remove`).
67. `/batch` for big mechanical multi-file changes (5–30 units, one worktree + PR each); `claude agents` for monitoring background sessions.
68. "A second session also works as an independent reviewer" that didn't watch the code being written.

**What you can stop doing** (table)
69. Managing context aggressively as main constraint — gone (1M window, auto-compaction); `/clear` between tasks still worth it.
70. IMPORTANT / ALL CAPS — "piling on emphasis mostly makes Claude over-apply the rule"; make it a hook/deny rule, or shorten the file.
71. Subagents to protect context — no longer needed; still good for parallelism, noisy output, independent review (at a token cost).
72. Delegating for a better answer — doesn't help; a *fresh reviewer* does.
73. `think hard`/`be thorough` — use effort; `ultrathink` still works per turn.
74. "Keep going / don't be lazy" — unnecessary; give a check instead; `/goal` or Stop hook for unattended runs.
75. "Describe your architecture and file layout in `CLAUDE.md`" — "Claude reads the repo itself. Only write down what isn't in there."
76. "If any other advice on this page ever starts to feel like busywork, that's probably a sign it belongs in this table too."

### Inferences
- The guide's center of gravity has moved from "manage the model" (context, emphasis, plan-first rituals) to "close the loop" (checks, evidence, hooks/deny rules, human sign-off). An audit should weigh items 16, 29–37, 42, 48, 62 and 70/75 most heavily.
- Items 5, 42 and 48 cut against heavy enforcement: a repo with many hooks that enforce workflow preferences (e.g. "load skill X before editing") may be over-enforcing by the guide's standard, unless those are genuinely zero-exception rules.
- Items 32 and 62(5) directly match repos that require evidence (gate tables, failing-test quotes) and human-merged PRs.

### Gaps
- No length number is given on the best-practices page itself beyond pointing to the memory guide's "under 200" lines.
- The page does not discuss multi-file AGENTS.md hierarchies or per-directory instruction files beyond `.claude/rules/` (see Q3 for the memory page).

## Q2. Which anti-patterns / failure patterns does the guide list?

### Takeaway
The current guide has no named "common failure patterns" list. Its anti-patterns are spread across the four session diagnoses, warnings and tips, and the "What you can stop doing" table.

### Cited Findings
- No occurrence of "kitchen sink", "infinite exploration", "over-correct", or "trust-then-verify" in the current best-practices page or the 12 linked pages fetched (grep over raw markdown, 2026-12-21) — [best-practices](https://code.claude.com/docs/en/best-practices). These names come from an earlier version of the guide.
- Current equivalents in the guide:
  - Sessions carrying unrelated tasks: "a session that's collected three unrelated tasks re-reads all three on every turn of the fourth" → `/clear` between unrelated tasks — [best-practices](https://code.claude.com/docs/en/best-practices) (closest to old "kitchen-sink session").
  - Repeated corrections: "If you've corrected the same thing twice and it's still wrong, a third correction mostly adds to a conversation that already contains two failed attempts" → `/clear` plus a better prompt — [best-practices](https://code.claude.com/docs/en/best-practices) (old "over-correcting").
  - Bloated CLAUDE.md: lines get lost when the file grows; emphasis doesn't fix it; don't describe architecture/layout — [best-practices](https://code.claude.com/docs/en/best-practices) (old "over-specified CLAUDE.md").
  - "Said it was done and it wasn't quite"; "'All tests pass' on its own tells you very little" → checks plus evidence — [best-practices](https://code.claude.com/docs/en/best-practices) (old "trust-then-verify gap").
  - Reviewers that always find something; fixing every finding adds "extra abstraction layers and tests for cases that can't happen" → `skip style`, correctness-only review — [best-practices](https://code.claude.com/docs/en/best-practices).
  - Hooks for preferences; "forty" hooks/deny rules — [best-practices](https://code.claude.com/docs/en/best-practices).
  - Relying on auto mode or conversation statements for "never" rules — [best-practices](https://code.claude.com/docs/en/best-practices).
  - Using `max` effort on ordinary tasks ("tends to overthink") — [best-practices](https://code.claude.com/docs/en/best-practices).
  - Delegating to subagents for a better answer, or to protect context; subagents cost tokens and can be slower — [best-practices](https://code.claude.com/docs/en/best-practices).
  - Leaving `/loop` running in a long conversation; unattended runs without branch protection — [best-practices](https://code.claude.com/docs/en/best-practices).
  - Exploration flooding context: "Exploring a large codebase fills your context with file reads. Delegate the exploration so only the findings come back." — [common-workflows](https://code.claude.com/docs/en/common-workflows) (closest to old "infinite exploration").
- Plan-first is now a workflow option, not a core principle: "For changes you want to review first, switch to plan mode. Claude reads files and proposes a plan before starting the work." — [common-workflows](https://code.claude.com/docs/en/common-workflows). The best-practices page instead recommends an interview → SPEC.md → fresh session flow.

### Inferences
- An audit should not penalize a repo for lacking an "explore → plan → code" ritual; it should credit spec/plan steps as satisfying the "know what done looks like" item.

### Gaps
- I did not retrieve the older version of the guide, so I can't quote its exact failure-pattern wording from a primary source.

## Q3. What does the guidance say about CLAUDE.md: include, exclude, length, @imports, hierarchy, AGENTS.md?

### Takeaway
Keep each file under ~200 lines of concrete, verifiable, non-derivable facts (commands, gotchas, decisions, repeated corrections); move part-of-codebase rules to path-scoped `.claude/rules/` and procedures to skills; imports organize but don't save context. `AGENTS.md` is read natively when there's no `CLAUDE.md`/`CLAUDE.local.md`, including subdirectory AGENTS.md files on Read.

### Cited Findings
**Include / exclude**
- When to add: "Claude makes the same mistake a second time"; a code review catches something Claude should have known; you retype the same correction; a new teammate would need it — [memory](https://code.claude.com/docs/en/memory).
- "Keep it to facts Claude should hold in every session: build commands, conventions, project layout, 'always do X' rules. If an entry is a multi-step procedure or only matters for one part of the codebase, move it to a skill or a path-scoped rule" — [memory](https://code.claude.com/docs/en/memory). (Note: memory lists "project layout" while best-practices says not to describe file layout; best-practices is the newer framing, and `/doctor` "cuts content Claude can derive from the codebase, such as directory layouts, dependency lists, and architecture overviews, and keeps pitfalls, rationale, and conventions that differ from tool defaults" — [memory](https://code.claude.com/docs/en/memory).)
- Write concrete, verifiable instructions: "Use 2-space indentation" not "Format code properly"; "Run `npm test` before committing" not "Test your changes" — [memory](https://code.claude.com/docs/en/memory).
- CLAUDE.md is context, not enforcement: "To block an action regardless of what Claude decides, use a PreToolUse hook instead. The more specific and concise your instructions, the more consistently Claude follows them." — [memory](https://code.claude.com/docs/en/memory). If something must run at a specific point (before commit, after edit), "write it as a hook instead" — [memory](https://code.claude.com/docs/en/memory).

**Length and structure**
- "**Size**: target under 200 lines per CLAUDE.md file. Longer files consume more context and reduce adherence." — [memory](https://code.claude.com/docs/en/memory). Also "Rule of thumb: Keep CLAUDE.md under 200 lines. If it's growing, move reference content to skills or split into `.claude/rules/` files." — [features-overview](https://code.claude.com/docs/en/features-overview).
- "**Structure**: group related instructions under markdown headers and bullets." — [memory](https://code.claude.com/docs/en/memory).
- "**Consistency**: if two instructions contradict each other, Claude may pick one arbitrarily. Review… periodically"; use `/doctor prompt-audit` (covers CLAUDE.md, CLAUDE.local.md, AGENTS.md, rules, skills, commands, subagents) — [memory](https://code.claude.com/docs/en/memory).
- `/status` warns when a file loading at session start passes 40,000 characters (200K window); on-demand files (subdirectory CLAUDE.md, path-scoped rules) are truncated over a per-file limit (40,000 chars at 200K; 150,000 at 1M on later models) and Claude only gets the start — [memory](https://code.claude.com/docs/en/memory).

**@imports**
- `@path/to/import` expands files into context; relative to the importing file; max depth four hops; backtick-wrapped paths aren't imported — [memory](https://code.claude.com/docs/en/memory).
- "Imports help you organize a long file but don't reduce its context cost, because imported files load together with the CLAUDE.md that imports them." — [memory](https://code.claude.com/docs/en/memory).

**Location hierarchy**
- Managed → user (`~/.claude/CLAUDE.md`) → project (`./CLAUDE.md` or `./.claude/CLAUDE.md`, shared via git) → local (`./CLAUDE.local.md`, gitignored). Files above the working directory load at launch; "Files in subdirectories load on demand" when Claude reads/writes/edits a file there — [memory](https://code.claude.com/docs/en/memory).
- `.claude/rules/*.md`: one topic per file; without `paths` they load at launch; with `paths` frontmatter they load only for matching files. "For task-specific instructions that don't need to be in context all the time, use skills instead" — [memory](https://code.claude.com/docs/en/memory).
- Project-root CLAUDE.md is re-injected after `/compact`; nested files and path rules reload on demand; conversation-only instructions are lost — [memory](https://code.claude.com/docs/en/memory).
- `InstructionsLoaded` hook can log which instruction files load and why — [memory](https://code.claude.com/docs/en/memory).

**AGENTS.md compatibility**
- Default: AGENTS.md is read when there is no `CLAUDE.md`, `.claude/CLAUDE.md` or `CLAUDE.local.md` in the working directory or above; if one exists, only CLAUDE.md files load (unless it imports AGENTS.md) — [memory](https://code.claude.com/docs/en/memory). Requires v2.1.277+.
- Loading: every `AGENTS.md`/`.claude/AGENTS.md` in the working dir and above at session start; "a subdirectory's `AGENTS.md`, when Claude opens a file there with the Read tool and that subdirectory has none of the three `CLAUDE.md` files of its own"; `@path` imports inside AGENTS.md are expanded — [memory](https://code.claude.com/docs/en/memory).
- Pitfall: adding a `CLAUDE.local.md` in an AGENTS.md repo stops Claude reading AGENTS.md for that user, unless Project instructions is set to `claude-md-and-agents-md` — [memory](https://code.claude.com/docs/en/memory).
- Remove old workarounds: a CLAUDE.md that tells Claude *in words* to read AGENTS.md should be deleted or replaced with `@AGENTS.md`; a `SessionStart` hook that prints AGENTS.md should be removed (duplicates context) — [memory](https://code.claude.com/docs/en/memory).
- To share one file across tools: `@AGENTS.md` import in CLAUDE.md (preferred, Windows-safe) or a symlink — [memory](https://code.claude.com/docs/en/memory).
- Subagents load the same CLAUDE.md/AGENTS.md hierarchy as the main conversation, except Explore, Plan and web-fetch (and `omitClaudeMd: true` agents). "If a rule must [reach the subagent]… restate it in the prompt you give Claude when delegating." — [sub-agents](https://code.claude.com/docs/en/sub-agents).

### Inferences
- A repo using a root AGENTS.md plus per-directory AGENTS.md files is using a supported, native mechanism; per-directory files are the AGENTS.md analogue of subdirectory CLAUDE.md files (on-demand, but triggered by the Read tool specifically, not by edits or Bash). Path-scoped `.claude/rules/` is the guide's named mechanism and also loads on edits.
- Each AGENTS.md file is judged against the same 200-line / "only what Claude can't see" / no-architecture-description test.

### Gaps
- The docs don't say whether a subdirectory AGENTS.md loads when the first touch is an Edit/Write rather than a Read; the text only names the Read tool.

## Q4. Linked-page recommendations for the other topics (enough to judge a repo)

### Takeaway
Skills: concise bodies, <500-line SKILL.md, descriptions with key use case first (≤1,536 chars), `disable-model-invocation` for side-effect workflows, watch the listing budget. Hooks: deterministic enforcement, fast, `stop_hook_active` guard, `onFailure: block` for safety hooks. Subagents: focused, short distinct descriptions, minimal tools, checked into git. Permissions: deny > ask > allow, deny is not a security boundary for Bash. Worktrees: gitignore `.claude/worktrees/`, `.worktreeinclude`. MCP: share via committed `.mcp.json`, disable unused servers. Headless/CI: `--bare`, `--allowedTools`, `dontAsk`, caps.

### Cited Findings
**Skills** ([skills](https://code.claude.com/docs/en/skills))
- "Keep the body itself concise. Once a skill loads, its content stays in context across turns, so every line is a recurring token cost. State what to do rather than narrating how or why."
- "Keep `SKILL.md` under 500 lines. Move detailed reference material to separate files" and reference supporting files from SKILL.md so Claude knows when to load each.
- `description` is recommended; "Put the key use case first: the combined `description` and `when_to_use` text is truncated at 1,536 characters". Include "keywords users would naturally say".
- The skill listing budget is ~1% of the context window; with many skills, descriptions of least-used skills are dropped. Use `/doctor`, `/skill-doctor` (unused skills), `skillOverrides` "name-only", or trim descriptions.
- `disable-model-invocation: true` for side-effect workflows (`/commit`, `/deploy`); also removes the description from context. `user-invocable: false` for background knowledge.
- "Claude skipped a rule that must hold every time: move the rule into a hook"; put the most important instructions near the top (after compaction only the first 5,000 tokens of each re-attached skill survive, 25,000 combined).
- Evaluate skills with baseline comparisons in fresh sessions (with vs without the skill).
- Validate frontmatter with `claude plugin validate .claude/skills`.

**When to use which mechanism** ([features-overview](https://code.claude.com/docs/en/features-overview))
- Trigger table: convention wrong twice → CLAUDE.md; same prompt typed repeatedly → user-invocable skill; same playbook pasted 3rd time → skill; data copied from a browser → MCP; side task floods conversation → subagent; "something to happen every time without asking" → hook; second repository needs same setup → plugin.
- "Put guardrails in hooks. An instruction like 'never edit `.env`' in CLAUDE.md or a skill is a request, not a guarantee." "Pair a hook with a skill": PostToolUse linter hook + a fix skill.
- Context cost: CLAUDE.md every request; skills low (descriptions); hooks zero unless they return output; MCP low until used.

**Hooks** ([hooks-guide](https://code.claude.com/docs/en/hooks-guide))
- Hooks give "deterministic control: certain actions always happen rather than relying on the LLM".
- Use `SessionStart` with `compact` matcher to re-inject critical context after compaction; for every-session context prefer CLAUDE.md.
- Stop hooks must check `stop_hook_active` and exit early to avoid hitting the 8-block cap.
- Build JSON with `jq`, not string concatenation; put decision fields inside `hookSpecificOutput`.
- `PostToolUse` can't undo actions; review "Security considerations" before deploying hooks in shared environments.

**Subagents** ([sub-agents](https://code.claude.com/docs/en/sub-agents))
- Best practices: "Design focused subagents"; "Write descriptions that single out one subagent" (combined custom descriptions >15,000 tokens triggers a warning); "Limit tool access"; "Check into version control".
- Use main conversation for back-and-forth, shared-context phases, quick changes, latency; subagents for verbose output, tool restrictions, self-contained work returning a summary.
- Warning: many subagents returning detailed results "can consume significant context".
- `isolation: worktree` gives a subagent its own repo copy; `memory: project` recommended for persistent subagent memory.

**Permissions / sandbox** ([permissions](https://code.claude.com/docs/en/permissions), [sandboxing](https://code.claude.com/docs/en/sandboxing))
- "Rules are evaluated in order: deny, then ask, then allow… An allow rule can't carve an exception out of a deny rule."
- A Bash deny/ask rule "covers the invocation Claude usually produces and isn't a security boundary around the program."
- "Bash sandboxing isn't a security boundary… To limit what Claude Code itself can reach, run it in a container or virtual machine."

**Worktrees / parallel** ([worktrees](https://code.claude.com/docs/en/worktrees), [common-workflows](https://code.claude.com/docs/en/common-workflows))
- "Add `.claude/worktrees/` to your `.gitignore`"; a worktree is a fresh checkout, so initialize dependencies; use `.worktreeinclude` for gitignored files.

**MCP** ([mcp](https://code.claude.com/docs/en/mcp))
- Share team servers via `--scope project` / committed `.mcp.json`; project servers need per-user approval after workspace trust; disable unused servers (best-practices).

**Plugins** ([plugins](https://code.claude.com/docs/en/plugins))
- "Use a plugin when you want several skills, subagents, hooks, or MCP servers packaged as one unit… to share your own setup, install it in many projects." Components work without a plugin.

**Headless / CI** ([headless](https://code.claude.com/docs/en/headless))
- "`--bare` is the recommended mode for scripted and SDK calls that don't need hooks, and will become the default for `-p`." Without `--bare`, `claude -p` runs a project's hooks and `.mcp.json` servers even in an untrusted folder.

### Inferences
- For a single-repo project, not packaging as a plugin is consistent with the guidance (plugins are for reuse across repos/distribution).
- Many repo-specific skills are fine if descriptions are tight and the listing stays within budget; `/skill-doctor` and `/doctor` are the official ways to check.

### Gaps
- Exact current skill-listing budget in characters depends on the model's context window (1%); no fixed number is published.
- I did not fetch `permission-modes`, `auto-mode-config`, `hooks` (reference), `goal`, `code-review-local` or `routines` in full; their key points are only as summarized on the best-practices page.
