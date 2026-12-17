# ---------- fixture rows: the TypeScript row this script's language block serves ----------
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
FX_ROWS="typescript"
FX_NATIVE="typescript"

# The row's glob is `*.ts`, not the block's `*.ts*`: the matrix derives file
# names for the files it creates from it, and `fresh.ts*` is no file name.
# Every file the row writes is a `.ts` file, so both globs select the same set.
use_row() {
  FX_LINTER_CONFIG='eslint.config.mjs'
  FX_SETUP_FILE='eslint.config.ldd.mjs'
  FX_ADOPTED_CONFIG='eslint.config.ldd.mjs'
  FX_ROUTED_FILE='eslint.config.ldd.mjs'
  FX_RULE_ID_RE='^(@[a-z-]+/)?[a-z-]+(/[a-z*-]+)?$'
  # no-restricted-syntax needs the repository's config module path;
  # package-size is the gap linter's
  FX_ROUTED_SKIP='no-restricted-syntax package-size'
  FX_LENGTH_RULE='sonarjs/max-lines'
  FX_HELD_RULE='sonarjs/max-lines'
  FX_HELD_COUNT='code lines'
  FX_HELD_SKIP_RULE='max-lines'
  FX_LINTER_COMMENT='//'
  FX_EXT='.ts'
  FX_ERROR_TEXT_LINE=''
  FX_ERROR_KIND_LINE=''
  FX_ERROR_NEAR_LINE=''
  FX_ERROR_NESTED_LINE=''
  FX_ERROR_REVERSED_LINE=''
  FX_IMPORT_FILE='core/order.ts'
  FX_IMPORT_UNIT='core/order.ts'
  FX_IMPORT_INFRA='axios'
  FX_IMPORT_STD='node:fs/promises'
  FX_IMPORT_LOCAL='./money'
  FX_IMPORT_COMMENTED='zod'
  FX_EXPOSURE_FILE='api/handler.ts'
  FX_EXPOSURE_AT=4
  FX_EXPOSURE_TEXT='res.status(500).json({ error: err.message })'
  FX_SLICE_PKG=''
  FX_SLICE_CORE='src/features/orders/service.ts'
  FX_SLICE_STORE='src/features/orders/store.ts'
  FX_SLICE_EDGE='src/features/orders/handler.ts'
  FX_SLICE_INFRA='node:sqlite'
  FX_SLICE_EDGE_INFRA='node:http'
  FX_SLICE_CORE_STD='node:events'
  FX_SLICE_CORE_TEXT="import { EventEmitter } from 'node:events'\n\nexport const bus = new EventEmitter()\n"
  FX_SLICE_CORE_DRIVER_TEXT="import { EventEmitter } from 'node:events'\nimport { DatabaseSync } from 'node:sqlite'\n\nexport const bus = new EventEmitter()\nexport type Db = DatabaseSync\n"
  FX_SLICE_STORE_TEXT="import { DatabaseSync } from 'node:sqlite'\n\nexport const open = (p: string) => new DatabaseSync(p)\n"
  FX_SLICE_EDGE_TEXT="import { createServer } from 'node:http'\n\nexport const serve = () => createServer()\n"
  FX_SLICE_STORE_GLOB='src/**/store*.ts'
  FX_SLICE_EDGE_GLOB='src/**/handler*.ts'
  FX_SLICE_CORE_GLOB='src/**/service*.ts'
  FX_SLICE_MISS_GLOB='src/**/repo*.ts'
  FX_EXPOSURE_COMPACT='export function answer(res, ctx, err, myerr) {\n  res.send(err.message)\n  Response.json(err.message)\n  new Response(err.message)\n  ctx.body=err.message\n  res.send(myerr.message)\n  ctx.body=myerr.message\n}\n'
  FX_LINE_COMMENT='// note'
  FX_BLOCK_OPEN='/*'
  FX_BLOCK_CLOSE='*/'
  FX_SKIP_FILES='index.ts card.stories.ts'
  FX_GLOB='*.ts'
  FX_SRC_FILE="services/worker.ts"
  FX_SUPPRESS_LINE='// eslint-disable-next-line import/no-mutable-exports'
}

fx_write_marker() { # <dir> <module>
  printf '{"name": "%s", "private": true}\n' "$2" > "$1/package.json"
}

fx_write_code() {
  mkdir -p "$REPO/services"
  cat > "$REPO/services/worker.ts" <<'TS'
// Polling worker.

// eslint-disable-next-line import/no-mutable-exports
export let cache: Map<string, string> = new Map()

// Polls until the deadline.
export async function run(deadline: number): Promise<void> {
  while (Date.now() < deadline) {
    await new Promise((resolve) => setTimeout(resolve, 1000))
  }
  await new Promise((resolve) => setTimeout(resolve, 50))
}
TS
  cat > "$REPO/services/worker.test.ts" <<'TS'
import { it } from 'vitest'

it('runs', async () => {
  await new Promise((resolve) => setTimeout(resolve, 10))
})
TS
}

fx_test_file() { printf '%s/m%s.test.ts' "$1" "$2"; }

fx_write_linter_config() {
  printf "export default [{\n  rules: {\n    'sonarjs/max-lines': ['error', { maximum: 400 }],\n  },\n}]\n" > "$REPO/eslint.config.mjs"
}

fx_write_linter_config_in_comment() {
  printf "export default [{\n  rules: {\n    /* 'sonarjs/max-lines': ['error', { maximum: 400 }],\n       'max-lines': ['error', 400], */\n    'no-console': 'error', // 'max-lines': ['error', 400]\n  },\n}]\n" > "$REPO/eslint.config.mjs"
}

# max-lines-per-function limits a function, not a file.
fx_write_linter_config_other() {
  printf "export default [{\n  rules: {\n    'max-lines-per-function': ['error', 50],\n    'sonarjs/max-lines-per-function': ['error', { maximum: 50 }],\n  },\n}]\n" > "$REPO/eslint.config.mjs"
}

# sonarjs/max-lines has no skip option and counts code lines; ESLint's own
# max-lines has the two.
fx_write_linter_config_skip() { # <both|comments>
  local opts='skipComments: true, skipBlankLines: true'
  [[ "$1" == comments ]] && opts='skipComments: true'
  printf "export default [{\n  rules: {\n    'max-lines': ['error', { max: 400, %s }],\n  },\n}]\n" "$opts" > "$REPO/eslint.config.mjs"
}

fx_write_linter_config_value() { # <limit text>
  printf "export default [{\n  rules: {\n    'sonarjs/max-lines': ['error', { maximum: %s }],\n  },\n}]\n" "$1" > "$REPO/eslint.config.mjs"
}

fx_write_linter_config_nolimit() {
  printf "export default [{\n  rules: {\n    'sonarjs/max-lines': 'error',\n  },\n}]\n" > "$REPO/eslint.config.mjs"
}

fx_write_imports() {
  mkdir -p "$REPO/core"
  cat > "$REPO/core/order.ts" <<'TS'
import { isAxiosError } from 'axios'
// import { z } from 'zod'
import { money } from './money'

const { readFile } = await import(
  'node:fs/promises'
)

const help = 'run: import { z } from "zod"'
const usage = `
import { z } from 'zod'
`
TS
}

fx_write_exposure() { # [path]
  local p="${1:-$FX_EXPOSURE_FILE}"
  mkdir -p "$REPO/$(dirname "$p")"
  cat > "$REPO/$p" <<'TS'
export function handle(res: Res, err: Error): void {
  console.error(`save failed: ${err.message}`)
  res.status(500).json({ error: 'internal error' })
  res.status(500).json({ error: err.message })
}
TS
}
