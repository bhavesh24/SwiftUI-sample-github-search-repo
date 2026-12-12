#!/bin/bash
# PreToolUse hook (Bash): blocks git commits and pushes on develop/main.
# Exit 2 blocks the tool call and shows stderr to Claude.

cmd=$(jq -r '.tool_input.command // empty')
[ -z "$cmd" ] && exit 0

protected='develop|main'
is_commit=0
is_push=0
echo "$cmd" | grep -Eq '(^|[^[:alnum:]_-])git([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+commit([[:space:]]|$)' && is_commit=1
echo "$cmd" | grep -Eq '(^|[^[:alnum:]_-])git([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+push([[:space:]]|$)' && is_push=1
[ $is_commit -eq 0 ] && [ $is_push -eq 0 ] && exit 0

branch=$(git -C "${CLAUDE_PROJECT_DIR:-.}" branch --show-current 2>/dev/null)

block() {
  echo "Blocked: $1. Don't commit or push directly to develop or main. Branch from develop as feature/<name> or fix/<name> and open a PR against develop." >&2
  exit 2
}

if echo "$branch" | grep -Eqx "$protected"; then
  [ $is_commit -eq 1 ] && block "git commit on '$branch'"
  [ $is_push -eq 1 ] && block "git push from '$branch'"
fi

# Push naming a protected branch as a target, e.g. "origin develop", "HEAD:main", "refs/heads/main".
if [ $is_push -eq 1 ] && echo "$cmd" | grep -Eq "([[:space:]]|:|refs/heads/)\+?($protected)([[:space:];&|)]|$)"; then
  block "git push targeting develop or main"
fi

exit 0
