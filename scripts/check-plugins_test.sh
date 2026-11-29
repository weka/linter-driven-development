#!/usr/bin/env bash
# Fixture tests for check-plugins.sh: a copy of the ldd-pr-review plugin passes, and
# each broken copy fails with the problem it plants.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
check="$here/check-plugins.sh"
failed=0

# fixture <dir>: a marketplace that lists only a copy of ldd-pr-review.
fixture() {
  mkdir -p "$1/.claude-plugin"
  cp -R "$root/ldd-pr-review" "$1/ldd-pr-review"
  printf '{"name":"t","owner":{"name":"t"},"plugins":[{"name":"ldd-pr-review","source":"./ldd-pr-review"}]}\n' \
    >"$1/.claude-plugin/marketplace.json"
}

# expect <want exit> <want text> <name> <break command>
expect() {
  local want=$1 text=$2 name=$3 cmd=$4 dir out code
  dir=$(mktemp -d "${TMPDIR:-/tmp}/check-plugins.XXXXXX")
  fixture "$dir"
  (cd "$dir" && eval "$cmd")
  out=$(bash "$check" "$dir" 2>&1); code=$?
  rm -rf "$dir"
  if [[ $code -eq $want && "$out" == *"$text"* ]]; then
    echo "PASS  $name"
  else
    echo "FAIL  $name (exit $code, want $want)"; printf '%s\n' "$out"
    failed=1
  fi
}

expect 0 "OK" "an unchanged plugin passes" ":"
expect 1 "not valid JSON" "a broken plugin.json fails" \
  "printf '{' > ldd-pr-review/.claude-plugin/plugin.json"
expect 1 'names the plugin "other"' "a plugin.json name that differs from the marketplace fails" \
  "jq '.name=\"other\"' ldd-pr-review/.claude-plugin/plugin.json > p && mv p ldd-pr-review/.claude-plugin/plugin.json"
expect 1 'has the name "wrong"' "an agent name that differs from its file name fails" \
  "sed -i.bak 's/^name: cold-adversary/name: wrong/' ldd-pr-review/agents/cold-adversary.md"
expect 1 '"ldd-pr-review:cold-adversary"' "a reference to an agent that is gone fails" \
  "rm ldd-pr-review/agents/cold-adversary.md"
expect 1 "missing or not valid JSON" "a marketplace source that is wrong fails" \
  "jq '.plugins[0].source=\"./nowhere\"' .claude-plugin/marketplace.json > m && mv m .claude-plugin/marketplace.json"

exit "$failed"
