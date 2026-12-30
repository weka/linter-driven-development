#!/usr/bin/env bash
# Detection pass of the pre-commit review for the linter-driven-development plugin.
#
# Runs every falsifying question's detect line over the review's scope and
# writes three tables into the scope bundle: hits.tsv (one row per hit, capped
# per question with the overflow counted), hits-all.tsv (the same rows uncapped,
# for a capped question's reader) and counts.tsv (one row per question). The
# counts table and the per-family totals are printed; hunters read the hits
# table rows of their family. What each question asks stays in the rules — the
# detect line is the lead generator, never the judgment.
#
# Usage:  bash scripts/ldd-detect.sh [options] <bundle-dir>
#         <bundle-dir>      the bundle ldd-scope.sh wrote; its files.txt is the
#                           scope, hits.tsv and counts.tsv are written beside it.
#                           A directory holding groups.txt is a scope split by
#                           language: every group's bundle is run in turn by the
#                           ldd-detect.sh of the plugin that reviews it, under a
#                           "== <id> — <plugin> ==" line, and an excluded group
#                           says why it was not reviewed
#   --files <list>          read the scope from this file instead of files.txt
#   --root <dir>            the reviewed repository (default: cwd); scope paths
#                           are relative to it
#   --rules <dir>           the rule files (default: ../rules beside this script)
#   --cap <n>               hits kept per question in hits.tsv (default 40)
#   --plan                  print the parsed detect lines and exit; nothing runs
#   --glob <pattern>        the scope is one group of a language the table
#                           does not know, matched by this glob
#   --test-re <ERE>         test-file pattern over relative paths, same case.
#                           A bundle carries the pattern ldd-scope.sh used
#                           (test-re.txt), and a custom group its glob
#                           (language.txt): the bundle's values win, and a
#                           --glob or --test-re that differs is a usage error
#   --gate-budget <s>       wall-clock seconds the R9 gate may run (default: no
#                           limit); on expiry the gate is stopped and its
#                           questions are counted "inconclusive", never 0
#
# A gate that fails — an exit other than 0 or 1, or an exit 1 with no
# violation summary — makes its questions "inconclusive" the same way. The
# "R9 gate:" line and stderr name why: the gate's own error message, else its
# first other unindented line. The rest of the pass runs. Alone,
# check-repo-brain.sh still exits 2 on a failure. A script that exits other than
# 0 makes its questions "inconclusive" the same way; the "ldd-lint:" line names
# its exit code and first error line.
#
# The scope's language is the bundle's language.txt; without it, the files in
# files.txt tell it by extension, and a list that spans several languages is
# refused: ldd-scope.sh writes one bundle per language.
#
# Detect lines — one per numbered question under "## Falsifying questions":
#   Detect-grep: `<ERE>` [files=src|test|all] [exclude-path=<ERE>,<ERE>] [context=<n>]
#                grep -nHE over the scope files (default: the non-test ones);
#                exclude-path drops paths matching any listed ERE; context
#                appends the next n lines to each hit's excerpt
#   Detect-path: `<ERE>`   over the scope's relative paths (layer directories,
#                role-named packages); a hit's line is 0
#   Detect-gate: Q<n>      the R9 gate's [Q<n>] report lines, from one run of
#                check-repo-brain.sh beside this script over --root. On a
#                scoped bundle (no dirs.txt) the gate runs with --scope: it
#                checks the bundle's docs (docs.txt) in full, and in the
#                docs that name a scope file or cite a symbol the diff
#                removes only those links and symbols; it checks the code
#                edges of the scope's code files and no root wiring; with
#                no such doc its doc checks are skipped. The repository-wide findings belong to a
#                whole-repository review
#   Detect-script: <script> <subcommand> [--flag ...]
#                the gap linter's findings, from one run of a sibling script
#                (today ldd-lint, with file-length, package-size or
#                error-text) over the scope's files, forwarding --glob and
#                --test-re. A hit's file is the path, its line is the
#                linter's line (0 for a whole file or directory) and its
#                excerpt is the linter's message, which carries the
#                measurement and the limit's source.
#                The linter's threshold lines print under the "R9 gate:" line,
#                each as "ldd-lint: threshold: ...", so the report shows which
#                limit applied, whether the repository's own linter holds it,
#                and, for a held file-length rule read with --measure-held,
#                that the script measured against that linter's limit
#   Detect: judgment       no mechanical lead; the hunter runs the prose
# A question with no detect line, two of them, or a malformed one is an error:
# the generator's lint-core keeps the rule files honest, and this script refuses
# to run a table it cannot fill.
#
# Tables (tab-separated, no header):
#   hits.tsv    rule  question  kind  file  line  excerpt
#               the overflow row of a capped question: file "-", line 0,
#               excerpt "+<n> more hit(s) not listed"
#   hits-all.tsv  the same columns, every hit, no cap and no overflow row
#   counts.tsv  rule  question  kind  hits      (judgment rows carry "-", gate
#               rows "inconclusive" when the gate ran out of --gate-budget
#               or failed, script rows "inconclusive" when the script exited
#               other than 0)
#               the last row is SUPPRESS  -  grep  <n>: suppression directives
#               on the diff's added lines when the bundle has a diff.patch,
#               else over every scope file
# Two runs over one tree write byte-identical counts.tsv.
#
# Exit codes: 0 tables written (a failed gate's rows "inconclusive") ·
#             2 usage error, a detect line that does not parse, a pattern
#             grep rejects, or a non-empty scope in which no file matches the
#             source glob (a glob mismatch, never an empty table)
#
# Uses only POSIX-portable tools: grep, sed, awk, sort, wc, head. GNU grep's
# \b and \s are assumed, as the rules already assume them.

set -u

SCRIPT_NAME="ldd-detect"
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
RULES_DIR="$SCRIPT_DIR/../rules"
ROOT="$(pwd)"
FILES_LIST=""
CAP=40
PLAN=0
OPT_GLOB=""
OPT_TEST_RE=""
GATE_BUDGET=0
BUNDLE=""

