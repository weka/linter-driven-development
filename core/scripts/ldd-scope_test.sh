#!/usr/bin/env bash
# Fixture matrix for ldd-scope.sh — the scope bundle's own conformance test.
# residue-exempt: the routing cases name the sibling plugins on purpose.
#
# Each case builds a throwaway repository under a temp dir, runs the script
# against it and asserts the exit code, the bundle written and the summary
# lines. The single-language cases run once per fixture row of this plugin's
# language block; the mixed-repository cases (D, Python and Go in one tree)
# run once, and say which plugin each language group must go to: this one, a
# sibling plugin installed for the language, or none. The scripts read the
# installed plugins from the file LDD_INSTALLED_PLUGINS names, so every case
# sets it — to an empty list, or to the siblings found beside this plugin in
# the repository checkout — and the user's own installed plugins never decide a
# case.
#
# Usage:  bash scripts/ldd-scope_test.sh [path/to/ldd-scope.sh]
#         (default: the sibling ldd-scope.sh)
# Exit:   0 all cases pass · 1 any failure (details on stdout)
#
# Uses only POSIX-portable tools, like the script under test.

set -u
# A fixed git identity: without one, git looks up the host name for each reflog
# entry, and on some machines that lookup waits 5 s
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

HERE=$(cd "$(dirname "$0")" && pwd)
SCOPE_SH="${1:-$HERE/ldd-scope.sh}"
[[ -f "$SCOPE_SH" ]] || { echo "no such script: $SCOPE_SH" >&2; exit 2; }
SCOPE_SH=$(cd "$(dirname "$SCOPE_SH")" && pwd)/$(basename "$SCOPE_SH")
PLUGIN_DIR=$(cd "$(dirname "$SCOPE_SH")/.." && pwd)

pass=0 failed=0 skipped=0
CASE=""
OUT="" ERR="" CODE=0
ROW=""
REPO="" BUNDLE=""
NO_PLUGINS=$(mktemp)
printf '{ "version": 2, "plugins": {} }\n' > "$NO_PLUGINS"
SIBLINGS_FILE=$(mktemp)
export LDD_INSTALLED_PLUGINS="$NO_PLUGINS"
# The user's own session must not reach the cases.
unset LDD_PLUGIN_DIRS LDD_USER_SETTINGS LDD_JQ
trap 'rm -f "$NO_PLUGINS" "$SIBLINGS_FILE"' EXIT

# ---------- harness ----------
begin() { CASE="$1"; [[ -n "$ROW" ]] && CASE="[$ROW] $1"; REPO=$(mktemp -d); BUNDLE=$(mktemp -d); export LDD_INSTALLED_PLUGINS="$NO_PLUGINS"; }
finish() { rm -rf "$REPO" "$BUNDLE"; }
with_siblings() { export LDD_INSTALLED_PLUGINS="$SIBLINGS_FILE"; }

run_scope() { # [args...] — runs ldd-scope.sh over $REPO into $BUNDLE/scope-out
  rm -rf "$BUNDLE/scope-out"
  OUT=$(cd "$REPO" && bash "$SCOPE_SH" --out "$BUNDLE/scope-out" "$@" 2>"$BUNDLE/.stderr"); CODE=$?
  ERR=$(cat "$BUNDLE/.stderr"); rm -f "$BUNDLE/.stderr"
}
git_commit_repo() { # commits everything under $REPO, quietly
  (cd "$REPO" && git init -q && git add -A && git -c user.name=t -c user.email=t@t commit -qm init)
}

ok()   { pass=$((pass + 1)); echo "PASS  $CASE"; }
bad()  { failed=$((failed + 1)); echo "FAIL  $CASE — $1"; echo "      exit=$CODE"; printf '%s\n' "$OUT" "$ERR" | sed 's/^/      | /'; }
skip() { skipped=$((skipped + 1)); echo "SKIP  $CASE — $1"; }

expect_exit() { (( CODE == $1 )) || { bad "expected exit $1"; return 1; }; }
expect_has() { # <needle> — in stdout or stderr
  printf '%s\n%s\n' "$OUT" "$ERR" | grep -qF -- "$1" || { bad "missing: $1"; return 1; }
}
expect_not() {
  printf '%s\n%s\n' "$OUT" "$ERR" | grep -qF -- "$1" && { bad "unexpected: $1"; return 1; }
  return 0
}
expect_file_has() { # <file> <needle>
  grep -qF -- "$2" "$1" 2>/dev/null || { bad "$(basename "$1") lacks: $2"; return 1; }
}
expect_file_not() { # <file> <needle>
  grep -qF -- "$2" "$1" 2>/dev/null && { bad "$(basename "$1") has: $2"; return 1; }
  return 0
}
expect_flat() { # the bundle is one flat bundle of language <1>
  [[ ! -f "$BUNDLE/scope-out/groups.txt" ]] || { bad "groups.txt written for a single group reviewed here"; return 1; }
  [[ -f "$BUNDLE/scope-out/files.txt" ]] || { bad "no flat files.txt"; return 1; }
  [[ "$(head -1 "$BUNDLE/scope-out/language.txt" 2>/dev/null | cut -f1)" == "$1" ]] || { bad "language.txt is '$(cat "$BUNDLE/scope-out/language.txt" 2>/dev/null)', expected $1"; return 1; }
}
group_row() { # <id> — the group's row of groups.txt
  awk -F'\t' -v id="$1" '$1 == id' "$BUNDLE/scope-out/groups.txt" 2>/dev/null
}
expect_group() { # <id> <plugin|-> — the row names that reviewer and, when one, a bundle with files.txt
  local row; row=$(group_row "$1")
  [[ -n "$row" ]] || { bad "groups.txt has no $1 row: $(cat "$BUNDLE/scope-out/groups.txt" 2>/dev/null)"; return 1; }
  [[ "$(printf '%s' "$row" | cut -f2)" == "$2" ]] || { bad "$1 group reviewed by '$(printf '%s' "$row" | cut -f2)', expected $2: $row"; return 1; }
  if [[ "$2" != "-" ]]; then
    [[ -f "$BUNDLE/scope-out/$1/files.txt" ]] || { bad "$1 group has no bundle"; return 1; }
    [[ "$(printf '%s' "$row" | cut -f4)" == "$BUNDLE/scope-out/$1" ]] || { bad "$1 row names bundle '$(printf '%s' "$row" | cut -f4)'"; return 1; }
  fi
}

