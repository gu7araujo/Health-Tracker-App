#!/usr/bin/env bash
# Claude Code PreToolUse hook on file writes and Bash: refuses an edit to a Swift file under
# Presentation/Views or HealthTrackerTests, or to a skill or its records (.agents/skills,
# .claude/skills, .agents/skill-sources.json, skills-lock.json), until its skill (swiftui-specialist,
# swift-testing-expert, managing-skills) has been loaded in this session and agent, as recorded by
# skill-loaded.sh. On Bash it refuses the skills CLI's add, update, remove and install, an Xcode
# skills export, and a command that deletes, moves or writes files under a skills directory until managing-skills
# is loaded. Other files and commands pass, and so do a plugin skill's files where that plugin is
# not installed.
set -uo pipefail
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh" || exit 1
# Fail closed (settings.json sets onFailure "block"): input jq can't read would look like nothing to refuse.
field .tool_name >/dev/null || exit 1

skills_skill=managing-skills skills_doc=.agents/skill-sources.json
if [ "$(field .tool_name)" = Bash ]; then
  commands="$(simple_commands)"
  what="$(awk '
    /^(npx|bunx|pnpx|pnpm dlx|yarn dlx)( -y| --yes)* skills(@[^ ]*)? (a|add|update|upgrade|remove|rm|i|install|experimental_install)( |$)/ ||
    /^skills (a|add|update|upgrade|remove|rm|i|install|experimental_install)( |$)/ ||
    /^agent skills / ||
    /^(rm|git (rm|mv|checkout|restore))( .*)? [^ ]*(\.agents|\.claude)\/skills/ ||
    /^(cp|mv|ln|rsync) / && $NF ~ /(\.agents|\.claude)\/skills/ { print; exit }' <<<"$commands")"
  [ -n "$what" ] || exit 0
  what="Running \`$what\`" skill=$skills_skill doc=$skills_doc
else
  rel="$(edited_path)" || exit 0
  case "$rel" in
    HealthTracker/Presentation/Views/*.swift) skill=swiftui-specialist doc=HealthTracker/Presentation/AGENTS.md ;;
    HealthTrackerTests/*.swift) skill=swift-testing-expert:swift-testing-expert doc=HealthTrackerTests/AGENTS.md ;;
    .agents/skills/* | .claude/skills/* | .agents/skill-sources.json | skills-lock.json) skill=$skills_skill doc=$skills_doc ;;
    *) exit 0 ;;
  esac
  what="Editing $rel"
fi
[ ! -e "$(state_path "$(skill_marker "$skill")")" ] || exit 0
# A plugin skill can only be loaded where its plugin is installed, for the user or for this project
# (a worktree shares its main checkout's install), and enabled by the merged settings (local over
# project over user). A cloud session or another clone may lack it.
if [[ "$skill" == *:* ]]; then
  config="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
  project="${CLAUDE_PROJECT_DIR:-$(dirname "$0")/../..}"
  main="$(git -C "$project" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || exit 0
  id="$(jq -r --arg prefix "${skill%%:*}@" --arg main "${main%/.git}" 'first(.plugins | to_entries[]
    | select((.key | startswith($prefix)) and any(.value[]; .scope == "user" or .projectPath == $main)) | .key) // empty' \
    "$config/plugins/installed_plugins.json" 2>/dev/null)"
  [ -n "$id" ] || exit 0
  settings=()
  for file in "$config/settings.json" "$project/.claude/settings.json" "$project/.claude/settings.local.json"; do
    [ ! -f "$file" ] || settings+=("$file")
  done
  [ "${#settings[@]}" -gt 0 ] && jq -e -s --arg id "$id" 'map(.enabledPlugins // {} | select(has($id)) | .[$id]) | last == true' \
    "${settings[@]}" >/dev/null 2>&1 || exit 0
fi

jq -n --arg reason "$what needs Skill(\"$skill\") loaded in this session first ($doc). Call it, then retry." \
  '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $reason}}'