usage() { sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
die() { echo "$SCRIPT_NAME: $*" >&2; exit 2; }

# value <option> <remaining argument count> — a value-taking option needs one
value() { (( $2 >= 2 )) || die "$1 needs a value"; }

while (( $# > 0 )); do
  case "$1" in
    --files)   value "$1" $#; FILES_LIST="$2"; shift 2 ;;
    --root)    value "$1" $#; ROOT="$2"; shift 2 ;;
    --rules)   value "$1" $#; RULES_DIR="$2"; shift 2 ;;
    --cap)     value "$1" $#; CAP="$2"; shift 2 ;;
    --plan)    PLAN=1; shift ;;
    --glob)    value "$1" $#; OPT_GLOB="$2"; shift 2 ;;
    --test-re) value "$1" $#; OPT_TEST_RE="$2"; shift 2 ;;
    --gate-budget) value "$1" $#; GATE_BUDGET="$2"; shift 2 ;;
    -h|--help) usage ;;
    --*)       die "unknown option: $1" ;;
    *)         [[ -n "$BUNDLE" ]] && die "one bundle directory, got also: $1"; BUNDLE="$1"; shift ;;
  esac
done
[[ "$CAP" =~ ^[0-9]+$ ]] || die "--cap takes a number, got: $CAP"
[[ "$GATE_BUDGET" =~ ^[0-9]+$ ]] || die "--gate-budget takes a number of seconds, got: $GATE_BUDGET"
[[ -d "$RULES_DIR" ]] || die "no rules directory: $RULES_DIR"
RULES_DIR=$(cd "$RULES_DIR" && pwd)
if (( ! PLAN )); then
  [[ -n "$BUNDLE" ]] || die "pass the bundle directory (see --help)"
  [[ -d "$BUNDLE" ]] || die "not a directory: $BUNDLE"
  BUNDLE=$(cd "$BUNDLE" && pwd)
  [[ -z "$FILES_LIST" ]] && FILES_LIST="$BUNDLE/files.txt"
  [[ -f "$FILES_LIST" || -f "$BUNDLE/groups.txt" ]] || die "no scope list: $FILES_LIST"
  FILES_LIST=$(cd "$(dirname "$FILES_LIST")" && pwd)/$(basename "$FILES_LIST")
  [[ -d "$ROOT" ]] || die "not a directory: $ROOT"
  cd "$ROOT" || exit 2
fi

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

# ==================== language block: any language ====================
# Everything language-specific the review scripts need. The driver calls only
# the LANG_* variables and lang_* functions defined here. This is the generic
# plugin's block: one row per language the language table above names, so a
# group of any of them is reviewed here when no plugin written for that
# language is installed. Which file is which language is the table, shared by
# every plugin; this block only says how each language writes a comment, a
# suppression directive and a test file.
#
# Contract:
#   LANG_NATIVE         the language ids this plugin reviews itself; a group of
#                       any other id is routed to the plugin that owns it
#   lang_configure <id> sets the variables below for that id; "custom" is the
#                       --glob override: a language the table does not know,
#                       reviewed with the broad row at the end; "other" is a
#                       code file the table lists with no row of its own,
#                       reviewed with the same broad row;
#                       exit 2 for an id this block has no row for
#   LANG_EXCLUDE_RE     ERE over a relative path: never reviewed
#   LANG_OUTPUT_RE      ERE over a relative path: build output unless git keeps the
#                       file; empty when the language has no such folder
#   LANG_SUPPRESS_RE    ERE: a lint-suppression directive on a source line
#   LANG_COMMENT_RE     ERE: a source line that carries a comment (bracket
#                       expressions, no backslashes: the driver hands it to
#                       awk -v, which eats `\*` under gawk)
#   LANG_DIRECTIVE_RE   ERE: a comment line that is a directive, not prose
#   LANG_GENERATED_RE   ERE: a marker in a file's head that says it is generated
#   lang_is_test <path> exit 0 iff the path is a test file (--test-re overrides)
LANG_NATIVE="go python d rust c cpp java kotlin ruby shell typescript javascript csharp other custom"
LANG_ID=""

