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
MAX_LINES=450
WARN_FILES=8
MAX_FILES=13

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

# ---------- fixture rows: one per language the detected block supports ----------
# The matrix runs its cases once per row. use_row sets the row's variables and
# the fx_* builders write that language's files; the cases read only these.
#
#   FX_ROWS            the row ids, space-separated
#   FX_NATIVE          of the mixed repository's languages (d, go, python,
#                      typescript, other), the ones this plugin's block
#                      reviews itself
#   FX_GLOB            find(1) -name pattern for the row's source files
#   FX_SRC_FILE        the production file under a layer directory: two sleep
#                      calls and one suppression directive
#   FX_SUPPRESS_LINE   the suppression directive's line, as the diff adds it
#   fx_write_marker <dir> <module>   write the project marker for a (sub-)project
#   fx_write_code                    write $FX_SRC_FILE and a test file with a sleep
#
# The gap linter's matrix (ldd-lint_test.sh) reads these as well:
#   FX_EXT             the source suffix of the files the lint cases write
#   FX_ERROR_TEXT_LINE a code line that branches on an error's message text,
#   FX_ERROR_KIND_LINE and one that branches on its kind; both "" when the
#                      gap linter has no error-text pattern for the language
#   FX_ERROR_NEAR_LINE a code line with a text test and an unrelated error text
#                      outside its call; "" when the language has no pattern
#   FX_ERROR_NESTED_LINE a text test whose call holds a nested call before the
#                      error text; "" when the language has no pattern
#   FX_ERROR_REVERSED_LINE an equality test with the error text on the right;
#                      "" when the language has no pattern
#   FX_IMPORT_FILE     a source file under core/ that fx_write_imports writes,
#                      with one import of each origin and one module named only
#                      in a comment; FX_IMPORT_UNIT the unit the doctor names
#                      for it; FX_IMPORT_INFRA, FX_IMPORT_STD and
#                      FX_IMPORT_LOCAL its imports of an infrastructure
#                      module, a standard-library module and a local module,
#                      as boundaries prints them; FX_IMPORT_COMMENTED the
#                      module that a comment and a string literal name
#   fx_write_imports                 write $FX_IMPORT_FILE and what makes its
#                                    local import local
#   FX_EXPOSURE_FILE   a source file that fx_write_exposure writes: a handler
#                      that logs an error's text, answers with a generic
#                      message, and on line FX_EXPOSURE_AT writes the error's
#                      text into the response; FX_EXPOSURE_TEXT that line,
#                      trimmed
#   fx_write_exposure [path]         write that file, at <path> when given
#   FX_SLICE_CORE, FX_SLICE_STORE and FX_SLICE_EDGE  the domain, store and
#                      handler files of one vertical-slice package, which
#                      fx_write_slice writes from FX_SLICE_CORE_TEXT (or
#                      FX_SLICE_CORE_DRIVER_TEXT, which also imports the
#                      driver), FX_SLICE_STORE_TEXT and FX_SLICE_EDGE_TEXT;
#                      FX_SLICE_PKG the unit the doctor names for the package
#                      ("" when a unit is a file); FX_SLICE_INFRA the driver,
#                      FX_SLICE_EDGE_INFRA the server, FX_SLICE_CORE_STD the
#                      domain file's own import; FX_SLICE_*_GLOB a glob of the
#                      store, handler and domain files, and one that matches
#                      no file. All "" when the row has no slice case
#   FX_EXPOSURE_COMPACT a source file whose lines 2 to 5 write an error's text
#                      right after the ( or = of a response, and whose lines
#                      6 and 7 name a longer identifier; "" when the row has
#                      no such case
#   FX_LINE_COMMENT    a comment-only line
#   FX_BLOCK_OPEN      the line that opens a block comment, "" when the
#   FX_BLOCK_CLOSE     language has none, and the line that closes it
#   FX_SKIP_FILES      source file names a directory count leaves out
#   FX_ROUTED_FILE     the plugin's recommended config under setup/ for the
#                      language, which enables every rule id the refactoring
#                      routing table routes to a design rule; FX_RULE_ID_RE the
#                      shape of the language's rule ids in that table, and
#                      FX_ROUTED_SKIP the ids the config leaves out on purpose;
#                      all "" when the plugin's table names no linter rule
#   FX_ADOPTED_CONFIG  the name under which a repository keeps the plugin's
#                      recommended config as its own file and imports it; ""
#                      when the setup is copied into the linter's own config
#   FX_SETUP_FILE      the plugin's recommended config under setup/ that holds
#                      the file-length limit, and FX_LENGTH_RULE its rule; both
#                      "" when the language's linter has no file-length rule
#   fx_test_file <dir> <n>             a test file's path in <dir>
#   FX_LINTER_CONFIG   the path, under the repository root, of the file that
#                      fx_write_linter_config writes, and FX_LINTER_COMMENT the
#                      marker that turns one of its lines into a comment
#   fx_write_linter_config           the repository linter config that names
#                                    the language's file-length rule
#   fx_write_linter_config_other     a linter config that names a rule of a
#                                    similar name and no file-length rule
#   fx_write_linter_config_in_comment  a linter config that names the file-length
#                                    rule only inside comments
#   FX_HELD_RULE       the rule as the gap linter names it when the repository's
#                      linter holds file length, and FX_HELD_COUNT what that
#                      linter counts: "lines" or "code lines"
#   FX_HELD_SKIP_RULE  the rule's name under fx_write_linter_config_skip, when it
#                      differs from FX_HELD_RULE
#   fx_write_linter_config_skip <both|comments>  the config of
#                                    fx_write_linter_config with the linter's skip
#                                    options set, for comments and blank lines or
#                                    for comments only; exit 1 when the linter has
#                                    no skip option
#   fx_write_linter_config_nolimit   a config that names the file-length rule and
#                                    sets no limit that the gap linter can read
#   fx_write_linter_config_value <text>  the config of fx_write_linter_config with
#                                    <text> as the limit, such as 1_000
FX_ROWS="go python"
FX_NATIVE="go python d typescript other"

use_row() {
  case "$1" in
    go)
      FX_LINTER_CONFIG='.golangci.yml'
      FX_SETUP_FILE='golangci.yaml'
      FX_ADOPTED_CONFIG=''
      FX_ROUTED_FILE=''
      FX_RULE_ID_RE=''
      FX_ROUTED_SKIP=''
      FX_LENGTH_RULE='file-length-limit'
      FX_HELD_RULE='revive file-length-limit'
      FX_HELD_COUNT='lines'
      FX_LINTER_COMMENT='#'
      FX_EXT='.go'
      FX_ERROR_TEXT_LINE='ok := strings.Contains(err.Error(), "duplicate key")'
      FX_ERROR_KIND_LINE='ok := errors.Is(err, ErrConflict)'
      FX_ERROR_NEAR_LINE='log.Print(strings.Contains(name, "x"), err.Error())'
      FX_ERROR_NESTED_LINE='ok := strings.EqualFold(strings.ToLower(kind), err.Error())'
      FX_ERROR_REVERSED_LINE='ok := "duplicate key" == err.Error()'
      FX_IMPORT_FILE='core/order.go'
      FX_IMPORT_UNIT='core'
      FX_IMPORT_INFRA='github.com/jackc/pgx/v5/pgconn'
      FX_IMPORT_STD='errors'
      FX_IMPORT_LOCAL='example.com/shop/money'
      FX_IMPORT_COMMENTED='github.com/lib/pq'
      FX_EXPOSURE_FILE='api/handler.go'
      FX_EXPOSURE_AT=6
      FX_EXPOSURE_TEXT='http.Error(w, fmt.Errorf("save: %w", err).Error(), http.StatusInternalServerError)'
      FX_SLICE_PKG='internal/worker'
      FX_SLICE_CORE='internal/worker/service.go'
      FX_SLICE_STORE='internal/worker/store.go'
      FX_SLICE_EDGE='internal/worker/handler.go'
      FX_SLICE_INFRA='database/sql'
      FX_SLICE_EDGE_INFRA='net/http'
      FX_SLICE_CORE_STD='errors'
      FX_SLICE_CORE_TEXT='package worker\n\nimport "errors"\n\nvar ErrGone = errors.New("gone")\n'
      FX_SLICE_CORE_DRIVER_TEXT='package worker\n\nimport (\n\t"database/sql"\n\t"errors"\n)\n\nvar ErrGone, _ = errors.New("gone"), sql.ErrNoRows\n'
      FX_SLICE_STORE_TEXT='package worker\n\nimport "database/sql"\n\ntype Store struct{ db *sql.DB }\n'
      FX_SLICE_EDGE_TEXT='package worker\n\nimport "net/http"\n\nfunc Serve(w http.ResponseWriter) {}\n'
      FX_SLICE_STORE_GLOB='internal/**/store*.go'
      FX_SLICE_EDGE_GLOB='internal/**/handler*.go'
      FX_SLICE_CORE_GLOB='internal/**/service*.go'
      FX_SLICE_MISS_GLOB='internal/**/repo*.go'
      FX_EXPOSURE_COMPACT=''
      FX_LINE_COMMENT='// note'
      FX_BLOCK_OPEN='/*'
      FX_BLOCK_CLOSE='*/'
      FX_SKIP_FILES='api.pb.go store_gen.go'
      FX_GLOB='*.go'
      FX_SRC_FILE="services/worker.go"
      FX_SUPPRESS_LINE='var cache = map[string]string{} //nolint:gochecknoglobals // TODO'
      ;;
    python)
      FX_LINTER_CONFIG='.pylintrc'
      FX_SETUP_FILE=''
      FX_ADOPTED_CONFIG=''
      FX_ROUTED_FILE=''
      FX_RULE_ID_RE=''
      FX_ROUTED_SKIP=''
      FX_LENGTH_RULE=''
      FX_HELD_RULE='pylint max-module-lines'
      FX_HELD_COUNT='lines'
      FX_LINTER_COMMENT=';'
      FX_EXT='.py'
      FX_ERROR_TEXT_LINE='ok = "duplicate key" in str(e)'
      FX_ERROR_KIND_LINE='ok = isinstance(e, Conflict)'
      FX_ERROR_NEAR_LINE='m = re.match(pattern, name); print(str(e))'
      FX_ERROR_NESTED_LINE='m = re.search(pattern(kind), str(e))'
      FX_ERROR_REVERSED_LINE='ok = "duplicate key" == e.args[0]'
      FX_IMPORT_FILE='core/order.py'
      FX_IMPORT_UNIT='core/order.py'
      FX_IMPORT_INFRA='sqlalchemy.exc'
      FX_IMPORT_STD='os'
      FX_IMPORT_LOCAL='core'
      FX_IMPORT_COMMENTED='requests'
      FX_EXPOSURE_FILE='api/routes.py'
      FX_EXPOSURE_AT=12
      FX_EXPOSURE_TEXT='raise HTTPException(status_code=400, detail=str(e))'
      FX_SLICE_PKG=''
      FX_SLICE_CORE='shop/orders/service.py'
      FX_SLICE_STORE='shop/orders/store.py'
      FX_SLICE_EDGE='shop/orders/views.py'
      FX_SLICE_INFRA='sqlite3'
      FX_SLICE_EDGE_INFRA='http.server'
      FX_SLICE_CORE_STD='errno'
      FX_SLICE_CORE_TEXT='import errno\n'
      FX_SLICE_CORE_DRIVER_TEXT='import errno\nimport sqlite3\n'
      FX_SLICE_STORE_TEXT='import sqlite3\n'
      FX_SLICE_EDGE_TEXT='import http.server\n'
      FX_SLICE_STORE_GLOB='shop/**/store*.py'
      FX_SLICE_EDGE_GLOB='shop/**/views*.py'
      FX_SLICE_CORE_GLOB='shop/**/service*.py'
      FX_SLICE_MISS_GLOB='shop/**/repo*.py'
      FX_EXPOSURE_COMPACT=''
      FX_LINE_COMMENT='# note'
      FX_BLOCK_OPEN=''
      FX_BLOCK_CLOSE=''
      FX_SKIP_FILES='__init__.py api_pb2.py'
      FX_GLOB='*.py'
      FX_SRC_FILE="services/worker.py"
      FX_SUPPRESS_LINE='CACHE: dict[str, str] = {}  # noqa: PLW0603'
      ;;
  esac
}

fx_write_marker() { # <dir> <module>
  case "$ROW" in
    go)     printf 'module example.com/%s\n\ngo 1.22\n' "$2" > "$1/go.mod" ;;
    python) printf '[project]\nname = "%s"\nversion = "0.1.0"\n' "$2" > "$1/pyproject.toml" ;;
  esac
}

fx_write_code() {
  mkdir -p "$REPO/services"
  case "$ROW" in
    go)
      cat > "$REPO/services/worker.go" <<'GO'
package services

import "time"

var cache = map[string]string{} //nolint:gochecknoglobals // TODO

// Run polls until the deadline.
func Run(deadline time.Time) {
	for time.Now().Before(deadline) {
		time.Sleep(time.Second)
	}
	time.Sleep(50 * time.Millisecond)
}
GO
      cat > "$REPO/services/worker_test.go" <<'GO'
package services_test

import (
	"testing"
	"time"
)

func TestRun(t *testing.T) {
	time.Sleep(10 * time.Millisecond)
}
GO
      ;;
    python)
      mkdir -p "$REPO/tests"
      cat > "$REPO/services/worker.py" <<'PY'
"""Polling worker."""

import time

CACHE: dict[str, str] = {}  # noqa: PLW0603


def run(deadline: float) -> None:
    """Poll until the deadline."""
    while time.monotonic() < deadline:
        time.sleep(1)
    time.sleep(0.05)
PY
      cat > "$REPO/tests/test_worker.py" <<'PY'
import time


def test_run() -> None:
    time.sleep(0.01)
PY
      ;;
  esac
}

fx_test_file() {
  case "$ROW" in
    go)     printf '%s/m%s_test.go' "$1" "$2" ;;
    python) printf '%s/test_m%s.py' "$1" "$2" ;;
  esac
}

fx_write_linter_config() {
  case "$ROW" in
    go)     printf 'linters-settings:\n  revive:\n    rules:\n      - name: file-length-limit\n        arguments:\n          - max: 400\n' > "$REPO/.golangci.yml" ;;
    python) printf '[MAIN]\nmax-module-lines=400\n' > "$REPO/.pylintrc" ;;
  esac
}

fx_write_linter_config_in_comment() {
  case "$ROW" in
    go)     printf 'version: "2" # consider file-length-limit\n' > "$REPO/.golangci.yml" ;;
    python) printf '[MAIN]\nmax-args=4  # max-module-lines=400 later\n' > "$REPO/.pylintrc" ;;
  esac
}

