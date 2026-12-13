---
name: cli-build
description: Build the HealthTracker app or compile the test target with xcodebuild, the fallback once an Xcode MCP build call has returned an error you can quote. Use before any xcodebuild build in a main session; workflow subagents and gates use scripts/quality or the Xcode MCP (parallel-agents skill).
---

# Build HealthTracker from the CLI

The fallback the runner table in root `AGENTS.md` (Building and Validating) allows: only after an Xcode MCP build or test call errors, quoting that error. A device or preview tool's error doesn't count. Pipe every command through `xcbeautify` for readable output. The one exception is recording a demo video (`visual-proof` skill).

Build the app:
```bash
xcodebuild -project HealthTracker.xcodeproj -scheme HealthTracker -configuration Debug build | xcbeautify
```

Compile the tests without running them (faster; use to check test code compiles):
```bash
xcodebuild build-for-testing -project HealthTracker.xcodeproj -scheme HealthTracker | xcbeautify
```

**Done when:** the command ends in `Build Succeeded`. A failure prints the offending file and line — fix and rebuild until green.
