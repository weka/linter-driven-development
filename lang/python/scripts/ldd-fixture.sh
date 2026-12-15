# ---------- fixture rows: the Python row this script's language block serves ----------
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
#                      in a comment; FX_IMPORT_UNIT the unit boundaries names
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
#                      FX_SLICE_PKG the unit boundaries names for the package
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
FX_ROWS="python"
FX_NATIVE="python"

use_row() {
  FX_LINTER_CONFIG='pyproject.toml'
  FX_SETUP_FILE=''
  FX_ADOPTED_CONFIG=''
  FX_ROUTED_FILE='ruff.toml'
  FX_RULE_ID_RE='^[A-Z]+[0-9]+$'
  FX_ROUTED_SKIP=''
  FX_LENGTH_RULE=''
  FX_HELD_RULE='pylint max-module-lines'
  FX_HELD_COUNT='lines'
  FX_LINTER_COMMENT='#'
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
}

fx_write_marker() { # <dir> <module>
  printf '[project]\nname = "%s"\nversion = "0.1.0"\n' "$2" > "$1/pyproject.toml"
}

fx_write_code() {
  mkdir -p "$REPO/services" "$REPO/tests"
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
}

fx_test_file() { printf '%s/test_m%s.py' "$1" "$2"; }

fx_write_linter_config() {
  printf '[tool.pylint.format]\nmax-module-lines = 400\n' > "$REPO/pyproject.toml"
}

fx_write_linter_config_in_comment() {
  printf '[tool.pylint.design]\nmax-args = 4  # max-module-lines = 400 later\n' > "$REPO/pyproject.toml"
}

fx_write_linter_config_other() {
  printf '[tool.pylint.design]\nmax-args = 4\n' > "$REPO/pyproject.toml"
}

# pylint's max-module-lines counts every line and has no skip option.
fx_write_linter_config_skip() { return 1; }

fx_write_linter_config_value() { # <limit text>
  printf '[tool.pylint.format]\nmax-module-lines = %s\n' "$1" > "$REPO/pyproject.toml"
}

fx_write_linter_config_nolimit() {
  printf '[tool.pylint.format]\nmax-module-lines = none\n' > "$REPO/pyproject.toml"
}

fx_write_imports() {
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
}

fx_write_exposure() { # [path]
  local p="${1:-$FX_EXPOSURE_FILE}"
  mkdir -p "$REPO/$(dirname "$p")"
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
}
