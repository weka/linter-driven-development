#!/usr/bin/env bash
# Fixture matrix for ldd-lint.sh — the gap linter's own conformance test.
#
# Each case builds a throwaway tree under a temp dir, runs the script against
# it and asserts the exit code and the lines it prints. The cases are the same
# for every language; the language-specific parts — the source suffix, how a
# comment and a test file are written, the file a directory count leaves out,
# and the repository linter config that holds a file-length limit — come from
# the fixture rows spliced in below. A script whose language block serves
# several languages runs the whole matrix once per row.
#
# Usage:  bash scripts/ldd-lint_test.sh [path/to/ldd-lint.sh]
#         (default: the sibling ldd-lint.sh)
# Exit:   0 all cases pass · 1 any failure (details on stdout)
#
# Uses only POSIX-portable tools, like the script under test.

set -u
# A fixed git identity: without one, git looks up the host name for each reflog
# entry, and on some machines that lookup waits 5 s
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

HERE=$(cd "$(dirname "$0")" && pwd)
LINT="${1:-$HERE/ldd-lint.sh}"
[[ -f "$LINT" ]] || { echo "no such script: $LINT" >&2; exit 2; }
LINT=$(cd "$(dirname "$LINT")" && pwd)/$(basename "$LINT")
MAX_LINES={{.FileMaxLines}}
WARN_FILES={{.PackageWarnFiles}}
MAX_FILES={{.PackageMaxFiles}}

# No test reads the machine's own installed plugins: an installed plugin
# written for a language changes what the generic doctor does.
NO_PLUGINS=$(mktemp)
printf '{ "version": 2, "plugins": {} }\n' > "$NO_PLUGINS"
export LDD_INSTALLED_PLUGINS="$NO_PLUGINS"
# The user's own session must not reach the cases.
unset LDD_PLUGIN_DIRS LDD_USER_SETTINGS LDD_JQ

pass=0 failed=0 skipped=0
CASE=""
VERDICT=""
OUT="" ERR="" CODE=0
ROW=""
REPO=""
TAB=$(printf '\t')

# ---------- harness ----------
# Each case gets one verdict: pass, fail or skip. A case counts once, as its
# verdict says: a bad after an ok turns the pass into a failure, an ok after a
# bad changes nothing, and a case that ends with no verdict fails.
begin() { CASE="$1"; [[ -n "$ROW" ]] && CASE="[$ROW] $1"; VERDICT=""; REPO=$(mktemp -d); }
finish() {
  [[ -n "$VERDICT" ]] || bad "the case ended with no verdict"
  rm -rf "$REPO"
}

run_lint() { # <subcommand> [options...] — runs the script over $REPO
  local errf; errf=$(mktemp)
  OUT=$(cd "$REPO" && bash "$LINT" "$@" --root . 2>"$errf"); CODE=$?
  ERR=$(cat "$errf"); rm -f "$errf"
}

ok() {
  [[ -z "$VERDICT" ]] || return 0
  VERDICT=pass; pass=$((pass + 1)); echo "PASS  $CASE"
}
# bad <why> — the case fails; exit 1, so a chain "{ check || bad …; } && ok"
# stops before ok
bad() {
  [[ "$VERDICT" == pass ]] && pass=$((pass - 1))
  [[ "$VERDICT" == fail ]] || failed=$((failed + 1))
  VERDICT=fail
  echo "FAIL  $CASE — $1"; echo "      exit=$CODE"; printf '%s\n' "$OUT" "$ERR" | sed 's/^/      | /'
  return 1
}
skip() { VERDICT=skip; skipped=$((skipped + 1)); echo "SKIP  $CASE — $1"; }

expect_exit() { (( CODE == $1 )) || { bad "expected exit $1"; return 1; }; }
expect_has() { # <needle> — in stdout or stderr
  printf '%s\n%s\n' "$OUT" "$ERR" | grep -qF -- "$1" || { bad "missing: $1"; return 1; }
}
expect_not() {
  printf '%s\n%s\n' "$OUT" "$ERR" | grep -qF -- "$1" && { bad "unexpected: $1"; return 1; }
  return 0
}
expect_no_finding() { # no line names a file or directory of the tree
  printf '%s\n' "$OUT" | grep -qE '^[^ ]+: [0-9]+ ' && { bad "unexpected finding"; return 1; }
  return 0
}

# ---------- fixture builders ----------
# write_src <path> <code> [<comments> [<blanks> [<block lines>]]] — a source
# file with that many code lines, comment-only lines, blank lines and lines of
# one block comment, in that order.
write_src() {
  local path="$REPO/$1" code="$2" com="${3:-0}" blank="${4:-0}" block="${5:-0}" i
  mkdir -p "$(dirname "$path")"
  {
    for (( i = 1; i <= code; i++ )); do printf 'v%d = %d\n' "$i" "$i"; done
    for (( i = 1; i <= com; i++ )); do printf '%s\n' "$FX_LINE_COMMENT"; done
    for (( i = 1; i <= blank; i++ )); do printf '\n'; done
    if (( block > 0 )); then
      printf '%s\n' "$FX_BLOCK_OPEN"
      for (( i = 3; i <= block; i++ )); do printf '   inside the block\n'; done
      printf '%s\n' "$FX_BLOCK_CLOSE"
    fi
  } > "$path"
}

# fill_dir <dir> <sources> [<tests>] — that many one-line source and test files
fill_dir() {
  local i
  for (( i = 1; i <= $2; i++ )); do write_src "$1/m$i$FX_EXT" 1; done
  for (( i = 1; i <= ${3:-0}; i++ )); do write_src "$(fx_test_file "$1" "$i")" 1; done
}

{{include "scripts/ldd-fixture.sh"}}

{{include "scripts/ldd-strip-comments.sh"}}

{{include "scripts/ldd-lint-langs.sh"}}

{{include "scripts/ldd-lint-fakes.sh"}}

# run_doctor [options...] — runs the doctor over $REPO with only the fakes in
# $REPO/.bin and the system directories on PATH, so an installed linter never
# answers for a fake
run_doctor() {
  local errf; errf=$(mktemp)
  OUT=$(cd "$REPO" && PATH="$REPO/.bin:/usr/bin:/bin" "$BASH" "$LINT" doctor "$@" --root . 2>"$errf"); CODE=$?
  ERR=$(cat "$errf"); rm -f "$errf"
}

# run_brief [options...] — runs doctor --brief over $REPO, with the doctor's PATH
run_brief() {
  local errf; errf=$(mktemp)
  OUT=$(cd "$REPO" && PATH="$REPO/.bin:/usr/bin:/bin" "$BASH" "$LINT" doctor --brief "$@" --root . 2>"$errf"); CODE=$?
  ERR=$(cat "$errf"); rm -f "$errf"
}

# brief_line <dir> <what differs> — the line --brief prints for a project
brief_line() { printf '⚙️ Lint setup (%s): %s — run /{{.CmdPrefix}}-setup' "$1" "$2"; }

# linter_not_called — exit 0 when the fake linter of the run was not called (only one
# fake logs its calls); the other fakes cannot tell, so they pass
linter_not_called() { [[ ! -e "$REPO/.bin/calls.log" ]]; }

# write_record <yaml body> — the agreement record of the repository
write_record() { printf '%s\n' "$1" > "$REPO/.ldd-lint.yaml"; }