fx_write_linter_config_other() {
  case "$ROW" in
    go)     printf 'linters-settings:\n  revive:\n    rules:\n      - name: argument-limit\n        arguments: [4]\n' > "$REPO/.golangci.yml" ;;
    python) printf '[MAIN]\nmax-args=4\n' > "$REPO/.pylintrc" ;;
  esac
}

fx_write_linter_config_skip() { # <both|comments>
  local opts='skip-comments: true, skip-blank-lines: true'
  [[ "$1" == comments ]] && opts='skip-comments: true'
  case "$ROW" in
    go)     printf 'linters-settings:\n  revive:\n    rules:\n      - name: file-length-limit\n        arguments:\n          - max: 400\n            %s\n' "${opts//, /$'\n            '}" > "$REPO/.golangci.yml" ;;
    python) return 1 ;;
  esac
}

fx_write_linter_config_value() { # <limit text>
  case "$ROW" in
    go)     printf 'linters-settings:\n  revive:\n    rules:\n      - name: file-length-limit\n        arguments:\n          - max: %s\n' "$1" > "$REPO/.golangci.yml" ;;
    python) printf '[MAIN]\nmax-module-lines=%s\n' "$1" > "$REPO/.pylintrc" ;;
  esac
}

fx_write_linter_config_nolimit() {
  case "$ROW" in
    go)     printf 'linters-settings:\n  revive:\n    rules:\n      - name: file-length-limit\n      - name: argument-limit\n        arguments: [4]\n' > "$REPO/.golangci.yml" ;;
    python) printf '[MAIN]\nmax-module-lines=none\n' > "$REPO/.pylintrc" ;;
  esac
}

fx_write_imports() {
  case "$ROW" in
    go)
      mkdir -p "$REPO/core"
      printf 'module example.com/shop\n\ngo 1.22\n' > "$REPO/go.mod"
      cat > "$REPO/core/order.go" <<'GO'
package core

import (
	`errors`
	// "github.com/lib/pq" is not imported
	pgconn "github.com/jackc/pgx/v5/pgconn"

	"example.com/shop/money"
)

var usage = `
import "github.com/lib/pq"
`
GO
      ;;
    python)
      mkdir -p "$REPO/core"
      cat > "$REPO/core/order.py" <<'PY'
import os
# import requests is named in a comment only
from sqlalchemy.exc import IntegrityError
from core import money

USAGE = """
import requests
"""
PY
      ;;
  esac
}

fx_write_exposure() { # [path]
  local p="${1:-$FX_EXPOSURE_FILE}"
  mkdir -p "$REPO/$(dirname "$p")"
  case "$ROW" in
    go)
      cat > "$REPO/$p" <<'GO'
package api

func handle(w http.ResponseWriter, err error) {
	slog.Error("save failed", "error", err.Error())
	http.Error(w, "internal error", http.StatusInternalServerError)
	http.Error(w, fmt.Errorf("save: %w", err).Error(), http.StatusInternalServerError)
}
GO
      ;;
    python)
      cat > "$REPO/$p" <<'PY'
import logging
from fastapi import HTTPException


def create(repo):
    try:
        repo.save()
    except ValueError as e:
        logging.error("save failed: %s", str(e))
        raise HTTPException(status_code=500, detail="internal error")
    except KeyError as e:
        raise HTTPException(status_code=400, detail=str(e))
    finally:
        logger.error("save failed", error=str(e), status_code=500)
PY
      ;;
  esac
}

# LINT_STRIP_AWK walks each line one character at a time. A quote opens a
# string that a comment marker cannot end; single and double quotes close at
# the end of the line, a backtick string (c and d) and a triple-quoted string
# (hash) run on. A block comment may open after code and run on. In the styles c
# and d, a slash where a value starts opens a regular expression literal of
# JavaScript when a closing slash is on the same line: a comment marker or a
# quote inside it opens nothing. A slash after an operand is a division.
LINT_STRIP_AWK='
function starts_value(before) {
  sub(/[ \t]+$/, "", before)
  return before == "" || before ~ /[(,=:[!&|?{;~^%]$/ || before ~ /=>$/ ||
    before ~ /(^|[^A-Za-z0-9_$.])(return|typeof|case|in|of|do|else|void|delete|throw|yield|await)$/
}
function regex_end(line, i, n,    j, c, in_class) {
  for (j = i + 1; j <= n; j++) {
    c = substr(line, j, 1)
    if (c == "\\") j++
    else if (c == "[") in_class = 1
    else if (c == "]") in_class = 0
    else if (c == "/" && !in_class) return j
  }
  return 0
}
BEGIN { bq = sprintf("%c", 96); sq = sprintf("%c", 39); dq = "\"" }
{
  line = $0; out = ""; n = length(line); i = 1
  if (q == dq || q == sq) q = ""
  while (i <= n) {
    if (inblock) {
      if (substr(line, i, length(closer)) == closer) { inblock = 0; i += length(closer); out = out " "; continue }
      i++; continue
    }
    ch = substr(line, i, 1)
    if (q != "") {
      if (ch == "\\" && (q == dq || q == sq)) { out = out substr(line, i, 2); i += 2; continue }
      if (substr(line, i, length(q)) == q) { out = out q; i += length(q); q = ""; continue }
      if (!(blank && (q == bq || length(q) == 3))) out = out ch
      i++; continue
    }
    if (style == "hash" || style == "ini") {
      if (ch == "#") break
      if (style == "ini" && ch == ";" && out ~ /^[ \t]*$/) break
      three = substr(line, i, 3)
      if (style == "hash" && (three == dq dq dq || three == sq sq sq)) { q = three; out = out three; i += 3; continue }
    } else {
      two = substr(line, i, 2)
      if (two == "//") break
      if (two == "/*" || (style == "d" && two == "/+")) { inblock = 1; closer = (two == "/+") ? "+/" : "*/"; out = out " "; i += 2; continue }
      if (ch == "/" && starts_value(out) && (end = regex_end(line, i, n))) { out = out substr(line, i, end - i + 1); i = end + 1; continue }
      if (ch == bq) { q = bq; out = out ch; i++; continue }
    }
    if (ch == dq || ch == sq) { q = ch; out = out ch; i++; continue }
    out = out ch; i++
  }
  print out
}
'

lint_strip_comments() { # <style> <file> [blank]
  awk -v style="$1" -v blank="${3:-0}" "$LINT_STRIP_AWK" "$2"
}

# ==================== linter table ====================
# What the gap linter needs to know per language id: how a comment is written,
# which source files a directory count leaves out, and whether the
# repository's own linter holds the file-length limit. The same table is
# rendered into every plugin, so two plugins measure one file the same way.
# residue-exempt: the table names every language's linter and config file on
# purpose, the same in every rendering.
#
#   lint_comment_style <id>         c (// and /* */), d (also /+ +/) or hash (#)
#   lint_strip_comments <style> <file> [blank]  the file with every comment
#                                   removed and string literals kept, one output
#                                   line per input line: a comment-only line
#                                   prints empty. With blank 1, the text inside a
#                                   string that can span lines (a backtick
#                                   string, a triple-quoted string) is dropped.
#                                   Styles: c, d, hash (# and triple-quoted
#                                   strings), ini (# and a leading ;)
#   lint_package_skip_re <id>       ERE over a relative path: source files a
#                                   directory count leaves out (an index module,
#                                   a package marker, generated stubs); "" for none
#   lint_error_text_re <id>         ERE over a code line with comments removed:
#                                   a branch on an error's message text (R13);
#                                   "" for a language whose linter config holds
#                                   it, or that has no pattern
#   lint_error_exposure_mode <id>   how error-exposure reads the language: re
#                                   (lint_error_exposure_re over each code
#                                   line), ast (lint_error_exposure_ast, which
#                                   needs python3), or "" for no check
#   lint_error_exposure_re <id>     ERE over a code line with comments removed:
#                                   an error's default text written into a
#                                   response, a status or a rendered view (R13
#                                   I1); lint_error_exposure_skip_re <id> the
#                                   lines that are log calls, never a finding
#   lint_error_exposure_ast         reads "path" lines on stdin and prints
#                                   "path TAB line TAB excerpt" for each error
#                                   text that flows into a response, an HTTP
#                                   exception or a template (Python, by AST)
#   lint_imports <id> <file>        the import specifiers of a source file, one
#                                   per line, in file order: a Go import path,
#                                   a Python module ("." first when relative;
#                                   "+a.b" for a name b of "from a import b",
#                                   which may be a submodule),
#                                   a JavaScript or TypeScript module specifier;
#                                   nothing for a language with no reader
#   lint_import_origin <id> <spec>  local, std, third-party or unknown: where an
#                                   import comes from, as boundaries reports it;
#                                   reads LINT_LOCAL_NAMES, the local module
#                                   roots lint_local_names <id> lists, and for
#                                   Python LINT_PY_STD, which
#                                   lint_py_std_load fills once
#   lint_py_submodule <spec> <origin>  exit 0 when a "+a.b" line of
#                                   lint_imports can name a module
#   lint_file_length_rule <id>      "<rule> in <config file>" when a linter config
#                                   at the repository root names a file-length
#                                   rule outside a comment, else
#                                   nothing. A named rule belongs to the linter:
#                                   its limit, its counting and whether it is on
#                                   are the repository's decision.
#   lint_file_length_setting <id> <rule>  the limit and the counting of the rule
#                                   that lint_file_length_rule named, read from
#                                   its config file as text: "<max> <skip
#                                   comments> <skip blanks>", each skip 1 or 0;
#                                   max is "-" when the config sets no whole
#                                   number above 0 that the reader finds
#   lint_setup_files                one line per recommended config under the
#                                   plugin's setup/: file TAB the tool that checks it
#   lint_setup_check <file> <setup dir> <work dir>  run that tool's own check of
#                                   the file; exit 0 when the tool accepts it
#   lint_file_length_proposal <id>  what would hold the limit in the
#                                   repository's linter: the rule, named after
#                                   the plugin's recommended config under setup/
#                                   that sets it, or the .ldd-lint.yaml entry when
#                                   the language's linter has no such rule
#   lint_doctor_linter <id>         the linter the doctor compares for the
#                                   language; "" when the plugin recommends none
#   lint_doctor_extensions <id>     the file extensions of a language with a
#                                   linter, without the dot, space-separated:
#                                   the ones lang_of_path gives that id
#   lint_config_names <linter>      the names of the config files that give
#                                   the linter its settings for the files of
#                                   their directory and below, space-separated;
#                                   "" when the linter reads one config for the
#                                   whole project (ESLint 9 resolves one config
#                                   from the working directory)
#   lint_config_file <linter> <path>  exit 0 when the file, of one of those
#                                   names, is a config of the linter: a
#                                   pyproject.toml only with a [tool.ruff section
#   lint_reports_settings <linter>  exit 0 when the linter reports the setting
#                                   of each rule, so the doctor compares values;
#                                   exit 1 when it reports only which rules run
#   lint_doctor <id> <setup dir> <file>  compare the repository's linter with
#                                   the plugin's recommended config for the
#                                   language. <file> is a source file of the
#                                   language, for a linter that resolves its
#                                   settings per file. Prints tab-separated
#                                   records, never an empty field:
#                                     note TAB <text>
#                                     config TAB <linter> TAB <path>
#                                     row TAB <linter> TAB <rule> TAB <state> TAB <recommended> TAB <current> TAB <source>
#                                   A config record names the repository's own
#                                   config file the linter read; there is none
#                                   when the linter read no file. The caller
#                                   writes its path relative to the working
#                                   directory (root_relative of ldd-lint.sh).
#                                   The rules: the ones the recommended config
#                                   enables, as the linter resolves it, beyond
#                                   the linter's default set, and the default
#                                   rules it names that the repository does not
#                                   run. state: runs · missing · limit looser
#                                   or limit stricter (the repository's setting
#                                   lets more code pass, or less, than the
#                                   recommended one) · options differ (the two
#                                   settings differ in a way that is not one
#                                   limit) · named (the rule is
#                                   named outside comments in the repository's
#                                   config; the linter was not asked) · cannot
#                                   verify: <why>. recommended and current: the
#                                   setting as the linter reports it, or "see
#                                   <file>: <key>" when the linter cannot report
#                                   it and a reader must look there, or "-".
#                                   source: linter (the linter said whether the
#                                   rule runs) or presence check (the rule was
#                                   found by name). An output the doctor cannot
#                                   read is "cannot verify", never an empty list.
#                                   A "cannot verify" row of rule "-" says that
#                                   the doctor cannot check the linter at all;
#                                   a row of a named rule says that it cannot
#                                   check that rule only
#   lint_cannot_local <state>       exit 0 when a "cannot verify" state names a
#                                   cause on this machine only: the linter is
#                                   not installed, or not on PATH

lint_comment_style() {
  case "$1" in
    python|ruby|shell) printf 'hash' ;;
    d)                 printf 'd' ;;
    *)                 printf 'c' ;;
  esac
}

lint_package_skip_re() {
  case "$1" in
    go)                    printf '%s' '(_gen|\.pb)\.go$' ;;
    python)                printf '%s' '(^|/)(__init__|conftest)\.py$|_pb2(_grpc)?\.py$' ;;
    typescript|javascript) printf '%s' '(^|/)index\.[cm]?[jt]sx?$|\.stories\.[cm]?[jt]sx?$' ;;
  esac
  return 0
}

# Go: a substring, prefix or equality test on err.Error(). Python: a test on
# str(e), repr(e) or e.args[0] of a name that holds an exception. A call's
# arguments may hold calls one level deep; the error text must be an argument
# of that call, not of a call after it. TypeScript leaves it to the
# no-restricted-syntax selectors of the recommended config.
lint_error_text_re() {
  local exc='(e|err|exc|error|ex|exception)'
  case "$1" in
    go)
      printf '%s' 'strings\.(Contains|HasPrefix|HasSuffix|EqualFold|Index)[A-Za-z]*\(([^()]|\([^()]*\))*\.Error\(\)|\.Error\(\)[[:space:]]*[!=]=|[!=]=[[:space:]]*[A-Za-z_][A-Za-z0-9_.]*\.Error\(\)' ;;
    python)
      printf '%s' "in[[:space:]]+(str|repr)\\($exc\\)|(str|repr)\\($exc\\)\\.(startswith|endswith|find|index|count)\\(|(str|repr)\\($exc\\)[[:space:]]*[!=]=|[!=]=[[:space:]]*(str|repr)\\($exc\\)|(^|[^A-Za-z0-9_])$exc\\.args\\[0\\][[:space:]]*[!=]=|[!=]=[[:space:]]*$exc\\.args\\[0\\]|re\\.(search|match|fullmatch)\\(([^()]|\\([^()]*\\))*(str|repr)\\($exc\\)" ;;
  esac
  return 0
}

