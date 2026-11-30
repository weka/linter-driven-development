# ==================== language table ====================
# How a file's language is told, and which plugin owns a language. The same
# table is rendered into every plugin, so two plugins that split one scope
# agree on every file. The language block below says which of these ids this
# plugin reviews itself; the rest are routed to the plugin that owns them.
# residue-exempt: the table names every language's extension and plugin on
# purpose, the same in every rendering.
#
#   lang_of_path <path>       the language id of a source file, by extension:
#                             "custom" for a file matching --glob (then nothing
#                             else is a source file), "other" for a code file
#                             of a language with no row of its own (the
#                             generic plugin reviews it), "" for a file that is
#                             not source (a manifest, a doc, a build file, data)
#   dedicated_plugin_for <id> the plugin written for that language, or ""
#   GENERIC_PLUGIN            the plugin that reviews any language
#   plugin_cmd_prefix <name>  the prefix of that plugin's commands, as in
#                             /<prefix>-setup
#   installed_plugin_dir <n>  the folder of plugin <n> that this session can
#                             use, or "" when there is none
#   plugin_absence_reason <n> why installed_plugin_dir found no folder
GENERIC_PLUGIN='linter-driven-development'

# A .h header is C++ when the repository has C++ sources, C otherwise.
HEADER_LANG=""
header_lang() {
  [[ -n "$HEADER_LANG" ]] && { printf '%s' "$HEADER_LANG"; return; }
  if { git ls-files -- '*.cpp' '*.cc' '*.cxx' '*.hpp' 2>/dev/null || find . -type f \( -name '*.cpp' -o -name '*.cc' -o -name '*.cxx' -o -name '*.hpp' \) -not -path './.git/*' 2>/dev/null; } | head -1 | grep -q .; then
    HEADER_LANG=cpp
  else
    HEADER_LANG=c
  fi
  printf '%s' "$HEADER_LANG"
}

lang_of_path() {
  local b="${1##*/}"
  if [[ -n "${OPT_GLOB:-}" ]]; then
    case "$b" in $OPT_GLOB) printf 'custom' ;; esac
    return 0
  fi
  case "$b" in
    *.go)                                   printf 'go' ;;
    *.py)                                   printf 'python' ;;
    *.d|*.di)                               printf 'd' ;;
    *.rs)                                   printf 'rust' ;;
    *.c)                                    printf 'c' ;;
    *.h)                                    header_lang ;;
    *.cpp|*.cc|*.cxx|*.hpp|*.hh|*.hxx)      printf 'cpp' ;;
    *.java)                                 printf 'java' ;;
    *.kt|*.kts)                             printf 'kotlin' ;;
    *.rb)                                   printf 'ruby' ;;
    *.sh|*.bash)                            printf 'shell' ;;
    *.ts|*.tsx)                             printf 'typescript' ;;
    *.js|*.jsx|*.mjs|*.cjs)                 printf 'javascript' ;;
    *.cs)                                   printf 'csharp' ;;
    # Code of a language with no row above. The list is explicit: an
    # extension on no list is not source, so data and docs stay out.
    *.php|*.swift|*.scala|*.sc|*.lua|*.sql|*.pl|*.pm|*.r|*.R|*.ex|*.exs|\
    *.erl|*.hrl|*.hs|*.ml|*.mli|*.clj|*.cljs|*.dart|*.groovy|*.gradle|\
    *.vb|*.fs|*.fsx|*.zig|*.nim|*.jl|*.ps1|*.psm1|*.m|*.mm|*.vue|*.svelte|\
    *.tf|*.proto|*.zsh|*.fish)              printf 'other' ;;
  esac
  return 0
}

dedicated_plugin_for() {
  case "$1" in
    go|python)              printf '%s-linter-driven-development' "$1" ;;
    typescript|javascript)  printf 'ts-react-linter-driven-development' ;;
  esac
  return 0
}

plugin_cmd_prefix() {
  case "$1" in
    go-linter-driven-development)        printf 'go-ldd' ;;
    python-linter-driven-development)    printf 'py-ldd' ;;
    ts-react-linter-driven-development)  printf 'tsr-ldd' ;;
    *)                                   printf 'ldd' ;;
  esac
  return 0
}

