#!/usr/bin/env bash
# Scope bundle of the pre-commit review for the linter-driven-development plugin.
#
# Resolves the review's scope from the rung the caller names, splits it by the
# language of each file, writes one bundle per language group — the bundle the
# hunters and the comment critic read — and prints one summary line per group
# plus a last line whose last word is the path to hand to ldd-detect.sh. The
# bundles are the only thing the review writes.
#
# Usage:  bash scripts/ldd-scope.sh [options] [<file>...]
#   Rungs — the first that applies:
#     <file>...            an explicit scope — files, or directories expanded
#                          to the source files under them; the diff is the
#                          working tree against HEAD for those files
#     --base <ref>         the branch against its base: <ref>...HEAD
#     --all                every source file of the repository; no diff
#     (none)               the working tree against HEAD, plus untracked files
#   --root <dir>           the reviewed repository (default: cwd)
#   --out <dir>            write the bundle here (default: a new mktemp -d)
#   --max-lines <n>        a file longer than this is listed, not bundled
#                          (default 2000)
#   --glob <pattern>       review only the files matching this glob, as one
#                          group of a language the table does not know
#   --test-re <ERE>        test-file pattern over relative paths, every group
#   --lang <id>            review only this language group, here, with no
#                          routing — the flag a plugin passes when it routes a
#                          group to this one
#
# Languages: a file's language is told by its extension (the language table
# below). A code file of a language with no row of its own is in the group
# "other", which the linter-driven-development plugin reviews. A file with no
# source extension is not in scope; stderr names its extension, or that it has
# none. Every language
# group goes to the plugin that reviews it: a language this plugin's block
# serves is bundled here; a language another installed plugin is written for
# goes to that plugin's ldd-scope.sh, which writes the group's bundle; a
# language with no installed plugin of its own is bundled here when this block
# has a row for it, else by the linter-driven-development plugin when it is
# installed, else the group is excluded and every one of its files is named on
# stderr with the reason. A plugin is found as installed_plugin_dir in the
# language table says: its folder in LDD_PLUGIN_DIRS, else an entry of the
# installed-plugins file; with jq, only an entry for the user or this project
# that the settings do not disable.
#
# One group reviewed here writes the bundle flat under --out. Several groups,
# or one group another plugin reviews, write groups.txt under --out and one
# bundle per group in --out/<id>/:
#   groups.txt     "<id> TAB <plugin> TAB <plugin dir> TAB <bundle dir> TAB <note>"
#                  per group, ids sorted; an excluded group has "-" in the
#                  plugin, dir and bundle columns and its reason in the note
#
# The bundle:
#   language.txt   the group's language id; "custom TAB <glob>" under --glob
#   test-re.txt    the --test-re pattern, when one was passed, so ldd-detect.sh
#                  tells test files the same way
#   docs.txt       on a scoped rung, the markdown files the rung touches, one
#                  relative path per line, deleted ones included: the docs the
#                  R9 gate checks in full; --all writes none
#   files.txt      the scope, one relative path per line. A file left out of
#                  scope/ keeps its line with the reason: (not bundled: deleted),
#                  (not bundled: binary), (not bundled: <n> lines) over the
#                  limit, (not bundled: generated) by the language's markers
#   skipped.txt    the source files of the group that are out of scope,
#                  "<path> TAB <reason>": a dependency or generated path, or a
#                  build output folder whose file git ignores; no file when
#                  nothing is skipped
#   diff.patch     on a scoped rung, git's unified diff over the scope's source
#                  files, paths relative to --root (git diff --relative); untracked files have no diff and appear under scope/
#                  only; --all writes none
#   scope/<path>.txt  one per bundled file: a "==> <path> <==" header, then the
#                  text with its own line numbers (cat -n), so a finding read
#                  from the bundle anchors like a grep -n hit
#   dirs.txt       on --all: "<dir> TAB <files> TAB <lines>" per source
#                  directory, for the hunters' reading orders
#   comments.txt   the comment lines the critic judges, "file:line:text ⏎ code",
#                  the code being the first non-blank, non-comment line below
#                  the comment — the declaration it documents, so the critic
#                  can tell a comment's subject without opening the file: on a
#                  scoped rung the diff's added lines that carry the language's
#                  comment marker, plus every comment line of a bundled file the
#                  diff does not touch (an untracked file, or a committed file
#                  named on the command line); on --all every comment line of
#                  the bundled files — minus directive lines (pragmas, build
#                  tags, the linter's suppression directive, doc-test output
#                  markers)
#
# Summary lines (stdout, last word of the last line the path for ldd-detect.sh):
#   ldd-scope: <n> files bundled, <m> listed not bundled, diff <k> lines, <c> comment lines → <bundle>
#   with "<s> skipped, " after "not bundled, " when files are skipped; stderr
#   names the first 20: "ldd-scope: skipped <path> (<reason>)"
#   and with several groups, one line per group first:
#   ldd-scope[<id> via <plugin>]: <n> files bundled, … → <bundle>
#   ldd-scope[<id>]: <n> files excluded: no language block matched (.<ext>)
#   ldd-scope: <g> language groups (<ids>), <x> excluded → <dir>
#   when skipping leaves nothing to review, stderr also gives the count and the
#   list: "ldd-scope: skipped <s> file(s) in all, listed in <dir>/skipped.txt"
# An empty scope writes no bundle and prints "ldd-scope: nothing to review";
# the caller reports that, never a clean verdict.
#
# Exit codes: 0 bundle written (or nothing to review) · 1 every group was
#             excluded: the scope holds source files no installed plugin
#             reviews, named on stderr · 2 usage error, not a git repository on
#             a rung that needs one, or a --out that is not an empty directory
#
# Uses only POSIX-portable tools plus git: grep, sed, awk, sort, wc, cat, head.