# ---------- error exposure (R13 I1) ----------
# A tripwire: an error's default text written where a client reads it. A log
# line is not a trust boundary, so a line that is a log call never fires. The
# review's question on I1 judges what a pattern cannot see.
lint_error_exposure_mode() {
  case "$1" in
    go|typescript|javascript) printf 're' ;;
    python)                   printf 'ast' ;;
  esac
  return 0
}

# Go: http.Error, a gRPC status, a JSON or text body of gin, echo or fiber, a
# map or struct field named for an error, and a raw write to the response
# writer, each built from err.Error() (or, for a format call, from an err
# argument). TypeScript and JavaScript: an error's message or stack in a JSX
# expression, in res.send/json/end/write (Express, Fastify's reply), in
# Response.json or new Response, or in a Koa body; and an error's message as
# the value of a conditional or a fallback (err instanceof Error ? err.message
# : '...'), which a view keeps in state and then shows.
lint_error_exposure_re() {
  local ev='(e|err|error|ex|exc|exception|reason)'
  case "$1" in
    go)
      printf '%s' 'http\.Error\([^,]+,[^;]*\.Error\(\)|status\.(Error|New)\(codes\.[A-Za-z]+,[^;]*\.Error\(\)|status\.(Errorf|Newf)\(codes\.[A-Za-z]+,[^;]*,[[:space:]]*(err|e)[),]|\.(JSON|IndentedJSON|PureJSON|String|XML|AbortWithStatusJSON|AbortWithError|SendString)\([^;]*\.Error\(\)|"(error|err|message|msg|detail|details|reason)"[[:space:]]*:[[:space:]]*[A-Za-z_][A-Za-z0-9_.]*\.Error\(\)|(Error|Err|Message|Msg|Detail|Details|Reason)[[:space:]]*:[[:space:]]*[A-Za-z_][A-Za-z0-9_.]*\.Error\(\)|\.Write\(\[\]byte\([^;]*\.Error\(\)|(io\.WriteString|fmt\.Fprint[a-z]*)\((w|rw|resp|writer|c\.Writer|c\.Response\(\))[,)][^;]*(\.Error\(\)|,[[:space:]]*(err|e)[),])' ;;
    typescript|javascript)
      printf '%s' "(^|[^\$])\\{[[:space:]]*$ev\\??\\.(message|stack)[[:space:]]*\\}|(res|reply|response)\\.(status\\([^)]*\\)\\.|code\\([^)]*\\)\\.)?(send|json|end|write)\\((.*[^A-Za-z0-9_\$])?$ev\\??\\.(message|stack)([^A-Za-z0-9_\$]|\$)|(Response|NextResponse)\\.json\\((.*[^A-Za-z0-9_\$])?$ev\\??\\.(message|stack)([^A-Za-z0-9_\$]|\$)|new[[:space:]]+Response\\((.*[^A-Za-z0-9_\$])?$ev\\??\\.(message|stack)([^A-Za-z0-9_\$]|\$)|ctx\\.body[[:space:]]*=(.*[^A-Za-z0-9_\$])?$ev\\??\\.(message|stack)([^A-Za-z0-9_\$]|\$)|(\\?\\??|\\|\\|)[[:space:]]*$ev\\??\\.message([^A-Za-z0-9_\$]|\$)" ;;
  esac
  return 0
}

lint_error_exposure_skip_re() {
  case "$1" in
    # a logger receiver: a logger package or variable, or a field named for
    # one (s.logger.Error, h.log.Info); never a method name alone, which
    # would also match fmt.Errorf("...") wrapping an error into a response
    go)                    printf '%s' '(^|[^A-Za-z0-9_.])(log|slog|logger|logrus|zap|zerolog|klog|glog|l|lg|sugar)\.[A-Za-z]+\(|\.(log|logger|Log|Logger|lg|sugar)(\(\))?\.[A-Za-z]+\(|Fields\{' ;;
    # a logger call, or a throw, which wraps the text into a new error
    typescript|javascript) printf '%s' '(^|[^A-Za-z0-9_$])(console|logger|log|pino|winston)\.[A-Za-z]+\(|(^|[^A-Za-z0-9_$])throw[[:space:]]' ;;
  esac
  return 0
}

# LINT_EXPOSURE_PY: names bound by "except ... as <name>" in a function are
# its caught errors. A caught error's text is str() or repr() of it, an
# f-string or a format that holds it, its args or message, and anywhere the
# text of traceback.format_exc() or format_exception(). A finding is such
# text inside a sink: an HTTP exception or response (FastAPI, Starlette,
# Flask, Django, aiohttp), a template render, abort(), any call that takes a
# status, status_code or http_status keyword or a named status as an argument
# (HTTPStatus.NOT_FOUND, status.HTTP_404_NOT_FOUND: a house response helper or
# exception; a call to a log method such as error or info is not one, so a
# structured log line with a status field never fires), or a dict returned by a
# route handler (a function under a decorator named for an HTTP method or a
# route). A logging call is never a sink.
LINT_EXPOSURE_PY='
import ast, sys
SINKS = {"HTTPException", "JSONResponse", "PlainTextResponse", "HTMLResponse", "Response",
         "ORJSONResponse", "UJSONResponse", "abort", "jsonify", "make_response",
         "render_template", "render_template_string", "TemplateResponse", "render",
         "HttpResponse", "JsonResponse", "HttpResponseBadRequest", "HttpResponseServerError",
         "HttpResponseNotFound", "HttpResponseForbidden", "json_response",
         "HTTPBadRequest", "HTTPInternalServerError", "HTTPNotFound", "HTTPConflict",
         "WebSocketException", "HTTPError"}
ROUTE = {"get", "post", "put", "patch", "delete", "head", "options", "route", "api_route", "websocket"}
STATUS = {"status", "status_code", "http_status"}
LOG = {"debug", "info", "warning", "warn", "error", "exception", "critical", "fatal", "log", "msg"}
TB = {"format_exc", "format_exception", "format_exception_only", "format_tb"}
def name_of(f):
    if isinstance(f, ast.Name): return f.id
    if isinstance(f, ast.Attribute): return f.attr
    return ""
def tainted(node, caught):
    for n in ast.walk(node):
        if isinstance(n, ast.Call):
            fn = name_of(n.func)
            if fn in ("str", "repr", "format") and any(isinstance(a, ast.Name) and a.id in caught for a in n.args):
                return True
            if fn in TB: return True
        if isinstance(n, ast.FormattedValue) and isinstance(n.value, ast.Name) and n.value.id in caught:
            return True
        if isinstance(n, ast.BinOp) and isinstance(n.op, ast.Mod) and isinstance(n.left, ast.Constant) \
           and isinstance(n.left.value, str) and any(isinstance(x, ast.Name) and x.id in caught for x in ast.walk(n.right)):
            return True
        if isinstance(n, ast.Attribute) and n.attr in ("args", "message", "msg", "detail") \
           and isinstance(n.value, ast.Name) and n.value.id in caught:
            return True
    return False
def named_status(a):
    if not isinstance(a, ast.Attribute): return False
    base = name_of(a.value)
    return base == "HTTPStatus" or (base == "status" and a.attr.startswith("HTTP_"))
def route(fn):
    for d in fn.decorator_list:
        f = d.func if isinstance(d, ast.Call) else d
        if isinstance(f, ast.Attribute) and f.attr in ROUTE: return True
    return False
def scan(path, out):
    try:
        src = open(path, encoding="utf-8", errors="replace").read()
        tree = ast.parse(src, path)
    except (SyntaxError, ValueError, OSError):
        return
    lines = src.splitlines()
    seen = set()
    def hit(node):
        ln = node.lineno
        if ln in seen: return
        seen.add(ln)
        text = lines[ln - 1].strip()[:120] if ln <= len(lines) else ""
        out.append((path, ln, text))
    for fn in ast.walk(tree):
        if not isinstance(fn, (ast.FunctionDef, ast.AsyncFunctionDef)): continue
        caught = {h.name for h in ast.walk(fn) if isinstance(h, ast.ExceptHandler) and h.name}
        is_route = route(fn)
        for n in ast.walk(fn):
            if isinstance(n, ast.Call) and (name_of(n.func) in SINKS or (name_of(n.func) not in LOG and (any(k.arg in STATUS for k in n.keywords) or any(named_status(a) for a in n.args)))):
                if any(tainted(a, caught) for a in list(n.args) + [k.value for k in n.keywords]):
                    hit(n)
            elif is_route and isinstance(n, ast.Return) and isinstance(n.value, ast.Dict):
                if any(v is not None and tainted(v, caught) for v in n.value.values):
                    hit(n)
out = []
for p in sys.stdin.read().splitlines():
    if p: scan(p, out)
for path, ln, text in sorted(out):
    print(path + "\t" + str(ln) + "\t" + text)
'

lint_error_exposure_ast() {
  python3 -I -c "$LINT_EXPOSURE_PY"
}

