#!/usr/bin/env bash
# Checks that every plugin the marketplace lists can load and that its names agree:
#   - the marketplace manifest and each plugin.json are valid JSON;
#   - each plugin.json name equals the name of its marketplace entry;
#   - each agent's frontmatter name equals its file name, and each skill's
#     frontmatter name equals its directory name;
#   - each "<plugin>:<name>" reference that a plugin makes to itself names an
#     agent, a skill or a command that the plugin has.
#
# Usage: bash scripts/check-plugins.sh [<repo root>]
set -uo pipefail
root=${1:-$(cd "$(dirname "$0")/.." && pwd)}
manifest="$root/.claude-plugin/marketplace.json"
fails=0
fail() { echo "check-plugins: $*"; fails=$((fails + 1)); }

# frontmatter_name <file>: the name in the frontmatter that opens the file. The
# frontmatter must start on line 1 and end at the first closing "---". A file
# with no such frontmatter, or with no name in it, prints nothing.
frontmatter_name() {
  awk 'NR == 1 { if ($0 != "---") exit; inside = 1; next }
       $0 == "---" { closed = 1; exit }
       name == "" && /^name:/ { sub(/^name:[[:space:]]*/, ""); name = $0 }
       END { if (closed) print name }' "$1" | tr -d '"'"'"
}
# check_name <plugin> <file label> <want> <got>
check_name() {
  if [[ -z "$4" ]]; then fail "$1: $2 has no name in a frontmatter that starts on line 1 and is closed"
  elif [[ "$4" != "$3" ]]; then fail "$1: $2 has the name \"$4\""
  fi
}

command -v jq >/dev/null 2>&1 || { echo "check-plugins: jq is not installed"; exit 2; }
if ! jq -e . "$manifest" >/dev/null 2>&1; then
  echo "check-plugins: $manifest is not valid JSON"
  exit 1
fi
# One line per plugin: name TAB source. A source that is not a path (a GitHub or
# URL source) fails the check: that plugin is not in this repo.
if ! entries=$(jq -er '.plugins | if length == 0 then error("no plugins") else .[] end
    | [(.name // error("a plugin has no name")),
       (.source | if type == "string" then . else error("plugin \(.) has a source that is not a path") end)]
    | @tsv' "$manifest" 2>&1); then
  echo "check-plugins: $manifest: $entries"
  exit 1
fi
dups=$(printf '%s\n' "$entries" | cut -f1 | sort | uniq -d)
[[ -z "$dups" ]] || fail "the marketplace lists these names more than once: $dups"

while IFS=$'\t' read -r name source; do
  dir="$root/${source#./}"
  pj="$dir/.claude-plugin/plugin.json"
  if ! jq -e . "$pj" >/dev/null 2>&1; then
    fail "$name: $pj is missing or not valid JSON"
    continue
  fi
  pj_name=$(jq -r '.name' "$pj")
  [[ "$pj_name" == "$name" ]] || fail "$name: plugin.json names the plugin \"$pj_name\""

  known=(-)
  for f in "$dir"/agents/*.md; do
    [[ -e "$f" ]] || continue
    stem=$(basename "$f" .md)
    got=$(frontmatter_name "$f")
    check_name "$name" "agents/$stem.md" "$stem" "$got"
    known+=("$stem")
  done
  for f in "$dir"/skills/*/SKILL.md; do
    [[ -e "$f" ]] || continue
    stem=$(basename "$(dirname "$f")")
    got=$(frontmatter_name "$f")
    check_name "$name" "skills/$stem/SKILL.md" "$stem" "$got"
    known+=("$stem")
  done
  for f in "$dir"/commands/*.md; do
    [[ -e "$f" ]] || continue
    known+=("$(basename "$f" .md)")
  done

  refs=$(grep -rhoE "(^|[^a-z0-9-])$name:[a-z0-9-]+" --include='*.md' --include='*.json' "$dir" 2>/dev/null \
    | sed -E "s/^.*$name://" | sort -u)
  for ref in $refs; do
    found=0
    for k in "${known[@]}"; do [[ "$k" == "$ref" ]] && { found=1; break; }; done
    (( found )) || fail "$name: a file names \"$name:$ref\", but the plugin has no agent, skill or command \"$ref\""
  done
done <<<"$entries"

if (( fails > 0 )); then
  echo "check-plugins: $fails problem(s)"
  exit 1
fi
echo "check-plugins: OK"