# ---------- fixture builders ----------
mk_docs() {
  mkdir -p "$REPO/docs"
  printf -- '---\nokf_version: "0.2"\n---\n# Map\n' > "$REPO/docs/index.md"
  printf '# Fixture\n\n@docs/index.md\n' > "$REPO/CLAUDE.md"
}
mk_repo() { fx_write_marker "$REPO" fixture; fx_write_code; mk_docs; }

{{include "scripts/ldd-fixture.sh"}}

{{include "scripts/ldd-mixed-fixture.sh"}}

# fx_comment_line — a one-line comment in the row's language, for added lines
fx_comment_line() { case "$FX_GLOB" in *.py) printf '# added by the test\n' ;; *) printf '// added by the test\n' ;; esac; }
# fx_ext — the row's source suffix, for files the cases create
fx_ext() { printf '%s' "${FX_GLOB#\*}"; }

# fx_dependency_dir — a folder the row's language block never reviews
fx_dependency_dir() { case "$FX_GLOB" in *.go|*.d) printf 'vendor' ;; *) printf 'node_modules' ;; esac; }
# fx_has_output_dirs — the row's block takes build/ for build output unless git keeps it
fx_has_output_dirs() { [[ "$FX_GLOB" == "*.py" || "$PLUGIN_DIR" == */ts-react-* ]]; }