lang_configure() {
  LANG_ID="$1"
  LANG_OUTPUT_RE=''
  LANG_GENERATED_RE='Code generated .* DO NOT EDIT|DO NOT EDIT|@generated|automatically generated|Generated by'
  case "$1" in
    go)
      LANG_EXCLUDE_RE='(^|/)(vendor|\.git|testdata)/'
      LANG_SUPPRESS_RE='//nolint'
      LANG_COMMENT_RE='//'
      LANG_DIRECTIVE_RE='//(go:|nolint| Output:|line |export |extern )'
      ;;
    python)
      LANG_EXCLUDE_RE='(^|/)(\.venv|venv|\.git|node_modules|__pycache__|\.tox)/'
      LANG_OUTPUT_RE='(^|/)(build|dist)/'
      LANG_SUPPRESS_RE='#\s*(noqa|pylint:\s*disable|type:\s*ignore|ty:\s*ignore)'
      LANG_COMMENT_RE='(#|""")'
      LANG_DIRECTIVE_RE='#\s*(noqa|type:|ty:|pragma|fmt:|pylint:|ruff:|isort:|!)|>>>'
      ;;
    d)
      # D comments: // line, /* block */ and /+ nested +/. D-Scanner's
      # suppression is a comment: // @suppress(dscanner.<check>). A file's
      # inline `unittest` blocks test the production code beside them and keep
      # the file a production file; a test file is one under a test directory
      # or named *_test.d.
      LANG_EXCLUDE_RE='(^|/)(\.git|\.dub|vendor)/'
      LANG_SUPPRESS_RE='@suppress\('
      LANG_COMMENT_RE='(//|/[*]|/[+])'
      LANG_DIRECTIVE_RE='@suppress\(|dfmt (on|off)|#!'
      ;;
    rust)
      LANG_EXCLUDE_RE='(^|/)(\.git|target|vendor)/'
      LANG_SUPPRESS_RE='#!?\[allow\('
      LANG_COMMENT_RE='(//|/[*])'
      LANG_DIRECTIVE_RE='rustfmt::skip|clippy::'
      ;;
    c|cpp)
      LANG_EXCLUDE_RE='(^|/)(\.git|third_party|vendor)/'
      LANG_SUPPRESS_RE='NOLINT|cppcheck-suppress|#pragma (warning\s*\(\s*disable|GCC diagnostic ignored|clang diagnostic ignored)'
      LANG_COMMENT_RE='(//|/[*])'
      LANG_DIRECTIVE_RE='NOLINT|cppcheck-suppress|clang-format (on|off)|IWYU'
      ;;
    java|kotlin)
      LANG_EXCLUDE_RE='(^|/)(\.git|target|\.gradle)/'
      LANG_OUTPUT_RE='(^|/)build/'
      LANG_SUPPRESS_RE='@Suppress(Warnings)?\(|NOSONAR|noinspection|CHECKSTYLE:OFF|ktlint-disable|detekt:'
      LANG_COMMENT_RE='(//|/[*])'
      LANG_DIRECTIVE_RE='noinspection|CHECKSTYLE|NOSONAR|@formatter:|ktlint-|detekt:'
      ;;
    ruby)
      LANG_EXCLUDE_RE='(^|/)(\.git|vendor/bundle|tmp)/'
      LANG_SUPPRESS_RE='rubocop:disable|steep:ignore'
      LANG_COMMENT_RE='(#|=begin)'
      LANG_DIRECTIVE_RE='rubocop:|frozen_string_literal|encoding:|#!'
      ;;
    shell)
      LANG_EXCLUDE_RE='(^|/)(\.git)/'
      LANG_SUPPRESS_RE='shellcheck disable'
      LANG_COMMENT_RE='#'
      LANG_DIRECTIVE_RE='shellcheck|#!'
      ;;
    typescript|javascript)
      LANG_EXCLUDE_RE='(^|/)(\.git|node_modules|dist)/'
      LANG_SUPPRESS_RE='eslint-disable|@ts-(ignore|expect-error|nocheck)|biome-ignore'
      LANG_COMMENT_RE='(//|/[*])'
      LANG_DIRECTIVE_RE='eslint-|@ts-|prettier-ignore|biome-ignore|/// *<reference|#!'
      ;;
    csharp)
      LANG_EXCLUDE_RE='(^|/)(\.git|bin|obj)/'
      LANG_SUPPRESS_RE='#pragma warning disable|\[SuppressMessage'
      LANG_COMMENT_RE='(//|/[*])'
      LANG_DIRECTIVE_RE='ReSharper|#pragma'
      ;;
    other|custom)
      # A language with no row of its own: every common comment marker and
      # suppression spelling, so the review needs no row per language.
      LANG_EXCLUDE_RE='(^|/)(vendor|\.git|node_modules|\.venv|target)/'
      LANG_OUTPUT_RE='(^|/)(build|dist)/'
      LANG_SUPPRESS_RE='nolint|noqa|pylint:\s*disable|eslint-disable|#\[allow\(|@SuppressWarnings|type:\s*ignore|NOSONAR|rubocop:disable|shellcheck disable'
      LANG_COMMENT_RE='(//|#|/[*]|--|""")'
      LANG_DIRECTIVE_RE='//go:|nolint|#\s*(noqa|type:|pragma|!)|eslint-|@ts-|pragma'
      ;;
    *) return 2 ;;
  esac
  return 0
}