set -u

SCRIPT_NAME="ldd-scope"
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
PLUGIN_DIR=$(cd "$SCRIPT_DIR/.." && pwd)
PLUGIN_NAME="linter-driven-development"
ROOT="$(pwd)"
OUT=""
MAX_LINES=2000
OPT_GLOB=""
OPT_TEST_RE=""
OPT_LANG=""
RUNG="worktree"
BASE=""
EXPLICIT=()

usage() { sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
die() { echo "$SCRIPT_NAME: $*" >&2; exit 2; }

# value <option> <remaining argument count> — a value-taking option needs one
value() { (( $2 >= 2 )) || die "$1 needs a value"; }

while (( $# > 0 )); do
  case "$1" in
    --root)      value "$1" $#; ROOT="$2"; shift 2 ;;
    --out)       value "$1" $#; OUT="$2"; shift 2 ;;
    --max-lines) value "$1" $#; MAX_LINES="$2"; shift 2 ;;
    --glob)      value "$1" $#; OPT_GLOB="$2"; shift 2 ;;
    --test-re)   value "$1" $#; OPT_TEST_RE="$2"; shift 2 ;;
    --lang)      value "$1" $#; OPT_LANG="$2"; shift 2 ;;
    --base)      value "$1" $#; RUNG="base"; BASE="$2"; shift 2 ;;
    --all)       RUNG="all"; shift ;;
    -h|--help)   usage ;;
    --)          shift; while (( $# > 0 )); do EXPLICIT+=("$1"); shift; done ;;
    --*)         die "unknown option: $1" ;;
    *)           EXPLICIT+=("$1"); shift ;;
  esac