# ========================= single-language cases =========================
run_row_cases() {

begin "a directory argument is expanded to the source files under it"
mk_repo; git_commit_repo; run_scope services
expect_exit 0 && expect_has "files bundled" && expect_flat "$ROW" \
  && { grep -qx "$FX_SRC_FILE" "$BUNDLE/scope-out/files.txt" || bad "files.txt lacks $FX_SRC_FILE"; } \
  && grep -qx "$FX_SRC_FILE" "$BUNDLE/scope-out/files.txt" && ok
finish

begin "a committed file named on a clean tree contributes every comment line"
mk_repo; git_commit_repo; run_scope "$FX_SRC_FILE"
expect_exit 0 && expect_has "diff 0 lines" \
  && { grep -q "^$FX_SRC_FILE:[0-9]*:" "$BUNDLE/scope-out/comments.txt" || bad "comments.txt has no line of $FX_SRC_FILE"; } \
  && grep -q "^$FX_SRC_FILE:[0-9]*:" "$BUNDLE/scope-out/comments.txt" && ok
finish

begin "a comment line carries the code line below it"
mk_repo; git_commit_repo; run_scope "$FX_SRC_FILE"
expect_exit 0 && { grep -q " ⏎ " "$BUNDLE/scope-out/comments.txt" || bad "no code line after a comment in comments.txt"; } \
  && grep -q " ⏎ " "$BUNDLE/scope-out/comments.txt" && ok
finish

begin "an empty explicit scope prints nothing to review"
mk_repo; git_commit_repo; mkdir -p "$REPO/empty"; run_scope empty
expect_exit 0 && expect_has "nothing to review" && ok
finish

begin "a rung of files with no source extension prints nothing to review and names the extensions"
mk_repo; git_commit_repo
printf 'x: 1\n' > "$REPO/services/config.yaml"
run_scope services/config.yaml
expect_exit 0 && expect_has "nothing to review" && expect_has ".yaml" && expect_has "--glob" && ok
finish

begin "--base diffs the branch against its base and keeps only the added comment lines"
mk_repo; git_commit_repo
fx_comment_line >> "$REPO/$FX_SRC_FILE"
(cd "$REPO" && git -c user.name=t -c user.email=t@t commit -qam change)
run_scope --base HEAD~1
expect_exit 0 && expect_flat "$ROW" && { grep -qx "$FX_SRC_FILE" "$BUNDLE/scope-out/files.txt" || bad "files.txt lacks the changed file"; } \
  && { [[ -s "$BUNDLE/scope-out/diff.patch" ]] || bad "diff.patch is empty on --base"; } \
  && { (( $(wc -l < "$BUNDLE/scope-out/comments.txt") == 1 )) || bad "comments.txt should carry the one added comment line, has $(wc -l < "$BUNDLE/scope-out/comments.txt")"; } \
  && grep -q "added by the test" "$BUNDLE/scope-out/comments.txt" && ok
finish

begin "the worktree rung takes changed and untracked files, every comment line of the untracked one"
mk_repo; git_commit_repo
fx_comment_line >> "$REPO/$FX_SRC_FILE"
{ fx_comment_line; fx_comment_line; } > "$REPO/services/fresh$(fx_ext)"
run_scope
expect_exit 0 && { grep -qx "$FX_SRC_FILE" "$BUNDLE/scope-out/files.txt" || bad "files.txt lacks the changed file"; } \
  && { grep -qx "services/fresh$(fx_ext)" "$BUNDLE/scope-out/files.txt" || bad "files.txt lacks the untracked file"; } \
  && { (( $(grep -c "^services/fresh" "$BUNDLE/scope-out/comments.txt") == 2 )) || bad "the untracked file's two comment lines are not both in comments.txt"; } \
  && (( $(grep -c "^$FX_SRC_FILE:" "$BUNDLE/scope-out/comments.txt") == 1 )) && ok
finish

begin "--all writes dirs.txt with a file and line count per directory"
mk_repo; git_commit_repo; run_scope --all
expect_exit 0 && { [[ -f "$BUNDLE/scope-out/dirs.txt" ]] || bad "no dirs.txt on --all"; } \
  && { grep -qE "^services	[0-9]+	[0-9]+$" "$BUNDLE/scope-out/dirs.txt" || bad "dirs.txt has no 'services TAB files TAB lines' row: $(cat "$BUNDLE/scope-out/dirs.txt")"; } \
  && { (( $(awk -F'\t' '{ n += $2 } END { print n + 0 }' "$BUNDLE/scope-out/dirs.txt") == 2 )) || bad "dirs.txt file counts do not sum to the 2 bundled files"; } \
  && { [[ ! -f "$BUNDLE/scope-out/diff.patch" ]] || bad "--all wrote a diff.patch"; } && ok
finish

begin "a deleted, a binary, an over-long and a generated file are listed, not bundled"
mk_repo; git_commit_repo
printf '\000\001\002binary\n' > "$REPO/services/blob$(fx_ext)"
{ fx_comment_line; seq 1 5 | sed 's/^/x = /'; } > "$REPO/services/long$(fx_ext)"
{ printf '%s\n' "$(fx_comment_line | sed 's/added by the test/@generated by a tool/')"; fx_comment_line; } > "$REPO/services/gen$(fx_ext)"
rm "$REPO/$FX_SRC_FILE"
run_scope --max-lines 3 "$FX_SRC_FILE" "services/blob$(fx_ext)" "services/long$(fx_ext)" "services/gen$(fx_ext)"
expect_exit 0 && expect_has "4 listed not bundled" \
  && { grep -q "^$FX_SRC_FILE (not bundled: deleted)$" "$BUNDLE/scope-out/files.txt" || bad "deleted file not listed as deleted"; } \
  && { grep -q "^services/blob$(fx_ext) (not bundled: binary)$" "$BUNDLE/scope-out/files.txt" || bad "binary file not listed as binary"; } \
  && { grep -q "^services/long$(fx_ext) (not bundled: 6 lines)$" "$BUNDLE/scope-out/files.txt" || bad "long file not listed with its line count"; } \
  && { grep -q "^services/gen$(fx_ext) (not bundled: generated)$" "$BUNDLE/scope-out/files.txt" || bad "generated file not listed as generated"; } \
  && { [[ ! -d "$BUNDLE/scope-out/scope/services" ]] || bad "a not-bundled file was written under scope/"; } && ok
finish

begin "a tracked file under build/ is reviewed, never taken for build output"
mk_repo; mkdir -p "$REPO/build/pkg"; fx_comment_line > "$REPO/build/pkg/kept$(fx_ext)"; git_commit_repo
printf '\n' >> "$REPO/build/pkg/kept$(fx_ext)"; fx_comment_line >> "$REPO/build/pkg/kept$(fx_ext)"
fx_comment_line > "$REPO/build/pkg/fresh$(fx_ext)"
run_scope
expect_exit 0 && expect_not "skipped" \
  && expect_file_has "$BUNDLE/scope-out/files.txt" "build/pkg/kept$(fx_ext)" \
  && expect_file_has "$BUNDLE/scope-out/files.txt" "build/pkg/fresh$(fx_ext)" \
  && expect_file_has "$BUNDLE/scope-out/diff.patch" "build/pkg/kept$(fx_ext)" && ok
finish

begin "a file under a dependency folder is skipped by name, never silently"
mk_repo; dep=$(fx_dependency_dir); mkdir -p "$REPO/$dep/lib"; fx_comment_line > "$REPO/$dep/lib/x$(fx_ext)"; git_commit_repo
run_scope "$FX_SRC_FILE" "$dep/lib/x$(fx_ext)"
expect_exit 0 && expect_has "1 skipped" && expect_has "ldd-scope: skipped $dep/lib/x$(fx_ext) (" \
  && expect_file_has "$BUNDLE/scope-out/skipped.txt" "$dep/lib/x$(fx_ext)" \
  && expect_file_not "$BUNDLE/scope-out/files.txt" "$dep/lib/x$(fx_ext)" && ok
finish

begin "a scope of skipped files only names them and prints nothing to review"
mk_repo; dep=$(fx_dependency_dir); mkdir -p "$REPO/$dep/lib"; fx_comment_line > "$REPO/$dep/lib/x$(fx_ext)"; git_commit_repo
run_scope "$dep/lib/x$(fx_ext)"
expect_exit 0 && expect_has "nothing to review" && expect_has "skipped $dep/lib/x$(fx_ext) (" && ok
finish

begin "a scope of more than 20 skipped files only gives the count and the full list"
mk_repo; dep=$(fx_dependency_dir); mkdir -p "$REPO/$dep/lib"
for n in $(seq 1 23); do fx_comment_line > "$REPO/$dep/lib/x$n$(fx_ext)"; done; git_commit_repo
run_scope "$dep/lib"
expect_exit 0 && expect_has "nothing to review" && expect_has "skipped 23 file(s) in all, listed in $BUNDLE/scope-out/skipped.txt" \
  && { (( $(wc -l < "$BUNDLE/scope-out/skipped.txt") == 23 )) || bad "skipped.txt does not name all 23"; } && ok
finish

begin "more than 20 skipped files print 20 names and the count of the rest"
mk_repo; dep=$(fx_dependency_dir); mkdir -p "$REPO/$dep/lib"
for n in $(seq 1 23); do fx_comment_line > "$REPO/$dep/lib/x$n$(fx_ext)"; done; git_commit_repo
run_scope --all
expect_exit 0 && expect_has "23 skipped" && expect_has "skipped 3 more file(s)" \
  && { (( $(wc -l < "$BUNDLE/scope-out/skipped.txt") == 23 )) || bad "skipped.txt does not name all 23"; } && ok
finish

if fx_has_output_dirs; then
begin "a file under build/ that git ignores is skipped with the reason"
mk_repo; mkdir -p "$REPO/build"; fx_comment_line > "$REPO/build/out$(fx_ext)"; printf 'build/\n' > "$REPO/.gitignore"; git_commit_repo
run_scope "$FX_SRC_FILE" "build/out$(fx_ext)"
expect_exit 0 && expect_has "skipped build/out$(fx_ext) (build output that git ignores)" \
  && expect_file_not "$BUNDLE/scope-out/files.txt" "build/out" && ok
finish

begin "outside git a file under build/ is skipped with the reason"
mk_repo; mkdir -p "$REPO/build"; fx_comment_line > "$REPO/build/out$(fx_ext)"
run_scope --all
expect_exit 0 && expect_has "skipped build/out$(fx_ext) (build output folder, no git to ask)" \
  && expect_file_not "$BUNDLE/scope-out/files.txt" "build/out" && ok
finish
fi

begin "--out refuses a directory that is not empty (exit 2)"
mk_repo; git_commit_repo
mkdir -p "$BUNDLE/scope-out"; : > "$BUNDLE/scope-out/stale"
OUT=$(cd "$REPO" && bash "$SCOPE_SH" --out "$BUNDLE/scope-out" "$FX_SRC_FILE" 2>&1); CODE=$?; ERR=""
expect_exit 2 && expect_has "empty" && ok
finish

begin "--glob reviews the matching files as one group of an unknown language"
mk_repo; git_commit_repo
printf '// a zig comment\nconst x = 1;\n' > "$REPO/services/main.zig"
run_scope --glob '*.zig' services
expect_exit 0 && expect_flat "custom" && expect_has "1 files bundled" \
  && { grep -qx "services/main.zig" "$BUNDLE/scope-out/files.txt" || bad "files.txt lacks the .zig file"; } \
  && { ! grep -qx "$FX_SRC_FILE" "$BUNDLE/scope-out/files.txt" || bad "files.txt has the row's file beside the --glob files"; } \
  && expect_file_has "$BUNDLE/scope-out/language.txt" "*.zig" && ok
finish

begin "a single-language repository writes one flat bundle, every sibling plugin installed or not"
mk_repo; git_commit_repo
if [[ -z "$SIBLINGS" ]]; then skip "no sibling plugin beside $PLUGIN_DIR"; finish; return; fi
with_siblings; run_scope --all
if [[ "{{.Plugin}}" == "$ROW-linter-driven-development" ]] || ! have_sibling "$ROW-linter-driven-development"; then
  expect_exit 0 && expect_flat "$ROW" && expect_has "files bundled" && ok
else
  expect_exit 0 && expect_group "$ROW" "$ROW-linter-driven-development" && expect_has "1 language groups" \
    && { grep -qx "$FX_SRC_FILE" "$BUNDLE/scope-out/$ROW/files.txt" || bad "the routed bundle lacks $FX_SRC_FILE"; } && ok
fi
finish

begin "a comment marker inside a string literal is not a comment line"
mk_repo; mkdir -p "$REPO/lib"
{ fx_comment_line; printf 'x = "#tag #tag" + "//tag // tag"\n'; } > "$REPO/lib/thing.zz"
git_commit_repo
run_scope --glob '*.zz' lib/thing.zz
expect_exit 0 && { grep -q "added by the test" "$BUNDLE/scope-out/comments.txt" || bad "the real comment line is missing"; } \
  && grep -q "added by the test" "$BUNDLE/scope-out/comments.txt" \
  && { ! grep -q '^lib/thing.zz:2:' "$BUNDLE/scope-out/comments.txt" || bad "the string literal line is listed as a comment"; } \
  && ! grep -q '^lib/thing.zz:2:' "$BUNDLE/scope-out/comments.txt" && ok
finish

} # run_row_cases