lang_is_test() {
  [[ -n "${OPT_TEST_RE:-}" ]] && { printf '%s\n' "$1" | grep -qE -- "$OPT_TEST_RE"; return; }
  case "$LANG_ID" in
    go) [[ "$1" == *_test.go ]] ;;
    python)
      case "$1" in
        *_test.py|test_*.py|*/test_*.py|conftest.py|*/conftest.py|tests/*|*/tests/*) return 0 ;;
      esac
      return 1 ;;
    d)
      case "$1" in
        *_test.d|test/*|*/test/*|tests/*|*/tests/*|testing/*|*/testing/*) return 0 ;;
      esac
      return 1 ;;
    rust)
      case "$1" in
        *_test.rs|tests/*|*/tests/*|benches/*|*/benches/*) return 0 ;;
      esac
      return 1 ;;
    java|kotlin)
      case "$1" in
        *Test.java|*Tests.java|*IT.java|*Test.kt|*Tests.kt|src/test/*|*/src/test/*|src/*Test/*|*/src/*Test/*) return 0 ;;
      esac
      return 1 ;;
    ruby)
      case "$1" in
        *_spec.rb|*_test.rb|spec/*|*/spec/*|test/*|*/test/*) return 0 ;;
      esac
      return 1 ;;
    csharp)
      case "$1" in
        *Test.cs|*Tests.cs|*.Tests/*|*/*.Tests/*|test/*|*/test/*|tests/*|*/tests/*) return 0 ;;
      esac
      return 1 ;;
    *)
      case "$1" in
        *_test.*|*.test.*|*.spec.*|*Test.*|test_*|*/test_*|test/*|*/test/*|tests/*|*/tests/*|spec/*|*/spec/*|__tests__/*|*/__tests__/*) return 0 ;;
      esac
      return 1 ;;
  esac
}
# ================== end language block: any language ==================

# ==================== skipped paths ====================
# Which source files are never reviewed or measured, and why. The same in every
# plugin's scripts. LANG_EXCLUDE_RE names paths that are never the
# repository's own code. LANG_OUTPUT_RE names folders that hold build output in
# many repositories and source in others, so git decides: a file that git tracks
# or does not ignore is source.
#
#   load_git_ignored    reads paths on stdin, once, before the first skip_reason;
#                       one git call answers for all of them
#   skip_reason <path>  prints why the path is skipped; exit 1, and no text,
#                       when it is not
ASK_GIT=0
GIT_IGNORED=""
load_git_ignored() {
  ASK_GIT=0; GIT_IGNORED=""
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 0
  ASK_GIT=1
  GIT_IGNORED=$(git -c core.quotepath=off check-ignore --stdin 2>/dev/null)
  return 0
}

skip_reason() {
  if [[ "$1" =~ $LANG_EXCLUDE_RE ]]; then
    printf 'a dependency, tool or generated path: %s' "$(printf '%s' "${BASH_REMATCH[0]}" | sed 's|^/||; s|/$||')"
    return 0
  fi
  [[ -n "$LANG_OUTPUT_RE" && "$1" =~ $LANG_OUTPUT_RE ]] || return 1
  if (( ! ASK_GIT )); then printf 'build output folder, no git to ask'; return 0; fi
  case $'\n'"$GIT_IGNORED"$'\n' in
    *$'\n'"$1"$'\n'*) printf 'build output that git ignores'; return 0 ;;
  esac
  return 1
}
# ================== end skipped paths ==================

# ---------- a scope split by language: one run per group ----------
if (( ! PLAN )) && [[ -f "$BUNDLE/groups.txt" ]]; then
  failed=0
  while IFS=$'\t' read -r id plugin plugin_dir bundle note; do
    [[ -n "$id" ]] || continue
    if [[ "$bundle" == "-" ]]; then
      echo "== $id — not reviewed: $note =="
      echo
      continue
    fi
    echo "== $id — $plugin${note:+ ($note)} =="
    script="$plugin_dir/scripts/ldd-detect.sh"
    if [[ ! -f "$script" ]]; then
      echo "$SCRIPT_NAME: $plugin has no ldd-detect.sh at $script; the $id group is inconclusive" >&2
      failed=1
      continue
    fi
    args=(--root "$ROOT" --cap "$CAP")
    [[ -n "$OPT_TEST_RE" ]] && args+=(--test-re "$OPT_TEST_RE")
    (( GATE_BUDGET > 0 )) && args+=(--gate-budget "$GATE_BUDGET")
    bash "$script" "${args[@]}" "$bundle" || { failed=1; echo "$SCRIPT_NAME: the $id group's detection pass failed; it is inconclusive" >&2; }
    echo
  done < "$BUNDLE/groups.txt"
  (( failed == 0 )) || exit 2
  exit 0
fi

# ---------- the scope's language ----------
# --plan parses the rules and never touches the tree, so the language block is
# configured only for a run.
LANG_ID=""
if (( ! PLAN )); then
  if [[ -f "$BUNDLE/language.txt" ]]; then
    IFS=$'\t' read -r LANG_ID glob < "$BUNDLE/language.txt"
    [[ "$LANG_ID" == "custom" && -n "$OPT_GLOB" && "$OPT_GLOB" != "$glob" ]] \
      && die "--glob '$OPT_GLOB' differs from the bundle's glob '$glob' (ldd-scope.sh wrote it; drop --glob)"
    [[ "$LANG_ID" == "custom" ]] && OPT_GLOB="$glob"
  else
    ids=""
    while IFS= read -r line; do
      f="${line%% (not bundled:*}"; f="${f#./}"
      [[ -n "$f" ]] || continue
      id=$(lang_of_path "$f")
      [[ -n "$id" ]] || continue
      case " $ids " in *" $id "*) ;; *) ids="$ids $id" ;; esac
    done < "$FILES_LIST"
    ids="${ids# }"
    [[ -n "$ids" ]] || die "no source file in the scope list $FILES_LIST (pass --glob '<pattern>' for a language the table does not know)"
    [[ "$ids" == *" "* ]] && die "the scope list spans several languages ($ids); ldd-scope.sh writes one bundle per language"
    LANG_ID="$ids"
  fi
  # the test-file pattern ldd-scope.sh used, so the two scripts cannot disagree
  # on what a test file is
  if [[ -f "$BUNDLE/test-re.txt" ]]; then
    b_test_re=$(cat "$BUNDLE/test-re.txt")
    [[ -n "$OPT_TEST_RE" && "$OPT_TEST_RE" != "$b_test_re" ]] \
      && die "--test-re '$OPT_TEST_RE' differs from the bundle's '$b_test_re' (ldd-scope.sh wrote it; drop --test-re)"
    OPT_TEST_RE="$b_test_re"
  fi
  lang_configure "$LANG_ID" || die "this plugin has no language block for $LANG_ID"
fi

# ---------- the plan: every detect line, parsed ----------
# One row per question: rule TAB question TAB kind TAB pattern TAB flags.
# A parse problem prints "ERR TAB <rule> TAB <question> TAB <message>".
PLAN_AWK='
function flush() {
  if (q == 0) return
  if (ndetect == 0) print "ERR\t" rule "\t" q "\tno detect line"
  else if (ndetect > 1) print "ERR\t" rule "\t" q "\t" ndetect " detect lines (exactly one)"
  else print row
}
FNR == 1 { rule = FILENAME; sub(/^.*\//, "", rule); sub(/-.*$/, "", rule); insec = 0; q = 0; ndetect = 0; row = "" }
/^## / { if (insec) { flush(); q = 0; ndetect = 0 }; insec = ($0 ~ /^## Falsifying questions/); next }
!insec { next }
/^[0-9]+\. \*\*/ { flush(); q = $0; sub(/\..*$/, "", q); q = q + 0; ndetect = 0; row = ""; next }
q > 0 && /^[ \t]*Detect(-[a-z]+)?:/ {
  ndetect++
  line = $0; sub(/^[ \t]*/, "", line)
  kind = line; sub(/:.*$/, "", kind); sub(/^Detect-?/, "", kind)
  rest = line; sub(/^[^:]*:[ \t]*/, "", rest); sub(/[ \t]+$/, "", rest)
  if (kind == "" && rest == "judgment") { row = rule "\t" q "\tjudgment\t\t"; next }
  if (kind == "gate") {
    if (rest ~ /^Q[0-9]+$/) row = rule "\t" q "\tgate\t" rest "\t"
    else print "ERR\t" rule "\t" q "\tDetect-gate takes Q<n>, got: " rest
    next
  }
  if (kind == "script") {
    if (rest ~ /^[a-z][a-z0-9-]* [a-z][a-z-]*( --[a-z][a-z-]*)*$/) row = rule "\t" q "\tscript\t" rest "\t"
    else print "ERR\t" rule "\t" q "\tDetect-script takes <script> <subcommand> [--flag ...], got: " rest
    next
  }
  if (kind == "grep" || kind == "path") {
    if (rest !~ /^`.*`/) { print "ERR\t" rule "\t" q "\tDetect-" kind " needs a backticked pattern: " rest; next }
    pat = substr(rest, 2)
    n = 0; for (i = length(pat); i >= 1; i--) if (substr(pat, i, 1) == "`") { n = i; break }
    flags = substr(pat, n + 1); sub(/^[ \t]+/, "", flags)
    pat = substr(pat, 1, n - 1)
    if (pat == "") { print "ERR\t" rule "\t" q "\tempty pattern"; next }
    if (kind == "path" && flags != "") { print "ERR\t" rule "\t" q "\tDetect-path takes no flags: " flags; next }
    row = rule "\t" q "\t" kind "\t" pat "\t" flags
    next
  }
  print "ERR\t" rule "\t" q "\tunknown detect kind: " line
}
END { if (insec) flush() }
'