# ---------- boundaries ----------
# lint_imports reads the file with comments removed, so an import named in a
# comment is not an import. Go reads only up to the first declaration, where
# its imports end. Python and TypeScript drop the text of long strings
# (triple-quoted, backtick), so an import named in a docstring is not one; a
# TypeScript static import must start its statement, so "import ... from"
# inside a quoted string is not one either, and a require() or import() call
# may put its module on the next line. Go: the path of each import line or import block
# item. Python: the module of "import a.b" (each name of a list) and of
# "from a.b import c"; a relative module keeps its dots. JavaScript and
# TypeScript: the specifier of import ... from, a bare import, export ...
# from, require() and import().
lint_imports() { # <id> <file>
  case "$1" in
    go)
      # Go puts every import before the first declaration, so the reader
      # stops there: a raw string below it that holds an import line is never
      # read. A path may be quoted with double quotes or backticks.
      lint_strip_comments c "$2" | awk -v bq='`' '
        !block && /^(func|var|const|type)([[:space:](]|$)/ { exit }
        /^[[:space:]]*import[[:space:]]*\(/ { block = 1; next }
        block && /^[[:space:]]*\)/ { block = 0; next }
        block || /^[[:space:]]*import[[:space:]]/ {
          if (match($0, /"[^"]+"/)) print substr($0, RSTART + 1, RLENGTH - 2)
          else if (match($0, bq "[^" bq "]+" bq)) print substr($0, RSTART + 1, RLENGTH - 2)
        }' ;;
    python)
      # "from a import b" may import the submodule a.b: each name b of an
      # absolute module also gives the line "+a.b", which boundaries keeps
      # only when a.b can be a module. A parenthesised list may span lines.
      lint_strip_comments hash "$2" 1 | awk '
        function names(m, r,   n, i, p, parts) {
          sub(/\).*$/, "", r); sub(/;.*$/, "", r)
          n = split(r, parts, ",")
          for (i = 1; i <= n; i++) {
            p = parts[i]; sub(/^[[:space:]]+/, "", p); sub(/[[:space:]].*$/, "", p)
            if (p ~ /^[A-Za-z_][A-Za-z0-9_]*$/) print "+" m "." p
          }
        }
        inlist { names(mod, $0); if ($0 ~ /\)/) inlist = 0; next }
        /^[[:space:]]*from[[:space:]]+[.A-Za-z_]/ {
          s = $0; sub(/^[[:space:]]*from[[:space:]]+/, "", s); m = s; sub(/[[:space:]].*$/, "", m); print m
          if (m ~ /^\./ || !sub(/^[^[:space:]]+[[:space:]]+import[[:space:]]*/, "", s)) next
          if (s ~ /^\(/) { sub(/^\(/, "", s); if (s !~ /\)/) { mod = m; inlist = 1 } }
          names(m, s); next
        }
        /^[[:space:]]*import[[:space:]]+[A-Za-z_]/ {
          s = $0; sub(/^[[:space:]]*import[[:space:]]+/, "", s); sub(/[;(].*$/, "", s)
          n = split(s, parts, ",")
          for (i = 1; i <= n; i++) { p = parts[i]; sub(/^[[:space:]]+/, "", p); sub(/[[:space:]].*$/, "", p); if (p != "") print p }
        }' ;;
    typescript|javascript)
      # a static import starts its statement (import ... from, a bare import,
      # export ... from, or the "} from" line of a multi-line import); a
      # require() or import() call may sit anywhere in an expression
      lint_strip_comments c "$2" 1 | awk -v q="'" '
        function spec(s) { sub("^[^\"" q "]*[\"" q "]", "", s); sub("[\"" q "].*$", "", s); return s }
        /^[[:space:]]*(import|export)[[:space:]]/ || /^[[:space:]]*}[[:space:]]*from[[:space:]]*["\047]/ {
          s = $0
          if (match(s, /(^|[^A-Za-z0-9_$.])from[[:space:]]*["\047][^"\047]+["\047]/)) { print spec(substr(s, RSTART, RLENGTH)); s = substr(s, RSTART + RLENGTH) }
          else if (match(s, /^[[:space:]]*import[[:space:]]*["\047][^"\047]+["\047]/)) { print spec(substr(s, RSTART, RLENGTH)); s = substr(s, RSTART + RLENGTH) }
        }
        # a call whose module is on the next line: join the two lines
        carry != "" { $0 = carry " " $0; carry = "" }
        /(^|[^A-Za-z0-9_$.])(require|import)[[:space:]]*\([[:space:]]*$/ { carry = $0; next }
        { s = $0
          while (match(s, /(^|[^A-Za-z0-9_$.])(require|import)[[:space:]]*\([[:space:]]*["\047][^"\047]+["\047]/)) {
            print spec(substr(s, RSTART, RLENGTH)); s = substr(s, RSTART + RLENGTH)
          } }' ;;
  esac
  return 0
}

# lint_local_names <id> — the names that mark an import as local, one per
# line. Go: the module path of each go.mod of the repository. Python: each
# name directly under an import root (the repository root, src/, a directory
# with a pyproject.toml, setup.py or setup.cfg). JavaScript and TypeScript: the path aliases of a
# tsconfig or jsconfig at the root, exact or wildcard ("@/x", "~/x" and "#x"
# are always local).
lint_local_names() { # <id>
  case "$1" in
    go)
      list_repo | grep -E '(^|/)go\.mod$' | while IFS= read -r m; do
        awk '$1 == "module" { print $2; exit }' "./$m"
      done ;;
    python)
      awk -F'\t' '$1 == "python" { print $2 }' "$INVENTORY" "$SCOPE" | LC_ALL=C sort -u > "$LINT_TMP/py-files"
      # the import roots: the repository root, src/, and each directory that
      # holds a pyproject.toml, setup.py or setup.cfg; a name directly under a
      # root is local
      { printf '.\nsrc\n'
        list_repo | grep -E '(^|/)(pyproject\.toml|setup\.py|setup\.cfg)$' | while IFS= read -r m; do dir_of "$m"; done
      } | LC_ALL=C sort -u > "$LINT_TMP/py-roots"
      # a nested package's name is not a root name: shop/http/ must not make
      # "import http.client" local
      awk 'NR == FNR { root[$0] = 1; next }
        { n = split($0, c, "/"); d = "."
          for (i = 1; i <= n; i++) {
            name = c[i]; if (i == n) sub(/\.py$/, "", name)
            if (d in root) print name
            d = (d == ".") ? c[i] : d "/" c[i]
          } }' "$LINT_TMP/py-roots" "$LINT_TMP/py-files" ;;
    typescript|javascript)
      for f in tsconfig.json jsconfig.json tsconfig.base.json; do
        [[ -f "$f" ]] || continue
        # each key of "paths", exact ("@client") or wildcard ("@w/*", read as "@w")
        tr -d '\n' < "$f" | awk '{
          s = $0; p = index(s, "\"paths\""); if (!p) exit
          s = substr(s, p + 7); s = substr(s, index(s, "{") + 1); d = 1; out = ""
          for (i = 1; i <= length(s) && d > 0; i++) { c = substr(s, i, 1); if (c == "{") d++; if (c == "}") d--; if (d == 1) out = out c }
          while (match(out, /"[^"]+"[[:space:]]*:/)) {
            k = substr(out, RSTART + 1, RLENGTH - 1); sub(/"[[:space:]]*:$/, "", k); sub(/\/?\*$/, "", k)
            if (k != "") print k
            out = substr(out, RSTART + RLENGTH)
          } }'
      done ;;
  esac | awk 'NF && !seen[$0]++'
}

# The modules of the Python standard library, from the python3 on PATH; the
# list stays empty without one, and every non-local module is then unknown.
LINT_PY_STD=""
LINT_PY_STD_SUB=""
LINT_PY_STD_READ=0
LINT_NODE_STD=" assert async_hooks buffer child_process cluster console constants crypto dgram diagnostics_channel dns domain events fs http http2 https inspector module net os path perf_hooks process punycode querystring readline repl stream string_decoder sys timers tls trace_events tty url util v8 vm wasi worker_threads zlib "

# lint_py_std_load — fill LINT_PY_STD once. Call it directly, never in a
# command substitution: a subshell would drop the list, and each import would
# start python3 again.
lint_py_std_load() {
  (( LINT_PY_STD_READ )) && return 0
  LINT_PY_STD_READ=1
  local out
  # line 1: the top-level modules; line 2: the submodules of each standard
  # package, found on disk with no import
  out=$(python3 -I -c '
import sys, os, pkgutil, importlib.util, sysconfig
# Python 3.9 and older have no stdlib_module_names: list the stdlib directory
# and lib-dynload, which holds the native modules (_ssl, _sqlite3)
lib = sysconfig.get_paths()["stdlib"]
top = sorted(getattr(sys, "stdlib_module_names", None) or (
    set(sys.builtin_module_names)
    | {m.name for m in pkgutil.iter_modules([lib, os.path.join(lib, "lib-dynload")])}))
sub = []
# walk(paths, prefix) — every module below a package, nested ones included,
# read from its directories with no import
def walk(paths, prefix):
    for m in pkgutil.iter_modules(paths):
        sub.append(prefix + m.name)
        if m.ispkg and hasattr(m.module_finder, "path"):
            walk([os.path.join(m.module_finder.path, m.name)], prefix + m.name + ".")
for n in top:
    try:
        spec = importlib.util.find_spec(n)
    except Exception:
        continue
    if spec and spec.submodule_search_locations:
        walk(spec.submodule_search_locations, n + ".")
print(" ".join(top))
print(" ".join(sub))' 2>/dev/null || true)
  LINT_PY_STD=$(sed -n 1p <<< "$out"); LINT_PY_STD_SUB=$(sed -n 2p <<< "$out")
  [[ -n "$LINT_PY_STD" ]] && LINT_PY_STD=" $LINT_PY_STD "
  [[ -n "$LINT_PY_STD_SUB" ]] && LINT_PY_STD_SUB=" $LINT_PY_STD_SUB "
  return 0
}

# lint_py_submodule <spec> <origin> — exit 0 when the "+a.b" line of
# lint_imports names a standard submodule that exists. A third-party or local
# name is not kept: without the package on disk the reader cannot tell a
# submodule from a function, and the module of the line already names it.
lint_py_submodule() {
  [[ "$2" == std && "$LINT_PY_STD_SUB" == *" $1 "* ]]
}

lint_import_origin() { # <id> <spec>
  local id="$1" s="$2" top l
  case "$id" in
    go)
      while IFS= read -r l; do
        [[ -n "$l" ]] || continue
        [[ "$s" == "$l" || "$s" == "$l/"* ]] && { printf 'local'; return 0; }
      done <<< "$LINT_LOCAL_NAMES"
      top=${s%%/*}
      if [[ "$top" == *.* ]]; then printf 'third-party'; else printf 'std'; fi ;;
    python)
      [[ "$s" == .* ]] && { printf 'local'; return 0; }
      top=${s%%.*}
      printf '%s\n' "$LINT_LOCAL_NAMES" | grep -qxF -- "$top" && { printf 'local'; return 0; }
      if [[ -z "$LINT_PY_STD" ]]; then printf 'unknown'
      elif [[ "$LINT_PY_STD" == *" $top "* ]]; then printf 'std'
      else printf 'third-party'; fi ;;
    typescript|javascript)
      case "$s" in
        .*|/*|@/*|~/*|\#*) printf 'local'; return 0 ;;
        node:*) printf 'std'; return 0 ;;
      esac
      while IFS= read -r l; do
        [[ -n "$l" ]] || continue
        [[ "$s" == "$l" || "$s" == "$l/"* ]] && { printf 'local'; return 0; }
      done <<< "$LINT_LOCAL_NAMES"
      top=${s%%/*}
      if [[ "$LINT_NODE_STD" == *" $top "* ]]; then printf 'std'; else printf 'third-party'; fi ;;
    *) printf 'unknown' ;;
  esac
}

# _lint_config_style <config file> — how that config format writes a comment
_lint_config_style() {
  case "$1" in
    *.yaml|*.yml|*.toml) printf 'hash' ;;
    *.cfg|*.ini|.pylintrc|pylintrc) printf 'ini' ;;
    *) printf 'c' ;;
  esac
}

# _lint_names <ERE> <file>... — print the first file whose text outside its
# comments matches the pattern
_lint_names() {
  local re="$1" f p; shift
  for f in "$@"; do
    [[ -f "$f" ]] || continue
    p="./$f"; [[ "$f" == /* ]] && p="$f"
    lint_strip_comments "$(_lint_config_style "$f")" "$p" 2>/dev/null | grep -qE -- "$re" && { printf '%s' "$f"; return 0; }
  done
  return 1
}

# The ESLint configs a repository root may hold. eslint.config.ldd.mjs is the
# plugin's recommended fragment: a repository that adopts it keeps it beside
# eslint.config.js and imports it.
LINT_ESLINT_CONFIGS=(eslint.config.js eslint.config.mjs eslint.config.cjs eslint.config.ts eslint.config.mts eslint.config.cts
                     eslint.config.ldd.mjs .eslintrc .eslintrc.js .eslintrc.cjs .eslintrc.json .eslintrc.yml .eslintrc.yaml)

lint_file_length_rule() {
  local f
  case "$1" in
    go)
      f=$(_lint_names 'file-length-limit' .golangci.yaml .golangci.yml .golangci.toml .golangci.json) \
        && printf 'revive file-length-limit in %s' "$f" ;;
    typescript|javascript)
      if f=$(_lint_names 'sonarjs/max-lines([^-a-zA-Z]|$)' "${LINT_ESLINT_CONFIGS[@]}"); then
        printf 'sonarjs/max-lines in %s' "$f"
      elif f=$(_lint_names '(^|[^-/a-zA-Z])max-lines([^-a-zA-Z]|$)' "${LINT_ESLINT_CONFIGS[@]}"); then
        printf 'max-lines in %s' "$f"
      fi ;;
    python)
      f=$(_lint_names '^[[:space:]]*max-module-lines[[:space:]]*=' pyproject.toml .pylintrc pylintrc setup.cfg tox.ini) \
        && printf 'pylint max-module-lines in %s' "$f" ;;
  esac
  return 0
}

# _lint_entry_block <file> <anchor ERE> — the text of the config entry that
# the anchor names, comments removed, on one line: the rest of the anchor's
# line, then the lines under it, until a line that starts the next rule (a
# "name" key), a TOML table header, or a line indented less than the anchor's.
# Exit 1 when the config has no such entry.
_lint_entry_block() {
  local f="$1" p="./$1"; [[ "$f" == /* ]] && p="$f"
  lint_strip_comments "$(_lint_config_style "$f")" "$p" 2>/dev/null | awk -v anchor="$2" -v q="'" '
    function indent(s) { match(s, /^[ \t]*/); return RLENGTH }
    BEGIN { name = "name[\"" q "]?[ \t]*[:=]" }
    !found {
      if (match($0, anchor)) {
        found = 1; ind = indent($0); out = substr($0, RSTART + RLENGTH)
        if (match(out, name)) out = substr(out, 1, RSTART - 1)
      }
      next
    }
    /^[ \t]*$/ { next }
    indent($0) < ind { exit }
    $0 ~ ("^[ \t]*-?[ \t]*[\"" q "]?" name) { exit }
    /^[ \t]*\[\[?[A-Za-z]/ { exit }
    { out = out " , " $0 }
    END { if (!found) exit 1; print out }'
}

# _lint_entry_brackets <file> <anchor ERE> — the "[...]" that follows the
# first mention of the anchor in a config where a bracket follows (a rule
# written as ["error", {...}]), comments removed, on one line. Exit 1 when no
# mention is followed by a bracket: a rule set to a bare severity has no
# options to read.
_lint_entry_brackets() {
  local f="$1" p="./$1"; [[ "$f" == /* ]] && p="$f"
  lint_strip_comments "$(_lint_config_style "$f")" "$p" 2>/dev/null | awk -v anchor="$2" '
    { text = text $0 "\n" }
    END {
      while (match(text, anchor)) {
        text = substr(text, RSTART + RLENGTH)
        s = text; sub(/^[ \t\n]*[:,]?[ \t\n]*/, "", s)
        if (substr(s, 1, 1) != "[") continue
        depth = 0
        for (i = 1; i <= length(s); i++) {
          c = substr(s, i, 1)
          if (c == "[") depth++
          else if (c == "]" && --depth == 0) { out = substr(s, 1, i); gsub(/\n/, " ", out); print out; exit }
        }
      }
      exit 1
    }'
}

# _lint_opt_number <text> <key ERE> — the whole number after <key>: or <key>=;
# nothing when a value goes on past its digits (1_000, 400 + 200, 400.5)
_lint_opt_number() {
  local re="(^|[^a-z0-9_-])$2[\"']?[[:space:]]*[:=][[:space:]]*[\"']?([0-9]+)[\"']?[[:space:]]*([],}]|\$)"
  [[ "$1" =~ $re ]] && printf '%s' "${BASH_REMATCH[2]}"
  return 0
}

# _lint_opt_true <text> <key ERE> — exit 0 when <key> is set to true
_lint_opt_true() {
  local re="(^|[^a-z0-9_-])$2[\"']?[[:space:]]*[:=][[:space:]]*[\"']?true"
  [[ "$1" =~ $re ]]
}

# What each linter counts, as far as its config says:
#   revive file-length-limit  every line, unless skipComments or skipBlankLines
#                             is set (golangci-lint takes both in kebab case)
#   pylint max-module-lines   every line; it has no skip option
#   ESLint max-lines          every line, unless skipComments or skipBlankLines
#                             is set; a bare number is the limit
#   sonarjs/max-lines         the lines of code: a blank line and a line that
#                             holds only a comment are not counted (the S138
#                             helper of eslint-plugin-sonarjs 3.0.7 skips both,
#                             and the rule has no skip option)
lint_file_length_setting() { # <id> <"<rule> in <config file>">
  local id="$1" f="${2##* in }" name="${2% in *}" t="" max="" sc=0 sb=0 re
  case "$id" in
    go)
      t=$(_lint_entry_block "$f" 'file-length-limit' | tr 'A-Z' 'a-z')
      max=$(_lint_opt_number "$t" 'max')
      _lint_opt_true "$t" 'skip[-_]?comments' && sc=1
      _lint_opt_true "$t" 'skip[-_]?blank[-_]?lines' && sb=1 ;;
    typescript|javascript)
      case "$name" in
        sonarjs/max-lines)
          t=$(_lint_entry_brackets "$f" 'sonarjs/max-lines([^-a-zA-Z]|$)' | tr 'A-Z' 'a-z')
          max=$(_lint_opt_number "$t" 'maximum'); sc=1; sb=1 ;;
        *)
          t=$(_lint_entry_brackets "$f" '(^|[^-/a-zA-Z])max-lines([^-a-zA-Z]|$)' | tr 'A-Z' 'a-z')
          max=$(_lint_opt_number "$t" 'max')
          re='^\[[^,]*,[[:space:]]*([0-9]+)[[:space:]]*([],]|$)'
          [[ -n "$max" || ! "$t" =~ $re ]] || max="${BASH_REMATCH[1]}"
          _lint_opt_true "$t" 'skipcomments' && sc=1
          _lint_opt_true "$t" 'skipblanklines' && sb=1 ;;
      esac ;;
    python)
      max=$(lint_strip_comments "$(_lint_config_style "$f")" "./$f" 2>/dev/null \
        | sed -n 's/^[[:space:]]*max-module-lines[[:space:]]*=[[:space:]]*\([0-9][0-9]*\)[[:space:]]*$/\1/p' | head -1) ;;
  esac
  [[ "$max" =~ ^[0-9]+$ ]] && (( max > 0 )) || { max="-"; sc=0; sb=0; }
  printf '%s %s %s' "$max" "$sc" "$sb"
  return 0
}

lint_setup_files() {
  printf 'golangci.yaml\tgolangci-lint\n'
  printf 'ruff.toml\truff\n'
  printf 'eslint.config.ldd.mjs\tnode\n'
}

lint_setup_check() { # <file> <setup dir> <work dir>
  case "$1" in
    golangci.yaml)         golangci-lint config verify -c "$2/$1" ;;
    ruff.toml)             printf 'x = 1\n' > "$3/ldd_setup_check.py" && (cd "$3" && ruff check --no-cache --config "$2/$1" ldd_setup_check.py) ;;
    eslint.config.ldd.mjs) node --check "$2/$1" ;;
    *)                     return 2 ;;
  esac
}