write_installed_plugins "$SIBLINGS_FILE" go-linter-driven-development python-linter-driven-development linter-driven-development ts-react-linter-driven-development

for ROW in $FX_ROWS; do
  use_row "$ROW"
  run_row_cases
done
ROW=""

# ========================= the mixed repository =========================
# expect_reviewer <id> — which plugin the scripts must send the group to, from
# this plugin's own rows (FX_NATIVE) and the installed siblings: a plugin
# written for the language when installed, else this plugin when it has the
# row, else the plugin for any language when installed, else nobody ("-").
is_native() { case " $FX_NATIVE " in *" $1 "*) return 0 ;; esac; return 1; }
expect_reviewer() {
  local ded=""
  case "$1" in go|python) ded="$1-linter-driven-development" ;; typescript) ded="ts-react-linter-driven-development" ;; esac
  if [[ -n "$ded" && "$ded" != "{{.Plugin}}" ]] && [[ "$LDD_INSTALLED_PLUGINS" == "$SIBLINGS_FILE" ]] && have_sibling "$ded"; then printf '%s' "$ded"; return; fi
  if is_native "$1"; then printf '%s' "{{.Plugin}}"; return; fi
  if [[ "{{.Plugin}}" != linter-driven-development ]] && [[ "$LDD_INSTALLED_PLUGINS" == "$SIBLINGS_FILE" ]] && have_sibling linter-driven-development; then printf 'linter-driven-development'; return; fi
  printf -- '-'
}
# check_mixed_groups — the three groups of the mixed diff, each with its own
# files, diff and comment lines, or excluded with every file named
check_mixed_groups() {
  local id who n_bundled=0
  (( $(grep -c . "$BUNDLE/scope-out/groups.txt") == 4 )) || { bad "groups.txt should have 4 rows: $(cat "$BUNDLE/scope-out/groups.txt")"; return 1; }
  [[ "$(cut -f1 "$BUNDLE/scope-out/groups.txt" | tr '\n' ' ')" == "d go python typescript " ]] || { bad "groups are not d, go, python, typescript in order"; return 1; }
  for id in d go python typescript; do
    who=$(expect_reviewer "$id")
    expect_group "$id" "$who" || return 1
    case "$id" in d) f="$MIXED_D"; c="added d comment" ;; go) f="$MIXED_GO"; c="added go comment" ;; python) f="$MIXED_PY"; c="added py comment" ;; typescript) f="$MIXED_TS"; c="added ts comment" ;; esac
    if [[ "$who" == "-" ]]; then
      expect_has "$f: no language block matched (.${f##*.})" || return 1
      continue
    fi
    n_bundled=$((n_bundled + 1))
    local b="$BUNDLE/scope-out/$id"
    [[ "$(cat "$b/files.txt")" == "$f" ]] || { bad "$id files.txt should hold only $f: $(cat "$b/files.txt")"; return 1; }
    [[ "$(head -1 "$b/language.txt")" == "$id" ]] || { bad "$id language.txt is $(cat "$b/language.txt")"; return 1; }
    expect_file_has "$b/diff.patch" "+++ b/$f" || return 1
    { grep -c '^+++ ' "$b/diff.patch" | grep -qx 1; } || { bad "$id diff.patch touches more than its own file"; return 1; }
    expect_file_has "$b/comments.txt" "$c" || return 1
    [[ "$(grep -c . "$b/comments.txt")" == 1 ]] || { bad "$id comments.txt should carry one added comment: $(cat "$b/comments.txt")"; return 1; }
  done
  expect_not "BUILD.bazel" || return 1
  expect_has "4 language groups (d, go, python, typescript)" || return 1
  if (( n_bundled > 0 )); then expect_exit 0; else expect_exit 1; fi
}