plan_file=$(mktemp)
trap 'rm -f "$plan_file" "${tmp_hits:-}" "${tmp_hits_all:-}" "${tmp_counts:-}" "${gate_out:-}" "${gate_scope:-}" "${gate_words:-}"; rm -rf "${script_cache:-}"' EXIT
rule_files=$(find "$RULES_DIR" -maxdepth 1 -name 'R*.md' | awk -F/ '{ n = $NF; sub(/^R/, "", n); sub(/-.*$/, "", n); print n "\t" $0 }' | sort -n | cut -f2)
[[ -n "$rule_files" ]] || die "no rule files (R*.md) under $RULES_DIR"
while IFS= read -r f; do
  awk "$PLAN_AWK" "$f" >> "$plan_file"
done <<< "$rule_files"

if grep -q '^ERR	' "$plan_file"; then
  grep '^ERR	' "$plan_file" | awk -F'\t' '{ printf "  %s Q%s: %s\n", $2, $3, $4 }' >&2
  die "$(grep -c '^ERR	' "$plan_file") detect line(s) do not parse (rules under $RULES_DIR)"
fi
[[ -s "$plan_file" ]] || die "no falsifying questions found under $RULES_DIR"

if (( PLAN )); then
  awk -F'\t' '{ printf "%s\tQ%s\t%s\t%s", $1, $2, $3, $4; if ($5 != "") printf "\t%s", $5; printf "\n" }' "$plan_file"
  exit 0
fi

# ---------- the scope ----------
# files.txt lines are "path" or "path (not bundled: <reason>)"; a not-bundled
# file still exists for grep unless it was deleted. Only the scope language's
# source files count, skipped paths are dropped, order is fixed for
# identical tables across runs.
load_git_ignored < <(sed -e 's/ (not bundled:.*$//' -e 's|^\./||' "$FILES_LIST")
SRC_FILES=()
TEST_FILES=()
ALL_FILES=()
n_present=0
while IFS= read -r line; do
  f="${line%% (not bundled:*}"
  f="${f#./}"
  [[ -z "$f" ]] && continue
  [[ -f "$f" ]] || continue
  n_present=$((n_present + 1))
  [[ "$(lang_of_path "$f")" == "$LANG_ID" ]] || continue
  skip_reason "$f" >/dev/null && continue
  ALL_FILES+=("$f")
done < <(LC_ALL=C sort -u "$FILES_LIST")
for f in ${ALL_FILES[@]+"${ALL_FILES[@]}"}; do
  if lang_is_test "$f"; then TEST_FILES+=("$f"); else SRC_FILES+=("$f"); fi
done
# A scope whose files exist but none of which is a source file is a glob
# mismatch between the scope and this run: an all-zero table would read as a
# clean review of nothing.
if (( ${#ALL_FILES[@]} == 0 && n_present > 0 )); then
  die "0 source + 0 test files: none of the $n_present file(s) in $FILES_LIST is a $LANG_ID source file (pass the --glob ldd-scope.sh used)"
fi

tmp_hits=$(mktemp)
tmp_hits_all=$(mktemp)
tmp_counts=$(mktemp)
gate_out=""
script_cache=""
SCRIPT_NOTES=""

# ROWS_AWK turns "file:line:text" grep output into "file TAB line TAB excerpt":
# the excerpt is one line, tabs to spaces, trimmed, cut at 200 characters.
ROWS_AWK='
{
  i = index($0, ":"); f = substr($0, 1, i - 1); rest = substr($0, i + 1)
  j = index(rest, ":"); l = substr(rest, 1, j - 1); t = substr(rest, j + 1)
  gsub(/\t/, " ", t); sub(/^[ ]+/, "", t); sub(/[ ]+$/, "", t)
  print f "\t" l "\t" substr(t, 1, 200)
}
'

# select_files <files=> <exclude-path=> — prints the scope subset, one per line
select_files() {
  local which="$1" excl="$2" f
  local -a list
  case "$which" in
    src|"") list=(${SRC_FILES[@]+"${SRC_FILES[@]}"}) ;;
    test)   list=(${TEST_FILES[@]+"${TEST_FILES[@]}"}) ;;
    all)    list=(${ALL_FILES[@]+"${ALL_FILES[@]}"}) ;;
    *)      return 1 ;;
  esac
  for f in ${list[@]+"${list[@]}"}; do
    if [[ -n "$excl" ]]; then
      printf '%s\n' "$f" | grep -qE -- "$(printf '%s' "$excl" | tr ',' '|')" && continue
    fi
    printf '%s\n' "$f"
  done
}

# parse_flags <flags> — sets FL_FILES FL_EXCLUDE FL_CONTEXT; exit 1 on a bad flag
parse_flags() {
  FL_FILES="src"; FL_EXCLUDE=""; FL_CONTEXT=0
  local fl
  for fl in $1; do
    case "$fl" in
      files=src|files=test|files=all) FL_FILES="${fl#files=}" ;;
      exclude-path=?*) FL_EXCLUDE="${fl#exclude-path=}" ;;
      context=*) FL_CONTEXT="${fl#context=}"; [[ "$FL_CONTEXT" =~ ^[0-9]+$ ]] || return 1 ;;
      *) return 1 ;;
    esac
  done
  return 0
}

