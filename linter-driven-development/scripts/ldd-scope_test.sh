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

# ---------- the mixed repository: D, Python, Go and TypeScript in one tree ----------
# residue-exempt: the fixture is the same four-language tree for every plugin.
# The same fixture for every plugin: a repository with setup.cfg and go.mod at
# its root, D under weka/, Python under qa/, Go under s3/mc/, TypeScript under
# web/, a Bazel build file and a doc. mk_mixed_repo commits it; mixed_change commits a change that
# touches one file of each language plus the build file, each with one added
# comment line, so --base HEAD~1 is the mixed diff; mixed_change_d commits a
# change to the D file alone.
#
# The cases that route a group to a sibling plugin need the siblings: the test
# looks for them beside this plugin's directory (the repository checkout) and
# writes an installed-plugins file naming the ones it finds. LDD_INSTALLED_PLUGINS
# points the scripts at that file — never at the user's own.
MIXED_D="weka/management/telemetry.d"
MIXED_D_TEST="weka/management/testing/telemetry_test.d"
MIXED_PY="qa/lib/s3_bucket.py"
MIXED_PY_TEST="qa/tests/test_telemetry.py"
MIXED_GO="s3/mc/main.go"
MIXED_GO_TEST="s3/mc/main_test.go"
MIXED_TS="web/src/App.tsx"
MIXED_TS_TEST="web/src/App.test.tsx"
MIXED_BAZEL="weka/management/BUILD.bazel"
MIXED_PHP="web/api/handler.php"
MIXED_JSON="web/api/settings.json"

mk_mixed_repo() {
  mkdir -p "$REPO/weka/management/testing" "$REPO/qa/lib" "$REPO/qa/tests" "$REPO/s3/mc" "$REPO/web/src"
  printf '{"name": "web", "private": true}\n' > "$REPO/web/package.json"
  printf '[metadata]\nname = fixture\n' > "$REPO/setup.cfg"
  printf 'module example.com/fixture\n\ngo 1.22\n' > "$REPO/go.mod"
  cat > "$REPO/$MIXED_D" <<'D'
module weka.management.telemetry;

/// Sends one telemetry record.
void send(string record) {
    // @suppress(dscanner.suspicious.unused_parameter)
    import core.thread : Thread;
    Thread.sleep(1.seconds);
}
D
  cat > "$REPO/$MIXED_D_TEST" <<'D'
module weka.management.testing.telemetry_test;

unittest {
    import core.thread : Thread;
    Thread.sleep(10.msecs);
}
D
  cat > "$REPO/$MIXED_PY" <<'PY'
"""S3 bucket helpers."""

import time

CACHE: dict[str, str] = {}  # noqa: PLW0603


def wait(deadline: float) -> None:
    """Poll until the deadline."""
    while time.monotonic() < deadline:
        time.sleep(1)
PY
  cat > "$REPO/$MIXED_PY_TEST" <<'PY'
import time


def test_wait() -> None:
    time.sleep(0.01)
PY
  cat > "$REPO/$MIXED_GO" <<'GO'
package main

import "time"

var cache = map[string]string{} //nolint:gochecknoglobals // TODO

// Run polls until the deadline.
func Run(deadline time.Time) {
	for time.Now().Before(deadline) {
		time.Sleep(time.Second)
	}
}

func main() {}
GO
  cat > "$REPO/$MIXED_GO_TEST" <<'GO'
package main

import (
	"testing"
	"time"
)

func TestRun(t *testing.T) {
	time.Sleep(10 * time.Millisecond)
}
GO
  cat > "$REPO/$MIXED_TS" <<'TS'
// The application shell.

// eslint-disable-next-line import/no-mutable-exports
export let cache: Map<string, string> = new Map()

export async function run(deadline: number): Promise<void> {
  while (Date.now() < deadline) {
    await new Promise((resolve) => setTimeout(resolve, 1000))
  }
}
TS
  cat > "$REPO/$MIXED_TS_TEST" <<'TS'
import { it } from 'vitest'

it('runs', async () => {
  await new Promise((resolve) => setTimeout(resolve, 10))
})
TS
  printf 'd_library(\n    name = "management",\n    srcs = glob(["*.d"]),\n)\n' > "$REPO/$MIXED_BAZEL"
  printf '# Fixture\n' > "$REPO/README.md"
  (cd "$REPO" && git init -q && git add -A && git -c user.name=t -c user.email=t@t commit -qm init)
}

mixed_change() {
  printf '// added d comment\n' >> "$REPO/$MIXED_D"
  printf '# added py comment\n' >> "$REPO/$MIXED_PY"
  printf '// added go comment\n' >> "$REPO/$MIXED_GO"
  printf '// added ts comment\n' >> "$REPO/$MIXED_TS"
  printf '# added bazel line\n' >> "$REPO/$MIXED_BAZEL"
  (cd "$REPO" && git -c user.name=t -c user.email=t@t commit -qam change)
}

# mixed_change_other commits a change to the Go file, a new PHP file (code of
# a language with no row of its own) and a new JSON file (data, not source).
mixed_change_other() {
  mkdir -p "$REPO/web/api"
  printf '// added go comment\n' >> "$REPO/$MIXED_GO"
  printf '<?php\n// added php comment\necho "ok";\n' > "$REPO/$MIXED_PHP"
  printf '{"debug": true}\n' > "$REPO/$MIXED_JSON"
  (cd "$REPO" && git add -A && git -c user.name=t -c user.email=t@t commit -qm change-other)
}

mixed_change_d() {
  printf '// added d comment\n' >> "$REPO/$MIXED_D"
  (cd "$REPO" && git -c user.name=t -c user.email=t@t commit -qam change-d)
}

# The sibling plugins beside this one in the repository checkout, as an
# installed-plugins file. SIBLINGS lists the names found; SIBLING_DIR_<name>
# is not needed: the file is what the scripts read.
SIBLINGS=""
write_installed_plugins() { # <file> [<plugin name>...] — names found beside this plugin
  local f="$1" name dir first=1; shift
  SIBLINGS=""
  printf '{\n  "version": 2,\n  "plugins": {\n' > "$f"
  for name in "$@"; do
    dir=$(cd "$HERE/../../$name" 2>/dev/null && pwd) || continue
    [[ -f "$dir/scripts/ldd-scope.sh" || -d "$dir/skills" ]] || continue
    (( first )) || printf ',\n' >> "$f"
    first=0
    printf '    "%s@weka-ldd": [\n      {\n        "scope": "user",\n        "installPath": "%s",\n        "version": "test"\n      }\n    ]' "$name" "$dir" >> "$f"
    SIBLINGS="$SIBLINGS $name"
  done
  printf '\n  }\n}\n' >> "$f"
  SIBLINGS="${SIBLINGS# }"
}
have_sibling() { case " $SIBLINGS " in *" $1 "*) return 0 ;; esac; return 1; }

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
if [[ "linter-driven-development" == "$ROW-linter-driven-development" ]] || ! have_sibling "$ROW-linter-driven-development"; then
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
  if [[ -n "$ded" && "$ded" != "linter-driven-development" ]] && [[ "$LDD_INSTALLED_PLUGINS" == "$SIBLINGS_FILE" ]] && have_sibling "$ded"; then printf '%s' "$ded"; return; fi
  if is_native "$1"; then printf '%s' "linter-driven-development"; return; fi
  if [[ "linter-driven-development" != linter-driven-development ]] && [[ "$LDD_INSTALLED_PLUGINS" == "$SIBLINGS_FILE" ]] && have_sibling linter-driven-development; then printf 'linter-driven-development'; return; fi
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