done
[[ "$MAX_LINES" =~ ^[0-9]+$ ]] || die "--max-lines takes a number, got: $MAX_LINES"
[[ -d "$ROOT" ]] || die "not a directory: $ROOT"
if (( ${#EXPLICIT[@]} > 0 )); then
  [[ "$RUNG" == "worktree" ]] || die "an explicit file list and --$RUNG do not combine"
  RUNG="explicit"
fi
[[ -n "$OPT_GLOB" && -n "$OPT_LANG" ]] && die "--glob and --lang do not combine"
if [[ -n "$OUT" ]]; then
  OUT=$(mkdir -p "$OUT" && cd "$OUT" && pwd) || die "cannot create --out: $OUT"
  [[ -z "$(ls -A "$OUT")" ]] || die "--out is not empty: $OUT"
fi
cd "$ROOT" || exit 2
ROOT=$(pwd)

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

is_native() { case " $LANG_NATIVE " in *" $1 "*) return 0 ;; esac; return 1; }
if [[ -n "$OPT_LANG" ]]; then
  is_native "$OPT_LANG" || die "this plugin has no language block for $OPT_LANG"
fi

in_git() { git rev-parse --is-inside-work-tree >/dev/null 2>&1; }
need_git() { in_git || die "not a git repository: $ROOT (pass files, or --all)"; }

# ---------- the candidates, per rung ----------
# Every file the rung names, before any language is told; deleted files stay,
# they are listed with their reason.
CANDIDATES=$(mktemp)
trap 'rm -f "$CANDIDATES" "${CLASSIFIED:-}" "${SKIPPED:-}"' EXIT
DIFF_ARGS=()
case "$RUNG" in
  explicit)
    # a directory argument stands for the source files under it
    for f in "${EXPLICIT[@]}"; do
      if [[ -d "$f" ]]; then
        if in_git; then git ls-files --cached --others --exclude-standard -- "$f"
        else find "$f" -type f; fi
      else
        printf '%s\n' "$f"
      fi
    done > "$CANDIDATES"
    in_git && DIFF_ARGS=(--relative HEAD --)
    ;;
  base)
    need_git
    git rev-parse --verify --quiet "$BASE^{commit}" >/dev/null || die "no such base ref: $BASE"
    git diff --name-only --relative "$BASE...HEAD" > "$CANDIDATES"
    DIFF_ARGS=(--relative "$BASE...HEAD" --)
    ;;
  all)
    if in_git; then git ls-files --cached --others --exclude-standard > "$CANDIDATES"
    else find . -type f -not -path './.git/*' > "$CANDIDATES"; fi
    ;;
  worktree)
    need_git
    { git diff --name-only --relative HEAD; git ls-files --others --exclude-standard; } > "$CANDIDATES"
    DIFF_ARGS=(--relative HEAD --)
    ;;
esac

# ---------- the groups: one per language in the scope ----------
# CLASSIFIED holds "<id> TAB <path>" per source file, sorted and unique.
CLASSIFIED=$(mktemp)
n_candidates=0
unknown_exts=""
n_unknown=0
no_ext=""
while IFS= read -r f; do
  f="${f#./}"
  [[ -z "$f" ]] && continue
  n_candidates=$((n_candidates + 1))
  id=$(lang_of_path "$f")
  if [[ -z "$id" ]]; then
    # Every file that is not source is counted and named by its extension,
    # read from the base name so a dotted directory is not taken for one; a
    # file with none (a Makefile, a script with a shebang) is named as such.
    n_unknown=$((n_unknown + 1))
    base="${f##*/}"
    case "$base" in
      *.*) ext=".${base##*.}"; case " $unknown_exts " in *" $ext "*) ;; *) unknown_exts="$unknown_exts $ext" ;; esac ;;
      *)    no_ext=1 ;;
    esac
    continue
  fi
  [[ -n "$OPT_LANG" && "$id" != "$OPT_LANG" ]] && continue
  printf '%s\t%s\n' "$id" "$f" >> "$CLASSIFIED"
done < "$CANDIDATES"
LC_ALL=C sort -u -o "$CLASSIFIED" "$CLASSIFIED"
# not_source_kinds — the extensions of the files that are not source, comma
# separated, with "no extension" last when such a file was seen
not_source_kinds() {
  local kinds="${unknown_exts# }"
  kinds="${kinds// /, }"
  [[ -n "$no_ext" ]] && kinds="${kinds:+$kinds, }no extension"
  printf '%s' "$kinds"
}

GROUP_IDS=$(cut -f1 "$CLASSIFIED" | LC_ALL=C sort -u)
if [[ -z "$GROUP_IDS" ]]; then
  echo "$SCRIPT_NAME: nothing to review"
  if (( n_unknown > 0 )) && [[ -z "$OPT_LANG" && -z "$OPT_GLOB" ]]; then
    echo "$SCRIPT_NAME: $n_candidates file(s) in the rung, none with a source extension the language table knows ($(not_source_kinds)); pass --glob '<pattern>' to review one of them as a language of its own" >&2
  fi
  exit 0
fi
n_groups=$(printf '%s\n' "$GROUP_IDS" | grep -c .)
if (( n_unknown > 0 )) && [[ -z "$OPT_LANG" && -z "$OPT_GLOB" ]]; then
  echo "$SCRIPT_NAME: $n_unknown file(s) not reviewed: not source by the language table ($(not_source_kinds))" >&2