lint_file_length_proposal() {
  case "$1" in
    go)                    printf "a setting to propose, never to add on your own: revive file-length-limit, as the plugin's setup/golangci.yaml sets it" ;;
    typescript|javascript) printf "a setting to propose, never to add on your own: sonarjs/max-lines, as the plugin's setup/eslint.config.ldd.mjs sets it" ;;
    python)                printf "ruff has no file-length rule, so this script holds the limit; a .ldd-lint.yaml entry file_max_lines: <n> states another" ;;
    *)                     printf "no linter rule is known for %s; a .ldd-lint.yaml entry file_max_lines: <n> states another limit" "$1" ;;
  esac
}

# ---------- doctor ----------
lint_doctor_linter() {
  case "$1" in
    go)                    printf 'golangci-lint' ;;
    python)                printf 'ruff' ;;
    typescript|javascript) printf 'eslint' ;;
  esac
  return 0
}

lint_config_names() {
  case "$1" in
    ruff) printf '%s' 'ruff.toml .ruff.toml pyproject.toml' ;;
  esac
  return 0
}

lint_config_file() {
  case "$1:${2##*/}" in
    ruff:pyproject.toml) grep -q '^\[tool\.ruff' "./$2" 2>/dev/null ;;
    *)                   return 0 ;;
  esac
}

lint_doctor_extensions() {
  case "$1" in
    go)         printf 'go' ;;
    python)     printf 'py' ;;
    typescript) printf 'ts tsx' ;;
    javascript) printf 'js jsx mjs cjs' ;;
  esac
  return 0
}

lint_reports_settings() {
  case "$1" in
    golangci-lint) return 1 ;;
  esac
  return 0
}

# lint_doctor <id> <setup dir> <file> [config] — the doctor's lines for the
# language's linter. A config is the file to compare in place of the
# repository's own: the linter reads it for the settings, for its own config
# check and for the rules that run, and the lines name it.
lint_doctor() {
  local cfg="${4:-}" t
  if [[ -n "$cfg" && ! -f "$cfg" ]]; then
    _lint_doctor_cannot "$(lint_doctor_linter "$1")" "the agreed config $cfg does not exist"
    return 0
  fi
  # Under the caller's LINT_TMP when it sets one, so its exit trap removes it
  t=$(mktemp -d "${LINT_TMP:-${TMPDIR:-/tmp}}/ldd-doctor.XXXXXX")
  case "$1" in
    go)                    _lint_doctor_golangci "$2/golangci.yaml" "$t" "$cfg" ;;
    python)                _lint_doctor_ruff "$2/ruff.toml" "$3" "$t" "$cfg" ;;
    typescript|javascript) _lint_doctor_eslint "$2/eslint.config.ldd.mjs" "$3" "$t" "$cfg" ;;
  esac
  rm -rf "$t"
}

_lint_doctor_cannot() { # <linter> <why>
  printf 'row\t%s\t-\tcannot verify: %s\t-\t-\tlinter\n' "$1" "$2"
}

# lint_cannot_local <state> — exit 0 when a "cannot verify" state names a cause
# on this machine only: the linter is not installed, or not on PATH. The other
# causes (the linter rejects a config, the agreed config is gone) are the same
# in every clone.
lint_cannot_local() {
  case "$1" in
    "cannot verify: golangci-lint is not installed"*) return 0 ;;
    "cannot verify: ruff is not on PATH"*)            return 0 ;;
    "cannot verify: eslint is not installed"*)        return 0 ;;
  esac
  return 1
}

# _lint_first_error <file> — the first line of a linter's stderr that names an
# error, else its first line, on one line
_lint_first_error() {
  { grep -m1 -iE 'error' "$1" || head -1 "$1"; } | tr '\t' ' '
}

# _lint_doctor_sets <recommended> <default> <repository> <recommended config>
# — "rule TAB runs" or "rule TAB missing" for every rule the recommended set
# enables beyond the linter's default set, and for every default rule the
# recommended config names outside comments that the repository does not run.
# Each of the first three files holds one rule per line, sorted with LC_ALL=C.
_lint_doctor_sets() {
  local r
  { LC_ALL=C comm -23 "$1" "$2"
    LC_ALL=C comm -12 "$1" "$2" | LC_ALL=C comm -23 - "$3" | while IFS= read -r r; do
      _lint_names "(^|[^A-Za-z0-9_-])$r([^A-Za-z0-9_-]|\$)" "$4" >/dev/null && printf '%s\n' "$r"
    done; } \
    | LC_ALL=C sort -u | while IFS= read -r r; do
      if grep -qxF -- "$r" "$3"; then printf '%s\truns\n' "$r"; else printf '%s\tmissing\n' "$r"; fi
    done
}

# golangci-lint reports which linters a config enables, never their settings.
# A setting of the recommended config is "see <file>: <key>" on both sides.

# _lint_golangci_names <file> — the linter names of a "linters --json"
# output's Enabled list, sorted
_lint_golangci_names() {
  tr -d '\n' < "$1" | sed 's/"Disabled":.*//' | grep -oE '"name":"[^"]+"' | sed 's/^"name":"//; s/"$//' | LC_ALL=C sort -u
}

# _lint_golangci_alternative <linter> — a linter the recommended config
# accepts in its place (its own comment says to enable one of the two)
_lint_golangci_alternative() {
  case "$1" in
    gocyclo) printf 'cyclop' ;;
  esac
  return 0
}

# _lint_golangci_tuned <config> <linter> — exit 0 when the config has a
# settings block for the linter
_lint_golangci_tuned() {
  lint_strip_comments hash "$1" | grep -qE -- "^[[:space:]]+$2:[[:space:]]*$"
}

# _lint_revive_rules <config> — "rule TAB 1" for a revive rule with
# arguments, "rule TAB 0" for one without, for every rule the config's revive
# block names
_lint_revive_rules() {
  lint_strip_comments hash "$1" | awk -v q="'" '
    function indent(s) { match(s, /^ */); return RLENGTH }
    /^[ \t]*$/ { next }
    inrev && indent($0) <= revind { inrev = 0; if (name != "") print name "\t0"; name = "" }
    /^[ \t]+revive:[ \t]*$/ { inrev = 1; revind = indent($0); next }
    !inrev { next }
    name != "" { print name "\t" ($0 ~ /^[ \t]+arguments:/ ? 1 : 0); name = "" }
    /^[ \t]*-[ \t]*name:[ \t]*/ { name = $0; sub(/^[ \t]*-[ \t]*name:[ \t]*/, "", name); gsub("[\"" q " \t]", "", name) }
    END { if (name != "") print name "\t0" }'
}

# _lint_golangci <chosen config> <arguments> — runs the linter, with -c <chosen
# config> when there is one
_lint_golangci() {
  local c="$1"; shift
  if [[ -n "$c" ]]; then golangci-lint "$@" -c "$c"; else golangci-lint "$@"; fi
}

# _lint_golangci_default — the config file the linter finds from this
# directory up, nothing when it finds none
_lint_golangci_default() {
  golangci-lint config path --json 2>/dev/null | sed -n 's/.*"path":"\([^"]*\)".*/\1/p'
}

# _lint_golangci_who — the binary on PATH and its version, as the doctor's
# note names them, so a reader can compare them with a version the project pins
_lint_golangci_who() {
  local v
  v=$(golangci-lint version --short 2>/dev/null | head -1)
  printf 'golangci-lint %s, version %s' "$(command -v golangci-lint)" "${v:-unknown}"
}

_lint_doctor_golangci() { # <recommended config> <work dir> [chosen config]
  local rec="$1" t="$2" chosen="${3:-}" out cfg dflt="" r re state tuned rv cv here alt held why who which="the repository config"
  command -v golangci-lint >/dev/null 2>&1 || { _lint_doctor_cannot golangci-lint "golangci-lint is not installed"; return 0; }
  who=$(_lint_golangci_who)
  golangci-lint linters --json -c "$rec" > "$t/rec.json" 2> "$t/err" \
    || { _lint_doctor_cannot golangci-lint "golangci-lint cannot run with the recommended config: $(_lint_first_error "$t/err")"; return 0; }
  golangci-lint linters --json --no-config > "$t/def.json" 2> "$t/err" \
    || { _lint_doctor_cannot golangci-lint "the linter fails with no config: $(_lint_first_error "$t/err")"; return 0; }
  if [[ -n "$chosen" ]]; then
    cfg="$chosen"; which="the chosen config"; dflt=$(_lint_golangci_default)
    [[ -z "$dflt" ]] || dflt=$(root_relative "$dflt")
  else
    # "path" is "" when the linter finds no config from this directory up
    out=$(golangci-lint config path --json 2>/dev/null) \
      || { _lint_doctor_cannot golangci-lint "the linter cannot say which config it reads"; return 0; }
    case "$out" in
      *'"path":'*) cfg=$(printf '%s' "$out" | sed -n 's/.*"path":"\([^"]*\)".*/\1/p')
                   [[ -z "$cfg" ]] || cfg=$(root_relative "$cfg") ;;
      *) _lint_doctor_cannot golangci-lint "cannot read the linter's answer to which config it reads"; return 0 ;;
    esac
  fi
  if [[ -n "$cfg" ]]; then
    # A schema failure is a rejection. Any other failure (no network for the
    # schema, for example) leaves the check unanswered: a note says so, with
    # the linter's message, and the doctor goes on.
    if ! _lint_golangci "$chosen" config verify > /dev/null 2> "$t/err"; then
      if grep -q '^jsonschema:' "$t/err"; then
        why=$(grep -m1 '^jsonschema:' "$t/err" | tr '\t' ' ')
        _lint_doctor_cannot golangci-lint "$which fails the linter's check: $why"
        return 0
      fi
      printf 'note\tgolangci-lint did not check the config: %s\n' "$(_lint_first_error "$t/err")"
    fi
    _lint_golangci "$chosen" linters --json > "$t/repo.json" 2> "$t/err" \
      || { _lint_doctor_cannot golangci-lint "the linter rejects $cfg: $(_lint_first_error "$t/err")"; return 0; }
    [[ -f "$cfg" ]] && printf 'config\tgolangci-lint\t%s\n' "$cfg"
    [[ -n "$dflt" && "$dflt" != "$cfg" && -f "$dflt" ]] && printf 'config\tgolangci-lint\t%s\n' "$dflt"
    printf 'note\t%s, %s %s; the linter reports which linters run, not their settings; revive rules are found by name, so enable-all-rules and a disabled rule are not seen\n' "$who" "$which" "$cfg"
    here="see $cfg"
  else
    cp "$t/def.json" "$t/repo.json"
    printf 'note\t%s, no repository config: the linter runs its default set\n' "$who"
    here="the linter's default"
  fi
  _lint_golangci_names "$t/rec.json" > "$t/rec"
  _lint_golangci_names "$t/def.json" > "$t/def"
  _lint_golangci_names "$t/repo.json" > "$t/repo"
  [[ -s "$t/rec" && -s "$t/def" ]] \
    || { _lint_doctor_cannot golangci-lint "cannot read the linter's list of the linters it runs"; return 0; }
  _lint_doctor_sets "$t/rec" "$t/def" "$t/repo" "$rec" | while IFS=$'\t' read -r r state; do
    rv=-; cv=-; alt=$(_lint_golangci_alternative "$r"); held="$r"
    if [[ "$state" == missing && -n "$alt" ]] && grep -qxF -- "$alt" "$t/repo"; then
      state=runs; held="$alt"
    fi
    if _lint_golangci_tuned "$rec" "$r"; then
      rv="see $rec: linters.settings.$r"
      [[ "$state" == runs && -n "$cfg" ]] && cv="see $cfg: linters.settings.$held, the linter's default when absent"
      [[ "$state" == runs && -z "$cfg" ]] && cv="the linter's default"
    fi
    [[ "$held" != "$r" ]] && cv="$held runs in its place; $cv"
    printf 'row\tgolangci-lint\t%s\t%s\t%s\t%s\tlinter\n' "$r" "$state" "$rv" "$cv"
  done
  grep -qxF revive "$t/rec" || return 0
  # The linter cannot say which revive rules run: a rule the repository's
  # config names outside comments is "named". The name field reads alike in
  # YAML (name: r), TOML (name = "r") and JSON ("name": "r").
  _lint_revive_rules "$rec" | while IFS=$'\t' read -r r tuned; do
    rv=-; cv=-; state=missing
    re="(^|[^A-Za-z0-9_-])[\"']?name[\"']?[[:space:]]*[:=][[:space:]]*[\"']?$r[\"']?([[:space:],}]|$)"
    grep -qxF revive "$t/repo" && [[ -n "$cfg" ]] && _lint_names "$re" "$cfg" >/dev/null && state=named
    if [[ "$tuned" == 1 ]]; then
      rv="see $rec: linters.settings.revive.rules, name $r"
      [[ "$state" == named ]] && cv="$here: linters.settings.revive.rules, name $r"
    fi
    printf 'row\tgolangci-lint\trevive %s\t%s\t%s\t%s\tpresence check\n' "$r" "$state" "$rv" "$cv"
  done
}

# ruff reports the rules it runs and every setting, resolved per file.

# _lint_ruff_rules <file> — the rule codes of a --show-settings output's
# linter.rules.enabled list, sorted
_lint_ruff_rules() {
  awk '/^linter\.rules\.enabled = \[\]/ { exit }
       /^linter\.rules\.enabled = \[/ { f = 1; next }
       f && /^\]/ { exit }
       f' "$1" | grep -oE '\([A-Z]+[0-9]+\)' | tr -d '()' | LC_ALL=C sort -u
}

# _lint_ruff_value <file> <key> — the value of linter.<key> in a
# --show-settings output
_lint_ruff_value() {
  awk -v k="linter.$2" '$1 == k && $2 == "=" { print $3; exit }' "$1"
}

# _lint_ruff_setting <code> — the setting that holds the rule's limit. Each is
# a maximum: a larger value lets more code pass.
_lint_ruff_setting() {
  case "$1" in
    C901)    printf 'mccabe.max_complexity' ;;
    PLR0911) printf 'pylint.max_returns' ;;
    PLR0912) printf 'pylint.max_branches' ;;
    PLR0913) printf 'pylint.max_args' ;;
    PLR0915) printf 'pylint.max_statements' ;;
    PLR1702) printf 'pylint.max_nested_blocks' ;;
  esac
  return 0
}