# _json_top_name <file>: the top-level "name" string of a JSON object, for a
# run without jq. It reads the file in any layout, and skips a "name" inside a
# nested object.
_json_top_name() {
  awk 'BEGIN { RS = "\001" } {
    n = length($0); depth = 0; key = ""; want = 0; i = 1
    while (i <= n) {
      c = substr($0, i, 1)
      if (c == "\"") {
        str = ""; j = i + 1
        while (j <= n) {
          d = substr($0, j, 1)
          if (d == "\\") { str = str substr($0, j, 2); j += 2; continue }
          if (d == "\"") break
          str = str d; j++
        }
        if (want) { print str; exit }
        key = (depth == 1) ? str : ""; i = j + 1; continue
      }
      if (c == ":") want = (depth == 1 && key == "name")
      else if (c == "{" || c == "[") { depth++; want = 0 }
      else if (c == "}" || c == "]") { depth--; want = 0 }
      else if (c == ",") { key = ""; want = 0 }
      i++
    }
  }' "$1"
}
# How a plugin is found, in this order:
#   1. LDD_PLUGIN_DIRS, a ":"-separated list of absolute plugin folders (the
#      folders a session loads with "claude --plugin-dir"): the first folder
#      whose .claude-plugin/plugin.json has the name <n>. A relative folder
#      does not count: the scripts run from --root, not from the caller's
#      folder.
#   2. The installed-plugins file (LDD_INSTALLED_PLUGINS names another file):
#      the first entry for <n> that has an installPath, has the scope "user"
#      or the scope "project" or "local" with a projectPath that holds $ROOT,
#      and that the settings do not disable. The settings are the user file
#      (LDD_USER_SETTINGS names another one; none when LDD_INSTALLED_PLUGINS
#      is set and LDD_USER_SETTINGS is not), then $ROOT/.claude/settings.json,
#      then $ROOT/.claude/settings.local.json; the last one that names the
#      entry decides.
# Step 2 needs jq (LDD_JQ names another binary). Without jq, the first entry
# of the file counts, with no scope or settings check, and the file must have
# one key per line, as Claude Code writes it.
_plugin_lookup() {
  local name="$1" root="${ROOT:-$(pwd)}" jq="${LDD_JQ:-jq}" d n
  command -v "$jq" >/dev/null 2>&1 || jq=""
  while IFS= read -r d; do
    [[ "$d" == /* && -f "$d/.claude-plugin/plugin.json" ]] || continue
    if [[ -n "$jq" ]]; then n=$("$jq" -r '.name // ""' "$d/.claude-plugin/plugin.json" 2>/dev/null)
    else n=$(_json_top_name "$d/.claude-plugin/plugin.json"); fi
    if [[ "$n" == "$name" ]]; then printf 'dir\t%s\n' "$(cd "$d" && pwd)"; return 0; fi
  done < <(printf '%s\n' "${LDD_PLUGIN_DIRS:-}" | tr ':' '\n')
  local f="${LDD_INSTALLED_PLUGINS:-$HOME/.claude/plugins/installed_plugins.json}"
  [[ -f "$f" ]] || { printf 'why\t%s\n' "$name is not installed (no $f)"; return 0; }
  if [[ -z "$jq" ]]; then
    d=$(awk -v key="\"$name@" '
      index($0, key) { if (/"installPath"/) exit; found = 1; next }
      found && /"[^"]*@[^"]*"[[:space:]]*:/ { exit }
      found && /"installPath"/ { sub(/^[^:]*:[ \t]*"/, ""); sub(/".*$/, ""); print; done = 1; exit }
      END { if (found && !done) print "-" }
    ' "$f")
    if [[ "$d" == "-" ]]; then printf 'why\t%s\n' "$name is listed with no installPath in $f"
    elif [[ -n "$d" ]]; then printf 'dir\t%s\n' "$d"
    elif grep -q "\"$name@" "$f"; then printf 'why\t%s\n' "$name is in $f, but without jq the file must have one key per line"
    else printf 'why\t%s\n' "$name is not listed in $f"; fi
    return 0
  fi
  local hits key path settings s v why=""
  # One line per entry: "dir TAB key TAB path" for an entry of this session,
  # else one "why" line.
  if ! hits=$("$jq" -r --arg n "$name@" --arg root "$root" '
    [(.plugins // {}) | to_entries[] | select(.key | startswith($n)) | .key as $k | .value[] | . + {key: $k}] as $all
    | [$all[] | select(.installPath != null and (.scope == "user"
          or ((.scope == "project" or .scope == "local") and .projectPath != null
              and (.projectPath as $pp | $root == $pp or ($root | startswith($pp + "/"))))))] as $here
    | if ($here | length) > 0 then $here[] | "dir\t\(.key)\t\(.installPath)"
      elif ($all | length) > 0 then "why\t" + ([
          ([$all[] | select(.installPath == null)] | select(length > 0) | "listed with no installPath"),
          ([$all[] | select(.installPath != null and (.scope == "project" or .scope == "local") and .projectPath != null) | .projectPath]
            | select(length > 0) | "listed only for another project (\(join(", ")))"),
          ([$all[] | select(.installPath != null and (.scope == "project" or .scope == "local") and .projectPath == null)]
            | select(length > 0) | "listed for a project with no projectPath"),
          ([$all[] | select(.installPath != null and .scope != "user" and .scope != "project" and .scope != "local") | .scope // "none"]
            | unique | select(length > 0) | "listed with an unknown scope (\(join(", ")))")
        ] | join("; "))
      else "why\tnot listed" end' "$f" 2>&1); then
    printf 'why\t%s\n' "$name: jq cannot read $f: ${hits##*$'\n'}"; return 0
  fi
  case "$hits" in
    "") printf 'why\t%s\n' "$name: $f is empty"; return 0 ;;
    why*) printf 'why\t%s %s in %s\n' "$name is" "${hits#why	}" "$f"; return 0 ;;
  esac
  if [[ -n "${LDD_USER_SETTINGS+x}" ]]; then settings="$LDD_USER_SETTINGS"
  elif [[ -n "${LDD_INSTALLED_PLUGINS:-}" ]]; then settings=""
  else settings="$HOME/.claude/settings.json"; fi
  while IFS=$'\t' read -r _ key path; do
    v="" d=""
    for s in "$settings" "$root/.claude/settings.json" "$root/.claude/settings.local.json"; do
      [[ -n "$s" && -f "$s" ]] || continue
      n=$("$jq" -r --arg k "$key" '.enabledPlugins[$k] | if . == null then "" else tostring end' "$s" 2>/dev/null) || continue
      [[ -n "$n" ]] && { v="$n"; d="$s"; }
    done
    if [[ "$v" != "false" ]]; then printf 'dir\t%s\n' "$path"; return 0; fi
    why="${why:-$name is disabled in $d}"
  done <<< "$hits"
  printf 'why\t%s\n' "$why"
}
installed_plugin_dir() { _plugin_lookup "$1" | awk -F'\t' '$1 == "dir" { print $2 }'; }
plugin_absence_reason() { _plugin_lookup "$1" | awk -F'\t' '$1 == "why" { print $2 }'; }
# ================== end language table ==================
