---
name: visual-proof
description: Capture what a HealthTracker change looks like (preview snapshot, screen still or demo video) and attach it to its pull request. Use when a diff changes anything a screen shows, such as layout, a View, an alert, a sheet, a color or on-screen text, before opening or updating the PR, or when asked for a screenshot or video in a PR.
---

# Visual proof

The user merges from the PR page, so a change they can see needs **proof** there: captures from the branch's last UI-affecting commit, showing the changed thing in `en` and `pt-BR`.

## 1. Pick the capture

| What changed | Capture |
|---|---|
| How an edited View looks at rest | Its `RenderPreview` snapshots (`HealthTracker/Presentation/AGENTS.md` names the variants) |
| A state a preview can't open (an alert, a sheet, a view model created inside the View) | A still of the running screen |
| A flow, a transition or an animation | A video of the flow, plus a still of its key moment |

Add a **before** still, captured the same way on `origin/main`, when the change alters something that already existed.

**Done when:** every visible change in the diff has a capture named for it.

## 2. Capture it

Show made-up data only: the repo is public and an attachment stays up. Capture on a simulator, in the isolated `-uiTesting` store or one seeded with `mock-sim-data`. `<out>` below is the absolute path of a folder you make outside the repo for the captures: write it out in each command, since a shell variable is gone by the next Bash call.

**Locale:** the launch arguments set it: `-AppleLanguages "(pt-BR)" -AppleLocale pt_BR`, or `(en)` and `en_GB`. Add `-uiTesting` for the isolated store, which starts empty; leave it out for a seeded one. Pass them as `commandLineArguments` in `device-interaction`, or after the bundle id in `xcrun simctl launch`. A UI test launches in English, so for a video in both locales its test relaunches `app` with those arguments for the second part.

**Preview snapshot:** copy the image `RenderPreview` returns to `<out>`.

**Still of a screen a UI test doesn't reach:** drive the app there with `device-interaction`, then `xcrun simctl io <udid> screenshot <out>/<name>.png`.

**Video:** record the UI test that covers the flow, so the demo and the proof are the same run. Write the test first if none covers it. `<udid>` is this branch's own `HT-<branch>` simulator (`cli-test`, section 1). Use `xcodebuild` here without a failed MCP call first: the MCP tests on clones, which `simctl` can't record by name.

```bash
xcrun simctl bootstatus <udid> -b
xcodebuild build-for-testing -scheme HealthTracker -destination 'id=<udid>' | xcbeautify
xcrun simctl io <udid> recordVideo --codec h264 --force <out>/raw.mp4 & recorder=$!
xcodebuild test-without-building -scheme HealthTracker -destination 'id=<udid>' \
  -only-testing:HealthTrackerUITests/<Suite>/<test> -parallel-testing-enabled NO | xcbeautify
kill -INT $recorder; wait $recorder
```

`simctl` finishes the file only on `INT`; any other signal leaves a video that won't open. The recording opens with the home screen while the test runner installs, so find the flow and cut to it. `frames.swift`, beside this file, writes one PNG per second you name, which also gives you the still:

```bash
swift .agents/skills/visual-proof/frames.swift <out>/raw.mp4 <out>/frame- 20 25 30 35
avconvert -p Preset1280x720 -s <out>/raw.mp4 -o <out>/demo.mp4 --start <s> --duration <s> --replace
```

Keep each file under 10 MB, GitHub's limit on a free plan.

**Done when:** you opened every still, and frames from the start, middle and end of the video, and each shows the changed thing, untruncated, in the locale its name says.

## 3. Attach it

Put a `## Visual proof` section after **Summary** in the PR body, stills side by side in a table and the video under it, each by its local path. `gh` uploads the files and swaps in their URLs:

```markdown
| English | Português |
|---|---|
| ![The alert in English](./alert-en.png) | ![The alert in Portuguese](./alert-pt-BR.png) |

![](./demo.mp4)
```

Write the body to `<out>/body.md`, then:

```bash
cd <out> && gh pr edit <n> --repo <owner>/<repo> --body-file body.md \
  --attach ./alert-en.png --attach ./alert-pt-BR.png --attach ./demo.mp4
```

`gh pr create` takes the same flags, plus `--title` and `--head <branch>`, because `<out>` is outside the repo. On a later edit, start from the live body (`gh pr view <n> --json body --jq .body`), which holds the uploaded URLs.

A session with no simulator (cloud) writes in that section which capture is missing and why, and tells the user a Mac session has to add it.

**Done when:** `gh pr view <n> --json body` shows an uploaded URL for every capture and no local path.