# _lint_limit_state <recommended> <current> — of a maximum: "runs" when the
# two are equal, "limit looser" when the current one is larger, "limit
# stricter" when it is smaller; "options differ" when one is not a whole number
_lint_limit_state() {
  if [[ "$1" == "$2" ]]; then printf 'runs'
  elif [[ ! "$1" =~ ^[0-9]+$ || ! "$2" =~ ^[0-9]+$ ]]; then printf 'options differ'
  elif (( $2 > $1 )); then printf 'limit looser'
  else printf 'limit stricter'; fi
}

# _lint_ruff_show <bin> <chosen config> <file> — the settings ruff resolves for
# the file, with --config <chosen config> when there is one
_lint_ruff_show() {
  if [[ -n "$2" ]]; then "$1" check --no-cache --color never --show-settings --config "$2" "$3"
  else "$1" check --no-cache --color never --show-settings "$3"; fi
}

# _lint_ruff_path <show-settings output> — its settings path, relative to the
# working directory (root_relative of ldd-lint.sh); nothing when ruff names none
_lint_ruff_path() {
  local p
  p=$(sed -n 's/^Settings path: "\(.*\)"$/\1/p' "$1")
  [[ -z "$p" ]] || root_relative "$p"
}

_lint_doctor_ruff() { # <recommended config> <file> <work dir> [chosen config]
  local rec="$1" f="./$2" t="$3" chosen="${4:-}" bin sp dflt="" from which="the repository's config" r state key rv cv a b
  bin=$(command -v ruff) || { _lint_doctor_cannot ruff "ruff is not on PATH; put the project's ruff on PATH (for example, activate the project's virtual environment) and run again"; return 0; }
  [[ -n "$2" ]] || { _lint_doctor_cannot ruff "no source file to resolve the settings for"; return 0; }
  "$bin" check --no-cache --color never --show-settings --config "$rec" "$f" > "$t/rec.txt" 2> "$t/err" \
    || { _lint_doctor_cannot ruff "ruff cannot run with the recommended config: $(_lint_first_error "$t/err")"; return 0; }
  "$bin" check --no-cache --color never --show-settings --isolated "$f" > "$t/def.txt" 2> "$t/err" \
    || { _lint_doctor_cannot ruff "the linter fails with no config: $(_lint_first_error "$t/err")"; return 0; }
  [[ -n "$chosen" ]] && which="the chosen config $chosen"
  _lint_ruff_show "$bin" "$chosen" "$f" > "$t/repo.txt" 2> "$t/err" \
    || { _lint_doctor_cannot ruff "the linter rejects $which: $(_lint_first_error "$t/err")"; return 0; }
  if [[ -n "$chosen" ]]; then
    sp="$chosen"; from="the chosen config $chosen"
    _lint_ruff_show "$bin" "" "$f" > "$t/dflt.txt" 2>/dev/null && dflt=$(_lint_ruff_path "$t/dflt.txt")
  else
    sp=$(_lint_ruff_path "$t/repo.txt")
    [[ -n "$sp" ]] || sp="no config file, the linter's defaults"
    from="$sp"
  fi
  [[ -f "$sp" ]] && printf 'config\truff\t%s\n' "$sp"
  [[ -n "$dflt" && "$dflt" != "$sp" && -f "$dflt" ]] && printf 'config\truff\t%s\n' "$dflt"
  printf 'note\truff %s, the settings resolved for %s from %s\n' "$bin" "$2" "$from"
  _lint_ruff_rules "$t/rec.txt" > "$t/rec"
  _lint_ruff_rules "$t/def.txt" > "$t/def"
  _lint_ruff_rules "$t/repo.txt" > "$t/repo"
  [[ -s "$t/rec" && -s "$t/def" ]] \
    || { _lint_doctor_cannot ruff "cannot read the linter's list of the rules it runs"; return 0; }
  _lint_doctor_sets "$t/rec" "$t/def" "$t/repo" "$rec" | while IFS=$'\t' read -r r state; do
    rv=-; cv=-
    key=$(_lint_ruff_setting "$r")
    if [[ -n "$key" ]]; then
      a=$(_lint_ruff_value "$t/rec.txt" "$key"); b=$(_lint_ruff_value "$t/repo.txt" "$key")
      rv="$key = $a"
      if [[ -z "$a" || ( "$state" == runs && -z "$b" ) ]]; then
        state="cannot verify: the linter reports no $key"; rv=-
      elif [[ "$state" == runs ]]; then
        cv="$key = $b"
        state=$(_lint_limit_state "$a" "$b")
      fi
    fi
    printf 'row\truff\t%s\t%s\t%s\t%s\tlinter\n' "$r" "$state" "$rv" "$cv"
  done
}

# ESLint: the doctor runs the project's own ESLint (node_modules/.bin/eslint)
# with --print-config on one source file: the config as ESLint resolves it,
# shared configs included.

# _lint_eslint_rules <config> — "rule TAB options" for every rule the
# recommended config sets, once per rule, in the order the config first sets
# it: options is the text after the severity when it fits on the rule's line,
# "..." when it runs on, "-" when there is none; a rule set to "off" (as for
# test files) is left out
_lint_eslint_rules() {
  lint_strip_comments c "$1" | awk -v q="'" '
    { line = $0; sub(/^[ \t]+/, "", line)
      if (substr(line, 1, 1) != q) next
      rest = substr(line, 2); i = index(rest, q); if (i == 0) next
      name = substr(rest, 1, i - 1); after = substr(rest, i + 1)
      if (substr(after, 1, 1) != ":") next
      sub(/^:[ \t]*/, "", after); c = substr(after, 1, 1)
      sev = after; sub(/^\[[ \t]*/, "", sev)
      if (substr(sev, 1, 5) == q "off" q || seen[name]++) next
      if (c == q) { print name "\t-"; next }
      if (c != "[") next
      opts = after; sub(/[ \t]*,?[ \t]*$/, "", opts)
      if (opts !~ /\]$/) { print name "\t..."; next }
      sub(/\]$/, "", opts); sub(/^\[[^,]*/, "", opts)
      if (opts == "") { print name "\t-"; next }
      sub(/^,[ \t]*/, "", opts); print name "\t" opts }'
}

# _lint_eslint_resolved <file> — "rule TAB severity TAB options" for every rule
# of an "eslint --print-config" output (JSON, two spaces per level); options
# is the rest of the rule's array on one line, "-" when there is none. A first
# line "#rules" says the output has a rules object, which may be empty
_lint_eslint_resolved() {
  awk '
    function flush() {
      if (key == "") return
      sub(/,$/, "", val); sub(/^\[/, "", val); sub(/\]$/, "", val)
      sev = val; sub(/,.*$/, "", sev); gsub(/"/, "", sev)
      opts = "-"; if (index(val, ",") > 0) opts = substr(val, index(val, ",") + 1)
      print key "\t" sev "\t" opts; key = ""
    }
    /^  "rules": [{][}]/ { print "#rules"; exit }
    /^  "rules": [{]/ { print "#rules"; r = 1; next }
    !r { next }
    /^  [}]/ { flush(); exit }
    /^    "/ { flush(); key = $0; sub(/^    "/, "", key); sub(/".*$/, "", key)
               val = $0; sub(/^    "[^"]*":[ ]*/, "", val); next }
    { v = $0; sub(/^ +/, "", v); val = val v }
    END { flush() }' "$1"
}

# _lint_eslint_error <file> — the line of ESLint's stderr that says what went
# wrong, past its "Oops!" banner and version line
_lint_eslint_error() {
  grep -vE '^(Oops!|ESLint: [0-9]|[[:space:]]*$)' "$1" > "$1.lines"
  { grep -m1 -i 'error' "$1.lines" || head -1 "$1.lines"; } | tr '\t' ' '
}

# _lint_eslint_compare <recommended options> <current options> — the state of
# a rule that runs: runs when the options agree, or when either side sets
# none; limit looser or limit stricter when the recommended options are one
# limit (a number, or one key with a number) and the current one holds that
# limit at another value; options differ otherwise. Each limit is a maximum.
_lint_eslint_compare() {
  local rn cn re_num='^[0-9]+$' re_key='^[{]([A-Za-z]+):([0-9]+)[}]$' k n m
  case "$1" in -|...) printf 'runs'; return 0 ;; esac
  [[ "$2" == - ]] && { printf 'runs'; return 0; }
  rn=$(printf '%s' "$1" | tr -d "\"' \t"); cn=$(printf '%s' "$2" | tr -d "\"' \t")
  [[ "$rn" == "$cn" ]] && { printf 'runs'; return 0; }
  if [[ "$rn" =~ $re_num ]]; then
    if [[ "$cn" =~ $re_num ]]; then _lint_limit_state "$rn" "$cn"; else printf 'options differ'; fi
    return 0
  fi
  if [[ "$rn" =~ $re_key ]]; then
    k="${BASH_REMATCH[1]}"; n="${BASH_REMATCH[2]}"
    m=$(printf '%s\n' "$cn" | sed -n "s/.*[{,]$k:\([0-9][0-9]*\)[,}].*/\1/p")
    if [[ -n "$m" && "$m" != "$n" ]]; then _lint_limit_state "$n" "$m"; return 0; fi
  fi
  printf 'options differ'
}

# _lint_eslint_bin — the project's ESLint: node_modules/.bin/eslint in this
# directory, or in a directory above it up to the top of the git work tree,
# where a workspace keeps its hoisted packages
_lint_eslint_bin() {
  local d top
  d=$(pwd -P); top=$(git rev-parse --show-toplevel 2>/dev/null) || top="$d"
  top=$(cd "$top" && pwd -P)
  while :; do
    [[ -x "$d/node_modules/.bin/eslint" ]] && { printf '%s' "$d/node_modules/.bin/eslint"; return 0; }
    [[ "$d" == "$top" || "$d" == / ]] && return 1
    d=$(dirname "$d")
  done
}

# _lint_eslint_pnp — exit 0 when a Yarn Plug'n'Play install serves this
# directory: then no node_modules/.bin holds ESLint
_lint_eslint_pnp() {
  local d top
  d=$(pwd -P); top=$(git rev-parse --show-toplevel 2>/dev/null) || top="$d"
  top=$(cd "$top" && pwd -P)
  while :; do
    [[ -f "$d/.pnp.cjs" ]] && return 0
    [[ "$d" == "$top" || "$d" == / ]] && return 1
    d=$(dirname "$d")
  done
}

# _lint_eslint_config_file — the repository's own ESLint config in the working
# directory: a flat config, else a legacy .eslintrc file, else package.json
# when it has an eslintConfig key; exit 1 when there is none
_lint_eslint_config_file() {
  local f
  for f in "${LINT_ESLINT_CONFIGS[@]}"; do
    [[ "$f" == eslint.config.ldd.mjs ]] && continue
    [[ -f "$f" ]] && { printf '%s' "$f"; return 0; }
  done
  [[ -f package.json ]] && grep -q '"eslintConfig"[[:space:]]*:' package.json && { printf 'package.json'; return 0; }
  return 1
}

# _lint_eslint_print <bin> <chosen config> <file> — the config ESLint resolves
# for the file, with -c <chosen config> when there is one
_lint_eslint_print() {
  if [[ -n "$2" ]]; then "$1" -c "$2" --print-config "$3"; else "$1" --print-config "$3"; fi
}

_lint_doctor_eslint() { # <recommended config> <file> <work dir> [chosen config]
  local rec="$1" t="$3" chosen="${4:-}" bin r ro sev opts state rv cv a b cfg dflt which="the repository's config"
  if ! bin=$(_lint_eslint_bin); then
    if _lint_eslint_pnp; then
      _lint_doctor_cannot eslint "eslint is not installed in node_modules: the project uses Yarn Plug'n'Play"
    else
      local sub
      sub=$(find . -maxdepth 4 -path '*/node_modules/.bin/eslint' -not -path '*/node_modules/*/node_modules/*' 2>/dev/null \
            | sed 's|^\./||; s|/node_modules/\.bin/eslint$||' | LC_ALL=C sort | head -3 | tr '\n' ' ')
      if [[ -n "$sub" ]]; then
        _lint_doctor_cannot eslint "eslint is not installed here, but in a project below: ${sub% }; run the doctor with --root on that project"
      else
        _lint_doctor_cannot eslint "eslint is not installed in this project (no node_modules/.bin/eslint): install its packages"
      fi
    fi
    return 0
  fi
  _lint_eslint_rules "$rec" > "$t/rec"
  [[ -s "$t/rec" ]] || { _lint_doctor_cannot eslint "cannot read the rules of the recommended config $rec"; return 0; }
  [[ -n "$2" ]] || { _lint_doctor_cannot eslint "no source file to resolve the config for"; return 0; }
  [[ -n "$chosen" ]] && which="the chosen config $chosen"
  _lint_eslint_print "$bin" "$chosen" "./$2" > "$t/repo.json" 2> "$t/err" \
    || { _lint_doctor_cannot eslint "the linter rejects $which: $(_lint_eslint_error "$t/err")"; return 0; }
  if [[ "$(tr -d '[:space:]' < "$t/repo.json")" == undefined ]]; then
    _lint_doctor_cannot eslint "ESLint ignores $2; run the doctor with --root on a directory whose files ESLint checks"
    return 0
  fi
  _lint_eslint_resolved "$t/repo.json" > "$t/resolved"
  grep -qx '#rules' "$t/resolved" || { _lint_doctor_cannot eslint "cannot read the linter's resolved config for $2"; return 0; }
  if [[ -n "$chosen" ]]; then
    printf 'config\teslint\t%s\n' "$chosen"
    dflt=$(_lint_eslint_config_file) && [[ "$dflt" != "$chosen" ]] && printf 'config\teslint\t%s\n' "$dflt"
    printf 'note\tESLint %s, the config resolved for %s from the chosen config %s\n' "$bin" "$2" "$chosen"
  else
    cfg=$(_lint_eslint_config_file) && printf 'config\teslint\t%s\n' "$cfg"
    printf 'note\tESLint %s, the config resolved for %s\n' "$bin" "$2"
  fi
  while IFS=$'\t' read -r r ro; do
    rv=-; cv=-; state=missing
    case "$ro" in
      -)    ;;
      ...)  rv="see $rec: rules['$r']" ;;
      *)    rv="$ro" ;;
    esac
    IFS=$'\t' read -r sev opts < <(awk -F'\t' -v r="$r" '$1 == r { print $2 "\t" $3; exit }' "$t/resolved")
    case "${sev:-0}" in
      0|off) ;;
      *)
        state=runs; cv="$opts"
        [[ "$sev" == 1 || "$sev" == warn ]] && cv="warn; $opts"
        state=$(_lint_eslint_compare "$ro" "$opts") ;;
    esac
    sev=""; opts=""
    printf 'row\teslint\t%s\t%s\t%s\t%s\tlinter\n' "$r" "$state" "$rv" "$cv"
  done < "$t/rec"
}
# ================== end linter table ==================