begin "mixed repository: the diff is split by language, one bundle per group, no sibling installed"
mk_mixed_repo; mixed_change; run_scope --base HEAD~1
check_mixed_groups && ok
finish

begin "mixed repository: each group goes to the plugin installed for its language"
mk_mixed_repo; mixed_change
if [[ -z "$SIBLINGS" ]]; then skip "no sibling plugin beside $PLUGIN_DIR"; finish
else
  with_siblings; run_scope --base HEAD~1
  check_mixed_groups && ok
  finish
fi

begin "mixed repository: a D-only diff is never nothing to review"
mk_mixed_repo; mixed_change_d; run_scope --base HEAD~1
if is_native d; then
  expect_exit 0 && expect_not "nothing to review" && expect_flat d && expect_has "1 files bundled" \
    && expect_file_has "$BUNDLE/scope-out/comments.txt" "added d comment" && ok
else
  expect_exit 1 && expect_not "nothing to review" && expect_has "$MIXED_D: no language block matched (.d)" \
    && expect_has "1 files excluded" && { [[ ! -d "$BUNDLE/scope-out/d" ]] || bad "an excluded group left a bundle"; } && ok
fi
finish

begin "mixed repository: a D-only diff goes to the plugin for any language when this one has no D row"
mk_mixed_repo; mixed_change_d
if is_native d; then skip "this plugin has its own D row"; finish
elif ! have_sibling linter-driven-development; then skip "no linter-driven-development beside $PLUGIN_DIR"; finish
else
  with_siblings; run_scope --base HEAD~1
  expect_exit 0 && expect_group d linter-driven-development && expect_has "1 language groups (d)" \
    && expect_file_has "$BUNDLE/scope-out/d/comments.txt" "added d comment" && ok
  finish
