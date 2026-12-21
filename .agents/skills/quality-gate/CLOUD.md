# The gate in a cloud session

The Mac-only gates run on CI, and you run them there yourself. Follow this file only on Linux, where `command -v xcrun` fails; a session on the Mac runs the gate locally (section 1). Without `gh` in the container, dispatch, list and read logs with the GitHub MCP's matching workflow-run tools.

1. Run what Linux can locally first: `scripts/tests/run` for the script tests that need no Xcode or SwiftLint, ShellCheck as CI's `lint` job runs it, and `scripts/fitness/run`. `scripts/ci/install-tools.sh build/tools/bin` installs the pinned ShellCheck: `scripts/tests/run` finds it there; put `build/tools/bin` first on `PATH` to run CI's command with it.
2. Commit and push the branch with a plain `git push`: off macOS the pre-push hook skips `scripts/quality` itself and says so, so no `SKIP_QUALITY=1` is needed. Then dispatch CI on it: `gh workflow run ci.yml --ref <branch>` (no PR needed). That run does `lint`, then `test`: `scripts/tests/run` and `CI=true scripts/quality --full`.
3. Find the run with `gh run list --workflow ci.yml --event workflow_dispatch --commit "$(git rev-parse HEAD)"` (it takes a few seconds to appear), and wait for it without ending your turn (~23–35 min): the background wait in `parallel-agents`' harness routing, or a scheduled check-in.
4. Read each job's result; on red, read the failing step's log (`gh run view <id> --log-failed`), fix, push, and dispatch again.

Before briefing review passes (`reviewing` skill), run `git fetch origin main && git remote set-head origin -a`: a cloud clone's `origin/main` can be out of date and `origin/HEAD` unset, which makes `git diff origin/main...` and the review diff's `git merge-base origin/main HEAD` take in other PRs' files.

The third-party plugins `.claude/settings.json` enables come from the environment's setup script, a copy of `scripts/cloud-setup`; `swift-lsp` needs Xcode and stays off. When `claude plugin list` lacks one of the others, tell the user instead of working without its skill.

Ask the user to run a command on their Mac only for what CI cannot do: a device, the Simulator UI, an Xcode MCP tool such as `RenderPreview`, or the captures `visual-proof` asks for.

**Done when:** the dispatched run on the branch's last commit is green, and the gate table that ends its `Quality gate` step's log is pasted, with the run link, into the final report and PR.