# with_context <file> <line> <excerpt> <n> — the excerpt plus the next n lines
with_context() {
  local f="$1" l="$2" ex="$3" n="$4"
  printf '%s' "$ex"
  (( n == 0 )) && return 0
  awk -v s="$l" -v n="$n" 'NR > s && NR <= s + n { gsub(/\t/, " "); sub(/^[ ]+/, ""); sub(/[ ]+$/, ""); if ($0 != "") printf " ⏎ %s", substr($0, 1, 200) }' "$f"
}

# record <rule> <q> <kind> <raw-hits-file> <context>
# raw rows: file TAB line TAB excerpt. Writes the capped hits and the count.
record() {
  local rule="$1" q="$2" kind="$3" raw="$4" after="$5" total kept f l ex
  total=$(wc -l < "$raw" | tr -d ' ')
  kept=0
  while IFS=$'\t' read -r f l ex; do
    ex=$(with_context "$f" "$l" "$ex" "$after")
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$rule" "$q" "$kind" "$f" "$l" "$ex" >> "$tmp_hits_all"
    (( kept >= CAP )) && continue
    kept=$((kept + 1))
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$rule" "$q" "$kind" "$f" "$l" "$ex" >> "$tmp_hits"
  done < "$raw"
  if (( total > kept )); then
    printf '%s\t%s\t%s\t-\t0\t+%s more hit(s) not listed\n' "$rule" "$q" "$kind" "$((total - kept))" >> "$tmp_hits"
  fi
  printf '%s\t%s\t%s\t%s\n' "$rule" "$q" "$kind" "$total" >> "$tmp_counts"
}