fi

# Cases: a diff that changes only D files, on a plugin with no row for the D
# language. Each case finds, or fails to find, the plugin for any language in
# a different way.

# plugin_entry <scope> <projectPath|-> — an installed-plugins file that lists
# only linter-driven-development
plugin_entry() {
  local pp=""; [[ "$2" != "-" ]] && pp=$(printf ',\n        "projectPath": "%s"' "$2")
  printf '{\n  "version": 2,\n  "plugins": {\n    "linter-driven-development@weka-ldd": [\n      {\n        "scope": "%s"%s,\n        "installPath": "%s",\n        "version": "test"\n      }\n    ]\n  }\n}\n' "$1" "$pp" "$GENERIC_DIR" > "$BUNDLE/installed.json"
  export LDD_INSTALLED_PLUGINS="$BUNDLE/installed.json"
}
GENERIC_DIR=$(cd "$PLUGIN_DIR/../linter-driven-development" 2>/dev/null && pwd)
lookup_case() { # <name> <needs jq: 1|0> <setup command> <check command>
  begin "plugin lookup: $1"
  if is_native d; then skip "this plugin has its own D row"; finish; return; fi
  if [[ -z "$GENERIC_DIR" || ! -f "$GENERIC_DIR/scripts/ldd-scope.sh" ]]; then skip "no linter-driven-development beside $PLUGIN_DIR"; finish; return; fi
  if [[ "$2" == 1 ]] && ! command -v jq >/dev/null 2>&1; then skip "jq is not installed"; finish; return; fi
  mk_mixed_repo; mixed_change_d
  eval "$3"; run_scope --base HEAD~1
  eval "$4" && ok
  unset LDD_PLUGIN_DIRS LDD_USER_SETTINGS LDD_JQ
  finish
}
DISABLE_USER='printf "{\"enabledPlugins\": {\"linter-driven-development@weka-ldd\": false}}\n" > "$BUNDLE/settings.json"; export LDD_USER_SETTINGS="$BUNDLE/settings.json"'
set_project() { mkdir -p "$REPO/.claude"; printf '{"enabledPlugins": {"linter-driven-development@weka-ldd": %s}}\n' "$2" > "$REPO/.claude/$1"; }
lookup_case "a folder in LDD_PLUGIN_DIRS reviews the group when no file lists it" 0 \
  'export LDD_PLUGIN_DIRS="/nonexistent:$GENERIC_DIR"' \
  'expect_exit 0 && expect_group d linter-driven-development'
# COMPACT_COPY: a copy of the generic plugin whose plugin.json is on one line,
# with a nested "name" before the top-level one.
COMPACT_COPY='cp -R "$GENERIC_DIR" "$BUNDLE/p" && printf "{\"author\":{\"name\":\"x\"},\"name\":\"linter-driven-development\"}" > "$BUNDLE/p/.claude-plugin/plugin.json"'
lookup_case "without jq, a one-line plugin.json in LDD_PLUGIN_DIRS names its plugin" 0 \
  "$COMPACT_COPY"'; export LDD_PLUGIN_DIRS="$BUNDLE/p" LDD_JQ=/nonexistent/jq' \
  'expect_exit 0 && expect_group d linter-driven-development'
lookup_case "a relative folder in LDD_PLUGIN_DIRS does not count" 0 \
  'ln -s "$GENERIC_DIR" "$REPO/.git/plug"; export LDD_PLUGIN_DIRS=".git/plug"' \
  'expect_exit 1 && expect_group d -'
lookup_case "an entry for this project reviews the group" 1 \
  'plugin_entry project "$REPO"' \
  'expect_exit 0 && expect_group d linter-driven-development'
lookup_case "an entry for another project does not count, and the note says so" 1 \
  'plugin_entry project /some/other/project' \
  'expect_exit 1 && expect_has "listed only for another project (/some/other/project)"'
lookup_case "an entry the user settings disable does not count, and the note says so" 1 \
  "plugin_entry user -; $DISABLE_USER" \
  'expect_exit 1 && expect_has "is disabled in $BUNDLE/settings.json"'
lookup_case "the project settings.json enables a plugin the user settings disable" 1 \
  "plugin_entry user -; $DISABLE_USER; set_project settings.json true" \
  'expect_exit 0 && expect_group d linter-driven-development'
lookup_case "the project settings.local.json disables a plugin the project settings.json enables" 1 \
  "plugin_entry user -; set_project settings.json true; set_project settings.local.json false" \
  'expect_exit 1 && expect_has "is disabled in $REPO/.claude/settings.local.json"'
NO_PATH='plugin_entry user -; sed "/installPath/d" "$BUNDLE/installed.json" > "$BUNDLE/x.json"; export LDD_INSTALLED_PLUGINS="$BUNDLE/x.json"'
lookup_case "an entry with no installPath does not count, and the note says so" 1 \
  "$NO_PATH" \
  'expect_exit 1 && expect_has "linter-driven-development is listed with no installPath in $BUNDLE/x.json"'