fi

# ---------- one bundle ----------
# write_bundle <out> <file>... — the bundle of one language group, with the
# language block configured for it. Sets BUNDLED_N, LISTED_N, DIFF_LINES and
# COMMENT_N for the caller's summary line.
write_bundle() {
  local OUT="$1"; shift   # the bundle directory; the nested helpers read it
  local SCOPE=("$@")
  mkdir -p "$OUT/scope"
  if [[ "$GROUP_ID" == "custom" ]]; then printf 'custom\t%s\n' "$OPT_GLOB" > "$OUT/language.txt"
  else printf '%s\n' "$GROUP_ID" > "$OUT/language.txt"; fi
  [[ -n "$OPT_TEST_RE" ]] && printf '%s\n' "$OPT_TEST_RE" > "$OUT/test-re.txt"
  if [[ "$RUNG" != "all" ]]; then
    sed 's|^\./||' "$CANDIDATES" | grep -E '\.md$' | LC_ALL=C sort -u > "$OUT/docs.txt"
  fi

  # not_bundled_reason <file> — prints the reason, or nothing when it is bundled
  not_bundled_reason() {
    local f="$1" n
    [[ -e "$f" ]] || { printf 'deleted'; return; }
    [[ -f "$f" ]] || { printf 'not a regular file'; return; }
    if [[ -s "$f" ]] && ! grep -Iq . -- "$f" 2>/dev/null; then printf 'binary'; return; fi
    n=$(wc -l < "$f" | tr -d ' ')
    (( n > MAX_LINES )) && { printf '%s lines' "$n"; return; }
    head -5 -- "$f" | grep -qE -- "$LANG_GENERATED_RE" && { printf 'generated'; return; }
    return 0
  }

  local BUNDLED=() f reason
  LISTED_N=0
  : > "$OUT/files.txt"
  for f in "${SCOPE[@]}"; do
    reason=$(not_bundled_reason "$f")
    if [[ -n "$reason" ]]; then
      printf '%s (not bundled: %s)\n' "$f" "$reason" >> "$OUT/files.txt"
      LISTED_N=$((LISTED_N + 1))
      continue
    fi
    printf '%s\n' "$f" >> "$OUT/files.txt"
    BUNDLED+=("$f")
    mkdir -p "$OUT/scope/$(dirname "$f")"
    { printf '==> %s <==\n' "$f"; cat -n -- "$f"; } > "$OUT/scope/$f.txt"
  done
  BUNDLED_N=${#BUNDLED[@]}

  DIFF_LINES=0
  if (( ${#DIFF_ARGS[@]} > 0 )); then
    git diff "${DIFF_ARGS[@]}" "${SCOPE[@]}" > "$OUT/diff.patch" 2>/dev/null || : > "$OUT/diff.patch"
    DIFF_LINES=$(wc -l < "$OUT/diff.patch" | tr -d ' ')
  fi

  if [[ "$RUNG" == "all" ]] && (( ${#BUNDLED[@]} > 0 )); then
    for f in "${BUNDLED[@]}"; do
      printf '%s\t%s\n' "$(dirname "$f")" "$(wc -l < "$f" | tr -d ' ')"
    done | awk -F'\t' '{ files[$1]++; lines[$1] += $2 } END { for (d in files) printf "%s\t%d\t%d\n", d, files[d], lines[d] }' \
         | LC_ALL=C sort > "$OUT/dirs.txt"
  fi

  # comments.txt — the critic's inventory: on a scoped rung the diff's added
  # comment lines plus every comment line of a bundled file the diff does not
  # touch (untracked, or committed and named on the command line); every comment
  # line of the bundle on --all; directives never count.
  # comment_filter — keeps the "file:line:text" lines whose text carries a
  # comment marker at the line start or after whitespace, with every
  # double-quoted string literal blanked first, so a # or // inside a trace
  # format string is not a comment; a """ docstring marker is kept
  comment_filter() {
    LC_ALL=C awk -v re="(^|[[:space:]])($LANG_COMMENT_RE)" '{
      i = index($0, ":"); rest = substr($0, i + 1); t = substr(rest, index(rest, ":") + 1)
      gsub(/"""/, "\001", t)
      gsub(/"([^"\\]|\\.)*"/, "\"\"", t)
      gsub(/\001/, "\"\"\"", t)
      if (t ~ re) print
    }'
  }
  # comment_lines_of <file>... — every comment line of the files, grep -nH shape
  comment_lines_of() {
    (( $# > 0 )) || return 0
    LC_ALL=C grep -nH -e '' -- "$@" 2>/dev/null | comment_filter | LC_ALL=C grep -vE -- "$LANG_DIRECTIVE_RE"
  }
  : > "$OUT/comments.txt"
  if [[ "$RUNG" == "all" ]]; then
    comment_lines_of ${BUNDLED[@]+"${BUNDLED[@]}"} > "$OUT/comments.txt"
  else
    if [[ -s "$OUT/diff.patch" ]]; then
      awk '
        /^\+\+\+ / { f = $2; sub(/^b\//, "", f); next }
        /^--- / { next }
        /^@@ / { s = $3; sub(/^\+/, "", s); sub(/,.*$/, "", s); n = s - 1; next }
        /^\+/ { n++; print f ":" n ":" substr($0, 2); next }
        /^-/ { next }
        { n++ }
      ' "$OUT/diff.patch" | comment_filter | LC_ALL=C grep -vE -- "$LANG_DIRECTIVE_RE" >> "$OUT/comments.txt"
    fi
    # a bundled file the diff does not touch has no added lines: every comment
    # line of it is the critic's (an untracked file, or a committed file named
    # on the command line on a clean tree)
    if (( ${#BUNDLED[@]} > 0 )); then
      local touched b UNTOUCHED=()
      touched=$(awk '/^\+\+\+ / { f = $2; sub(/^b\//, "", f); print f }' "$OUT/diff.patch" 2>/dev/null)
      for b in "${BUNDLED[@]}"; do
        printf '%s\n' "$touched" | grep -qxF -- "$b" || UNTOUCHED+=("$b")
      done
      comment_lines_of ${UNTOUCHED[@]+"${UNTOUCHED[@]}"} >> "$OUT/comments.txt"
    fi
  fi
  # Each comment line gets the first code line below it (" ⏎ <code>"): the
  # declaration a doc comment documents, or the statement an in-body comment
  # names. Files are read once each, in comments.txt order.
  if [[ -s "$OUT/comments.txt" ]]; then
    LC_ALL=C sort -t: -k1,1 -k2,2n "$OUT/comments.txt" | awk -v cre="^[ \t]*($LANG_COMMENT_RE)" '
      {
        i = index($0, ":"); f = substr($0, 1, i - 1); rest = substr($0, i + 1)
        j = index(rest, ":"); l = substr(rest, 1, j - 1) + 0
        if (f != cur) { cur = f; n = 0; delete buf; while ((getline line < f) > 0) buf[++n] = line; close(f) }
        code = ""
        for (k = l + 1; k <= n; k++) {
          s = buf[k]
          if (s ~ /^[ \t]*$/ || s ~ cre) continue
          gsub(/\t/, " ", s); sub(/^ +/, "", s); sub(/ +$/, "", s); code = substr(s, 1, 160); break
        }
        print $0 (code == "" ? "" : " ⏎ " code)
      }' > "$OUT/comments.tmp" && mv "$OUT/comments.tmp" "$OUT/comments.txt"
  fi
  COMMENT_N=$(wc -l < "$OUT/comments.txt" | tr -d ' ')
}

summary_body() { printf '%s files bundled, %s listed not bundled, %sdiff %s lines, %s comment lines → %s' "$BUNDLED_N" "$LISTED_N" "$SKIPPED_NOTE" "$DIFF_LINES" "$COMMENT_N" "$1"; }

# group_files <id> — the group's paths, one per line
group_files() { awk -F'\t' -v id="$1" '$1 == id { print $2 }' "$CLASSIFIED"; }

# name_skipped — the skipped files on stderr, the first 20 by name
MAX_SKIPPED_NAMES=20
name_skipped() {
  awk -F'\t' -v me="$SCRIPT_NAME" -v max="$MAX_SKIPPED_NAMES" '
    NR <= max { printf "%s: skipped %s (%s)\n", me, $1, $2 }
    END { if (NR > max) printf "%s: skipped %d more file(s)\n", me, NR - max }' "$SKIPPED" >&2
}

# keep_skipped <dir> — removes what a plugin left there for a group it does not
# review, but keeps the list of the skipped files
keep_skipped() {
  [[ -f "$1/skipped.txt" ]] || { rm -rf "$1"; return; }
  find "$1" -mindepth 1 -maxdepth 1 ! -name skipped.txt -exec rm -rf {} +
}

# bundle_here <id> <out> — the group reviewed by this plugin; exit 1 when the
# block's exclusions leave nothing: <out> then holds only skipped.txt
bundle_here() {
  GROUP_ID="$1"
  lang_configure "$1" || return 2
  local files=() f reason n_skipped=0
  : > "$SKIPPED"
  rm -f "$2/skipped.txt"
  while IFS= read -r f; do
    if reason=$(skip_reason "$f"); then
      printf '%s\t%s\n' "$f" "$reason" >> "$SKIPPED"
      n_skipped=$((n_skipped + 1))
    else
      files+=("$f")
    fi
  done < <(group_files "$1")
  name_skipped
  if (( ${#files[@]} == 0 )); then
    (( n_skipped > 0 )) || return 1
    mkdir -p "$2" && cp "$SKIPPED" "$2/skipped.txt" \
      && echo "$SCRIPT_NAME: skipped $n_skipped file(s) in all, listed in $2/skipped.txt" >&2
    return 1
  fi
  SKIPPED_NOTE=""
  (( n_skipped > 0 )) && SKIPPED_NOTE="$n_skipped skipped, "
  write_bundle "$2" "${files[@]}"
  (( n_skipped == 0 )) || cp "$SKIPPED" "$2/skipped.txt"
}

SKIPPED=$(mktemp)
load_git_ignored < <(cut -f2 "$CLASSIFIED")

# ---------- one group reviewed here: the flat bundle ----------
# reviewed_here <id> — this plugin reviews the group without asking another:
# its block has the row, and no plugin written for the language is installed
# (or this plugin was handed the group by one).
reviewed_here() {
  is_native "$1" || return 1
  [[ -n "$OPT_LANG" ]] && return 0
  local d; d=$(dedicated_plugin_for "$1")
  [[ -z "$d" || "$d" == "$PLUGIN_NAME" ]] && return 0
  [[ -z "$(installed_plugin_dir "$d")" ]]
}
only_id=$(printf '%s\n' "$GROUP_IDS" | head -1)
if (( n_groups == 1 )) && reviewed_here "$only_id"; then
  [[ -n "$OUT" ]] || OUT=$(mktemp -d)
  if ! bundle_here "$only_id" "$OUT"; then
    echo "$SCRIPT_NAME: nothing to review"
    exit 0
  fi
  echo "$SCRIPT_NAME: $(summary_body "$OUT")"
  exit 0
fi

# ---------- several groups, or a group another plugin reviews ----------
[[ -n "$OUT" ]] || OUT=$(mktemp -d)
rung_args=()
case "$RUNG" in
  base)     rung_args=(--base "$BASE") ;;
  all)      rung_args=(--all) ;;
  explicit) rung_args=(-- "${EXPLICIT[@]}") ;;
esac
pass_args=(--root "$ROOT" --max-lines "$MAX_LINES")
[[ -n "$OPT_TEST_RE" ]] && pass_args+=(--test-re "$OPT_TEST_RE")

# route_to <plugin dir> <id> <out> — the group's bundle written by that
# plugin's ldd-scope.sh. Prints its summary body, and passes on the skipped
# files it names; exit 1 when it found nothing to review, 2 when it could not run.
route_to() {
  local dir="$1" id="$2" out="$3" line err code
  [[ -f "$dir/scripts/ldd-scope.sh" ]] || return 2
  err=$(mktemp)
  line=$(bash "$dir/scripts/ldd-scope.sh" "${pass_args[@]}" --out "$out" --lang "$id" ${rung_args[@]+"${rung_args[@]}"} 2>"$err"); code=$?
  grep "^$SCRIPT_NAME: skipped " "$err" >&2
  rm -f "$err"
  (( code == 0 )) || return 2
  case "$line" in
    *'nothing to review') return 1 ;;
    "$SCRIPT_NAME: "*) printf '%s' "${line#"$SCRIPT_NAME: "}"; return 0 ;;
  esac
  return 2
}

n_excluded=0
n_bundled_groups=0
: > "$OUT/groups.txt"
for id in $GROUP_IDS; do
  dedicated=$(dedicated_plugin_for "$id")
  plugin="" plugin_dir="" bundle="" note="" body=""
  # 1. a plugin written for the language, installed and able to take the group
  if [[ -n "$dedicated" && "$dedicated" != "$PLUGIN_NAME" ]]; then
    dir=$(installed_plugin_dir "$dedicated")
    if [[ -n "$dir" ]]; then
      if body=$(route_to "$dir" "$id" "$OUT/$id"); then
        plugin="$dedicated" plugin_dir="$dir" bundle="$OUT/$id"
      else
        case $? in
          1) note="$dedicated found nothing to review in this group" ;;
          2) [[ -f "$dir/scripts/ldd-scope.sh" ]] && note="$dedicated at $dir could not take the group" || note="$dedicated has no review scripts" ;;
        esac
        keep_skipped "$OUT/$id"
      fi
    else
      note="$(plugin_absence_reason "$dedicated")"
    fi
  fi
  # 2. this plugin's own block
  if [[ -z "$plugin" ]] && is_native "$id"; then
    if bundle_here "$id" "$OUT/$id"; then
      plugin="$PLUGIN_NAME" plugin_dir="$PLUGIN_DIR" bundle="$OUT/$id"
      body=$(summary_body "$bundle")
      [[ -n "$note" ]] && note="$note; reviewed here"
    else
      keep_skipped "$OUT/$id"
      note="${note:+$note; }nothing to review after this block's exclusions"
      n_excluded=$((n_excluded + 1))
      printf '%s\t-\t-\t-\t%s\n' "$id" "$note" >> "$OUT/groups.txt"
      echo "$SCRIPT_NAME[$id]: $note"
      continue
    fi
  fi
  # 3. the plugin that reviews any language
  if [[ -z "$plugin" && "$PLUGIN_NAME" != "$GENERIC_PLUGIN" ]]; then
    dir=$(installed_plugin_dir "$GENERIC_PLUGIN")
    if [[ -z "$dir" ]]; then
      note="${note:+$note; }$(plugin_absence_reason "$GENERIC_PLUGIN")"
    elif body=$(route_to "$dir" "$id" "$OUT/$id"); then
      plugin="$GENERIC_PLUGIN" plugin_dir="$dir" bundle="$OUT/$id"
    else
      case $? in
        1) note="${note:+$note; }$GENERIC_PLUGIN found nothing to review in this group" ;;
        *) note="${note:+$note; }$GENERIC_PLUGIN at $dir could not take the group" ;;
      esac
      keep_skipped "$OUT/$id"
    fi
  fi
  # 4. nobody: the group is excluded, every file named
  if [[ -z "$plugin" ]]; then
    n=0
    while IFS= read -r f; do
      [[ -n "$f" ]] || continue
      n=$((n + 1))
      echo "$f: no language block matched (.${f##*.})" >&2
    done < <(awk -F'\t' -v id="$id" '$1 == id { print $2 }' "$CLASSIFIED")
    ext=$(awk -F'\t' -v id="$id" '$1 == id { print $2; exit }' "$CLASSIFIED"); ext=".${ext##*.}"
    note="no language block matched ($ext)${note:+; $note}"
    n_excluded=$((n_excluded + 1))
    printf '%s\t-\t-\t-\t%s\n' "$id" "$note" >> "$OUT/groups.txt"
    echo "$SCRIPT_NAME[$id]: $n files excluded: $note"
    continue
  fi
  n_bundled_groups=$((n_bundled_groups + 1))
  printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$plugin" "$plugin_dir" "$bundle" "$note" >> "$OUT/groups.txt"
  label="$id"
  [[ "$plugin" != "$PLUGIN_NAME" ]] && label="$id via $plugin"
  [[ -n "$note" ]] && label="$label ($note)"
  echo "$SCRIPT_NAME[$label]: $body"
done

ids=$(printf '%s\n' "$GROUP_IDS" | tr '\n' ' '); ids="${ids% }"
echo "$SCRIPT_NAME: $n_groups language groups (${ids// /, }), $n_excluded excluded → $OUT"
(( n_bundled_groups > 0 )) || exit 1
exit 0