run_grep() { # <rule> <q> <pattern> <flags>
  local rule="$1" q="$2" pat="$3" flags="$4" raw err code
  parse_flags "$flags" || die "$rule Q$q: bad detect flags: $flags"
  raw=$(mktemp); err=$(mktemp)
  local -a files=()
  while IFS= read -r f; do [[ -n "$f" ]] && files+=("$f"); done < <(select_files "$FL_FILES" "$FL_EXCLUDE")
  if (( ${#files[@]} > 0 )); then
    LC_ALL=C grep -nHE -e "$pat" -- "${files[@]}" 2>"$err" | awk "$ROWS_AWK" > "$raw"
    code=${PIPESTATUS[0]}
    if (( code == 2 )); then
      cat "$err" | head -3 >&2
      rm -f "$raw" "$err"
      die "$rule Q$q: grep rejected the pattern: $pat"
    fi
  fi
  record "$rule" "$q" grep "$raw" "$FL_CONTEXT"
  rm -f "$raw" "$err"
}

run_path() { # <rule> <q> <pattern>
  local rule="$1" q="$2" pat="$3" raw err code
  raw=$(mktemp); err=$(mktemp)
  if (( ${#ALL_FILES[@]} > 0 )); then
    printf '%s\n' "${ALL_FILES[@]}" | LC_ALL=C grep -E -- "$pat" 2>"$err" \
      | awk '{ print $0 "\t0\t" $0 }' > "$raw"
    code=${PIPESTATUS[1]}
    if (( code == 2 )); then
      cat "$err" | head -3 >&2
      rm -f "$raw" "$err"
      die "$rule Q$q: grep rejected the path pattern: $pat"
    fi
  fi
  record "$rule" "$q" path "$raw" 0
  rm -f "$raw" "$err"
}

# gate_scope_lists <scope-file> <words-file> — what a scoped gate run checks:
# every path of the scope (deleted ones too: a doc can still link to them) and
# of docs.txt; and the identifiers the diff removes — on its removed lines and
# on none of its added ones — the symbols a renamed or deleted declaration
# takes away from the docs that cite them. Comment lines (a line that opens
# with //, #, /*, *, -- or """) carry prose, not symbols, and are skipped,
# and a word the scope's files still carry after the change is not removed.
gate_scope_lists() {
  local scope="$1" words="$2" line f
  {
    while IFS= read -r line; do
      f="${line%% (not bundled:*}"; f="${f#./}"
      [[ -n "$f" ]] && printf '%s\n' "$f"
    done < "$FILES_LIST"
    [[ -f "$BUNDLE/docs.txt" ]] && cat "$BUNDLE/docs.txt"
  } | LC_ALL=C sort -u > "$scope"
  : > "$words"
  [[ -s "$BUNDLE/diff.patch" ]] || return 0
  grep -vE '^(\+\+\+|---) ' "$BUNDLE/diff.patch" | grep -E '^[-+]' \
    | LC_ALL=C awk '
        {
          s = substr($0, 1, 1); t = substr($0, 2)
          if (t ~ /^[ \t]*(\/\/|#|\/\*|\*|--|""")/) next
          while (match(t, /[A-Za-z_][A-Za-z0-9_]*/)) {
            w = substr(t, RSTART, RLENGTH); t = substr(t, RSTART + RLENGTH)
            if (s == "+") add[w] = 1; else del[w] = 1
          }
        }
        END { for (w in del) if (!(w in add)) print w }' \
    | LC_ALL=C sort > "$words.removed"
  if (( ${#ALL_FILES[@]} > 0 )); then
    cat -- "${ALL_FILES[@]}" | LC_ALL=C tr -cs 'A-Za-z0-9_' '\n' \
      | LC_ALL=C awk -v list="$words.removed" '
          BEGIN { while ((getline w < list) > 0) gone[w] = 1 }
          ($0 in gone) { delete gone[$0] }
          END { for (w in gone) print w }' | LC_ALL=C sort > "$words"
  else
    cp "$words.removed" "$words"
  fi
  rm -f "$words.removed"
}

# gate_error_line — why the gate failed: its own first error line when it wrote
# one, else the first line that is neither a report line (those are indented)
# nor its scope line, such as the shell's or a tool's message.
gate_error_line() {
  LC_ALL=C awk '
    /^[ \t]/ || /^check-repo-brain: scope — / { next }
    /^check-repo-brain: / { own = $0; exit }
    other == "" { other = $0 }
    END {
      line = (own != "") ? own : other
      if (line == "") line = "no error message"
      gsub(/\t/, " ", line); print substr(line, 1, 200)
    }' "$gate_out"
}

# The R9 gate runs once, lazily; its [Q<n>] lines are split by question. With
# --gate-budget the gate runs as its own process group, so expiry stops every
# process it started, not only its shell. The gate exits 0 clean and 1 after
# its violation summary; any other end is a failure, and its questions are
# inconclusive, never clean.
GATE_STATE="whole repository"
run_gate_once() {
  [[ -n "$gate_out" ]] && return 0
  gate_out=$(mktemp)
  local gate="$SCRIPT_DIR/check-repo-brain.sh" code=0 start pid scope_line
  local -a args=()
  [[ -f "$gate" ]] || die "Detect-gate needs $gate beside this script"
  if [[ ! -f "$BUNDLE/dirs.txt" ]]; then
    gate_scope=$(mktemp); gate_words=$(mktemp)
    gate_scope_lists "$gate_scope" "$gate_words"
    args=(--scope "$gate_scope" --words "$gate_words")
  fi
  if (( GATE_BUDGET == 0 )); then
    bash "$gate" ${args[@]+"${args[@]}"} "$ROOT" > "$gate_out" 2>&1 || code=$?
  else
    start=$SECONDS
    set -m
    bash "$gate" ${args[@]+"${args[@]}"} "$ROOT" > "$gate_out" 2>&1 &
    pid=$!
    set +m
    while kill -0 "$pid" 2>/dev/null; do
      if (( SECONDS - start >= GATE_BUDGET )); then
        kill -TERM -- "-$pid" 2>/dev/null
        wait "$pid" 2>/dev/null
        GATE_STATE="inconclusive — stopped after the ${GATE_BUDGET}s --gate-budget"
        return 0
      fi
      sleep 0.2
    done
    wait "$pid" || code=$?
  fi
  if (( code > 1 )) || { (( code == 1 )) && ! grep -qE '^check-repo-brain: [0-9]+ violation' "$gate_out"; }; then
    GATE_STATE="inconclusive — the gate failed (exit $code): $(gate_error_line)"
    head -5 "$gate_out" >&2
    echo "$SCRIPT_NAME: R9 gate: $GATE_STATE" >&2
    return 0
  fi
  scope_line=$(grep -m1 '^check-repo-brain: scope — ' "$gate_out")
  [[ -n "$scope_line" ]] && GATE_STATE="scoped, ${scope_line#check-repo-brain: scope — }"
  return 0
}

run_gate() { # <rule> <q> <Qn>
  local rule="$1" q="$2" qn="$3" raw tab
  run_gate_once
  if [[ "$GATE_STATE" == inconclusive* ]]; then
    printf '%s\t%s\tgate\tinconclusive\n' "$rule" "$q" >> "$tmp_counts"
    return 0
  fi
  raw=$(mktemp)
  tab=$(printf '\t')
  # "[Qn] <file>[:line] — <message> — see <conventions>" becomes
  # "<file> TAB line TAB <message>"; the em dashes are split by sed, which
  # matches bytes, so awk never counts multibyte characters. The tag must open
  # the line: a "[Qn]" inside a path is not a report line for that question.
  grep -E "^[[:space:]]*(advisory: )?\[$qn\] " "$gate_out" \
    | sed -e 's/^[[:space:]]*//' -e "s/^\(advisory: \)\{0,1\}\[$qn\] /\1/" \
          -e 's/ — see [^—]*$//' -e "s/ — /$tab/" -e 's/^advisory: \([^\t]*\)\t/\1\tadvisory: /' \
    | awk -F'\t' '
      {
        loc = $1; rest = (NF > 1) ? $2 : ""
        if (NF == 1) { print "-\t0\t" loc; next }
        sub(/^\.\//, "", loc)
        file = loc; line = 0
        if (match(loc, /:[0-9]+$/)) { file = substr(loc, 1, RSTART - 1); line = substr(loc, RSTART + 1) + 0 }
        print file "\t" line "\t" rest
      }' > "$raw"
  # A scoped review owns only the gate lines about its own files and the docs
  # that cite them; the gate's --scope run reports nothing else (an orphan doc
  # elsewhere or an unwired root is the repository's state, not the diff's).
  record "$rule" "$q" gate "$raw" 0
  rm -f "$raw"
}

run_judgment() { # <rule> <q>
  printf '%s\t%s\tjudgment\t-\n' "$1" "$2" >> "$tmp_counts"
}

# note_script <line> — remember one line for the summary, once
note_script() {
  case "$SCRIPT_NOTES" in
    *"$1"*) ;;
    *) SCRIPT_NOTES="${SCRIPT_NOTES}${SCRIPT_NOTES:+
}$1" ;;
  esac
}

# run_script <rule> <q> <spec> — spec is "<script> <subcommand> [--flag ...]".
# One run per distinct spec: its stdout, stderr and exit code are kept in the
# cache directory. Exit 0 makes the stdout rows (path TAB line TAB message) the
# question's hits; any other exit makes the question inconclusive, never clean.
run_script() {
  local rule="$1" q="$2" spec="$3" name sub flags key out err codef code first
  local -a args
  name="${spec%% *}"; sub="${spec#* }"; flags=""
  case "$sub" in *" "*) flags="${sub#* }"; sub="${sub%% *}" ;; esac
  [[ -f "$SCRIPT_DIR/$name.sh" ]] || die "$rule Q$q: Detect-script needs $SCRIPT_DIR/$name.sh beside this script"
  [[ -n "$script_cache" ]] || script_cache=$(mktemp -d)
  key=$(printf '%s' "$spec" | tr -c 'A-Za-z0-9' '_')
  out="$script_cache/$key.out"; err="$script_cache/$key.err"; codef="$script_cache/$key.code"
  if [[ ! -f "$codef" ]]; then
    args=($sub $flags --root . --files "$FILES_LIST" --tsv)
    [[ -n "$OPT_GLOB" ]] && args+=(--glob "$OPT_GLOB")
    [[ -n "$OPT_TEST_RE" ]] && args+=(--test-re "$OPT_TEST_RE")
    code=0
    bash "$SCRIPT_DIR/$name.sh" "${args[@]}" > "$out" 2> "$err" || code=$?
    echo "$code" > "$codef"
    if (( code == 0 )); then
      while IFS= read -r first; do
        case "$first" in "threshold: "*) note_script "$name: $first" ;; esac
      done < "$err"
    else
      first=$(head -1 "$err" | tr '\t' ' ' | cut -c1-200)
      note_script "$name: inconclusive — exit $code: ${first:-no error message}"
      head -5 "$err" >&2
    fi
  fi
  code=$(cat "$codef")
  if (( code != 0 )); then
    printf '%s\t%s\tscript\tinconclusive\n' "$rule" "$q" >> "$tmp_counts"
    return 0
  fi
  record "$rule" "$q" script "$out" 0
}

# ---------- run the plan ----------
while IFS=$'\t' read -r rule q kind pat flags; do
  case "$kind" in
    grep)     run_grep "$rule" "$q" "$pat" "$flags" ;;
    path)     run_path "$rule" "$q" "$pat" ;;
    gate)     run_gate "$rule" "$q" "$pat" ;;
    script)   run_script "$rule" "$q" "$pat" ;;
    judgment) run_judgment "$rule" "$q" ;;
  esac
done < "$plan_file"

# ---------- the suppression scan ----------
suppress_hits=$(mktemp)
if [[ -s "$BUNDLE/diff.patch" ]]; then
  # every added line as "file TAB line TAB text", then the directive pattern
  # anchored past the two leading fields
  awk '
    /^\+\+\+ / { f = $2; sub(/^b\//, "", f); next }
    /^--- / { next }
    /^@@ / { s = $3; sub(/^\+/, "", s); sub(/,.*$/, "", s); n = s - 1; next }
    /^\+/ { n++; t = substr($0, 2); gsub(/\t/, " ", t); sub(/^[ ]+/, "", t); print f "\t" n "\t" substr(t, 1, 200); next }
    /^-/ { next }
    { n++ }
  ' "$BUNDLE/diff.patch" | LC_ALL=C grep -E -- "^[^"$'\t'"]*"$'\t'"[0-9]+"$'\t'".*($LANG_SUPPRESS_RE)" > "$suppress_hits"
elif (( ${#ALL_FILES[@]} > 0 )); then
  LC_ALL=C grep -nHE -e "$LANG_SUPPRESS_RE" -- "${ALL_FILES[@]}" 2>/dev/null | awk "$ROWS_AWK" > "$suppress_hits"
fi
record SUPPRESS - grep "$suppress_hits" 0
rm -f "$suppress_hits"

# ---------- write the tables ----------
cp "$tmp_hits" "$BUNDLE/hits.tsv"
cp "$tmp_hits_all" "$BUNDLE/hits-all.tsv"
cp "$tmp_counts" "$BUNDLE/counts.tsv"

# ---------- print the counts table and the family totals ----------
n_grep=$(awk -F'\t' '$3 == "grep" && $1 != "SUPPRESS"' "$plan_file" | wc -l | tr -d ' ')
n_path=$(awk -F'\t' '$3 == "path"' "$plan_file" | wc -l | tr -d ' ')
n_gate=$(awk -F'\t' '$3 == "gate"' "$plan_file" | wc -l | tr -d ' ')
n_script=$(awk -F'\t' '$3 == "script"' "$plan_file" | wc -l | tr -d ' ')
n_judg=$(awk -F'\t' '$3 == "judgment"' "$plan_file" | wc -l | tr -d ' ')
n_q=$(wc -l < "$plan_file" | tr -d ' ')
echo "$SCRIPT_NAME: $n_q questions ($n_grep grep, $n_path path, $n_gate gate, $n_script script, $n_judg judgment) over ${#SRC_FILES[@]} source + ${#TEST_FILES[@]} test files → $BUNDLE/hits.tsv, counts.tsv"
(( n_gate > 0 )) && [[ -n "$gate_out" ]] && echo "R9 gate: $GATE_STATE"
[[ -n "$SCRIPT_NOTES" ]] && printf '%s\n' "$SCRIPT_NOTES"
echo
awk -F'\t' 'BEGIN { printf "%-9s %-4s %-9s %s\n", "rule", "q", "kind", "hits" }
  { q = ($2 == "-") ? "-" : "Q" $2; printf "%-9s %-4s %-9s %s\n", $1, q, $3, $4 }' "$BUNDLE/counts.tsv"
echo
awk -F'\t' '
  BEGIN {
    fam["R1"] = "types"; fam["R2"] = "types"; fam["R11"] = "types"; fam["R12"] = "types"
    fam["R3"] = "structure"; fam["R4"] = "structure"; fam["R5"] = "structure"
    fam["R6"] = "tests-and-deps"; fam["R7"] = "tests-and-deps"; fam["R8"] = "tests-and-deps"; fam["R10"] = "tests-and-deps"; fam["R13"] = "tests-and-deps"
    fam["R9"] = "documentation"
    order[1] = "types"; order[2] = "structure"; order[3] = "tests-and-deps"; order[4] = "documentation"
    rules["types"] = "R1 R2 R11 R12"; rules["structure"] = "R3 R4 R5"
    rules["tests-and-deps"] = "R6 R7 R8 R10 R13"; rules["documentation"] = "R9"
  }
  $1 == "SUPPRESS" { supp = $4; next }
  {
    f = fam[$1]; if (f == "") f = "other"
    nq[f]++
    if ($3 == "judgment") { nj[f]++; next }
    if ($4 == "inconclusive") { ni[f]++; next }
    if ($4 + 0 > 0) { hits[f] += $4; nh[f]++; rh[f, $1] += $4 }
  }
  END {
    for (i = 1; i <= 4; i++) {
      f = order[i]
      printf "%-15s %5d hit(s) in %d of %d questions, %d judgment", f, hits[f] + 0, nh[f] + 0, nq[f] + 0, nj[f] + 0
      if (ni[f] + 0 > 0) printf ", %d inconclusive", ni[f]
      per = ""; n = split(rules[f], rs, " ")
      for (j = 1; j <= n; j++) if (rh[f, rs[j]] + 0 > 0) per = per (per == "" ? "" : " · ") rs[j] " " rh[f, rs[j]]
      if (per != "") printf " — %s", per
      printf "\n"
    }
    printf "%-15s %5d hit(s)\n", "suppressions", supp + 0
  }' "$BUNDLE/counts.tsv"
exit 0