# record_item <linter> <rule> <value> <reason> — one item line, as the
# record writes it: a double-quoted scalar with a backslash and a quote escaped
record_item() {
  local t="$1 $2 = $3 | $4"
  t=${t//\\/\\\\}; t=${t//\"/\\\"}
  printf '  - "%s"\n' "$t"
}

# names_linter — an item of "agreed" that names the row's linter and agrees no
# row, so a --brief run counts the linter's rows and nothing else changes
names_linter() { record_item "$FAKE_LINTER" "ldd-test-no-rule" "org" "the record names the linter"; }

# doctor_field <rule> <field number> — one field of the doctor's TSV row
doctor_field() { printf '%s\n' "$OUT" | awk -F'\t' -v r="$1" -v n="$2" '$3 == r { print $n; exit }'; }

# run_agree [options...] — runs the agree subcommand over $REPO with the doctor's fakes
run_agree() {
  local errf; errf=$(mktemp)
  OUT=$(cd "$REPO" && PATH="$REPO/.bin:/usr/bin:/bin" "$BASH" "$LINT" agree "$@" --root . 2>"$errf"); CODE=$?
  ERR=$(cat "$errf"); rm -f "$errf"
}

# record_read <function> [args...] — runs a record reader of the script over
# the record in $REPO, so a test reads a line back as the doctor reads it
record_read() {
  ( cd "$REPO" && OVERRIDE_FILE=.ldd-lint.yaml \
    && eval "$(sed -n '/^record_has() {/,/^}/p;/^record_items() {/,/^}/p;/^record_agreed() {/,/^}/p;/^record_linters() {/,/^}/p' "$LINT")" \
    && "$@" )
}

# expect_out <text> — stdout is exactly that text
expect_out() { [[ "$OUT" == "$1" ]] || { bad "expected output: $1"; return 1; }; }

# tree_sum — one checksum line per file of $REPO, to prove a run wrote nothing
tree_sum() { (cd "$REPO" && find . -type f -not -path './.bin/*' -exec cksum {} + | LC_ALL=C sort); }

# ========================= cases =========================
run_row_cases() { # runs every case against the current row

begin "a file at the limit passes and one line over is a finding"
write_src "src/at$FX_EXT" "$MAX_LINES"; write_src "src/over$FX_EXT" $((MAX_LINES + 1))
run_lint file-length
expect_exit 0 && expect_has "src/over$FX_EXT: $((MAX_LINES + 1)) code lines (limit $MAX_LINES, profile default)" \
  && expect_not "src/at$FX_EXT:" && ok
finish

begin "comment-only and blank lines are not counted by the plugin's default"
write_src "src/long$FX_EXT" $((MAX_LINES - 10)) 20 20
run_lint file-length
expect_exit 0 && expect_no_finding && ok
finish

begin "the lines of a block comment are comment-only"
if [[ -z "$FX_BLOCK_OPEN" ]]; then skip "the language has no block comment"; finish
else
  write_src "src/long$FX_EXT" $((MAX_LINES - 10)) 0 0 30
  run_lint file-length
  expect_exit 0 && expect_no_finding && ok
  finish
fi

begin "a block comment opened after code ends the code on that line"
if [[ -z "$FX_BLOCK_OPEN" ]]; then skip "the language has no block comment"; finish
else
  mkdir -p "$REPO/src"
  { printf 'v0 = 1 %s note\n' "$FX_BLOCK_OPEN"; for (( i = 1; i <= 40; i++ )); do printf '   inside the block\n'; done
    printf '%s\n' "$FX_BLOCK_CLOSE"; for (( i = 1; i <= MAX_LINES - 1; i++ )); do printf 'v%d = %d\n' "$i" "$i"; done; } > "$REPO/src/a$FX_EXT"
  run_lint file-length
  expect_exit 0 && expect_no_finding && ok
  finish
fi

begin "a comment marker inside a string literal is code"
mkdir -p "$REPO/src"
for (( i = 1; i <= MAX_LINES + 1; i++ )); do printf 's%d = "a//b#c/*d"\n' "$i"; done > "$REPO/src/a$FX_EXT"
run_lint file-length
expect_exit 0 && expect_has "src/a$FX_EXT: $((MAX_LINES + 1)) code lines" && ok
finish

begin "a test file over the limit is not measured"
write_src "$(fx_test_file src 1)" $((MAX_LINES + 50))
run_lint file-length
expect_exit 0 && expect_no_finding && ok
finish

begin "a generated file over the limit is not measured"
write_src "src/gen$FX_EXT" $((MAX_LINES + 50))
{ printf '%s DO NOT EDIT\n' "$FX_LINE_COMMENT"; cat "$REPO/src/gen$FX_EXT"; } > "$REPO/src/gen.tmp" && mv "$REPO/src/gen.tmp" "$REPO/src/gen$FX_EXT"
run_lint file-length
expect_exit 0 && expect_no_finding && ok
finish

begin "the plugin's default names a linter setting to propose, never to add"
write_src "src/a$FX_EXT" 1
run_lint file-length
SETUP_DIR="$(dirname "$LINT")/../setup"
if [[ -n "$FX_SETUP_FILE" ]]; then
  expect_exit 0 && expect_has "profile default ($MAX_LINES code lines)" \
    && expect_has "a setting to propose, never to add on your own: " \
    && expect_has "$FX_LENGTH_RULE, as the plugin's setup/$FX_SETUP_FILE sets it" \
    && { grep -q -- "$FX_LENGTH_RULE" "$SETUP_DIR/$FX_SETUP_FILE" && grep -q -- "$MAX_LINES" "$SETUP_DIR/$FX_SETUP_FILE" || bad "setup/$FX_SETUP_FILE does not set $FX_LENGTH_RULE at $MAX_LINES"; } \
    && grep -q -- "$FX_LENGTH_RULE" "$SETUP_DIR/$FX_SETUP_FILE" && ok
else
  expect_exit 0 && expect_has "profile default ($MAX_LINES code lines)" && expect_has "a .ldd-lint.yaml entry file_max_lines" && ok
fi
finish

begin "a file-length rule in the linter config hands file length to the linter"
fx_write_linter_config
write_src "src/over$FX_EXT" $((MAX_LINES + 50))
run_lint file-length
expect_exit 0 && expect_has "held by " && expect_no_finding && ok
finish

begin "a similar rule of another name leaves file length to the gap linter"
fx_write_linter_config_other
write_src "src/over$FX_EXT" $((MAX_LINES + 1))
run_lint file-length
expect_exit 0 && expect_not "held by " && expect_has "src/over$FX_EXT: $((MAX_LINES + 1)) code lines" && ok
finish

begin "a file-length rule that is commented out leaves file length to the gap linter"
fx_write_linter_config
sed "s|^|$FX_LINTER_COMMENT |" "$REPO/$FX_LINTER_CONFIG" > "$REPO/cfg.tmp" && mv "$REPO/cfg.tmp" "$REPO/$FX_LINTER_CONFIG"
write_src "src/over$FX_EXT" $((MAX_LINES + 1))
run_lint file-length
expect_exit 0 && expect_not "held by " && expect_has "src/over$FX_EXT: $((MAX_LINES + 1)) code lines" && ok
finish

begin "a file-length rule named only inside comments leaves file length to the gap linter"
fx_write_linter_config_in_comment
write_src "src/over$FX_EXT" $((MAX_LINES + 1))
run_lint file-length
expect_exit 0 && expect_not "held by " && expect_has "src/over$FX_EXT: $((MAX_LINES + 1)) code lines" && ok
finish

begin "the recommended config enables every rule the routing table routes to a design rule"
if [[ -z "$FX_ROUTED_FILE" ]]; then skip "this plugin's routing table names no linter rule"; finish
else
  table=$(grep -l '^| Linter failure | Route |' "$(dirname "$LINT")"/../skills/refactoring/*.md | head -1)
  missing=""; checked=0
  while IFS= read -r id; do
    case " $FX_ROUTED_SKIP " in *" $id "*) continue ;; esac
    checked=$((checked + 1))
    case "$id" in
      *'*') re="(^|[^A-Za-z0-9/@-])${id%\*}" ;;
      *)    re="(^|[^A-Za-z0-9/@-])${id}([^A-Za-z0-9/-]|\$)" ;;
    esac
    grep -qE -- "$re" "$(dirname "$LINT")/../setup/$FX_ROUTED_FILE" || missing="$missing $id"
  done < <(awk -F'|' '
      /^\| Linter failure \| Route \|/ { t = 1; next }
      t && /^\|---/ { next }
      t && /^\|/ { if ($3 ~ /rules\/R/) { c = $2; while (match(c, /`[^`]+`/)) { print substr(c, RSTART + 1, RLENGTH - 2); c = substr(c, RSTART + RLENGTH) } } next }
      t { t = 0 }' "$table" | grep -E -- "$FX_RULE_ID_RE" | LC_ALL=C sort -u)
  { [[ -n "$table" ]] && (( checked > 0 )) || bad "no routed rule id found in the routing table"; } \
    && { [[ -z "$missing" ]] || bad "setup/$FX_ROUTED_FILE lacks:$missing"; } && [[ -z "$missing" ]] && ok
  finish
fi

begin "the recommended fragment, kept as its own file and imported, hands file length to the linter"
if [[ -z "$FX_ADOPTED_CONFIG" ]]; then skip "this language's setup is copied into the linter's own config"; finish
else
  cp "$(dirname "$LINT")/../setup/$FX_ADOPTED_CONFIG" "$REPO/$FX_ADOPTED_CONFIG"
  write_src "src/over$FX_EXT" $((MAX_LINES + 50))
  run_lint file-length
  expect_exit 0 && expect_has "held by " && expect_has "in $FX_ADOPTED_CONFIG" && expect_no_finding && ok
  finish
fi

# ---- --measure-held: the review runs no linter, so the script measures against the held limit ----
begin "--measure-held reads the held limit and the rule from the config"
fx_write_linter_config
write_src "src/over$FX_EXT" 401; write_src "src/at$FX_EXT" 400
run_lint file-length --measure-held
expect_exit 0 \
  && expect_has "held by $FX_HELD_RULE in $FX_LINTER_CONFIG, limit 400 $FX_HELD_COUNT; this script measured the files against that limit because the review runs no linter" \
  && expect_has "src/over$FX_EXT: 401 $FX_HELD_COUNT (limit 400, $FX_HELD_RULE in $FX_LINTER_CONFIG)" \
  && expect_not "src/at$FX_EXT:" && expect_not "profile default" && ok
finish

begin "--measure-held leaves a file at the held limit alone, though the limit is below the default"
fx_write_linter_config
write_src "src/at$FX_EXT" 400
run_lint file-length --measure-held
expect_exit 0 && expect_has "limit 400 " && expect_no_finding && ok
finish

begin "--measure-held counts the way the held linter counts"
fx_write_linter_config
write_src "src/mixed$FX_EXT" 390 20 20
run_lint file-length --measure-held
if [[ "$FX_HELD_COUNT" == "lines" ]]; then
  expect_exit 0 && expect_has "src/mixed$FX_EXT: 430 lines (limit 400, $FX_HELD_RULE in $FX_LINTER_CONFIG)" && ok
else
  expect_exit 0 && expect_no_finding && ok
fi
finish

begin "--measure-held counts as the config says: skipped comments and blank lines are not counted"
if ! fx_write_linter_config_skip both; then skip "the language's linter has no skip option"; finish
else
  write_src "src/mixed$FX_EXT" 390 20 20
  write_src "src/over$FX_EXT" 401 20 20
  run_lint file-length --measure-held
  expect_exit 0 && expect_has "limit 400 code lines" \
    && expect_has "src/over$FX_EXT: 401 code lines (limit 400, ${FX_HELD_SKIP_RULE:-$FX_HELD_RULE} in " \
    && expect_not "src/mixed$FX_EXT:" && ok
  finish
fi

begin "--measure-held says what a count skips when the config skips only comments"
if ! fx_write_linter_config_skip comments; then skip "the language's linter has no skip option"; finish
else
  write_src "src/mixed$FX_EXT" 390 20 20
  run_lint file-length --measure-held
  expect_exit 0 && expect_has "limit 400 lines without comment lines" \
    && expect_has "src/mixed$FX_EXT: 410 lines without comment lines (limit 400, " && ok
  finish
fi

begin "--measure-held reads the plugin's recommended config, copied as the repository's own"
if [[ -z "$FX_SETUP_FILE" ]]; then skip "the language's linter is not configured by a setup file"; finish
else
  target="${FX_ADOPTED_CONFIG:-$FX_LINTER_CONFIG}"
  cp "$(dirname "$LINT")/../setup/$FX_SETUP_FILE" "$REPO/$target"
  write_src "src/over$FX_EXT" $((MAX_LINES + 1)) 20 20; write_src "src/at$FX_EXT" "$MAX_LINES" 20 20
  run_lint file-length --measure-held
  expect_exit 0 && expect_has "limit $MAX_LINES code lines" \
    && expect_has "src/over$FX_EXT: $((MAX_LINES + 1)) code lines (limit $MAX_LINES, $FX_HELD_RULE in $target)" \
    && expect_not "src/at$FX_EXT:" && ok
  finish
fi

begin "--measure-held falls back to the profile default when the config sets no limit it can read, and says so"
fx_write_linter_config_nolimit
write_src "src/over$FX_EXT" $((MAX_LINES + 1)); write_src "src/at$FX_EXT" "$MAX_LINES"
run_lint file-length --measure-held
expect_exit 0 \
  && expect_has "held by $FX_HELD_RULE in $FX_LINTER_CONFIG, but this script cannot read its limit from $FX_LINTER_CONFIG; it measured the files at the profile default ($MAX_LINES code lines) because the review runs no linter" \
  && expect_has "src/over$FX_EXT: $((MAX_LINES + 1)) code lines (limit $MAX_LINES, profile default)" \
  && expect_not "src/at$FX_EXT:" && ok
finish

begin "--measure-held reads a limit only as a whole number: an expression or a separator is unreadable"
write_src "src/over$FX_EXT" $((MAX_LINES + 1))
bad_value=""
for v in '1_000' '400 + 200' '400.5'; do
  fx_write_linter_config_value "$v"
  run_lint file-length --measure-held
  expect_exit 0 && expect_has "cannot read its limit from $FX_LINTER_CONFIG" \
    && expect_has "src/over$FX_EXT: $((MAX_LINES + 1)) code lines (limit $MAX_LINES, profile default)" || { bad_value="$v"; break; }
done
[[ -z "$bad_value" ]] && ok
finish

begin "--measure-held reads a limit that stands before a comma, a brace or the end"
fx_write_linter_config_value 400
write_src "src/over$FX_EXT" 401
run_lint file-length --measure-held
expect_exit 0 && expect_has "src/over$FX_EXT: 401 $FX_HELD_COUNT (limit 400, " && ok
finish

begin "a carriage return does not make a blank line a code line"
mkdir -p "$REPO/src"
write_src "src/crlf$FX_EXT" $((MAX_LINES - 10)) 0 30
awk '{ printf "%s\r\n", $0 }' "$REPO/src/crlf$FX_EXT" > "$REPO/src/crlf.tmp" && mv "$REPO/src/crlf.tmp" "$REPO/src/crlf$FX_EXT"
run_lint file-length
expect_exit 0 && expect_no_finding && ok
finish

begin "--measure-held does not count a blank line of a CRLF file when the config skips blank lines"
if ! fx_write_linter_config_skip both; then skip "the language's linter has no skip option"; finish
else
  write_src "src/crlf$FX_EXT" 390 0 20
  awk '{ printf "%s\r\n", $0 }' "$REPO/src/crlf$FX_EXT" > "$REPO/src/crlf.tmp" && mv "$REPO/src/crlf.tmp" "$REPO/src/crlf$FX_EXT"
  run_lint file-length --measure-held
  expect_exit 0 && expect_has "limit 400 code lines" && expect_no_finding && ok
  finish
fi

begin "--measure-held does not read a limit from the next rule's options"
fx_write_linter_config_nolimit
write_src "src/over$FX_EXT" 6
run_lint file-length --measure-held
expect_exit 0 && expect_not "limit 4 " && expect_not "limit 6 " && expect_no_finding && ok
finish

begin "--measure-held leaves a rule named only inside comments to the gap linter"
fx_write_linter_config_in_comment
write_src "src/over$FX_EXT" $((MAX_LINES + 1))
run_lint file-length --measure-held
expect_exit 0 && expect_not "held by " && expect_has "src/over$FX_EXT: $((MAX_LINES + 1)) code lines (limit $MAX_LINES, profile default)" && ok
finish

begin "--measure-held does not measure a test file or a generated file"
fx_write_linter_config
write_src "$(fx_test_file src 1)" 450
write_src "src/gen$FX_EXT" 450
{ printf '%s DO NOT EDIT\n' "$FX_LINE_COMMENT"; cat "$REPO/src/gen$FX_EXT"; } > "$REPO/src/gen.tmp" && mv "$REPO/src/gen.tmp" "$REPO/src/gen$FX_EXT"
run_lint file-length --measure-held
expect_exit 0 && expect_no_finding && ok
finish

begin "--measure-held with --tsv writes the finding as a row and the threshold line to stderr"
fx_write_linter_config
write_src "src/over$FX_EXT" 401
run_lint file-length --measure-held --tsv
{ [[ "$OUT" == "src/over$FX_EXT${TAB}0${TAB}401 $FX_HELD_COUNT (limit 400, $FX_HELD_RULE in $FX_LINTER_CONFIG)" ]] || bad "expected one row"; } \
  && [[ "$ERR" == "threshold: "*"held by $FX_HELD_RULE in $FX_LINTER_CONFIG, limit 400 "* ]] && ok
finish

begin "without --measure-held a held rule still measures none"
fx_write_linter_config
write_src "src/over$FX_EXT" $((MAX_LINES + 50))
run_lint file-length
expect_exit 0 && expect_has "held by $FX_HELD_RULE in $FX_LINTER_CONFIG; the repository's linter reports long files, so this script measures none" \
  && expect_not "limit 400" && expect_no_finding && ok
finish

begin "--measure-held is a usage error with package-size"
write_src "src/a$FX_EXT" 1
run_lint package-size --measure-held
expect_exit 2 && expect_has "only file-length takes --measure-held" && ok
finish

begin "--measure-held is a usage error with the doctor"
run_lint doctor --measure-held
expect_exit 2 && expect_has "only file-length takes --measure-held" && ok
finish

begin ".ldd-lint.yaml sets the limit when the linter holds none"
printf 'file_max_lines: 100  # this repository\n' > "$REPO/.ldd-lint.yaml"
write_src "src/a$FX_EXT" 101
run_lint file-length
expect_exit 0 && expect_has "set by .ldd-lint.yaml" && expect_has "src/a$FX_EXT: 101 code lines (limit 100, .ldd-lint.yaml)" && ok
finish

begin "a .ldd-lint.yaml value that is not a positive integer is inconclusive (exit 2)"
printf 'file_max_lines: lots\n' > "$REPO/.ldd-lint.yaml"
write_src "src/a$FX_EXT" 1
run_lint file-length
expect_exit 2 && expect_has "file_max_lines must be a positive integer" && ok
finish

begin "a directory below the warning size is not a finding"
fill_dir pkg $((WARN_FILES - 1)) 3
for f in $FX_SKIP_FILES; do write_src "pkg/$f" 1; done
run_lint package-size
expect_exit 0 && expect_no_finding && ok
finish

begin "a directory at the warning size is a warning"
fill_dir pkg "$WARN_FILES"
run_lint package-size
expect_exit 0 && expect_has "pkg: $WARN_FILES source files (warning at $WARN_FILES, profile default)" && ok
finish

begin "a directory at the limit is over the limit"
fill_dir pkg "$MAX_FILES"
run_lint package-size
expect_exit 0 && expect_has "pkg: $MAX_FILES source files (limit $MAX_FILES, profile default)" && ok
finish

begin "--over-limit lists the directories at or over the limit and leaves out the warning zone"
fill_dir a "$WARN_FILES"; fill_dir b "$MAX_FILES"
run_lint package-size --over-limit
expect_exit 0 && expect_has "b: $MAX_FILES source files (limit $MAX_FILES, profile default)" \
  && expect_not "a:" && expect_not "warning at $WARN_FILES, profile" && ok
finish

begin "--over-limit with file-length is a usage error"
write_src "src/a$FX_EXT" 1
run_lint file-length --over-limit
expect_exit 2 && expect_has "only package-size takes --over-limit" && ok
finish

begin ".ldd-lint.yaml sets the directory sizes"
printf 'package_warn_files: 2\npackage_max_files: 3\n' > "$REPO/.ldd-lint.yaml"
fill_dir small 2; fill_dir big 3
run_lint package-size
expect_exit 0 && expect_has "small: 2 source files (warning at 2, .ldd-lint.yaml)" \
  && expect_has "big: 3 source files (limit 3, .ldd-lint.yaml)" && ok
finish

begin "error-text reports a branch on an error's text with its line, and not a branch on its kind"
if [[ -z "$FX_ERROR_TEXT_LINE" ]]; then
  skip "no error-text pattern for this language"
else
  mkdir -p "$REPO/src"
  printf '%s\n%s\n%s\n%s\n%s\n%s\n' "$FX_LINE_COMMENT" "$FX_ERROR_KIND_LINE" "$FX_ERROR_TEXT_LINE" \
    "$FX_ERROR_NEAR_LINE" "$FX_ERROR_NESTED_LINE" "$FX_ERROR_REVERSED_LINE" > "$REPO/src/a$FX_EXT"
  run_lint error-text --tsv
  expect_exit 0 && expect_has "src/a$FX_EXT${TAB}3${TAB}error inspected by its text: $FX_ERROR_TEXT_LINE" \
    && expect_has "src/a$FX_EXT${TAB}5${TAB}error inspected by its text: $FX_ERROR_NESTED_LINE" \
    && expect_has "src/a$FX_EXT${TAB}6${TAB}error inspected by its text: $FX_ERROR_REVERSED_LINE" \
    && expect_not "${TAB}2${TAB}" && expect_not "${TAB}4${TAB}" && ok
fi
finish

begin "error-text leaves out test files and comments"
if [[ -z "$FX_ERROR_TEXT_LINE" ]]; then
  skip "no error-text pattern for this language"
else
  t=$(fx_test_file src 1); mkdir -p "$REPO/${t%/*}"
  printf '%s\n' "$FX_ERROR_TEXT_LINE" > "$REPO/$t"
  printf '%s %s\n' "${FX_LINE_COMMENT%% *}" "$FX_ERROR_TEXT_LINE" > "$REPO/src/b$FX_EXT"
  printf '%s\n' "$FX_ERROR_TEXT_LINE" > "$REPO/src/c$FX_EXT"
  run_lint error-text --tsv
  expect_exit 0 \
    && { [[ "$OUT" == "src/c$FX_EXT${TAB}1${TAB}error inspected by its text: $FX_ERROR_TEXT_LINE" ]] \
      || bad "want only the plain source file's hit, got: $OUT"; } && ok
fi
finish

begin "error-text names the language it has no pattern for"
if [[ -n "$FX_ERROR_TEXT_LINE" ]]; then
  skip "this language has an error-text pattern"
else
  write_src "src/a$FX_EXT" 1
  run_lint error-text
  expect_exit 2 && expect_has "error text — no pattern for this language" \
    && expect_has "error-text: not measured:" && ok
fi
finish

# fx_origin <origin> — the origin boundaries prints for a non-local module of
# the row: a Python module is unknown when no python3 can name the standard
# library
fx_origin() {
  if [[ "$ROW" == python ]] && ! command -v python3 >/dev/null 2>&1; then printf 'unknown'; else printf '%s' "$1"; fi
}

begin "boundaries prints each import of a unit with its origin, and not a module named in a comment or a string"
fx_write_imports
run_lint boundaries
first="$OUT"
run_lint boundaries
expect_exit 0 \
  && expect_has "$ROW${TAB}$FX_IMPORT_FILE${TAB}$FX_IMPORT_INFRA${TAB}$(fx_origin third-party)" \
  && expect_has "$ROW${TAB}$FX_IMPORT_FILE${TAB}$FX_IMPORT_STD${TAB}$(fx_origin std)" \
  && expect_has "$ROW${TAB}$FX_IMPORT_FILE${TAB}$FX_IMPORT_LOCAL${TAB}local" \
  && expect_not "$FX_IMPORT_COMMENTED" \
  && { [[ "$OUT" == "$first" ]] || bad "two runs over one tree printed different rows"; } \
  && { [[ "$OUT" == "$(printf '%s\n' "$OUT" | LC_ALL=C sort)" ]] || bad "the rows are not sorted"; } && ok
finish

begin "boundaries leaves out test files"
fx_write_imports
t=$(fx_test_file probe 1); mkdir -p "$REPO/${t%/*}"
cp "$REPO/$FX_IMPORT_FILE" "$REPO/$t"
run_lint boundaries
expect_exit 0 && expect_has "$FX_IMPORT_INFRA" && expect_not "probe" && ok
finish

if [[ "$ROW" == python ]] && command -v python3 >/dev/null 2>&1; then
begin "boundaries names the submodule of \"from a import b\", and not a class or a function"
mkdir -p "$REPO/core"
cat > "$REPO/core/fetch.py" <<'PY'
from urllib import error
from http import client, HTTPStatus
from os import getcwd
from urllib import (
    parse,
    request as req,
)
from google.cloud import storage, Client
from sqlalchemy.exc import IntegrityError
from concurrent.futures import process
from xml.etree import ElementTree
PY
run_lint boundaries
expect_exit 0 \
  && expect_has "python${TAB}core/fetch.py${TAB}urllib.error${TAB}std" \
  && expect_has "python${TAB}core/fetch.py${TAB}http.client${TAB}std" \
  && expect_has "python${TAB}core/fetch.py${TAB}urllib.parse${TAB}std" \
  && expect_has "python${TAB}core/fetch.py${TAB}urllib.request${TAB}std" \
  && expect_has "python${TAB}core/fetch.py${TAB}http${TAB}std" \
  && expect_has "python${TAB}core/fetch.py${TAB}concurrent.futures.process${TAB}std" \
  && expect_has "python${TAB}core/fetch.py${TAB}xml.etree.ElementTree${TAB}std" \
  && expect_not "core/fetch.py${TAB}urllib${TAB}" && expect_not "${TAB}xml.etree${TAB}" \
  && expect_has "python${TAB}core/fetch.py${TAB}google.cloud${TAB}third-party" \
  && expect_has "python${TAB}core/fetch.py${TAB}sqlalchemy.exc${TAB}third-party" \
  && expect_not "HTTPStatus" && expect_not "os.getcwd" && expect_not "google.cloud.storage" \
  && expect_not "Client" && expect_not "IntegrityError" && ok
finish

begin "boundaries finds the standard library, native modules included, on a Python with no stdlib_module_names"
mkdir -p "$REPO/core" "$REPO/.shim"
real=$(command -v python3)
cat > "$REPO/.shim/python3" <<SH
#!/bin/sh
# python3 as Python 3.9 sees it: no sys.stdlib_module_names
if [ "\$1" = -I ] && [ "\$2" = -c ]; then
  exec "$real" -I -c 'import sys; sys.__dict__.pop("stdlib_module_names", None); exec(sys.argv[1])' "\$3"
fi
exec "$real" "\$@"
SH
chmod +x "$REPO/.shim/python3"
printf 'import json\nimport _sqlite3\nfrom urllib import error\n' > "$REPO/core/native.py"
PATH="$REPO/.shim:$PATH" run_lint boundaries
expect_exit 0 \
  && expect_has "python${TAB}core/native.py${TAB}json${TAB}std" \
  && expect_has "python${TAB}core/native.py${TAB}_sqlite3${TAB}std" \
  && expect_has "python${TAB}core/native.py${TAB}urllib.error${TAB}std" && ok
finish

begin "doctor: a standard submodule imported by \"from a import b\" is named in the core, and a debt item on it or on its package covers it"
mkdir -p "$REPO/core"
printf 'from urllib import error\n' > "$REPO/core/fetch.py"
fake_doctor adopt
write_record "agreed: []
layers:
  - \"core core\"
infrastructure:
  - \"urllib.error\""
run_doctor
r1=0; expect_exit 0 && expect_has "doctor: core/fetch.py imports urllib.error, infrastructure, in the core" && r1=1
write_record "agreed: []
layers:
  - \"core core\"
infrastructure:
  - \"urllib\"
boundary_debt:
  - \"core/fetch.py urllib\""
run_doctor
r2=0; expect_exit 0 && expect_not "the layer map was agreed without it" && r2=1
# "from urllib import error" is the import of urllib.error only, as
# "import urllib.error" is: its debt item leaves no warning on urllib
write_record "agreed: []
layers:
  - \"core core\"
infrastructure:
  - \"urllib\"
boundary_debt:
  - \"core/fetch.py urllib.error\""
run_doctor
(( r1 && r2 )) && expect_exit 0 && expect_not "the layer map was agreed without it" && ok
finish
fi

if [[ -n "$FX_EXPOSURE_COMPACT" ]]; then
begin "error-exposure reports an error's text right after the ( or = of a response"
mkdir -p "$REPO/api"
printf '%b' "$FX_EXPOSURE_COMPACT" > "$REPO/api/compact$FX_EXT"
run_lint error-exposure --tsv
expect_exit 0 \
  && { [[ "$(cut -f1,2 <<<"$OUT")" == "api/compact$FX_EXT${TAB}2"$'\n'"api/compact$FX_EXT${TAB}3"$'\n'"api/compact$FX_EXT${TAB}4"$'\n'"api/compact$FX_EXT${TAB}5" ]] \
    || bad "want the hits on lines 2 to 5 only, got: $OUT"; } && ok
finish
fi

# fx_write_slice [with-driver] — a vertical-slice package: a domain file, a
# store file and a handler file; the domain file also imports the driver with
# an argument
fx_write_slice() {
  local f
  for f in "$FX_SLICE_CORE" "$FX_SLICE_STORE" "$FX_SLICE_EDGE"; do mkdir -p "$REPO/${f%/*}"; done
  if [[ -n "${1:-}" ]]; then printf '%b' "$FX_SLICE_CORE_DRIVER_TEXT" > "$REPO/$FX_SLICE_CORE"
  else printf '%b' "$FX_SLICE_CORE_TEXT" > "$REPO/$FX_SLICE_CORE"; fi
  printf '%b' "$FX_SLICE_STORE_TEXT" > "$REPO/$FX_SLICE_STORE"
  printf '%b' "$FX_SLICE_EDGE_TEXT" > "$REPO/$FX_SLICE_EDGE"
}

if [[ -n "$FX_SLICE_CORE" ]]; then
begin "boundaries names each file of a package as its unit, and --by-file changes nothing"
fx_write_slice
run_lint boundaries --by-file
by_file="$OUT"
run_lint boundaries
expect_exit 0 \
  && expect_has "$ROW${TAB}$FX_SLICE_STORE${TAB}$FX_SLICE_INFRA${TAB}std" \
  && expect_has "$ROW${TAB}$FX_SLICE_CORE${TAB}$FX_SLICE_CORE_STD${TAB}std" \
  && expect_has "$ROW${TAB}$FX_SLICE_EDGE${TAB}$FX_SLICE_EDGE_INFRA${TAB}std" \
  && expect_not "$ROW${TAB}${FX_SLICE_CORE%/*}${TAB}" \
  && { [[ "$OUT" == "$by_file" ]] || bad "--by-file changed the rows"; } && ok
finish

begin "doctor: in a slice package, an adapter glob takes the store files out of the core, and a domain file that imports the driver is named"
fx_write_slice with-driver; fake_doctor adopt
write_record "agreed: []
layers:
  - \"core ${FX_SLICE_CORE%%/*}\"
  - \"adapter $FX_SLICE_STORE_GLOB\"
  - \"edge $FX_SLICE_EDGE_GLOB\"
infrastructure:
  - \"$FX_SLICE_INFRA\"
  - \"$FX_SLICE_EDGE_INFRA\""
run_doctor
r1=0; expect_exit 0 \
  && expect_has "doctor: $FX_SLICE_CORE imports $FX_SLICE_INFRA, infrastructure, in the core" \
  && expect_not "doctor: $FX_SLICE_STORE imports" && expect_not "doctor: $FX_SLICE_EDGE imports" \
  && { [[ -z "$FX_SLICE_PKG" ]] || expect_not "doctor: $FX_SLICE_PKG imports"; } && r1=1
fx_write_slice
run_doctor
(( r1 )) && expect_exit 0 && expect_not "the layer map was agreed without it" && ok
finish

if [[ -n "$FX_SLICE_PKG" ]]; then
begin "doctor: an adapter glob splits a package also when the adapter file imports nothing"
fx_write_slice with-driver; fake_doctor adopt
printf '%b' "${FX_SLICE_STORE_TEXT%%import*}" > "$REPO/$FX_SLICE_STORE"
write_record "agreed: []
layers:
  - \"core ${FX_SLICE_CORE%%/*}\"
  - \"adapter $FX_SLICE_STORE_GLOB\"
  - \"edge $FX_SLICE_EDGE_GLOB\"
infrastructure:
  - \"$FX_SLICE_INFRA\""
run_doctor
expect_exit 0 \
  && expect_has "doctor: $FX_SLICE_CORE imports $FX_SLICE_INFRA, infrastructure, in the core" \
  && expect_not "doctor: $FX_SLICE_PKG imports" && ok
finish
fi

begin "doctor: an infrastructure item that ends in \$ names that module only, not the modules below it"
fx_write_slice with-driver; fake_doctor adopt
write_record "agreed: []
layers:
  - \"core ${FX_SLICE_CORE%%/*}\"
infrastructure:
  - \"${FX_SLICE_INFRA%%[./]*}\$\""
run_doctor
r1=0; expect_exit 0 && r1=1
# a parent module with "$" does not cover the driver below it
[[ "$FX_SLICE_INFRA" != *[./]* ]] || expect_not "the layer map was agreed without it" || r1=0
write_record "agreed: []
layers:
  - \"core ${FX_SLICE_CORE%%/*}\"
infrastructure:
  - \"$FX_SLICE_INFRA\$\""
run_doctor
# with no adapter item, a package unit is not split into files
(( r1 )) && expect_exit 0 && expect_has "doctor: ${FX_SLICE_PKG:-$FX_SLICE_CORE} imports $FX_SLICE_INFRA, infrastructure, in the core" && ok
finish

begin "agree --record layers takes an adapter glob that matches a file, and refuses a core glob or one that matches nothing"
fx_write_slice
run_lint agree --record layers "adapter ./$FX_SLICE_STORE_GLOB"
r1=0; expect_exit 0 && expect_out "  - \"adapter $FX_SLICE_STORE_GLOB\"" && r1=1
run_lint agree --record layers "core $FX_SLICE_CORE_GLOB"
r2=0; expect_exit 2 && expect_has "a glob names adapter or edge files" && r2=1
run_lint agree --record layers "adapter $FX_SLICE_MISS_GLOB"
(( r1 && r2 )) && expect_exit 2 && expect_has "the glob matches no file under the root" && ok
finish

begin "agree --record layers refuses a glob whose only file is tracked but deleted"
fx_write_slice
git -C "$REPO" init -q 2>/dev/null; git -C "$REPO" add -A >/dev/null 2>&1
rm -f "$REPO/$FX_SLICE_STORE"
run_lint agree --record layers "adapter $FX_SLICE_STORE_GLOB"
expect_exit 2 && expect_has "the glob matches no file under the root" && ok
finish
fi

begin "boundaries --by-file belongs to boundaries only"
fx_write_imports
run_lint file-length --by-file
expect_exit 2 && expect_has "only boundaries takes --by-file" && ok
finish

begin "boundaries with a subcommand option of another subcommand is a usage error"
fx_write_imports
run_lint boundaries --over-limit
expect_exit 2 && expect_has "only package-size takes --over-limit" && ok
finish

begin "error-exposure reports an error's text in a response, and not a log line or a generic message"
fx_write_exposure
run_lint error-exposure --tsv
if [[ "$ROW" == python ]] && ! command -v python3 >/dev/null 2>&1; then
  expect_exit 2 && expect_has "python3 is not on PATH" && expect_has "error-exposure: not measured: python" && ok
else
  expect_exit 0 \
    && { [[ "$OUT" == "$FX_EXPOSURE_FILE${TAB}$FX_EXPOSURE_AT${TAB}error text crosses a trust boundary: $FX_EXPOSURE_TEXT" ]] \
      || bad "want only the response line's hit, got: $OUT"; } && ok
fi
finish

if [[ "$ROW" == python ]] && command -v python3 >/dev/null 2>&1; then
begin "error-exposure reads a house response helper by its named status"
mkdir -p "$REPO/api"
cat > "$REPO/api/lookup.py" <<'PY'
from http import HTTPStatus

from rest_framework import status


def lookup(svc, write_json, note):
    try:
        return svc.get()
    except KeyError as err:
        return write_json(HTTPStatus.SERVICE_UNAVAILABLE, {"error": str(err)})
    except ValueError as err:
        return write_json(status.HTTP_400_BAD_REQUEST, {"error": repr(err)})
    except OSError as err:
        note("lookup", str(err))
        return write_json(HTTPStatus.SERVICE_UNAVAILABLE, {"error": "store unavailable"})
PY
run_lint error-exposure --tsv
expect_exit 0 \
  && { [[ "$OUT" == "api/lookup.py${TAB}10${TAB}"*$'\n'"api/lookup.py${TAB}12${TAB}"* && "$OUT" != *$'\n'*$'\n'* ]] \
    || bad "want the two named-status responses only, got: $OUT"; } && ok
finish
fi

begin "agree --record prints a checked item of a layer-map key"
fx_write_imports
run_lint agree --record layers "core core/"
expect_exit 0 && expect_out '  - "core core"' && ok
finish

begin "agree --record refuses a role, a path or a policy it does not know"
fx_write_imports
run_lint agree --record layers "domain core"
r1=0; expect_exit 2 && expect_has "the role is core, adapter or edge" && r1=1
run_lint agree --record layers "core nowhere"
r2=0; expect_exit 2 && expect_has "no such path under the root: nowhere" && r2=1
run_lint agree --record error_convention "$ROW policy sometimes"
(( r1 && r2 )) && expect_exit 2 && expect_has "the policy is fail, retry or degrade" && ok
finish

begin "agree --record writes a path as the import map writes it"
fx_write_imports
run_lint agree --record layers "core ./core/"
r1=0; expect_exit 0 && expect_out '  - "core core"' && r1=1
run_lint agree --record boundary_debt "./$FX_IMPORT_FILE $FX_IMPORT_INFRA"
(( r1 )) && expect_exit 0 && expect_out "  - \"$FX_IMPORT_FILE $FX_IMPORT_INFRA\"" && ok
finish

begin "agree --record takes a declined derived rule, and refuses one without off or org and a reason"
fx_write_imports
run_lint agree --record boundary_rules "depguard core-no-infrastructure = off | bans are reviewed"
r1=0; expect_exit 0 && expect_out '  - "depguard core-no-infrastructure = off | bans are reviewed"' && r1=1
run_lint agree --record boundary_rules "depguard = 7"
(( r1 )) && expect_exit 2 && expect_has "<rule> = <off|org> | <reason>" && ok
finish

begin "agree --record names the language of a convention item, and refuses an item without one"
fx_write_imports
run_lint agree --record error_convention "$ROW policy fail"
r1=0; expect_exit 0 && expect_out "  - \"$ROW policy fail\"" && r1=1
run_lint agree --record error_convention "policy fail"
(( r1 )) && expect_exit 2 && expect_has "<language> <part> <value>" && ok
finish

begin "agree --record takes no other agree option"
fx_write_imports
run_lint agree --record infrastructure "$FX_IMPORT_INFRA" --fingerprint
expect_exit 2 && expect_has "agree --record takes no other agree option" && ok
finish

begin "error-exposure leaves out test files"
if [[ "$ROW" == python ]] && ! command -v python3 >/dev/null 2>&1; then
  skip "python3 is not on PATH"
else
  fx_write_exposure
  fx_write_exposure "$(fx_test_file api 1)"
  run_lint error-exposure --tsv
  expect_exit 0 \
    && { [[ "$OUT" == "$FX_EXPOSURE_FILE${TAB}$FX_EXPOSURE_AT${TAB}"* && "$OUT" != *$'\n'* ]] \
      || bad "want only the source file's hit, got: $OUT"; } && ok
fi
finish

if [[ "$ROW" == typescript || "$ROW" == javascript ]]; then
begin "error-exposure reports an error's message kept for a view, and not a throw or a log line"
mkdir -p "$REPO/views"
cat > "$REPO/views/save.ts" <<'TS'
export function onFail(err: unknown, set: (m: string) => void): void {
  set(err instanceof Error ? err.message : 'save failed')
  const shown = reason ?? err.message
  throw new Error(`save: ${err instanceof Error ? err.message : err}`)
  console.error(err instanceof Error ? err.message : err)
  const known = err?.message
}
TS
run_lint error-exposure --tsv
expect_exit 0 \
  && { [[ "$(cut -f1,2 <<<"$OUT")" == "views/save.ts${TAB}2"$'\n'"views/save.ts${TAB}3" ]] \
    || bad "want the hits on lines 2 and 3 only, got: $OUT"; } && ok
finish
fi

begin "--tsv writes path, line 0 and message as rows, and the threshold to stderr"
write_src "src/over$FX_EXT" $((MAX_LINES + 1))
run_lint file-length --tsv
expect_exit 0 \
  && { [[ "$OUT" == "src/over$FX_EXT${TAB}0${TAB}$((MAX_LINES + 1)) code lines (limit $MAX_LINES, profile default)" ]] || bad "stdout is not the one row"; } \
  && [[ "$OUT" == "src/over$FX_EXT${TAB}0${TAB}"* ]] \
  && { [[ "$ERR" == "threshold: "* ]] || bad "threshold line not on stderr"; } && [[ "$ERR" == "threshold: "* ]] && ok
finish

begin "--files measures only the files it names"
write_src "src/named$FX_EXT" $((MAX_LINES + 1)); write_src "src/other$FX_EXT" $((MAX_LINES + 1))
printf 'src/named%s (not bundled: %s lines)\n' "$FX_EXT" $((MAX_LINES + 1)) > "$REPO/files.txt"
run_lint file-length --files files.txt
expect_exit 0 && expect_has "src/named$FX_EXT:" && expect_not "src/other$FX_EXT:" && ok
finish

begin "in a git repository an ignored file is not measured"
write_src "src/kept$FX_EXT" $((MAX_LINES + 1)); write_src "build/out$FX_EXT" $((MAX_LINES + 1))
printf 'build/\n' > "$REPO/.gitignore"
(cd "$REPO" && git init -q)
run_lint file-length
expect_exit 0 && expect_has "src/kept$FX_EXT:" && expect_not "build/out$FX_EXT:" && ok
finish

begin "in a git repository a tracked file under build/ is measured"
write_src "build/kept$FX_EXT" $((MAX_LINES + 1))
(cd "$REPO" && git init -q && git add -A)
run_lint file-length
expect_exit 0 && expect_has "build/kept$FX_EXT:" && ok
finish

begin "a path that starts with a dash is measured, never read as an option"
fill_dir "-pkg" "$MAX_FILES"; write_src "-src/over$FX_EXT" $((MAX_LINES + 1))
run_lint package-size; first="$OUT"
run_lint file-length
expect_exit 0 && { [[ "$first" == *"-pkg: $MAX_FILES source files"* ]] || bad "the dash-named directory was not counted"; } \
  && [[ "$first" == *"-pkg: $MAX_FILES source files"* ]] && expect_has "-src/over$FX_EXT: $((MAX_LINES + 1)) code lines" && ok
finish

begin "in a git repository an ignored source file is not counted in its directory"
fill_dir pkg "$MAX_FILES"
printf 'pkg/*\n!pkg/m1%s\n' "$FX_EXT" > "$REPO/.gitignore"
(cd "$REPO" && git init -q)
run_lint package-size
expect_exit 0 && expect_no_finding && ok
finish

begin "--files picks the directories, and each is counted in full"
fill_dir pkg "$MAX_FILES"
printf 'pkg/m1%s\n' "$FX_EXT" > "$REPO/files.txt"
run_lint package-size --files files.txt
expect_exit 0 && expect_has "pkg: $MAX_FILES source files (limit $MAX_FILES, profile default)" && ok
finish

begin "two runs print the same output"
write_src "src/over$FX_EXT" $((MAX_LINES + 1)); fill_dir pkg "$MAX_FILES"
run_lint package-size; first="$OUT"
run_lint package-size
expect_exit 0 && { [[ "$OUT" == "$first" ]] || bad "the second run printed something else"; } && [[ "$OUT" == "$first" ]] && ok
finish

begin "a tree without a source file is measured clean"
printf 'notes\n' > "$REPO/README.md"
run_lint file-length
expect_exit 0 && expect_has "no source file in scope" && ok
finish

begin "a code file of a language with no row of its own is never measured"
mkdir -p "$REPO/db"
for (( i = 0; i <= MAX_FILES; i++ )); do printf -- '-- migration\nSELECT %s;\n' "$i" > "$REPO/db/m$i.sql"; done
for (( i = 0; i <= MAX_LINES; i++ )); do printf 'SELECT %s;\n' "$i"; done > "$REPO/db/big.sql"
run_lint file-length; fl="$OUT"
run_lint package-size
expect_exit 0 && expect_has "no source file in scope" \
  && { [[ "$fl" == *"no source file in scope"* ]] || bad "file-length measured an .sql file: $fl"; } && ok
finish

# --- doctor ---
fake_doctor_row
SETUP_DIR="$(dirname "$LINT")/../setup"

begin "doctor: a repository that adopts the recommended config runs every rule"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
run_doctor
expect_exit 0 && expect_has "$FAKE_LINTER $FAKE_RULE: $FAKE_RUNS;" && expect_not ": missing;" \
  && expect_not ": limit " && expect_not "cannot verify" \
  && { [[ -z "$FAKE_WARN" ]] || expect_has "$FAKE_WARN"; } && ok
finish

begin "doctor: a config that loads and sets no rule lists every recommended rule as missing"
if [[ -z "$FAKE_NORULES" ]]; then skip "the linter has no config without rules to report"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor norules
  run_doctor
  expect_exit 0 && expect_has "$FAKE_LINTER $FAKE_RULE: missing;" && expect_not "cannot verify" && expect_not ": runs;" && ok
  finish
fi

for fmt in toml json; do
  begin "doctor: a rule named in a $fmt config is named"
  case " $FAKE_FORMATS " in
    *" $fmt "*)
      write_src "src/a$FX_EXT" 1; fake_doctor "$fmt"
      run_doctor
      expect_exit 0 && expect_has "$FAKE_LINTER $FAKE_NAMED_RULE: named;" \
        && expect_has "$FAKE_LINTER revive early-return: missing;" && ok ;;
    *) skip "the language's linter has no $fmt config" ;;
  esac
  finish
done

begin "doctor: a rule set with options that are not one limit is options differ, never runs"
if [[ -z "$FAKE_OPTIONS" ]]; then skip "the linter reports no such options"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor optsdiffer
  run_doctor
  expect_exit 0 && expect_has "$FAKE_OPTIONS" && ok
  finish
fi

begin "doctor: the config is resolved for a source file, not a tool's config at the root"
if [[ -z "$FAKE_NORULES" ]]; then skip "the linter resolves one config for the repository"; finish
else
  write_src "tool.config$FX_EXT" 1; write_src "src/a$FX_EXT" 1; fake_doctor adopt
  run_doctor
  expect_exit 0 && expect_has "the config resolved for src/a$FX_EXT" && ok
  finish
fi

begin "doctor: a linter installed only in a project below the root names that project"
if [[ -z "$FAKE_NORULES" ]]; then skip "the linter is not installed per project"; finish
else
  write_src "web/src/a$FX_EXT" 1; fake_doctor adopt
  mkdir -p "$REPO/web" && mv "$REPO/node_modules" "$REPO/web/node_modules"
  run_doctor
  expect_exit 0 && expect_has "but in a project below: web; run the doctor with --root on that project" && ok
  finish
fi

begin "doctor: a source file the linter ignores cannot verify"
if [[ -z "$FAKE_IGNORED" ]]; then skip "the linter resolves its settings for any file"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor ignored
  run_doctor
  expect_exit 0 && expect_has "$FAKE_IGNORED" && expect_not ": runs;" && ok
  finish
fi

begin "doctor: a recommended rule the repository does not run is missing"
write_src "src/a$FX_EXT" 1; fake_doctor missing
run_doctor
expect_exit 0 && expect_has "$FAKE_LINTER $FAKE_RULE: missing;" && ok
finish

begin "doctor: a row shows the recommended setting beside the repository's own"
write_src "src/a$FX_EXT" 1; fake_doctor relaxed
run_doctor
expect_exit 0 && expect_has "$FAKE_RELAXED" && ok
finish

begin "doctor: a limit the repository sets lower than the recommended one is stricter"
if [[ -z "$FAKE_TIGHTENED" ]]; then skip "the linter reports no setting to compare"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor tightened
  run_doctor
  expect_exit 0 && expect_has "$FAKE_TIGHTENED" && ok
  finish
fi

begin "doctor: a linter the recommended config accepts in place of another runs for it"
if [[ -z "$FAKE_ALTERNATIVE" ]]; then skip "the recommended config names no alternative"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor alternative
  run_doctor
  expect_exit 0 && expect_has "$FAKE_ALTERNATIVE" && ok
  finish
fi

begin "doctor: a rule named only inside a comment of the repository's config is missing"
if [[ -z "$FAKE_NAMED_RULE" ]]; then skip "the linter reports every rule itself"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor commented
  run_doctor
  expect_exit 0 && expect_has "$FAKE_LINTER $FAKE_NAMED_RULE: missing;" && ok
  finish
fi

begin "doctor: a rule kept at the agreed value is agreed"
if [[ -z "$FAKE_RELAXED" ]]; then skip "the linter reports no setting to compare"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor relaxed
  run_doctor --tsv
  cur=$(doctor_field "$FAKE_RULE" 6)
  write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "$cur" "the team keeps it | for now")"
  run_doctor
  expect_exit 0 && expect_has "$FAKE_RULE: agreed;" && expect_not "$FAKE_RULE: limit looser" && ok
  finish
fi

begin "doctor: an agreed rule whose value changed shows both values"
if [[ -z "$FAKE_RELAXED" || -n "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports no setting to compare"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor relaxed
  write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "99" "the team keeps it")"
  run_doctor
  expect_exit 0 && expect_has "$FAKE_RULE: limit looser;" && expect_has "; agreed: 99" && expect_not "$FAKE_RULE: agreed;" && ok
  finish
fi

begin "doctor: a missing rule agreed off is agreed"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "off" "the team does not use it")"
run_doctor
expect_exit 0 && expect_has "$FAKE_RULE: agreed;" && expect_not "$FAKE_RULE: missing" && ok
finish

begin "doctor: a missing rule agreed at a value keeps its state and shows the value"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "7" "the team keeps it")"
run_doctor
expect_exit 0 && expect_has "$FAKE_RULE: missing;" && expect_has "; agreed: 7" && ok
finish

begin "doctor: an infrastructure import in a core path that the layer map was agreed without is named"
fx_write_imports; fake_doctor adopt
write_record "agreed: []
layers:
  - \"core core\"
infrastructure:
  - \"${FX_IMPORT_INFRA%%[./]*}\""
run_doctor
expect_exit 0 && { printf '%s\n' "$ERR" | grep -qxF "doctor: $FX_IMPORT_UNIT imports $FX_IMPORT_INFRA, infrastructure, in the core (R13 I2); the layer map was agreed without it" \
  || bad "no layer line on stderr"; } && ok
finish

begin "doctor: a core path and a boundary-debt unit written with ./ or a trailing / match the import map"
fx_write_imports; fake_doctor adopt
write_record "agreed: []
layers:
  - \"core ./core/\"
infrastructure:
  - \"${FX_IMPORT_INFRA%%[./]*}\"
boundary_debt:
  - \"./$FX_IMPORT_UNIT $FX_IMPORT_INFRA\""
run_doctor
r1=0; expect_exit 0 && expect_not "the layer map was agreed without it" && r1=1
write_record "agreed: []
layers:
  - \"core ./core/\"
infrastructure:
  - \"${FX_IMPORT_INFRA%%[./]*}\""
run_doctor
(( r1 )) && expect_exit 0 && expect_has "doctor: $FX_IMPORT_UNIT imports $FX_IMPORT_INFRA, infrastructure, in the core" && ok
finish

begin "doctor: an infrastructure import that the record tracks as boundary debt, or outside the core, is not named"
fx_write_imports; fake_doctor adopt
write_record "agreed: []
layers:
  - \"core core\"
  - \"core elsewhere\"
infrastructure:
  - \"${FX_IMPORT_INFRA%%[./]*}\"
boundary_debt:
  - \"$FX_IMPORT_UNIT $FX_IMPORT_INFRA\""
run_doctor
expect_exit 0 && expect_not "the layer map was agreed without it" && ok
finish

begin "doctor: a local module that the record lists as infrastructure is named in the core"
fx_write_imports; fake_doctor adopt
write_record "agreed: []
layers:
  - \"core core\"
infrastructure:
  - \"$FX_IMPORT_LOCAL\""
run_doctor
expect_exit 0 && expect_has "doctor: $FX_IMPORT_UNIT imports $FX_IMPORT_LOCAL, infrastructure, in the core" && ok
finish

begin "doctor: a failure policy other than fail, retry or degrade is named"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
write_record "agreed: []
error_convention:
  - \"$ROW policy sometimes\""
run_doctor
expect_exit 0 && expect_has "doctor: .ldd-lint.yaml: error_convention policy must be fail, retry or degrade, got: sometimes" && ok
finish

begin "doctor --brief counts an infrastructure import in the core as a difference"
fx_write_imports; fake_doctor adopt
write_record "agreed:
$(names_linter)
layers:
  - \"core core\"
infrastructure:
  - \"${FX_IMPORT_INFRA%%[./]*}\""
git -C "$REPO" init -q 2>/dev/null; git -C "$REPO" add -A >/dev/null 2>&1
run_brief
expect_exit 0 && expect_has "⚙️ Lint setup (.): 1 rule differs from what the team agreed" && ok
finish

begin "doctor: a missing rule agreed at no setting (-) is not agreed"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "-" "the team kept the rule with no setting")"
run_doctor
expect_exit 0 && expect_has "$FAKE_RULE: missing;" && expect_has "; agreed: -" && expect_not "$FAKE_RULE: agreed;" && ok
finish

begin "doctor: a rule that runs and is agreed off keeps its state and shows off"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "off" "the team does not use it")"
run_doctor
expect_exit 0 && expect_has "$FAKE_RULE: $FAKE_RUNS;" && expect_has "; agreed: off" && expect_not "$FAKE_RULE: agreed;" && ok
finish

begin "doctor: a rule with no setting in its row is agreed at any value but off"
if [[ -z "$FAKE_BARE_RULE" ]]; then skip "the linter has no rule without a setting"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor adopt
  write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_BARE_RULE" "an agreed value" "the team keeps it")"
  run_doctor
  expect_exit 0 && expect_has "$FAKE_BARE_RULE: agreed;" && ok
  finish
fi

begin "doctor: a rule whose recommended side is a place to read still compares the value"
if [[ -z "$FAKE_SEE_RULE" ]]; then skip "the linter has no such rule"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor adopt
  write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_SEE_RULE" "an agreed value" "the team keeps it")"
  run_doctor
  expect_exit 0 && expect_has "$FAKE_SEE_RULE: runs;" && expect_has "; agreed: an agreed value" && expect_not "$FAKE_SEE_RULE: agreed;" && ok
  finish
fi

begin "doctor: a rule the org owns is agreed at any value"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "org" "the company plan owns this value")"
run_doctor
expect_exit 0 && expect_has "$FAKE_RULE: agreed;" && ok
finish

begin "doctor: a rule the org owns stays agreed when the repository sets another value"
if [[ -z "$FAKE_RELAXED" ]]; then skip "the linter reports no setting to compare"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor relaxed
  write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "org" "the company plan owns this value")"
  run_doctor
  expect_exit 0 && expect_has "$FAKE_RULE: agreed;" && ok
  finish
fi

begin "doctor: a rule agreed by name is agreed whatever its value, when the linter reports no value"
if [[ -z "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports a value for each rule"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor relaxed
  write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "an old value" "the team keeps it")"
  run_doctor
  expect_exit 0 && expect_has "$FAKE_RULE: agreed;" && expect_not "agreed: an old value" && ok
  finish
fi

begin "doctor: an item of another linter agrees no row"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed:
$(record_item "other-linter" "$FAKE_RULE" "off" "the team does not use it")"
run_doctor
expect_exit 0 && expect_has "$FAKE_RULE: missing;" && expect_not ": agreed;" && ok
finish

begin "doctor: an empty agreed list agrees no row"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed: []"
run_doctor
expect_exit 0 && expect_has "$FAKE_RULE: missing;" && expect_not ": agreed;" && ok
finish

begin "doctor: a row that cannot verify is never agreed"
if [[ -z "$FAKE_BIN" ]]; then skip "the doctor runs no linter for this language"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor reject
  write_record "agreed:
$(record_item "$FAKE_LINTER" "-" "org" "the team keeps it")"
  run_doctor
  expect_exit 0 && expect_has "cannot verify" && expect_not ": agreed;" && ok
  finish
fi

begin "doctor: file_max_lines still reads beside an agreed list"
write_record "file_max_lines: 100
agreed:
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "org" "the company plan owns this value")"
write_src "src/a$FX_EXT" 101
run_lint file-length
expect_exit 0 && expect_has "src/a$FX_EXT: 101 code lines (limit 100, .ldd-lint.yaml)" && ok
finish

begin "agree prints the record line with the doctor's current value"
write_src "src/a$FX_EXT" 1; fake_doctor relaxed
run_doctor --tsv
cur=$(doctor_field "$FAKE_RULE" 6)
run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision current --reason "the team keeps it"
expect_exit 0 && expect_out "$(record_item "$FAKE_LINTER" "$FAKE_RULE" "$cur" "the team keeps it")" && ok
finish

begin "agree off and org print the decision as the value"
write_src "src/a$FX_EXT" 1; fake_doctor relaxed
run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision off --reason "the team does not use it"
off_ok=0; expect_exit 0 && expect_out "$(record_item "$FAKE_LINTER" "$FAKE_RULE" off "the team does not use it")" && off_ok=1
run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision org --reason "the company plan owns it"
(( off_ok )) && expect_exit 0 && expect_out "$(record_item "$FAKE_LINTER" "$FAKE_RULE" org "the company plan owns it")" && ok
finish

begin "a record line with : # | quote and backslash reads back unchanged"
write_src "src/a$FX_EXT" 1; fake_doctor relaxed
run_doctor --tsv
cur=$(doctor_field "$FAKE_RULE" 6)
run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision current --reason 'a: b # c | "d" \e'
write_record "agreed:
$OUT"
want="$FAKE_LINTER $FAKE_RULE = $cur | "'a: b # c / "d" \e'
got=$(record_read record_items agreed); val=$(record_read record_agreed "$FAKE_LINTER" "$FAKE_RULE")
expect_exit 0 && { [[ "$got" == "$want" ]] || bad "read back: $got"; } \
  && { [[ "$val" == "$cur" ]] || bad "value read back: $val"; } && ok
finish

begin "agree writes a line the doctor accepts: the row turns agreed"
if [[ -z "$FAKE_RELAXED" ]]; then skip "the linter reports no setting to compare"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor relaxed
  run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision current --reason 'a: b # c | "d" \e'
  write_record "agreed:
$OUT"
  run_doctor
  expect_exit 0 && expect_has "$FAKE_RULE: agreed;" && ok
  finish
fi

begin "agree: a rule that runs and is kept as it is turns the row agreed"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision current --reason "the team keeps it"
write_record "agreed:
$OUT"
run_doctor
expect_exit 0 && expect_has "$FAKE_RULE: agreed;" && ok
finish

begin "agree: current on a rule that does not run is exit 2 and says to use off"
write_src "src/a$FX_EXT" 1; fake_doctor missing
run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision current --reason "the team keeps it"
expect_exit 2 && expect_has "does not run" && expect_has "--decision off" && { [[ -z "$OUT" ]] || bad "stdout is not empty"; } && ok
finish

begin "agree: off on a rule that does not run turns the row agreed"
write_src "src/a$FX_EXT" 1; fake_doctor missing
run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision off --reason "the team does not use it"
write_record "agreed:
$OUT"
run_doctor
expect_exit 0 && expect_has "$FAKE_RULE: agreed;" && ok
finish

begin "agree --fingerprint notes a linter with no compared config file and exits 0"
if [[ -z "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports its settings, so it has no fingerprint"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor adopt
  rm -f "$REPO/$FAKE_CONFIG"
  run_agree --fingerprint
  expect_exit 0 && { [[ -z "$OUT" ]] || bad "stdout is not empty"; } && expect_has "no config file of $FAKE_LINTER was compared" && ok
  finish
fi

begin "agree --linters prints the linter of the run as one item"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
run_agree --linters
expect_exit 0 && expect_out "  - \"$FAKE_LINTER\"" && ok
finish

begin "agree --linters prints the line although the repository drifts from the recommended config"
write_src "src/a$FX_EXT" 1; fake_doctor missing
run_agree --linters
expect_exit 0 && expect_out "  - \"$FAKE_LINTER\"" && ok
finish

begin "agree --linters skips a linter that cannot verify, with a note, and exits 0"
if [[ -z "$FAKE_BIN" ]]; then skip "the doctor runs no linter for this language"; finish
else
  write_src "src/a$FX_EXT" 1
  run_agree --linters
  expect_exit 0 && { [[ -z "$OUT" ]] || bad "stdout is not empty"; } && expect_has "agree: no linter of this run could be checked, so there is no linters line" \
    && expect_has "$FAKE_LINTER" && ok
  finish
fi

begin "agree --linters never edits a file"
write_src "src/a$FX_EXT" 1; fake_doctor missing
before=$(tree_sum)
run_agree --linters
expect_exit 0 && { [[ "$(tree_sum)" == "$before" ]] || bad "the tree changed"; } && ok
finish

begin "agree --linters does not combine with the other agree options (exit 2)"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
: > "$REPO/x.cfg"
r1=1
run_agree --linters --fingerprint; expect_exit 2 && expect_has "agree takes one of" && { [[ -z "$OUT" ]] || bad "stdout is not empty"; } || r1=0
run_agree --linters --lint-config "$FAKE_LINTER" x.cfg; expect_exit 2 && expect_has "agree takes one of" || r1=0
run_agree --linters --rule "$FAKE_RULE"; expect_exit 2 && expect_has "agree takes one of" || r1=0
run_agree --linters --linter "$FAKE_LINTER"; expect_exit 2 && expect_has "agree takes one of" || r1=0
run_agree --linters --decision off --reason why; expect_exit 2 && expect_has "agree takes one of" || r1=0
(( r1 )) && ok
finish

begin "doctor --linters is a usage error (exit 2)"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
run_doctor --linters
expect_exit 2 && expect_has "only agree takes: --linters" && ok
finish

begin "the linters record key is read back by record_linters"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
run_agree --linters
write_record "agreed: []
linters:
$OUT"
got=$(record_read record_linters)
[[ "$got" == "$FAKE_LINTER" ]] && ok || bad "read: $got"
finish

begin "record_linters reads the linters key with the items of the other keys, once each"
write_record "agreed:
  - \"b-linter r = 1 | why\"
lint_fingerprint:
  - \"a-linter x.cfg 0000\"
linters:
  - \"c-linter\"
  - \"a-linter\"
  - \"b-linter\""
got=$(record_read record_linters | tr '\n' ' ')
[[ "$got" == "a-linter b-linter c-linter " ]] && ok || bad "read: $got"
finish

begin "agree for a rule with no row is a usage error (exit 2)"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
run_agree --linter "$FAKE_LINTER" --rule no-such-rule --decision off --reason "typo"
expect_exit 2 && expect_has "no doctor row for $FAKE_LINTER no-such-rule" && { [[ -z "$OUT" ]] || bad "stdout is not empty"; } && ok
finish

begin "agree with an unknown decision, an empty reason or a missing option is a usage error (exit 2)"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision maybe --reason "why"
r1=0 r2=0
expect_exit 2 && expect_has "decision" && expect_has "maybe" && r1=1
run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision off --reason ""
expect_exit 2 && expect_has "reason" && r2=1
run_agree --linter "$FAKE_LINTER" --decision off --reason "why"
(( r1 && r2 )) && expect_exit 2 && expect_has "--rule" && ok
finish

begin "agree for a linter that cannot verify is exit 2 and names the cause"
if [[ -z "$FAKE_BIN" ]]; then skip "the doctor runs no linter for this language"; finish
else
  write_src "src/a$FX_EXT" 1
  run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision off --reason "why"
  expect_exit 2 && expect_has "cannot verify: $FAKE_BIN is not " && { [[ -z "$OUT" ]] || bad "stdout is not empty"; } && ok
  finish
fi

begin "agree replaces every | of a reason, so the value stays the first part"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision off --reason "a | | b | c"
expect_exit 0 && expect_out "  - \"$FAKE_LINTER $FAKE_RULE = off | a / / b / c\"" && ok
finish

begin "agree --fingerprint prints one hash per compared config"
if [[ -z "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports its settings, so it has no fingerprint"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor adopt
  run_agree --fingerprint
  expect_exit 0 && expect_out "  - \"$FAKE_LINTER $FAKE_CONFIG $(git hash-object "$REPO/$FAKE_CONFIG")\"" && ok
  finish
fi

begin "agree --fingerprint falls back to the checksum when git cannot hash"
if [[ -z "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports its settings, so it has no fingerprint"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor adopt
  mkdir -p "$REPO/.bin"; printf '#!/bin/sh\nexit 1\n' > "$REPO/.bin/git"; chmod +x "$REPO/.bin/git"
  run_agree --fingerprint
  sum=$(cksum < "$REPO/$FAKE_CONFIG" | cut -d' ' -f1)
  expect_exit 0 && expect_out "  - \"$FAKE_LINTER $FAKE_CONFIG $sum\"" && ok
  finish
fi

begin "agree --fingerprint for a linter that cannot verify is exit 2"
if [[ -z "$FAKE_BIN" ]]; then skip "the doctor runs no linter for this language"; finish
else
  write_src "src/a$FX_EXT" 1
  run_agree --fingerprint
  expect_exit 2 && expect_has "cannot verify: $FAKE_BIN is not " && ok
  finish
fi

begin "doctor --config compares that file"
write_src "src/a$FX_EXT" 1; fake_doctor missing; fake_doctor_strict strict-cfg
run_doctor
r1=0; expect_exit 0 && expect_has "$FAKE_LINTER $FAKE_RULE: missing;" && r1=1
run_doctor --config strict-cfg
(( r1 )) && expect_exit 0 && expect_has "$FAKE_LINTER $FAKE_RULE: $FAKE_RUNS;" && expect_not ": missing;" \
  && expect_has "the chosen config strict-cfg" && ok
finish

begin "doctor: a lint_config item makes the doctor compare that file"
write_src "src/a$FX_EXT" 1; fake_doctor missing; fake_doctor_strict strict-cfg
write_record "lint_config:
  - \"$FAKE_LINTER strict-cfg\""
run_doctor
expect_exit 0 && expect_has "$FAKE_LINTER $FAKE_RULE: $FAKE_RUNS;" && expect_not ": missing;" \
  && expect_has "the chosen config strict-cfg" && ok
finish

begin "doctor: a lint_config item of a linter the run does not report is ignored"
write_src "src/a$FX_EXT" 1; fake_doctor missing; fake_doctor_strict strict-cfg
write_record "lint_config:
  - \"other-linter strict-cfg\""
run_doctor
expect_exit 0 && expect_has "$FAKE_LINTER $FAKE_RULE: missing;" && expect_not "strict-cfg" && ok
finish

begin "doctor --config overrides a lint_config item"
write_src "src/a$FX_EXT" 1; fake_doctor missing; fake_doctor_strict strict-cfg; : > "$REPO/weak-cfg"
write_record "lint_config:
  - \"$FAKE_LINTER strict-cfg\""
run_doctor --config weak-cfg
expect_exit 0 && expect_has "$FAKE_LINTER $FAKE_RULE: missing;" && expect_has "the chosen config weak-cfg" && ok
finish

begin "doctor: a lint_config item whose path is not a file cannot verify"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
write_record "lint_config:
  - \"$FAKE_LINTER no-such.cfg\""
run_doctor
expect_exit 0 && expect_has "$FAKE_LINTER -: cannot verify: the agreed config no-such.cfg does not exist" && expect_not ": runs;" && ok
finish

begin "doctor: the linter's own config check reads the chosen file"
if [[ -z "$FAKE_CONFIG_CHECK" ]]; then skip "the linter has no config check of its own"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor invalid; fake_doctor_strict strict-cfg
  run_doctor --config strict-cfg
  expect_exit 0 && expect_not "cannot verify" && expect_has "$FAKE_RULE: $FAKE_RUNS;" \
    && { grep -q 'config verify -c strict-cfg' "$REPO/.bin/calls.log" || bad "the check did not get the chosen file"; } && ok
  finish
fi

begin "agree with --config works when the lint_config item names a file that is gone"
write_src "src/a$FX_EXT" 1; fake_doctor missing; fake_doctor_strict strict-cfg
write_record "agreed: []
lint_config:
  - \"$FAKE_LINTER gone-cfg\""
run_agree --config strict-cfg --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision current --reason "kept"
r1=0; expect_exit 0 && expect_has "$FAKE_LINTER $FAKE_RULE = " && r1=1
run_agree --linters --config strict-cfg
r2=0; (( r1 )) && expect_exit 0 && expect_out "  - \"$FAKE_LINTER\"" && r2=1
run_agree --fingerprint --config strict-cfg
r3=0; (( r2 )) && expect_exit 0 && r3=1
run_agree --linters
(( r3 )) && expect_exit 0 && expect_has "$FAKE_LINTER cannot be checked" && ok
finish

begin "agree reads the rows of the chosen file"
write_src "src/a$FX_EXT" 1; fake_doctor missing; fake_doctor_strict strict-cfg
run_doctor --tsv --config strict-cfg
cur=$(doctor_field "$FAKE_RULE" 6)
run_agree --config strict-cfg --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision current --reason "the team keeps it"
expect_exit 0 && expect_out "$(record_item "$FAKE_LINTER" "$FAKE_RULE" "$cur" "the team keeps it")" && ok
finish

begin "agree --fingerprint prints the chosen file and the repository's own config"
if [[ -z "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports its settings, so it has no fingerprint"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor adopt; fake_doctor_strict strict-cfg
  run_agree --fingerprint --config strict-cfg
  want="  - \"$FAKE_LINTER strict-cfg $(git hash-object "$REPO/strict-cfg")\"
  - \"$FAKE_LINTER $FAKE_CONFIG $(git hash-object "$REPO/$FAKE_CONFIG")\""
  expect_exit 0 && expect_out "$want" && ok
  finish
fi

begin "agree --fingerprint with a lint_config item prints both files too"
if [[ -z "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports its settings, so it has no fingerprint"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor adopt; fake_doctor_strict strict-cfg
  write_record "lint_config:
  - \"$FAKE_LINTER strict-cfg\""
  run_agree --fingerprint
  expect_exit 0 && expect_out "$want" && ok
  finish
fi

begin "agree --fingerprint prints one line when the chosen file is the repository's own config"
if [[ -z "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports its settings, so it has no fingerprint"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor adopt
  run_agree --fingerprint --config "$FAKE_CONFIG"
  expect_exit 0 && expect_out "  - \"$FAKE_LINTER $FAKE_CONFIG $(git hash-object "$REPO/$FAKE_CONFIG")\"" && ok
  finish
fi

begin "doctor: a config changed since the agreement is named"
if [[ -z "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports its settings, so it has no fingerprint"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor adopt
  run_agree --fingerprint
  write_record "lint_fingerprint:
$OUT"
  printf '# edited\n' >> "$REPO/$FAKE_CONFIG"
  run_doctor
  expect_exit 0 && { printf '%s\n' "$ERR" | grep -qx "doctor: $FAKE_CONFIG changed since the setup was agreed" \
    || bad "no change line on stderr"; } && ok
  finish
fi

begin "doctor: a config that is gone since the agreement is named"
if [[ -z "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports its settings, so it has no fingerprint"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor adopt
  run_agree --fingerprint
  write_record "lint_fingerprint:
$OUT"
  rm -f "$REPO/$FAKE_CONFIG"
  run_doctor
  expect_exit 0 && expect_has "doctor: $FAKE_CONFIG changed since the setup was agreed" && ok
  finish
fi

begin "doctor: an unchanged config prints no change line"
if [[ -z "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports its settings, so it has no fingerprint"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor adopt
  run_agree --fingerprint
  write_record "lint_fingerprint:
$OUT"
  run_doctor
  expect_exit 0 && expect_not "changed since" && ok
  finish
fi

begin "doctor: a fingerprint of a linter the run does not report is ignored"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
write_record "lint_fingerprint:
  - \"other-linter $FAKE_CONFIG 0000\""
run_doctor
expect_exit 0 && expect_not "changed since" && ok
finish

begin "agree --fingerprint prints no line for a linter that reports its settings"
if [[ -n "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports no setting, so its drift shows through the fingerprint"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor adopt; fake_doctor_strict strict-cfg
  run_agree --fingerprint
  r1=0; expect_exit 0 && expect_out "" && expect_not "no config file of" && r1=1
  run_agree --fingerprint --config strict-cfg
  (( r1 )) && expect_exit 0 && expect_out "" && expect_not "no config file of" && ok
  finish
fi

begin "doctor: a fingerprint item of a linter that reports its settings is ignored"
if [[ -n "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports no setting, so its drift shows through the fingerprint"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor adopt
  write_record "lint_fingerprint:
  - \"$FAKE_LINTER $FAKE_CONFIG 0000\"
agreed: []"
  printf '\n' >> "$REPO/$FAKE_CONFIG"
  run_doctor
  r1=0; expect_exit 0 && expect_not "changed since" && r1=1
  run_brief
  (( r1 )) && expect_exit 0 && expect_out "" && ok
  finish
fi

begin "doctor: a record line that matches no row is named in a warning"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
write_record "agreed:
$(record_item "$FAKE_LINTER" "no-such-rule" "off" "a typo")
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "org" "the company plan owns this value")"
run_doctor --tsv
expect_exit 0 && expect_has "doctor: .ldd-lint.yaml: no row for $FAKE_LINTER no-such-rule; the line is ignored" \
  && expect_not "no row for $FAKE_LINTER $FAKE_RULE;" \
  && { [[ "$(printf '%s\n' "$OUT" | awk -F'\t' '$4 == "agreed"' | wc -l | tr -d ' ')" == 1 ]] || bad "another row turned agreed"; } \
  && { printf '%s\n' "$ERR" | grep -q '^doctor: .ldd-lint.yaml: no row' || bad "the warning is not on stderr"; } && ok
finish

begin "doctor: a record line of a linter the run does not report is not warned about"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
write_record "agreed:
$(record_item "other-linter" "$FAKE_RULE" "off" "the team does not use it")"
run_doctor
expect_exit 0 && expect_not "no row for" && ok
finish

begin "doctor: a linter that cannot verify gets no warning for its record lines"
if [[ -z "$FAKE_BIN" ]]; then skip "the doctor runs no linter for this language"; finish
else
  write_src "src/a$FX_EXT" 1
  write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "off" "the team does not use it")"
  run_doctor
  expect_exit 0 && expect_has "cannot verify" && expect_not "no row for" && ok
  finish
fi

begin "doctor: a linter that is not installed cannot verify, never passes"
if [[ -z "$FAKE_BIN" ]]; then skip "the doctor runs no linter for this language"; finish
else
  write_src "src/a$FX_EXT" 1
  run_doctor
  expect_exit 0 && expect_has "$FAKE_LINTER -: cannot verify: $FAKE_BIN is not " && expect_not ": runs;" && ok
  finish
fi

begin "doctor: a linter output the doctor cannot read is cannot verify, never a pass"
if [[ -z "$FAKE_BIN" ]]; then skip "the doctor runs no linter for this language"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor garbled
  run_doctor
  expect_exit 0 && expect_has "$FAKE_LINTER -: cannot verify: cannot read" && expect_not ": runs;" && expect_not ": missing;" && ok
  finish
fi

begin "doctor: a linter that rejects the repository's config cannot verify"
if [[ -z "$FAKE_BIN" ]]; then skip "the doctor runs no linter for this language"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor reject
  run_doctor
  expect_exit 0 && expect_has "cannot verify: the linter rejects" && expect_not ": runs;" && ok
  finish
fi

begin "doctor: a config that fails the linter's own check cannot verify"
if [[ -z "$FAKE_CONFIG_CHECK" ]]; then skip "the linter has no config check of its own"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor invalid
  run_doctor
  expect_exit 0 && expect_has "cannot verify: the repository config fails the linter's check: jsonschema" \
    && expect_has "linters-settings" && expect_not ": missing;" && ok
  finish
fi

begin "doctor: a config check that cannot fetch the schema is not a rejection, and a note says the check did not run"
if [[ -z "$FAKE_CONFIG_CHECK" ]]; then skip "the linter has no config check of its own"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor noschema
  run_doctor
  expect_exit 0 && expect_not "cannot verify" && expect_has "$FAKE_RULE: $FAKE_RUNS;" \
    && expect_has "doctor: $ROW — $FAKE_LINTER did not check the config: Error: failed to get schema" && ok
  finish
fi

begin "doctor: --tsv rows have seven fields and the doctor lines go to stderr"
write_src "src/a$FX_EXT" 1; fake_doctor missing
run_doctor --tsv
expect_exit 0 && expect_has "doctor: " \
  && { [[ -n "$OUT" ]] && printf '%s\n' "$OUT" | awk -F'\t' 'NF != 7 { bad = 1 } END { exit bad }' \
       || bad "a row without seven fields"; } \
  && { printf '%s\n' "$OUT" | grep -q "^[a-z]*${TAB}$FAKE_LINTER${TAB}$FAKE_RULE${TAB}missing${TAB}" || bad "no TSV row for $FAKE_RULE"; } \
  && { printf '%s\n' "$ERR" | grep -q '^doctor: ' || bad "the doctor line is not on stderr"; } && ok
finish

begin "doctor: a config above the project, inside the git work tree, is named relative to the project"
if [[ -z "$FAKE_ABOVE" ]]; then skip "the linter looks for its config in the project only"; finish
else
  real=$REPO; REPO="$real/svc"; mkdir -p "$REPO"
  write_src "src/a$FX_EXT" 1; fake_doctor adopt; fake_doctor_config_above
  ( cd "$real" && git init -q . ) >/dev/null 2>&1
  up=$(cd "$real" && pwd -P)
  run_doctor
  r1=0; expect_exit 0 && expect_has "../$FAKE_CONFIG" && expect_not "$up/$FAKE_CONFIG" && expect_not "outside this repository" && r1=1
  if (( r1 )) && [[ -n "$FAKE_NO_SETTINGS" ]]; then
    run_agree --fingerprint
    expect_exit 0 && expect_out "  - \"$FAKE_LINTER ../$FAKE_CONFIG $(git hash-object "$real/$FAKE_CONFIG")\"" || r1=0
  fi
  (( r1 )) && ok
  REPO=$real; finish
fi

begin "doctor: a config outside the git work tree is named; agree leaves that linter out, and refuses its rules"
if [[ -z "$FAKE_ABOVE" ]]; then skip "the linter looks for its config in the project only"; finish
else
  real=$REPO; REPO="$real/svc"; mkdir -p "$REPO"
  write_src "src/a$FX_EXT" 1; fake_doctor adopt; fake_doctor_config_above
  ( cd "$REPO" && git init -q . ) >/dev/null 2>&1
  up=$(cd "$real" && pwd -P)
  run_doctor
  r1=0; expect_exit 0 && expect_has "the linter reads $up/$FAKE_CONFIG, outside this repository" && r1=1
  run_agree --fingerprint
  r2=0; (( r1 )) && expect_exit 0 && expect_has "agree: $FAKE_LINTER reads a config outside this repository, so there is no fingerprint line for it" \
    && { [[ -z "$OUT" ]] || bad "stdout is not empty"; } && r2=1
  run_agree --linters
  r3=0; (( r2 )) && expect_exit 0 && expect_has "agree: $FAKE_LINTER reads a config outside this repository, so there is no linters line for it" \
    && { [[ -z "$OUT" ]] || bad "stdout is not empty"; } && r3=1
  run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision off --reason "why"
  (( r3 )) && expect_exit 2 && expect_has "add a repository config first" && { [[ -z "$OUT" ]] || bad "stdout is not empty"; } && ok
  REPO=$real; finish
fi

begin "doctor: the settings are resolved for a file with no config nearer than the project root"
if [[ -z "$FAKE_NEARER_CONFIG" ]]; then skip "the linter reads one config for the whole project"; finish
else
  write_src "a-bench/a$FX_EXT" 1; : > "$REPO/a-bench/$FAKE_NEARER_CONFIG"; write_src "src/a$FX_EXT" 1; fake_doctor adopt
  run_doctor
  r1=0; expect_exit 0 && expect_has "resolved for src/a$FX_EXT" && expect_not "a-bench/$FAKE_NEARER_CONFIG" && r1=1
  rm -rf "$REPO/src"
  run_doctor
  (( r1 )) && expect_exit 0 && expect_has "resolved for a-bench/a$FX_EXT" \
    && expect_has "doctor: $ROW — each $ROW file has a config nearer than the project root: the doctor resolves the settings for a-bench/a$FX_EXT, under a-bench/$FAKE_NEARER_CONFIG" && ok
  finish
fi

begin "doctor: a shared config file without the linter's section is no nearer config"
if [[ -z "$FAKE_SHARED_CONFIG" ]]; then skip "the linter has no config file that other tools share"; finish
else
  write_src "a-bench/a$FX_EXT" 1; printf '[project]\nname = "bench"\n' > "$REPO/a-bench/$FAKE_SHARED_CONFIG"
  write_src "src/a$FX_EXT" 1; fake_doctor adopt
  run_doctor
  r1=0; expect_exit 0 && expect_has "resolved for a-bench/a$FX_EXT" && expect_not "nearer than the project root" && r1=1
  printf '%s\nline-length = 100\n' "$FAKE_SHARED_SECTION" >> "$REPO/a-bench/$FAKE_SHARED_CONFIG"
  run_doctor
  (( r1 )) && expect_exit 0 && expect_has "resolved for src/a$FX_EXT" && ok
  finish
fi

begin "doctor: the note names the linter binary the doctor ran"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
run_doctor
expect_exit 0 && expect_has "$FAKE_BIN_NOTE" && ok
finish

begin "doctor: a linter only in the project's virtual environment cannot verify and says to put it on PATH"
if [[ -z "$FAKE_VENV" ]]; then skip "the linter of this language has no virtual environment"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor adopt
  mkdir -p "$REPO/$(dirname "$FAKE_VENV")" && mv "$REPO/.bin" "$REPO/$FAKE_VENV"
  run_doctor
  expect_exit 0 && expect_has "cannot verify: $FAKE_BIN is not on PATH; put the project's $FAKE_BIN on PATH (for example, activate the project's virtual environment) and run again" \
    && expect_not ": runs;" && ok
  finish
fi

begin "doctor never edits a file"
write_src "src/a$FX_EXT" 1; fake_doctor relaxed
before=$(tree_sum)
run_doctor
expect_exit 0 && { [[ "$(tree_sum)" == "$before" ]] || bad "the tree changed"; } && ok
finish

begin "doctor: the installed linter reads the recommended config adopted as the repository's own"
if [[ -z "$FAKE_BIN" ]]; then skip "the doctor runs no linter for this language"; finish
elif [[ -z "$FAKE_REAL" ]]; then skip "the linter is installed per project, which the matrix cannot do"; finish
elif ! command -v "$FAKE_REAL" >/dev/null 2>&1; then skip "$FAKE_REAL is not on PATH"; finish
else
  write_src "src/a$FX_EXT" 1; real_doctor_adopt
  run_lint doctor
  expect_exit 0 && expect_has "$FAKE_LINTER $FAKE_RULE: runs;" && expect_not ": missing;" \
    && expect_not ": limit " && expect_not "cannot verify" && ok
  finish
fi

# --- doctor --brief ---
begin "--brief says nothing for a project with no record"
write_src "src/a$FX_EXT" 1; fake_doctor missing
run_brief
expect_exit 0 && expect_out "" && expect_not "doctor:" && linter_not_called && ok
finish

begin "--brief says nothing when every row runs or is agreed"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "org" "the company plan owns this value")"
run_brief
expect_exit 0 && expect_out "" && expect_not "doctor:" && ok
finish

begin "--brief names the count of rules not agreed"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed:
$(names_linter)"
run_brief
expect_exit 0 && expect_out "$(brief_line . "1 rule differs from what the team agreed")" && ok
finish

begin "--brief counts a missing rule and a changed config as two differences"
if [[ -z "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports its settings, so it has no fingerprint"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor missing
  run_agree --fingerprint
  write_record "agreed: []
lint_fingerprint:
$OUT"
  printf '# edited\n' >> "$REPO/$FAKE_CONFIG"
  run_brief
  expect_exit 0 && expect_out "$(brief_line . "2 rules differ from what the team agreed")" && ok
  finish
fi

begin "--brief counts a changed config"
if [[ -z "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports its settings, so it has no fingerprint"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor adopt
  run_agree --fingerprint
  write_record "agreed: []
lint_fingerprint:
$OUT"
  printf '# edited\n' >> "$REPO/$FAKE_CONFIG"
  run_brief
  expect_exit 0 && expect_out "$(brief_line . "1 rule differs from what the team agreed")" && ok
  finish
fi

begin "--brief says nothing for an unchanged config"
if [[ -z "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports its settings, so it has no fingerprint"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor adopt
  run_agree --fingerprint
  write_record "agreed: []
lint_fingerprint:
$OUT"
  run_brief
  expect_exit 0 && expect_out "" && ok
  finish
fi

begin "--brief does not count a missing rule that is agreed off"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "off" "the team does not use it")"
run_brief
expect_exit 0 && expect_out "" && ok
finish

begin "--brief counts a drifted agreed rule, whose state is not agreed"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "7" "the team keeps seven")"
run_brief
expect_exit 0 && expect_out "$(brief_line . "1 rule differs from what the team agreed")" && ok
finish

begin "--brief counts a rule agreed off that now runs, whatever its state"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "off" "the team does not use it")"
run_doctor --tsv
expect_has "${TAB}runs${TAB}" && expect_has "; agreed: off" \
  && { run_brief; expect_exit 0 && expect_out "$(brief_line . "1 rule differs from what the team agreed")"; } && ok
finish

begin "--brief does not count limit stricter"
if [[ -z "$FAKE_TIGHTENED" ]]; then skip "the linter reports no setting to compare"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor tightened
  write_record "agreed:
$(names_linter)"
  run_doctor
  expect_has "$FAKE_TIGHTENED" && { run_brief; expect_exit 0 && expect_out ""; } && ok
  finish
fi

begin "--brief does not count options that differ"
if [[ -z "$FAKE_OPTIONS" ]]; then skip "the linter reports no such options"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor optsdiffer
  write_record "agreed:
$(names_linter)"
  run_doctor
  expect_has "$FAKE_OPTIONS" && { run_brief; expect_exit 0 && expect_out ""; } && ok
  finish
fi

begin "--brief does not count a rule that is named in the config"
case " $FAKE_FORMATS " in
  *" toml "*)
    write_src "src/a$FX_EXT" 1; fake_doctor toml
    # every row the doctor lists as missing is agreed off, so only the named row is left
    agreed_all="agreed:"
    while IFS=$'\t' read -r r_linter r_rule; do
      agreed_all="$agreed_all
$(record_item "$r_linter" "$r_rule" "off" "the team does not use it")"
    done < <(cd "$REPO" && PATH="$REPO/.bin:/usr/bin:/bin" "$BASH" "$LINT" doctor --tsv --root . 2>/dev/null | awk -F'\t' '$4 == "missing" { print $2 "\t" $3 }')
    write_record "$agreed_all"
    run_doctor --tsv
    expect_has "${TAB}named${TAB}" && { run_brief; expect_exit 0 && expect_out ""; } && ok ;;
  *) skip "the language's linter has no named rows" ;;
esac
finish

begin "a project with a record below a root without one gets its line, the root none"
real=$REPO; REPO="$real/sub"; mkdir -p "$REPO"
write_src "src/a$FX_EXT" 1; fake_doctor missing
REPO=$real
[[ ! -d "$real/sub/.bin" ]] || mv "$real/sub/.bin" "$real/.bin"
write_src "src/b$FX_EXT" 1
write_record "agreed:
$(names_linter)"; mv "$REPO/.ldd-lint.yaml" "$REPO/sub/.ldd-lint.yaml"
( cd "$REPO" && git init -q . && git add -A ) >/dev/null 2>&1
run_brief
expect_exit 0 && expect_out "$(brief_line sub/ "1 rule differs from what the team agreed")" && ok
finish

begin "a project with a record below a root without git is found too"
real=$REPO; REPO="$real/sub"; mkdir -p "$REPO"
write_src "src/a$FX_EXT" 1; fake_doctor missing
REPO=$real
[[ ! -d "$real/sub/.bin" ]] || mv "$real/sub/.bin" "$real/.bin"
printf 'agreed:\n%s\n' "$(names_linter)" > "$REPO/sub/.ldd-lint.yaml"
run_brief
expect_exit 0 && expect_out "$(brief_line sub/ "1 rule differs from what the team agreed")" && ok
finish

begin "--brief says nothing when the linter is not installed on this machine, and exits 0"
if [[ -z "$FAKE_BIN" ]]; then skip "the doctor runs no linter for this language"; finish
else
  write_src "src/a$FX_EXT" 1
  write_record "agreed:
$(names_linter)"
  run_brief
  expect_exit 0 && expect_out "" && ok
  finish
fi

begin "--brief names a linter that cannot check before it counts rules"
if [[ -z "$FAKE_BIN" ]]; then skip "the doctor runs no linter for this language"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor reject
  write_record "agreed:
$(names_linter)"
  run_brief
  expect_exit 0 && expect_out "$(brief_line . "the linter cannot check this project")" && ok
  finish
fi

begin "--brief names a project whose agreed config is gone"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
write_record "agreed: []
lint_config:
  - \"$FAKE_LINTER no-such.cfg\""
run_brief
expect_exit 0 && expect_out "$(brief_line . "the linter cannot check this project")" && ok
finish

begin "a rule whose setting the linter cannot report blocks only that rule"
if [[ -z "$FAKE_NOKEY_RULE" ]]; then skip "the linter reports every setting it has"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor nokey
  run_doctor --tsv
  other=$(printf '%s\n' "$OUT" | awk -F'\t' '$4 == "runs" { print $3; exit }')
  r1=0; expect_exit 0 && { [[ "$(doctor_field "$FAKE_NOKEY_RULE" 4)" == "cannot verify: "* ]] || bad "no per-rule cannot verify row"; } \
    && { [[ -n "$other" ]] || bad "no other rule runs"; } && r1=1
  run_agree --linter "$FAKE_LINTER" --rule "$FAKE_NOKEY_RULE" --decision off --reason "why"
  r2=0; (( r1 )) && expect_exit 2 && expect_has "$FAKE_NOKEY_KEY" && expect_has "upgrade the linter" \
    && { [[ -z "$OUT" ]] || bad "stdout is not empty"; } && r2=1
  run_agree --linter "$FAKE_LINTER" --rule "$other" --decision off --reason "why"
  r3=0; (( r2 )) && expect_exit 0 && expect_has "$other = off" && r3=1
  run_agree --linters
  r4=0; (( r3 )) && expect_exit 0 && expect_out "  - \"$FAKE_LINTER\"" && r4=1
  run_agree --fingerprint
  r5=0; (( r4 )) && expect_exit 0 && r5=1
  write_record "agreed:
$(record_item "$FAKE_LINTER" "no-such-rule" "off" "a typo")"
  run_doctor
  r6=0; (( r5 )) && expect_has "no row for $FAKE_LINTER no-such-rule" && r6=1
  write_record "agreed: []
linters:
  - \"$FAKE_LINTER\""
  run_brief
  (( r6 )) && expect_exit 0 && expect_out "" && ok
  finish
fi

begin "--brief says nothing for a record with no item of the linter"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed: []"
run_brief
expect_exit 0 && expect_out "" && ok
finish

begin "--brief says nothing for a record that names only another linter"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed:
$(record_item other-linter some-rule off "another plugin's decision")
lint_fingerprint:
  - \"other-linter other.cfg 0000\"
lint_config:
  - \"other-linter other.cfg\""
run_brief
expect_exit 0 && expect_out "" && ok
finish

begin "--brief says nothing about a linter that cannot check when no item names it"
if [[ -z "$FAKE_BIN" ]]; then skip "the doctor runs no linter for this language"; finish
else
  write_src "src/a$FX_EXT" 1
  write_record "agreed:
$(record_item other-linter some-rule off "another plugin's decision")"
  run_brief
  expect_exit 0 && expect_out "" && ok
  finish
fi

begin "--brief counts the rows of a linter that only a lint_config item names"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed: []
lint_config:
  - \"$FAKE_LINTER $FAKE_CONFIG\""
run_brief
expect_exit 0 && expect_out "$(brief_line . "1 rule differs from what the team agreed")" && ok
finish

begin "--brief says nothing when the record names the linter and every row runs"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
run_agree --linters
write_record "agreed: []
linters:
$OUT"
run_brief
expect_exit 0 && expect_out "" && expect_not "doctor:" && ok
finish

begin "--brief counts a missing rule when the record names the linter and agrees no rule"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed: []
linters:
  - \"$FAKE_LINTER\""
run_brief
expect_exit 0 && expect_out "$(brief_line . "1 rule differs from what the team agreed")" && ok
finish

begin "--brief counts a looser limit when the record names the linter and agrees no rule"
if [[ -z "$FAKE_RELAXED" || -n "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports no setting to compare"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor relaxed
  write_record "agreed: []
linters:
  - \"$FAKE_LINTER\""
  run_brief
  expect_exit 0 && expect_out "$(brief_line . "1 rule differs from what the team agreed")" && ok
  finish
fi

begin "--brief says nothing for a record that agrees no rule and has no linters key"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed: []"
run_brief
expect_exit 0 && expect_out "" && linter_not_called && ok
finish

begin "--brief says nothing for a linters key with no agreed key"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "linters:
  - \"$FAKE_LINTER\""
run_brief
expect_exit 0 && expect_out "" && ok
finish

begin "--brief says nothing about a linter that the linters key leaves out"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed: []
linters:
  - \"other-linter\""
run_brief
expect_exit 0 && expect_out "" && ok
finish

begin "--brief says nothing for a .ldd-lint.yaml that holds only file_max_lines"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "file_max_lines: 500"
run_brief
expect_exit 0 && expect_out "" && linter_not_called && ok
finish

begin "--brief reads a record with no difference as no line"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
write_record "agreed:
$(names_linter)"
run_brief
expect_exit 0 && expect_out "" && ok
finish

begin "--brief says nothing and exits 0 for a record in a tree without a source file"
write_record "agreed: []"
run_brief
expect_exit 0 && expect_out "" && ok
finish

begin "--brief says nothing when the project has no recommended config (a doctor exit 2)"
write_src "src/a.rs" 1
write_record "agreed: []"
run_brief
expect_exit 0 && expect_out "" && ok
finish

begin "--brief: the doctor run of a project finds the same languages and sample file as a full run"
write_src "a$FX_EXT" 1; write_src ".hidden/b$FX_EXT" 1; write_src "$(fx_test_file tests 1)" 1
write_src "tool.config$FX_EXT" 1; write_src "src/c$FX_EXT" 1; fake_doctor missing
[[ -z "$FAKE_NEARER_CONFIG" ]] || { write_src "a-nested/n$FX_EXT" 1; : > "$REPO/a-nested/$FAKE_NEARER_CONFIG"; }
r1=1
for g in no-git git; do
  [[ "$g" == git ]] && ( cd "$REPO" && git init -q . && git add -A ) >/dev/null 2>&1
  run_doctor --tsv; full_out=$OUT; full_err=$ERR
  LDD_LINT_BRIEF_SCOPE=1 run_doctor --tsv
  expect_exit 0 && { [[ "$OUT" == "$full_out" && "$ERR" == "$full_err" ]] || bad "$g: the brief run differs: $ERR"; } || r1=0
done
(( r1 )) && ok
finish

begin "--brief never edits a file"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed:
$(names_linter)"
before=$(tree_sum)
run_brief
expect_exit 0 && { [[ "$(tree_sum)" == "$before" ]] || bad "the tree changed"; } && ok
finish

begin "agree current on a named rule whose name holds a space turns the row agreed, and a typo of it is warned about"
case " $FAKE_FORMATS " in
  *" toml "*)
    write_src "src/a$FX_EXT" 1; fake_doctor toml
    run_agree --linter "$FAKE_LINTER" --rule "$FAKE_NAMED_RULE" --decision current --reason "kept"
    r1=0; expect_exit 0 && r1=1
    write_record "agreed:
$OUT
$(record_item "$FAKE_LINTER" "revive no-such-spaced" "off" "typo")"
    run_doctor --tsv
    (( r1 )) && expect_has "doctor: .ldd-lint.yaml: no row for $FAKE_LINTER revive no-such-spaced; the line is ignored" \
      && expect_not "no row for $FAKE_LINTER $FAKE_NAMED_RULE" \
      && { [[ "$(doctor_field "$FAKE_NAMED_RULE" 4)" == agreed ]] || bad "named row not agreed: $(doctor_field "$FAKE_NAMED_RULE" 4)"; } && ok ;;
  *) skip "the language's linter has no named rows" ;;
esac
finish

begin "agree current over a record that agrees a missing rule off still refuses: the rule does not run"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "off" "the team does not use it")"
run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision current --reason "again"
expect_exit 2 && expect_has "does not run" && ok
finish

begin "agree current over a record with another agreed value prints the linter's current value"
if [[ -z "$FAKE_RELAXED" || -n "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports no setting to compare"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor relaxed
  run_doctor --tsv; cur=$(doctor_field "$FAKE_RULE" 6)
  write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "99" "old")"
  run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision current --reason "new"
  expect_exit 0 && expect_out "$(record_item "$FAKE_LINTER" "$FAKE_RULE" "$cur" "new")" && ok
  finish
fi

begin "agree: a reason with a newline, a carriage return and a tab stays one line"
write_src "src/a$FX_EXT" 1; fake_doctor adopt
run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision off --reason $'a\nb\rc\td'
expect_exit 0 && expect_out "  - \"$FAKE_LINTER $FAKE_RULE = off | a b c d\"" && ok
finish

begin "doctor: of two agreed items for one rule, the first wins"
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed:
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "off" "first")
$(record_item "$FAKE_LINTER" "$FAKE_RULE" "7" "second")"
run_doctor
expect_exit 0 && expect_has "$FAKE_RULE: agreed;" && ok
finish

begin "doctor: a fingerprint item whose path holds a space is checked"
if [[ -z "$FAKE_NO_SETTINGS" ]]; then skip "the linter reports its settings, so it has no fingerprint"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor adopt
  mv "$REPO/$FAKE_CONFIG" "$REPO/my $FAKE_CONFIG"
  write_record "lint_config:
  - \"$FAKE_LINTER my $FAKE_CONFIG\"
lint_fingerprint:
  - \"$FAKE_LINTER my $FAKE_CONFIG 0000\""
  run_doctor
  expect_exit 0 && expect_has "doctor: my $FAKE_CONFIG changed since the setup was agreed" && ok
  finish
fi

begin "--brief says nothing for a record below the root that git does not track"
real=$REPO; REPO="$real/sub"; mkdir -p "$REPO"
write_src "src/a$FX_EXT" 1; fake_doctor missing
REPO=$real
[[ ! -d "$real/sub/.bin" ]] || mv "$real/sub/.bin" "$real/.bin"
printf 'agreed:\n%s\n' "$(names_linter)" > "$REPO/sub/.ldd-lint.yaml"
( cd "$REPO" && git init -q . ) >/dev/null 2>&1
run_brief
expect_exit 0 && expect_out "" && ok
finish

begin "--brief says nothing for a record under node_modules outside git"
mkdir -p "$REPO/node_modules/pkg"
write_src "src/a$FX_EXT" 1; fake_doctor missing
printf 'agreed:\n%s\n' "$(names_linter)" > "$REPO/node_modules/pkg/.ldd-lint.yaml"
run_brief
expect_exit 0 && expect_out "" && ok
finish

begin "agree current on a limit stricter row turns the row agreed"
if [[ -z "$FAKE_TIGHTENED" ]]; then skip "the linter reports no setting to compare"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor tightened
  run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision current --reason "kept"
  r1=0; expect_exit 0 && r1=1
  write_record "agreed:
$OUT"
  run_doctor --tsv
  (( r1 )) && { [[ "$(doctor_field "$FAKE_RULE" 4)" == agreed ]] || bad "stricter row not agreed: $(doctor_field "$FAKE_RULE" 4)"; } && ok
  finish
fi

begin "agree current on an options differ row turns the row agreed"
if [[ -z "$FAKE_OPTIONS" ]]; then skip "the linter reports no such options"; finish
else
  write_src "src/a$FX_EXT" 1; fake_doctor optsdiffer
  orule=${FAKE_OPTIONS%%:*}
  run_agree --linter "$FAKE_LINTER" --rule "$orule" --decision current --reason "kept"
  r1=0; expect_exit 0 && r1=1
  write_record "agreed:
$OUT"
  run_doctor --tsv
  (( r1 )) && { [[ "$(doctor_field "$orule" 4)" == agreed ]] || bad "options row not agreed: $(doctor_field "$orule" 4)"; } && ok
  finish
fi

} # run_row_cases

for ROW in $FX_ROWS; do
  use_row "$ROW"
  run_row_cases
done
ROW=""

# --- row-independent ---
begin "doctor: a tree without a source file is inconclusive (exit 2)"
run_lint doctor
expect_exit 2 && expect_has "no source file in scope" && ok
finish

PLUGIN_NAME="{{.Plugin}}"
{{include "scripts/ldd-doctor-skip-cases.sh"}}

# run_bounded <args...> — runs the script without the harness's --root, and
# stops it after five seconds, so a regression that loops fails, never hangs
run_bounded() {
  local outf pid i; outf=$(mktemp)
  ( cd "$REPO" && exec bash "$LINT" "$@" ) > "$outf" 2>&1 &
  pid=$!
  for (( i = 0; i < 50; i++ )); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
  if kill -0 "$pid" 2>/dev/null; then kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; CODE=124; else wait "$pid"; CODE=$?; fi
  OUT=$(cat "$outf"); ERR=""; rm -f "$outf"
}

# rows_linters — the distinct linters of the fixture rows, one per line
rows_linters() {
  local r
  for r in $FX_ROWS; do ROW=$r; fake_doctor_row; printf '%s\n' "$FAKE_LINTER"; done | awk '!seen[$0]++'
  ROW=""
}

# two_linters <mode> — every row's source file and fake linter in that mode;
# FIRST_LINTER and FIRST_RULE name the first row's linter and rule, and the
# FAKE_* variables are the last row's
two_linters() {
  local r; FIRST_LINTER=""
  for r in $FX_ROWS; do
    use_row "$r"; ROW=$r; fake_doctor_row; write_src "src/a$FX_EXT" 1; fake_doctor "$1"
    [[ -n "$FIRST_LINTER" ]] || { FIRST_LINTER=$FAKE_LINTER; FIRST_RULE=$FAKE_RULE; }
  done
}

begin "--config with a run of two linters and no --linter is a usage error (exit 2)"
if (( $(rows_linters | wc -l) < 2 )); then skip "the plugin reports one linter"
else
  for r in $FX_ROWS; do use_row "$r"; write_src "src/a$FX_EXT" 1; done
  : > "$REPO/x.cfg"
  run_doctor --config x.cfg
  expect_exit 2 && expect_has "--config" && expect_has "--linter" && ok
fi
finish

begin "--config with --linter compares that file for that linter only"
if (( $(rows_linters | wc -l) < 2 )); then skip "the plugin reports one linter"
else
  two_linters missing; fake_doctor_strict strict-cfg
  run_doctor --config strict-cfg --linter "$FAKE_LINTER"
  r1=0; expect_exit 0 && expect_has "$FAKE_LINTER $FAKE_RULE: $FAKE_RUNS;" && expect_has "$FIRST_LINTER $FIRST_RULE: missing;" \
    && expect_has "the chosen config strict-cfg" && r1=1
  run_agree --config strict-cfg --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision current --reason "kept"
  r2=0; (( r1 )) && expect_exit 0 && expect_has "$FAKE_LINTER $FAKE_RULE = " && r2=1
  run_agree --fingerprint --config strict-cfg --linter "$FAKE_LINTER"
  (( r2 )) && expect_exit 0 && ok
fi
ROW=""; finish

begin "--linter that names a linter the run does not report is a usage error (exit 2)"
write_src "src/a$FX_EXT" 1; : > "$REPO/x.cfg"
run_doctor --config x.cfg --linter no-such-linter
expect_exit 2 && expect_has "--linter no-such-linter" && ok
finish

begin "doctor --linter without --config is a usage error (exit 2)"
write_src "src/a$FX_EXT" 1
run_doctor --linter a-linter
expect_exit 2 && expect_has "--linter" && expect_has "--config" && ok
finish

begin "--brief counts only the rows of the linters the record names"
if (( $(rows_linters | wc -l) < 2 )); then skip "the plugin reports one linter"
else
  two_linters missing
  write_record "agreed:
$(names_linter)"
  run_brief
  expect_exit 0 && expect_out "$(brief_line . "1 rule differs from what the team agreed")" && ok
fi
ROW=""; finish

begin "agree --linters prints each linter of a run of two linters"
if (( $(rows_linters | wc -l) < 2 )); then skip "the plugin reports one linter"
else
  two_linters adopt
  run_agree --linters
  want=$(rows_linters | LC_ALL=C sort | while IFS= read -r l; do printf '  - "%s"\n' "$l"; done)
  expect_exit 0 && expect_out "${want%$'\n'}" && ok
fi
ROW=""; finish

begin "agree --linters names a linter it leaves out, and prints the other linter"
if (( $(rows_linters | wc -l) < 2 )); then skip "the plugin reports one linter"
else
  for r in $FX_ROWS; do use_row "$r"; write_src "src/a$FX_EXT" 1; done
  # only the last row's linter is installed; the first row's linter cannot verify
  ROW=$r; fake_doctor_row; fake_doctor adopt
  first=$(rows_linters | head -1)
  ROW=$r; fake_doctor_row
  run_agree --linters
  expect_exit 0 && expect_out "  - \"$FAKE_LINTER\"" \
    && expect_has "agree: $first cannot be checked, so there is no linters line for it" \
    && expect_not "no linter of this run could be checked" && ok
fi
ROW=""; finish

begin "--brief counts the rows of every linter that agree --linters named, with no rule agreed"
if (( $(rows_linters | wc -l) < 2 )); then skip "the plugin reports one linter"
else
  two_linters missing
  run_agree --linters
  write_record "agreed: []
linters:
$OUT"
  run_brief
  expect_exit 0 && expect_out "$(brief_line . "2 rules differ from what the team agreed")" && ok
fi
ROW=""; finish

begin "--brief counts only the linters the linters key names, with no rule agreed"
if (( $(rows_linters | wc -l) < 2 )); then skip "the plugin reports one linter"
else
  two_linters missing
  write_record "agreed: []
linters:
  - \"$FAKE_LINTER\""
  run_brief
  expect_exit 0 && expect_out "$(brief_line . "1 rule differs from what the team agreed")" && ok
fi
ROW=""; finish

begin "--brief says nothing about a linter that cannot check when the record names only another"
if (( $(rows_linters | wc -l) < 2 )); then skip "the plugin reports one linter"
else
  for r in $FX_ROWS; do use_row "$r"; write_src "src/a$FX_EXT" 1; done
  # only the last row's linter is installed; the record names only that one
  ROW=$r; fake_doctor_row; fake_doctor adopt
  write_record "agreed:
$(names_linter)"
  run_brief
  expect_exit 0 && expect_out "" && ok
fi
ROW=""; finish

begin "agree for a linter that verifies is not blocked by another linter that cannot"
if (( $(rows_linters | wc -l) < 2 )); then skip "the plugin reports one linter"
else
  for r in $FX_ROWS; do use_row "$r"; write_src "src/a$FX_EXT" 1; done
  ROW=$r; fake_doctor_row; fake_doctor adopt
  run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision off --reason "kept"
  r1=0; expect_exit 0 && r1=1
  run_agree --fingerprint
  (( r1 )) && expect_exit 2 && ok
fi
ROW=""; finish

begin "agree --linters and --fingerprint leave out a linter whose config is outside the repository, and go on for the other"
if (( $(rows_linters | wc -l) < 2 )); then skip "the plugin reports one linter"
else
  real=$REPO; REPO="$real/svc"; mkdir -p "$REPO"
  two_linters adopt; fake_doctor_config_above
  ( cd "$REPO" && git init -q . ) >/dev/null 2>&1
  run_agree --linters
  r1=0; expect_exit 0 && expect_out "  - \"$FIRST_LINTER\"" \
    && expect_has "agree: $FAKE_LINTER reads a config outside this repository, so there is no linters line for it" && r1=1
  run_agree --fingerprint
  r2=0; (( r1 )) && expect_exit 0 && expect_has "agree: $FAKE_LINTER reads a config outside this repository" \
    && expect_not "$FAKE_LINTER ../" && r2=1
  run_agree --linter "$FIRST_LINTER" --rule "$FIRST_RULE" --decision off --reason "why"
  r3=0; (( r2 )) && expect_exit 0 && r3=1
  run_agree --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision off --reason "why"
  (( r3 )) && expect_exit 2 && expect_has "add a repository config first" && ok
  REPO=$real
fi
ROW=""; finish

begin "a record with CRLF line ends is read as with LF line ends"
ROW=$(printf '%s\n' $FX_ROWS | head -1); use_row "$ROW"; fake_doctor_row
write_src "src/a$FX_EXT" 1; fake_doctor missing
printf 'agreed:\r\n%s\r\nlinters:\r\n  - "%s"\r\n' "$(names_linter)" "$FAKE_LINTER" > "$REPO/.ldd-lint.yaml"
got=$(record_read record_items linters 2>&1)
r1=0; { [[ "$got" == "$FAKE_LINTER" ]] || bad "read: $got"; } && r1=1
run_brief
(( r1 )) && expect_exit 0 && expect_out "$(brief_line . "1 rule differs from what the team agreed")" && ok
ROW=""; finish

begin "--config with a path that is not a file is a usage error (exit 2)"
write_src "src/a$FX_EXT" 1
run_doctor --config no-such.cfg
expect_exit 2 && expect_has "--config: not a file: no-such.cfg" && ok
finish

begin "--config on another subcommand is a usage error (exit 2)"
write_src "src/a$FX_EXT" 1; : > "$REPO/x.cfg"
run_lint file-length --config x.cfg
expect_exit 2 && expect_has "only doctor and agree take --config" && ok
finish

L1=$(rows_linters | head -1)

begin "agree --lint-config prints the line and needs no source file"
mkdir -p "$REPO/sub"; : > "$REPO/sub/strict.yaml"
run_lint agree --lint-config "$L1" sub/strict.yaml
expect_exit 0 && expect_out "  - \"$L1 sub/strict.yaml\"" && ok
finish

begin "agree --lint-config for a path that is not a file is exit 2"
mkdir -p "$REPO/sub"
run_lint agree --lint-config "$L1" sub
expect_exit 2 && expect_has "not a file: sub" && { [[ -z "$OUT" ]] || bad "stdout is not empty"; } && ok
finish

begin "agree --lint-config escapes a quote and a backslash in the path"
: > "$REPO/a\"b.yaml"
run_lint agree --lint-config "$L1" 'a"b.yaml'
expect_exit 0 && expect_out "  - \"$L1 a\\\"b.yaml\"" && ok
finish

begin "agree --lint-config for a linter the plugin does not check is exit 2"
: > "$REPO/x.yaml"
run_lint agree --lint-config no-such-linter x.yaml
expect_exit 2 && expect_has "no-such-linter is not a linter of this plugin" && { [[ -z "$OUT" ]] || bad "stdout is not empty"; } && ok
finish

begin "agree --lint-config for a path outside the git work tree is exit 2"
real=$REPO; REPO="$real/proj"; mkdir -p "$REPO"; : > "$real/out.yaml"
( cd "$REPO" && git init -q . ) >/dev/null 2>&1
run_lint agree --lint-config "$L1" ../out.yaml
expect_exit 2 && expect_has "outside this repository" && { [[ -z "$OUT" ]] || bad "stdout is not empty"; } && ok
REPO=$real; finish

begin "agree --lint-config without its two values is a usage error (exit 2)"
run_bounded agree --lint-config a-linter
expect_exit 2 && expect_has "--lint-config needs" && ok
finish

begin "agree in a tree without a source file is inconclusive (exit 2)"
run_lint agree --fingerprint
expect_exit 2 && expect_has "no source file in scope" && ok
finish

begin "the record readers: a key kept as an empty list is present, an absent key is not"
write_record "agreed: []
lint_config:
  - \"a-linter x.yaml\""
record_read record_has agreed; a=$?
record_read record_has lint_config; b=$?
record_read record_has lint_fingerprint; c=$?
rm -f "$REPO/.ldd-lint.yaml"; record_read record_has agreed; d=$?
(( a == 0 && b == 0 && c != 0 && d != 0 )) && [[ -z "$(record_read record_items agreed)" ]] && ok || bad "has: $a $b $c $d"
finish

begin "the record readers: an item with no indent is read"
write_record 'agreed:
- "a-linter r1 = 3 | at column zero"
  - "a-linter r2 = off | indented"'
got=$(record_read record_items agreed); val=$(record_read record_agreed a-linter r1)
[[ "$got" == "a-linter r1 = 3 | at column zero
a-linter r2 = off | indented" && "$val" == 3 ]] && ok || bad "read: $got; value: $val"
finish

begin "the record readers: a blank line and a comment line inside a list do not end it"
write_record 'agreed:
  - "a-linter r1 = 3 | first"

  # a note of the team
  - "a-linter r2 = off | after the note"
linters:
  # the linters of the setup
  - "b-linter"'
got=$(record_read record_items agreed | tr '\n' '|'); lin=$(record_read record_linters | tr '\n' ' ')
[[ "$got" == "a-linter r1 = 3 | first|a-linter r2 = off | after the note|" && "$lin" == "a-linter b-linter " ]] \
  && ok || bad "read: $got; linters: $lin"
finish

begin "the record readers: a single-quoted item and a plain item are read"
write_record "agreed:
  - 'a-linter r1 = it''s 3 | single \"quoted\"'
  - a-linter r2 = off | plain   # a comment
  - \"a-linter r3 = 5 | double\""
got=$(record_read record_items agreed | tr '\n' '|')
[[ "$got" == "a-linter r1 = it's 3 | single \"quoted\"|a-linter r2 = off | plain|a-linter r3 = 5 | double|" ]] \
  && ok || bad "read: $got"
finish

begin "the record readers: a list ends at the next key, after blank and comment lines"
write_record 'lint_config:
  - "a-linter strict.yaml"

# the agreed rules
agreed:
  - "a-linter r1 = 3 | why"'
got=$(record_read record_items lint_config | tr '\n' '|'); ag=$(record_read record_items agreed)
[[ "$got" == "a-linter strict.yaml|" && "$ag" == "a-linter r1 = 3 | why" ]] && ok || bad "read: $got; agreed: $ag"
finish

begin "the record readers: a line under a list that is not an item is warned about once and ignored"
write_record 'agreed:
  - "a-linter r1 = 3 | first"
  note: not an item
  - "a-linter r2 = off | after it"'
got=$(record_read record_items agreed 2>/dev/null | tr '\n' '|'); warn=$(record_read record_items agreed 2>&1 >/dev/null)
[[ "$got" == "a-linter r1 = 3 | first|a-linter r2 = off | after it|" ]] || bad "read: $got"
[[ "$warn" == ".ldd-lint.yaml line 3: not an item of the list agreed; the line is ignored" ]] && ok || bad "warning: $warn"
finish

begin "doctor and --brief: a line that is not an item gives one warning per doctor run, and none from --brief"
ROW=$(printf '%s\n' $FX_ROWS | head -1); use_row "$ROW"; fake_doctor_row
write_src "src/a$FX_EXT" 1; fake_doctor missing
write_record "agreed:
$(names_linter)
  note: not an item"
run_doctor
r1=0; expect_exit 0 && { [[ "$(printf '%s\n' "$ERR" | grep -c 'not an item of the list agreed')" == 1 ]] || bad "not one warning"; } && r1=1
run_brief
(( r1 )) && expect_exit 0 && expect_out "$(brief_line . "1 rule differs from what the team agreed")" \
  && { [[ -z "$ERR" ]] || bad "--brief wrote to stderr"; } && ok
ROW=""; finish

begin "the extensions of each language with a linter are the ones the language table gives it"
wrong=""
for id in go python d rust c cpp java kotlin ruby shell typescript javascript csharp; do
  [[ -n "$(lint_doctor_linter "$id")" ]] || continue
  for e in $(lint_doctor_extensions "$id"); do
    got=$(eval "$(sed -n '/^lang_of_path() {/,/^}/p' "$LINT")"; OPT_GLOB=""; lang_of_path "x.$e")
    [[ "$got" == "$id" ]] || wrong="$wrong $id:.$e=$got"
  done
  [[ -n "$(lint_doctor_extensions "$id")" ]] || wrong="$wrong $id:none"
done
[[ -z "$wrong" ]] && ok || bad "extensions:$wrong"
finish

# root_relative <path> — runs the script's path helper from $REPO/svc
root_relative() {
  ( cd "$REPO/svc" && eval "$(sed -n '/^root_relative() {/,/^}/p' "$LINT")" && root_relative "$1" )
}

begin "a config path above the project is written relative to the project"
mkdir -p "$REPO/svc/sub"; : > "$REPO/a.cfg"; : > "$REPO/svc/sub/b.cfg"
up=$(cd "$REPO" && pwd -P)
r1=$(root_relative "$up/a.cfg"); r2=$(root_relative "$up/svc/sub/b.cfg"); r3=$(root_relative "sub/b.cfg"); r4=$(root_relative "../a.cfg")
[[ "$r1" == ../a.cfg && "$r2" == sub/b.cfg && "$r3" == sub/b.cfg && "$r4" == ../a.cfg ]] && ok || bad "got: $r1 | $r2 | $r3 | $r4"
finish

begin "--brief on another subcommand is a usage error (exit 2)"
write_src "src/a$FX_EXT" 1
run_lint file-length --brief
expect_exit 2 && expect_has "only doctor takes --brief" && ok
finish

begin "--brief with a --config or a --files is a usage error (exit 2)"
write_src "src/a$FX_EXT" 1; : > "$REPO/x.cfg"; : > "$REPO/list.txt"
run_doctor --brief --config x.cfg
expect_exit 2 && expect_has "--brief takes no --config or --files" \
  && { run_doctor --brief --files list.txt; expect_exit 2 && expect_has "--brief takes no --config or --files"; } && ok
finish

begin "a missing subcommand is a usage error (exit 2)"
run_lint
expect_exit 2 && expect_has "name a subcommand" && ok
finish

begin "a --files list that does not exist is a usage error (exit 2)"
run_lint file-length --files no-such-list.txt
expect_exit 2 && expect_has "no such file list" && ok
finish

for opt in --root --files --glob --test-re --linter --rule --decision --reason --config; do
  begin "$opt without its value is a usage error (exit 2)"
  run_bounded file-length "$opt"
  expect_exit 2 && expect_has "$opt needs a value" && ok
  finish
done

# --- the recommended configs under setup/, checked by their own linters when
# the machine has them ---
SETUP_DIR="$(dirname "$LINT")/../setup"

while IFS=$'\t' read -r setup_file setup_tool; do
  begin "setup/$setup_file passes its own linter's check"
  if ! command -v "$setup_tool" >/dev/null 2>&1; then skip "$setup_tool is not on PATH"; finish; continue; fi
  OUT=$(lint_setup_check "$setup_file" "$SETUP_DIR" "$REPO" 2>&1); CODE=$?; ERR=""
  expect_exit 0 && ok
  finish
done < <(lint_setup_files)

# ========================= summary =========================
echo
echo "ldd-lint_test: $pass passed, $failed failed, $skipped skipped"
(( failed == 0 ))