lookup_case "without jq, an entry with no installPath does not take the next plugin's folder" 0 \
  "$NO_PATH"'; sed "s|^  }$|  , \"other@m\": [ { \"scope\": \"user\", \"installPath\": \"/other/plugin\" } ] }|" "$BUNDLE/x.json" > "$BUNDLE/y.json"; export LDD_INSTALLED_PLUGINS="$BUNDLE/y.json" LDD_JQ=/nonexistent/jq' \
  'expect_exit 1 && expect_has "linter-driven-development is listed with no installPath in $BUNDLE/y.json" && expect_not "/other/plugin"'
lookup_case "an entry with an unknown scope does not count, and the note names the scope" 1 \
  'plugin_entry managed -' \
  'expect_exit 1 && expect_has "listed with an unknown scope (managed)"'
lookup_case "a zero-byte installed-plugins file is named as empty" 1 \
  ': > "$BUNDLE/installed.json"; export LDD_INSTALLED_PLUGINS="$BUNDLE/installed.json"' \
  'expect_exit 1 && expect_has "linter-driven-development: $BUNDLE/installed.json is empty"'
lookup_case "an installed-plugins file jq cannot parse is named with the jq error" 1 \
  'printf "{\n" > "$BUNDLE/installed.json"; export LDD_INSTALLED_PLUGINS="$BUNDLE/installed.json"' \
  'expect_exit 1 && expect_has "linter-driven-development: jq cannot read $BUNDLE/installed.json: jq: "'
lookup_case "an empty installed-plugins file names the plugin as not listed" 1 \
  'printf "{\"version\": 2, \"plugins\": {}}\n" > "$BUNDLE/installed.json"; export LDD_INSTALLED_PLUGINS="$BUNDLE/installed.json"' \
  'expect_exit 1 && expect_has "linter-driven-development is not listed in $BUNDLE/installed.json"'
lookup_case "an installed-plugins file on one line is read" 1 \
  'plugin_entry user -; tr -d "\n" < "$BUNDLE/installed.json" > "$BUNDLE/one.json"; export LDD_INSTALLED_PLUGINS="$BUNDLE/one.json"' \
  'expect_exit 0 && expect_group d linter-driven-development'
lookup_case "without jq, a file with one key per line is read" 0 \
  'plugin_entry user -; export LDD_JQ=/nonexistent/jq' \
  'expect_exit 0 && expect_group d linter-driven-development'
lookup_case "without jq, a file on one line names the real cause" 0 \
  'plugin_entry user -; tr -d "\n" < "$BUNDLE/installed.json" > "$BUNDLE/one.json"; export LDD_INSTALLED_PLUGINS="$BUNDLE/one.json" LDD_JQ=/nonexistent/jq' \
  'expect_exit 1 && expect_has "without jq the file must have one key per line"'

begin "mixed repository: a directory argument takes every language under it"
mk_mixed_repo; run_scope weka
if is_native d; then
  expect_exit 0 && expect_flat d && expect_has "2 files bundled" \
    && { grep -qx "$MIXED_D_TEST" "$BUNDLE/scope-out/files.txt" || bad "files.txt lacks the D test file"; } && ok
else
  expect_exit 1 && expect_has "$MIXED_D_TEST: no language block matched (.d)" && ok
fi
finish

begin "mixed repository: --all splits the repository into its four languages"
mk_mixed_repo; run_scope --all
check_all() {
  local id who
  (( $(grep -c . "$BUNDLE/scope-out/groups.txt") == 4 )) || { bad "groups.txt should have 4 rows"; return 1; }
  for id in d go python typescript; do
    who=$(expect_reviewer "$id")
    expect_group "$id" "$who" || return 1
    [[ "$who" == "-" ]] && continue
    [[ -f "$BUNDLE/scope-out/$id/dirs.txt" ]] || { bad "$id bundle has no dirs.txt on --all"; return 1; }
    (( $(grep -c . "$BUNDLE/scope-out/$id/files.txt") == 2 )) || { bad "$id bundle should hold 2 files: $(cat "$BUNDLE/scope-out/$id/files.txt")"; return 1; }
  done
}
check_all && ok
finish

begin "--lang keeps one group of the split, reviewed here"
mk_mixed_repo; mixed_change
first=$(printf '%s\n' $FX_NATIVE | head -1)
run_scope --lang "$first" --base HEAD~1
expect_exit 0 && expect_flat "$first" && expect_has "1 files bundled" && ok
finish

begin "--lang refuses a language this plugin has no row for (exit 2)"
mk_mixed_repo; mixed_change
other=""; for id in d go python typescript; do is_native "$id" || { other="$id"; break; }; done
if [[ -z "$other" ]]; then skip "this plugin has a row for every language of the mixed repository"; finish
else
  run_scope --lang "$other" --base HEAD~1
  expect_exit 2 && expect_has "no language block for $other" && ok
  finish
fi

