Origin: <where the work started>; Machine: <where it ran>

<!-- Where this work started and where it ran: the `file-pr` skill, section 3. -->

Closes #

<!-- The issue this PR does (`Part of #<n>` for part of it). Delete the line when there is none. -->

## Summary

<!-- What changed and why. -->

## Scenarios

<!-- For a new feature: the Gherkin scenarios it was built from, the same ones the agent briefs carried, each with the test that covers it (docs/decisions/0002-gherkin-in-briefs-and-prs.md). Delete the section otherwise. -->

## Visual proof

<!-- For a change a screen shows: the `visual-proof` skill's captures, in en and pt-BR. Delete the section otherwise. -->

## Merge risk

<!-- The `file-pr` skill's section 4 assessment: the overall level, then each category's verdict and its gaps. -->

## How verified

<!-- The root AGENTS.md Definition of done evidence that applies, and the commands you ran. -->

- Red → green test (name and failing assertion line):
- Scenario (en and pt-BR):
- Review passes and their findings:
- Skills that ran:
- Commands:

## Quality gate

<!-- Paste the table printed by `scripts/quality --full`. A change touching only docs or agent config (the `paths-ignore` paths in `.github/workflows/ci.yml`) is done at `scripts/quality --fast`: paste that table. -->

```text
```

## Threshold or rule changes

<!-- Lowered thresholds, new or raised entries in scripts/coverage-exceptions.txt or scripts/fitness/*-exceptions.txt, new silencers (swiftlint:disable, periphery:ignore and the others compiler-silencers.sh counts), each with its justification. Otherwise leave "None". -->

None

## After merge

<!-- Every step the user must take by hand once this merges, because merging alone doesn't finish the change: each step on its own line, saying what to do and where (paste the new `scripts/cloud-setup` into the cloud environment's setup script, change a repo setting, run a command on the Mac). Keep the section and write "Nothing" when there is none. -->

Nothing
