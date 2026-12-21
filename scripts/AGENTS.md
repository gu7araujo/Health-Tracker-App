# Scripts

The bash tooling behind the quality gate, the git hooks and CI. Each script's header comment is its spec (purpose, usage, exit codes); read it before changing the script.

## Map

- `quality` — the one gate: runs every check and prints the pass/fail table (`--help` lists the modes).
- `bootstrap` — setup per clone or new worktree: enables `.githooks`, installs the pinned tools into `build/tools/bin` (`ci/install-tools.sh`), writes the checkout's gitignored `buildServer.json` for swift-lsp, then runs `doctor`.
- `cloud-setup` — installs the third-party Claude Code plugins `.claude/settings.json` enables, which a cloud session otherwise lacks; the cloud environment's setup script holds a pasted copy. Change both together.
- `doctor` — compares installed tools with `tool-versions.env`; warns locally, fails under `CI=true`. Locally it also warns when swift-lsp's setup is incomplete: no `xcode-build-server`, no `buildServer.json`, or no build behind it.
- `lib/` — helpers behind `quality`; each file's header names its job. `tools-path.sh` (`prepend_tools_path <root>`, the one build/tools/bin PATH lookup) is also sourced by `doctor`, `tests/run`, `.githooks/pre-commit` and `.claude/hooks/format-swift.sh`.
- `ci/` — GitHub Actions steps: pinned tool install, Xcode selection, the iOS simulator runtime `--full` needs (`install-simulator-runtime.sh`, the SDK's version for `HealthTrackerIntentsUITests`), the job summary, the docs-only and app-change tests behind the `changes` job (`docs-only.sh`, `app-changes.sh`).
- `fitness/` — cross-file checks; `fitness/run` runs them all, except `persisted-shape-guard.sh` (warn-only, needs a base ref).
- `tests/` — a `test-*.sh` per script or config it covers (fixtures in `tests/fixtures/`); `tests/run` picks up every `test-*.sh`. CI runs it in the macOS `test` job, `quality` does not, so run `scripts/tests/run` yourself after a script or `.claude/agents/` change.
- `tool-versions.env` — pinned tool and Xcode versions, the iPhone model `lib/simulator.sh` clones for tests, and the iOS runtime build CI's `--full` downloads (`IOS_RUNTIME_BUILD`, bumped with `XCODE_VERSION`).
- `quality-thresholds.env` — coverage thresholds and ratchets; lowering one is the user's call.
- `coverage-exceptions.txt`, `fitness/*-exceptions.txt` — exemption lists; editing any of them is the user's call.

## Guardrail tests' threat model

The guardrail tests are the tests under `tests/` for the guardrail paths in the `reviewing` skill's High tier. They catch mistakes by the people and agents who can edit those files, and the user merges every PR. A gap in a guardrail is real when any of these holds:

- Someone without push access can reach it: a fork PR, a comment, PR content, a bot's event.
- An agent could make the edit by mistake, or to get its own task done (working around a hook counts).
- A real run, commit or PR shows it.

A gap that only an edit **crafted** to beat the check could open is out of scope: a decoy job, an exotic YAML encoding, a file crafted to parse differently here and on GitHub. The user's merge review covers those.

## Pitfalls

<pitfall_1>
**SIGPIPE UNDER PIPEFAIL** — every script runs `set -o pipefail`, so a reader that stops early fails the whole pipeline. In `cmd | grep -q` or `cmd | head`, the reader exits on its first match or line, `cmd` dies writing to the closed pipe with status 141, and the pipeline reports failure even though the match was found. It is a race that only input larger than the pipe buffer loses (~16 KB on macOS, 64 KB on Linux, where the `lint` job runs fitness), so small fixtures stay green. Read the whole input in one `awk` pass (as `protocol_only` in `fitness/test-mirror.sh` does), or `grep -q` the file or a here-string directly; add a test with input past 64 KB, red on both (`test-fitness-test-mirror.sh`, "larger than a pipe buffer").
</pitfall_1>