# check_other_group — the PHP file is the "other" group, sent to the plugin
# for any language; the JSON file is in no group and stderr names it
check_other_group() {
  local who; who=$(expect_reviewer other)
  expect_group go "$(expect_reviewer go)" || return 1
  expect_group other "$who" || return 1
  if [[ "$who" == "-" ]]; then
    expect_has "$MIXED_PHP: no language block matched (.php)" || return 1
  else
    [[ "$(cat "$BUNDLE/scope-out/other/files.txt")" == "$MIXED_PHP" ]] || { bad "other files.txt should hold only $MIXED_PHP: $(cat "$BUNDLE/scope-out/other/files.txt")"; return 1; }
    expect_file_has "$BUNDLE/scope-out/other/comments.txt" "added php comment" || return 1
  fi
  (( $(grep -c . "$BUNDLE/scope-out/groups.txt") == 2 )) || { bad "groups.txt should have 2 rows: $(cat "$BUNDLE/scope-out/groups.txt")"; return 1; }
  ! grep -rqF -- "$MIXED_JSON" "$BUNDLE/scope-out" || { bad "$MIXED_JSON is in a bundle"; return 1; }
  expect_has "1 file(s) not reviewed: not source by the language table (.json)"
}

begin "mixed repository: a PHP file goes to the plugin for any language, a JSON file is not reviewed, no sibling installed"
mk_mixed_repo; mixed_change_other; run_scope --base HEAD~1
check_other_group && ok
finish

begin "mixed repository: a PHP file goes to the plugin for any language, a JSON file is not reviewed"
mk_mixed_repo; mixed_change_other
if [[ -z "$SIBLINGS" ]]; then skip "no sibling plugin beside $PLUGIN_DIR"; finish
else
  with_siblings; run_scope --base HEAD~1
  check_other_group && ok
  finish
fi

begin "mixed repository: a file that a sibling plugin skips is named too"
if [[ -z "$SIBLINGS" ]]; then skip "no sibling plugin beside $PLUGIN_DIR"; else
mkdir -p "$REPO/svc" "$REPO/node_modules/lib"
printf '# a comment\nX = 1\n' | tee "$REPO/svc/a.py" > "$REPO/node_modules/lib/x.py"
printf 'package svc\n' > "$REPO/svc/b.go"
git_commit_repo; with_siblings; run_scope --all
expect_exit 0 && expect_has "1 skipped" && expect_has "ldd-scope: skipped node_modules/lib/x.py (" \
  && expect_file_has "$BUNDLE/scope-out/python/skipped.txt" "node_modules/lib/x.py" && ok
fi
finish

begin "mixed repository: a group of skipped files only keeps its full list"
if [[ -z "$SIBLINGS" ]]; then skip "no sibling plugin beside $PLUGIN_DIR"; else
mkdir -p "$REPO/svc" "$REPO/node_modules/lib"
for n in $(seq 1 23); do printf 'X = 1\n' > "$REPO/node_modules/lib/x$n.py"; done
printf 'package svc\n' > "$REPO/svc/b.go"
git_commit_repo; with_siblings; run_scope --all
expect_exit 0 && expect_has "skipped 23 file(s) in all, listed in $BUNDLE/scope-out/python/skipped.txt" \
  && { (( $(wc -l < "$BUNDLE/scope-out/python/skipped.txt") == 23 )) || bad "skipped.txt does not name all 23"; } \
  && { [[ "$(ls "$BUNDLE/scope-out/python")" == skipped.txt ]] || bad "more than the list is left"; } && ok
fi
finish

begin "a file with no extension is named as not reviewed, and a dotted directory is no extension"
mk_mixed_repo; mixed_change_other
mkdir -p "$REPO/tools/hooks.d"
printf 'all:\n\ttrue\n' > "$REPO/tools/hooks.d/Makefile"
(cd "$REPO" && git add -A && git -c user.name=t -c user.email=t@t commit -qm no-ext)
run_scope --base HEAD~2
expect_has "2 file(s) not reviewed: not source by the language table (.json, no extension)" && ok
finish

begin "--glob that matches nothing stays quiet about the files it leaves out"
mk_mixed_repo
mkdir -p "$REPO/tools"
printf 'all:\n\ttrue\n' > "$REPO/tools/Makefile"
(cd "$REPO" && git add -A && git -c user.name=t -c user.email=t@t commit -qm makefile-only)
run_scope --glob '*.nomatch' --base HEAD~1
expect_exit 0 && expect_has "nothing to review" && expect_not "none with a source extension" && ok
finish

begin "--glob overrides the split: the matching files are the one group"
mk_mixed_repo; mixed_change; run_scope --glob '*.d' --base HEAD~1
expect_exit 0 && expect_flat custom && expect_has "1 files bundled" \
  && [[ "$(cat "$BUNDLE/scope-out/files.txt")" == "$MIXED_D" ]] && ok
finish

# run_bounded <args...> — runs the script with exactly these arguments and
# stops it after five seconds, so a regression that loops fails, never hangs
run_bounded() {
  local outf pid i; outf=$(mktemp)
  ( cd "$REPO" && exec bash "$SCOPE_SH" "$@" ) > "$outf" 2>&1 &
  pid=$!
  for (( i = 0; i < 50; i++ )); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
  if kill -0 "$pid" 2>/dev/null; then kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; CODE=124; else wait "$pid"; CODE=$?; fi
  OUT=$(cat "$outf"); ERR=""; rm -f "$outf"
}

ROW=""
for opt in --root --out --max-lines --glob --test-re --lang --base; do
  begin "$opt without its value is a usage error (exit 2)"
  run_bounded "$opt"
  expect_exit 2 && expect_has "$opt needs a value" && ok
  finish
done

# ========================= summary =========================
echo
echo "ldd-scope_test: $pass passed, $failed failed, $skipped skipped"
(( failed == 0 ))