# ==================== fake linters for the doctor ====================
# What the doctor cases need per language id: a fake of the language's
# linter, which prints the output the real one prints, and the repository
# config the case writes. The fakes let the matrix run where no linter is
# installed; the "installed linter" case checks the parsers against the real
# output where one is.
# residue-exempt: the fakes name every language's linter and config file on
# purpose, the same in every rendering.
#
#   fake_doctor_row          set the row's FAKE_* variables (below)
#   fake_doctor <mode>       write the fake linter ($REPO/.bin, or the
#                            project's node_modules/.bin) and the repository
#                            config.
#                            Modes: adopt (the repository runs every
#                            recommended rule at the recommended settings),
#                            missing (it leaves FAKE_RULE out), relaxed (it sets
#                            a looser limit for FAKE_RULE), tightened (a
#                            stricter one), alternative (it runs, in place
#                            of a recommended linter, the one the recommended
#                            config accepts instead), commented (it names
#                            FAKE_NAMED_RULE only inside a comment), reject
#                            (the linter rejects the repository's config),
#                            garbled (the linter prints an output of another
#                            shape), ignored (the linter skips the file the
#                            doctor resolves the config for), optsdiffer
#                            (a rule set with other options), norules (the
#                            config loads and sets no rule), toml and json (the
#                            repository's config is in that format and names
#                            FAKE_NAMED_RULE), invalid (the linter's own
#                            config check fails on a schema error),
#                            noschema (that check cannot fetch the schema) and
#                            nokey (the repository runs every recommended rule,
#                            and the linter reports no FAKE_NOKEY_KEY)
#   fake_doctor_strict <path>  write a second config file at $REPO/<path>, which
#                            the linter reports on as on the recommended
#                            config; the golangci-lint fake logs its calls in
#                            $REPO/.bin/calls.log
#   fake_doctor_config_above  after fake_doctor: move the repository config to
#                            the directory above $REPO, and make the fake linter
#                            name it by its absolute path
#   real_doctor_adopt        copy the plugin's recommended config into $REPO as
#                            the repository's own config
#
#   FAKE_LINTER      the linter the doctor names in its rows
#   FAKE_BIN         the linter's executable
#   FAKE_REAL        the executable on PATH the installed-linter case needs;
#                    "" when the linter is installed per project
#   FAKE_RULE        a recommended rule with a setting
#   FAKE_RUNS        the state of a rule the adopted config holds
#   FAKE_RELAXED     the text of FAKE_RULE's row in the relaxed mode, and
#   FAKE_TIGHTENED   in the tightened mode; "" when the linter reports no
#                    setting, so the doctor cannot compare one
#   FAKE_ALTERNATIVE the text of the row in the alternative mode; "" when
#                    the recommended config names no alternative
#   FAKE_NAMED_RULE  a rule the doctor finds by name in the repository's
#                    config; "" when the linter reports every rule itself
#   FAKE_CONFIG      the repository config the fake modes write
#   FAKE_WARN        the text of a row whose rule the adopted config runs as a
#                    warning; "" when the linter reports no severity
#   FAKE_IGNORED     the text the doctor prints in the ignored mode; "" when
#                    the linter resolves its settings for any file
#   FAKE_NORULES     1 when the linter can report a config with no rule, is
#                    installed per project, and resolves its config per file
#   FAKE_OPTIONS     the text of a row in the optsdiffer mode (a rule set with
#                    options that are not one limit); "" when the linter
#                    reports no such options
#   FAKE_FORMATS     the other config formats the toml and json modes write;
#                    "" when the language has one
#   FAKE_NO_SETTINGS "yes" when the linter reports only which rules run, never
#                    a setting, so an agreed rule is matched by name; "" if not
#   FAKE_BARE_RULE   a rule that runs in the adopted config and has no setting
#                    in its row (recommended and current are "-"); "" when no
#                    such rule exists
#   FAKE_SEE_RULE    a rule whose recommended side is a place to read, though
#                    the linter reports the current setting; "" if none
#   FAKE_BIN_NOTE    the text the doctor's note gives for the linter binary it
#                    ran (and its version, where the doctor names one)
#   FAKE_VENV        the directory of a project's virtual environment, which
#                    the doctor does not search: the linter must be on PATH;
#                    "" when the language has none
#   FAKE_ABOVE       "yes" when the linter finds a config in the directory above
#                    the project (fake_doctor_config_above); "" if not
#   FAKE_CONFIG_CHECK "yes" when the linter has a config check of its own,
#                    which the invalid and noschema modes fail; "" if not
#   FAKE_NEARER_CONFIG a config file name the linter reads for the files of its
#                    directory and below; "" when the linter reads one config
#                    for the whole project
#   FAKE_SHARED_CONFIG a config file name that other tools share: it is a config
#                    of the linter only with the section FAKE_SHARED_SECTION;
#                    both "" when the linter has no such file
#   FAKE_NOKEY_RULE  a rule whose setting the nokey mode leaves out of the
#                    linter's report, and FAKE_NOKEY_KEY that setting; both ""
#                    when the linter reports no setting or the fake has no
#                    such mode

fake_doctor_row() {
  case "$ROW" in
    go)
      FAKE_LINTER='golangci-lint'; FAKE_BIN='golangci-lint'; FAKE_REAL='golangci-lint'; FAKE_RULE='funlen'; FAKE_RUNS='runs'; FAKE_TIGHTENED=''
      FAKE_WARN=''; FAKE_IGNORED=''; FAKE_NORULES=''; FAKE_OPTIONS=''; FAKE_FORMATS='toml json'; FAKE_CONFIG_CHECK='yes'
      FAKE_NO_SETTINGS='yes'; FAKE_BARE_RULE='gochecknoglobals'; FAKE_SEE_RULE=''
      FAKE_NOKEY_RULE=''; FAKE_NOKEY_KEY=''; FAKE_NEARER_CONFIG=''
      FAKE_SHARED_CONFIG=''; FAKE_SHARED_SECTION=''
      FAKE_BIN_NOTE='/.bin/golangci-lint, version 2.8.0,'; FAKE_VENV=''; FAKE_ABOVE='yes'
      FAKE_ALTERNATIVE="gocyclo: runs; recommended: see $(_fake_setup golangci.yaml): linters.settings.gocyclo; current: cyclop runs in its place; see .golangci.yaml: linters.settings.cyclop"
      FAKE_RELAXED="funlen: runs; recommended: see $(_fake_setup golangci.yaml): linters.settings.funlen; current: see .golangci.yaml: linters.settings.funlen, the linter's default when absent"
      FAKE_NAMED_RULE='revive file-length-limit'; FAKE_CONFIG='.golangci.yaml' ;;
    python)
      FAKE_LINTER='ruff'; FAKE_BIN='ruff'; FAKE_REAL='ruff'; FAKE_RULE='PLR0913'; FAKE_RUNS='runs'; FAKE_ALTERNATIVE=''
      FAKE_WARN=''; FAKE_IGNORED=''; FAKE_NORULES=''; FAKE_OPTIONS=''; FAKE_FORMATS=''; FAKE_CONFIG_CHECK=''
      FAKE_NO_SETTINGS=''; FAKE_BARE_RULE=''; FAKE_SEE_RULE=''
      FAKE_NOKEY_RULE='PLR0913'; FAKE_NOKEY_KEY='pylint.max_args'; FAKE_NEARER_CONFIG='ruff.toml'
      FAKE_SHARED_CONFIG='pyproject.toml'; FAKE_SHARED_SECTION='[tool.ruff.lint]'
      FAKE_BIN_NOTE='/.bin/ruff,'; FAKE_VENV='.venv/bin'; FAKE_ABOVE='yes'
      FAKE_RELAXED='PLR0913: limit looser; recommended: pylint.max_args = 4; current: pylint.max_args = 7'
      FAKE_TIGHTENED='PLR0913: limit stricter; recommended: pylint.max_args = 4; current: pylint.max_args = 3'
      FAKE_NAMED_RULE=''; FAKE_CONFIG='pyproject.toml' ;;
    typescript)
      FAKE_LINTER='eslint'; FAKE_BIN='eslint'; FAKE_REAL=''; FAKE_RULE='max-params'; FAKE_RUNS='runs'; FAKE_ALTERNATIVE=''
      FAKE_RELAXED='max-params: limit looser; recommended: 4; current: 6'
      FAKE_TIGHTENED='max-params: limit stricter; recommended: 4; current: 3'
      FAKE_OPTIONS='no-param-reassign: options differ; recommended: { props: true }; current: {"props": false}'
      FAKE_WARN='sonarjs/elseif-without-else: runs; recommended: -; current: warn; -'
      FAKE_IGNORED='cannot verify: ESLint ignores src/a'
      FAKE_NORULES=1; FAKE_FORMATS=''; FAKE_CONFIG_CHECK=''
      FAKE_NO_SETTINGS=''; FAKE_BARE_RULE=''; FAKE_SEE_RULE='no-magic-numbers'
      FAKE_NOKEY_RULE=''; FAKE_NOKEY_KEY=''; FAKE_NEARER_CONFIG=''
      FAKE_SHARED_CONFIG=''; FAKE_SHARED_SECTION=''
      FAKE_BIN_NOTE='/node_modules/.bin/eslint,'; FAKE_VENV=''; FAKE_ABOVE=''
      FAKE_NAMED_RULE=''; FAKE_CONFIG='eslint.config.mjs' ;;
  esac
}

# _fake_setup <file> — the plugin's recommended config of that name
_fake_setup() { printf '%s/%s' "$(cd "$(dirname "$LINT")/../setup" && pwd)" "$1"; }

# _fake_golangci_json <name>... — a "linters --json" output enabling those
_fake_golangci_json() {
  local n sep=""
  printf '{"Enabled":['
  for n in "$@"; do printf '%s{"name":"%s","description":"Checks \\"name\\":\\"x\\" text.","fast":true}' "$sep" "$n"; sep=","; done
  printf '],"Disabled":[{"name":"dupl","description":"Detects duplicate fragments of code."}]}\n'
}

# _fake_ruff_settings <settings path or ""> <max_args> <code>... — a
# "--show-settings" output enabling those codes; max_args "-" leaves that
# setting out
_fake_ruff_settings() {
  local sp="$1" args="$2" root c; shift 2
  root=$(cd "$REPO" && pwd -P)
  printf 'Resolved settings for: "%s/src/a.py"\n' "$root"
  [[ -n "$sp" ]] && printf 'Settings path: "%s/%s"\n' "$root" "$sp"
  printf '\n# Linter Settings\nlinter.exclude = []\nlinter.rules.enabled = [\n'
  for c in "$@"; do printf '\tsome-rule (%s),\n' "$c"; done
  printf ']\nlinter.rules.should_fix = [\n\tsome-rule (B006),\n]\n'
  printf 'linter.mccabe.max_complexity = 8\n'
  [[ "$args" == - ]] || printf 'linter.pylint.max_args = %s\n' "$args"
  printf 'linter.pylint.max_nested_blocks = 2\n'
}

_fake_bin() { # <name> <script body> [<dir>]
  local dir="${3:-$REPO/.bin}"
  mkdir -p "$dir"
  printf '#!/bin/sh\nd=$(dirname "$0")\n%s\n' "$2" > "$dir/$1"
  chmod +x "$dir/$1"
}

# _fake_eslint_json <mode> — an "eslint --print-config" output, laid out as
# ESLint lays it out, with every rule the recommended config sets at its
# recommended options: a number on its own line, a one-key limit as an object
# over several lines, other options left out
_fake_eslint_json() {
  local mode="$1" r ro rn n k sev re_num='^[0-9]+$' re_key='^[{]([A-Za-z]+):([0-9]+)[}]$'
  printf '{\n  "settings": {\n    "react": {\n      "version": "detect"\n    }\n  },\n  "rules": {\n'
  printf '    "constructor-super": [\n      0\n    ]'
  _lint_eslint_rules "$(_fake_setup eslint.config.ldd.mjs)" | while IFS=$'\t' read -r r ro; do
    rn=$(printf '%s' "$ro" | tr -d "\"' \t"); n=""; k=""; sev=2
    if [[ "$rn" =~ $re_num ]]; then n="$rn"
    elif [[ "$rn" =~ $re_key ]]; then k="${BASH_REMATCH[1]}"; n="${BASH_REMATCH[2]}"; fi
    [[ "$r" == sonarjs/elseif-without-else ]] && sev=1
    if [[ "$r" == max-params ]]; then
      case "$mode" in
        missing)   sev=0 ;;
        relaxed)   n=6 ;;
        tightened) n=3 ;;
      esac
    fi
    printf ',\n'
    if [[ "$r" == no-param-reassign && "$mode" == optsdiffer ]]; then
      printf '    "%s": [\n      2,\n      {\n        "props": false\n      }\n    ]' "$r"
    elif [[ -n "$k" && "$sev" != 0 ]]; then
      printf '    "%s": [\n      %s,\n      {\n        "%s": %s\n      }\n    ]' "$r" "$sev" "$k" "$n"
    elif [[ -n "$n" && "$sev" != 0 ]]; then
      printf '    "%s": [\n      %s,\n      %s\n    ]' "$r" "$sev" "$n"
    else
      printf '    "%s": [\n      %s\n    ]' "$r" "$sev"
    fi
  done
  printf '\n  },\n  "plugins": [\n    "react"\n  ]\n}\n'
}

fake_doctor() { # <mode>
  local mode="$1" b="$REPO/.bin"
  case "$ROW" in
    go)
      _fake_bin golangci-lint '
echo "$*" >> "$d/calls.log"
cfg=""; prev=""
for a in "$@"; do [ "$prev" = -c ] && cfg=$a; prev=$a; done
if [ "$1" = version ] && [ "$2" = --short ]; then echo 2.8.0; exit 0; fi
if [ "$1" = config ] && [ "$2" = verify ]; then
  if [ -f "$d/verify.txt" ] && [ -z "$cfg" ]; then cat "$d/verify.txt" >&2; exit 3; fi
  exit 0
fi
if [ "$1" = config ]; then cat "$d/path.json"; exit 0; fi
[ "$1" = linters ] || exit 9
for a in "$@"; do
  case "$a" in
    --no-config) cat "$d/default.json"; exit 0 ;;
    */setup/golangci.yaml) cat "$d/recommended.json"; exit 0 ;;
  esac
done
if [ -n "$cfg" ]; then
  [ -f "$cfg" ] || { echo "Error: no such config file: $cfg" >&2; exit 3; }
  if [ -f "$d/$(basename "$cfg").out" ]; then cat "$d/$(basename "$cfg").out"; exit 0; fi
fi
if [ -f "$d/reject.txt" ]; then cat "$d/reject.txt" >&2; exit 3; fi
cat "$d/repo.json"'
      printf '{"absolutePath":"/r/.golangci.yaml","path":".golangci.yaml"}\n' > "$b/path.json"
      _fake_golangci_json errcheck govet > "$b/default.json"
      _fake_golangci_json errcheck funlen gochecknoglobals gocyclo govet nestif revive > "$b/recommended.json"
      cp "$b/recommended.json" "$b/repo.json"
      cp "$(_fake_setup golangci.yaml)" "$REPO/.golangci.yaml"
      case "$mode" in
        missing)   _fake_golangci_json errcheck gochecknoglobals gocyclo govet nestif revive > "$b/repo.json" ;;
        alternative) _fake_golangci_json cyclop errcheck funlen gochecknoglobals govet nestif revive > "$b/repo.json" ;;
        relaxed)   sed 's/lines: 50/lines: 80/' "$(_fake_setup golangci.yaml)" > "$REPO/.golangci.yaml" ;;
        commented) sed 's/- name: file-length-limit/# - name: file-length-limit/' "$(_fake_setup golangci.yaml)" > "$REPO/.golangci.yaml" ;;
        toml)      rm -f "$REPO/.golangci.yaml"
                   printf '{"absolutePath":"/r/.golangci.toml","path":".golangci.toml"}\n' > "$b/path.json"
                   printf 'version = "2"\n# name = "early-return" only in a comment\n[[linters.settings.revive.rules]]\nname = "file-length-limit"\narguments = [{ max = 450 }]\n' > "$REPO/.golangci.toml" ;;
        json)      rm -f "$REPO/.golangci.yaml"
                   printf '{"absolutePath":"/r/.golangci.json","path":".golangci.json"}\n' > "$b/path.json"
                   printf '{"version": "2", "linters": {"settings": {"revive": {"rules": [{"name": "file-length-limit", "arguments": [{"max": 450}]}]}}}}\n' > "$REPO/.golangci.json" ;;
        invalid)   printf 'jsonschema: "" does not validate with "/additionalProperties": additional properties '"'"'linters-settings'"'"' not allowed\nThe command is terminated due to an error: the configuration contains invalid elements\n' > "$b/verify.txt" ;;
        noschema)  printf 'Error: failed to get schema: Get "https://golangci-lint.run/jsonschema/golangci.jsonschema.json": dial tcp: lookup golangci-lint.run: no such host\n' > "$b/verify.txt" ;;
        reject)    printf 'Error: can'"'"'t load config: unsupported version of the configuration: ""\n' > "$b/reject.txt" ;;
        garbled)   for f in path default recommended repo; do printf 'Enabled by your configuration linters:\nfunlen: Checks for long functions.\n' > "$b/$f.json"; done ;;
      esac ;;
    python)
      _fake_bin ruff '
cfg=""; prev=""
for a in "$@"; do
  case "$a" in
    --isolated) cat "$d/default.txt"; exit 0 ;;
    */setup/ruff.toml) cat "$d/recommended.txt"; exit 0 ;;
  esac
  [ "$prev" = --config ] && cfg=$a
  prev=$a
done
if [ -n "$cfg" ] && [ -f "$d/$(basename "$cfg").out" ]; then cat "$d/$(basename "$cfg").out"; exit 0; fi
if [ -f "$d/reject.txt" ]; then cat "$d/reject.txt" >&2; exit 2; fi
cat "$d/repo.txt"'
      _fake_ruff_settings '' 5 E401 F401 > "$b/default.txt"
      _fake_ruff_settings ruff.toml 4 B006 C901 E401 F401 PLR0913 PLR1702 > "$b/recommended.txt"
      _fake_ruff_settings pyproject.toml 4 B006 C901 E401 F401 PLR0913 PLR1702 > "$b/repo.txt"
      printf '[tool.ruff.lint]\nextend-select = ["B006", "C901", "PLR0913", "PLR1702"]\n' > "$REPO/pyproject.toml"
      case "$mode" in
        missing) _fake_ruff_settings pyproject.toml 4 B006 C901 E401 F401 PLR1702 > "$b/repo.txt" ;;
        relaxed) _fake_ruff_settings pyproject.toml 7 B006 C901 E401 F401 PLR0913 PLR1702 > "$b/repo.txt" ;;
        tightened) _fake_ruff_settings pyproject.toml 3 B006 C901 E401 F401 PLR0913 PLR1702 > "$b/repo.txt" ;;
        nokey)   _fake_ruff_settings pyproject.toml - B006 C901 E401 F401 PLR0913 PLR1702 > "$b/repo.txt" ;;
        reject)  printf 'ruff failed\n  Cause: Failed to parse pyproject.toml\n' > "$b/reject.txt" ;;
        garbled) for f in default recommended repo; do printf 'linter.rules.enabled = 3 rules\n' > "$b/$f.txt"; done ;;
      esac ;;
    typescript)
      b="$REPO/node_modules/.bin"
      _fake_bin eslint '
cfg=""; prev=""
for a in "$@"; do [ "$prev" = -c ] && cfg=$a; prev=$a; done
if [ -n "$cfg" ] && [ -f "$d/$(basename "$cfg").out" ]; then cat "$d/$(basename "$cfg").out"; exit 0; fi
if [ -f "$d/reject.txt" ]; then cat "$d/reject.txt" >&2; exit 2; fi
cat "$d/repo.json"' "$b"
      cp "$(_fake_setup eslint.config.ldd.mjs)" "$REPO/eslint.config.mjs"
      _fake_eslint_json "$mode" > "$b/repo.json"
      case "$mode" in
        reject)  rm -f "$REPO/eslint.config.mjs"
                 printf '\nOops! Something went wrong! :(\n\nESLint: 9.31.0\n\nESLint couldn'"'"'t find an eslint.config.(js|mjs|cjs) file.\n' > "$b/reject.txt" ;;
        garbled) printf 'Unexpected token < in JSON at position 0\n' > "$b/repo.json" ;;
        norules) printf '{\n  "languageOptions": {\n    "parser": "x"\n  },\n  "rules": {}\n}\n' > "$b/repo.json" ;;
        ignored) printf 'undefined\n' > "$b/repo.json" ;;
      esac ;;
  esac
}

# fake_doctor_strict <path> — a config file the doctor compares in place of the
# repository's own, written at $REPO/<path> after fake_doctor: the linter
# reports on it as it reports on the recommended config. The report is the
# file's name plus ".out" in the fake's directory; a file with no report is
# read as the repository's config.
fake_doctor_strict() {
  local p="$1" n b="$REPO/.bin"; n=$(basename "$p")
  mkdir -p "$REPO/$(dirname "$p")"
  case "$ROW" in
    go)         cp "$(_fake_setup golangci.yaml)" "$REPO/$p"; cp "$b/recommended.json" "$b/$n.out" ;;
    python)     cp "$(_fake_setup ruff.toml)" "$REPO/$p"; cp "$b/recommended.txt" "$b/$n.out" ;;
    typescript) cp "$(_fake_setup eslint.config.ldd.mjs)" "$REPO/$p"; _fake_eslint_json adopt > "$REPO/node_modules/.bin/$n.out" ;;
  esac
}

fake_doctor_config_above() {
  local up b="$REPO/.bin"; up=$(cd "$REPO/.." && pwd -P)
  case "$ROW" in
    go)     mv "$REPO/.golangci.yaml" "$up/.golangci.yaml"
            printf '{"absolutePath":"%s/.golangci.yaml","path":"%s/.golangci.yaml"}\n' "$up" "$up" > "$b/path.json" ;;
    python) mv "$REPO/pyproject.toml" "$up/pyproject.toml"
            _fake_ruff_settings ../pyproject.toml 4 B006 C901 E401 F401 PLR0913 PLR1702 > "$b/repo.txt" ;;
  esac
}

real_doctor_adopt() {
  case "$ROW" in
    go)         cp "$(_fake_setup golangci.yaml)" "$REPO/.golangci.yaml" ;;
    python)     cp "$(_fake_setup ruff.toml)" "$REPO/ruff.toml" ;;
    typescript) cp "$(_fake_setup eslint.config.ldd.mjs)" "$REPO/eslint.config.mjs" ;;
  esac
}
# ================== end fake linters for the doctor ==================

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
brief_line() { printf '⚙️ Lint setup (%s): %s — run /ldd-setup' "$1" "$2"; }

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

PLUGIN_NAME="linter-driven-development"
# ==================== doctor cases: a language left to its plugin ====================
# The generic plugin's doctor skips a language when the plugin written for it is
# installed. The cases name the Go plugin and its commands on purpose, the same
# in every rendering; every other rendering skips them.
# residue-exempt: the cases name the Go plugin, its command prefix and its linter.
GENERIC_PLUGIN='linter-driven-development'

# installed_fixture <plugin> — an installed-plugins file that names that plugin
installed_fixture() {
  printf '{\n  "version": 2,\n  "plugins": {\n    "%s@fixture": [\n      {\n        "scope": "user",\n        "installPath": "%s",\n        "version": "test"\n      }\n    ]\n  }\n}\n' \
    "$1" "$REPO/plugin" > "$REPO/installed.json"
}

begin "doctor: the generic plugin leaves a language to the installed plugin written for it"
if [[ "$PLUGIN_NAME" != "$GENERIC_PLUGIN" ]]; then skip "only the generic plugin leaves a language to another plugin"; finish
else
  mkdir -p "$REPO/plugin"; installed_fixture go-linter-driven-development
  write_src "src/a.go" 1
  LDD_INSTALLED_PLUGINS="$REPO/installed.json" run_doctor --tsv
  expect_exit 3 && expect_has "doctor: go — go-linter-driven-development is installed and checks this language; run /go-ldd-setup" \
    && { [[ -z "$OUT" ]] || bad "stdout is not empty"; } && ok
  finish

  begin "doctor: with --root ., a plugin installed for this project takes its language"
  if ! command -v jq >/dev/null 2>&1; then skip "jq is not installed"
  else
    mkdir -p "$REPO/plugin"; installed_fixture go-linter-driven-development
    sed "s|\"scope\": \"user\",|\"scope\": \"project\", \"projectPath\": \"$REPO\",|" "$REPO/installed.json" > "$REPO/project.json"
    write_src "src/a.go" 1
    LDD_INSTALLED_PLUGINS="$REPO/project.json" LDD_JQ="$(command -v jq)" run_doctor --tsv
    expect_exit 3 && expect_has "go-linter-driven-development is installed and checks this language" && ok
  fi
  finish

  begin "doctor: a language with no recommended config still ends the generic doctor with exit 2"
  mkdir -p "$REPO/plugin"; installed_fixture go-linter-driven-development
  write_src "src/a.go" 1; write_src "src/b.rs" 1
  LDD_INSTALLED_PLUGINS="$REPO/installed.json" run_doctor
  expect_exit 2 && expect_has "run /go-ldd-setup" && expect_has "doctor: rust — the plugin recommends no linter config" \
    && expect_has "no language in scope has a recommended linter config" && ok
  finish

  begin "doctor: with no plugin installed the generic doctor checks the language itself"
  ROW=go; fake_doctor_row; write_src "src/a.go" 1; fake_doctor adopt; ROW=""
  run_doctor
  expect_exit 0 && expect_has "$FAKE_LINTER $FAKE_RULE: $FAKE_RUNS;" && expect_not "is installed and checks this language" && ok
  finish

  begin "agree: a language left to an installed plugin gives no row and no line"
  mkdir -p "$REPO/plugin"; installed_fixture go-linter-driven-development
  write_src "src/a.go" 1
  LDD_INSTALLED_PLUGINS="$REPO/installed.json" run_agree --fingerprint
  expect_exit 2 && expect_has "belongs to an installed plugin" && { [[ -z "$OUT" ]] || bad "stdout is not empty"; } && ok
  finish

  begin "agree --linters: a language left to an installed plugin gives no line"
  mkdir -p "$REPO/plugin"; installed_fixture go-linter-driven-development
  write_src "src/a.go" 1
  LDD_INSTALLED_PLUGINS="$REPO/installed.json" run_agree --linters
  expect_exit 2 && expect_has "belongs to an installed plugin" && { [[ -z "$OUT" ]] || bad "stdout is not empty"; } && ok
  finish

  begin "agree --linters: a language left to an installed plugin is not printed beside another language"
  mkdir -p "$REPO/plugin"; installed_fixture go-linter-driven-development
  write_src "src/a.go" 1
  ROW=python; fake_doctor_row; write_src "src/a.py" 1; fake_doctor adopt; ROW=""
  LDD_INSTALLED_PLUGINS="$REPO/installed.json" run_agree --linters
  expect_exit 0 && expect_out "  - \"$FAKE_LINTER\"" && ok
  finish

  begin "doctor --config: a language left to an installed plugin is not a second linter"
  mkdir -p "$REPO/plugin"; installed_fixture go-linter-driven-development
  write_src "src/a.go" 1
  ROW=python; fake_doctor_row; write_src "src/a.py" 1; fake_doctor missing; fake_doctor_strict strict-cfg; ROW=""
  LDD_INSTALLED_PLUGINS="$REPO/installed.json" run_doctor --config strict-cfg
  r1=0; expect_exit 0 && expect_has "$FAKE_LINTER $FAKE_RULE: $FAKE_RUNS;" && expect_has "the chosen config strict-cfg" && r1=1
  LDD_INSTALLED_PLUGINS="$REPO/installed.json" run_agree --config strict-cfg --linter "$FAKE_LINTER" --rule "$FAKE_RULE" --decision current --reason "kept"
  (( r1 )) && expect_exit 0 && expect_has "$FAKE_LINTER $FAKE_RULE = " && ok
  finish

  begin "--brief says nothing for a project whose every language is left to an installed plugin"
  mkdir -p "$REPO/plugin"; installed_fixture go-linter-driven-development
  write_src "src/a.go" 1
  write_record "agreed: []"
  LDD_INSTALLED_PLUGINS="$REPO/installed.json" run_brief
  expect_exit 0 && expect_out "" && ok
  finish
fi
# ================== end doctor cases: a language left to its plugin ==================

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
