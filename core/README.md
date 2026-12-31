# Core

`core/` holds the language-neutral text of the linter-driven-development plugins:
rules, skills, agents, commands and the repo-brain gate, written once and rendered
per language. `lang/<lang>/` holds one binding per language: a `profile.yaml` with
the scalars the templates substitute, the snippet files they include, whole-file
overrides, and `passthrough/` for files copied into the plugin unchanged. Four
bindings exist: `lang/go/` renders `go-linter-driven-development/`; `lang/python/`
renders `python-linter-driven-development/`, adding a file wherever Python knowledge
beats detection and recording its positions in `docs/language-residue.md`, "The
Python binding"; `lang/ts-react/` renders `ts-react-linter-driven-development/` the
same way for a React application in TypeScript ("The ts-react binding" there); and
`lang/generic/` renders `linter-driven-development/`, the plugin for repositories
without a language binding — its profile holds phrases the model reads as
instructions, and it adds a file only where detection differs from knowledge
(`docs/language-residue.md`, "The generic binding").

`tools/ldd-gen` renders `core/` plus a binding into the plugin directory the
marketplace serves, and, for a binding whose profile names them, the standalone
coding-rules handbook and its implementer digest outside it (`coding-rules/go.md`
and `coding-rules/go.digest.md`, and the same pair for `python`, `ts-react` and
`generic`; "The handbook" below). Edit
sources here or under `lang/`, run `task generate` (and `task generate
BINDING=python`, `task generate BINDING=ts-react`, `task generate BINDING=generic`),
and commit all of them; `task check` fails when a plugin directory, a handbook or a
digest differs from its rendering.

## Templating

Go `text/template` with the default delimiters. Core files use only four constructs:

- `{{.Plugin}}`, `{{.Lang}}`, `{{.CmdPrefix}}`, `{{.SrcGlob}}`, `{{.TestGlob}}`,
  `{{.ProjectMarker}}`, `{{.Nolint}}`, `{{.CommentPrefix}}`, `{{.DefaultTest}}`,
  `{{.DefaultLint}}`, `{{.DefaultLintFix}}`, `{{.Nil}}`, `{{.Task}}`, `{{.DocForm}}`,
  `{{.DocComment}}`, `{{.SrcExt}}`, `{{.Unexported}}`, `{{.FileMaxLines}}`,
  `{{.PackageWarnFiles}}`, `{{.PackageMaxFiles}}` — scalars from `profile.yaml`.
  Six are single words core prose uses as common nouns (the missing value, a unit of
  concurrent work, the documentation comment form, the source-file suffix, the
  visibility of a non-public symbol); which sentences use them, and which Go idioms
  are includes instead, is recorded in `docs/language-residue.md`. The last three
  are the gap linter's thresholds, positive integers with the warning below the
  limit, so the prose that names a limit and the script that applies it cannot
  disagree. A template that names a scalar the profile does not define fails to
  render.
- `{{include "rules/R1/canonical-example.md"}}` — the body of that file under
  `lang/<lang>/`, with exactly one trailing newline removed. When the binding has no
  file of that name, the body comes from `core/includes/` under the same path: the
  language-neutral default, so a binding adds a file only where its language differs.
  A name found in neither place is an error. Files under `core/includes/` are never
  rendered as outputs. An include body is itself a template — it may name scalars —
  but it may not include another file. An include sits at a block boundary — a bullet, paragraph,
  fence or table row — never inside a sentence; which text is an include and which is
  reworded in core is decided in `docs/language-residue.md`.
- `{{invariantTable}}`, `{{invariantQuestions}}` and `{{invariantLabel "<rule>"}}` —
  R13's invariant table, its falsifying questions and a setup-config comment, read
  from `invariants.yaml`, the one source of the error invariants (`docs/generator.md`,
  "The error invariants source"). That file is data and is never rendered.
- `{{"{{"}}` — a literal `{{` in the rendered file. A core file that shows another
  tool's template text writes it this way: `{{"{{"}}.CLI_ARGS}}` renders to
  `{{.CLI_ARGS}}` (a Taskfile variable), and `${{"{{"}} github.base_ref }}` renders to
  `${{ github.base_ref }}` (a GitHub Actions expression). A closing `}}` needs no escape.

File-level rules the generator applies without template syntax:

- `include_fallback: {from: <lang>, under: <prefix>/}` in a profile makes another
  binding's include files stand in for the ones this binding lacks, for include
  names under that prefix only, before the core default is tried. One step only: a
  fallback binding may not itself fall back, and overrides and passthrough files
  never fall back. The generic binding uses it to read the Go case-study sections.
- `lang/<lang>/overrides/<core path>` replaces the core file of the same path (the
  path as written in `core/`, before file-name templating). The override is rendered as
  a template like the file it replaces and carries its own executable bit. An override
  with no matching core file is an error.
- File names are templates too: `core/commands/{{.CmdPrefix}}-analyze.md` renders
  to `commands/go-ldd-analyze.md` for the Go binding. The profile's `cmd_prefix` is
  limited to lower-case letters, digits and dashes, and a rendered path that is not a
  clean path inside the plugin is an error. `commands/wire-repo-brain.md` carries no
  prefix, so two installed bindings would both offer `/wire-repo-brain`; the second
  binding decides whether that command gets the prefix.
- This README and `invariants.yaml` are never rendered. Editor and OS
  droppings (`.DS_Store`, `._*`, `*.swp`, `*~`, `.#*`, `Thumbs.db`, `desktop.ini`) and
  any file or directory whose name the profile's `ignore` lists without a slash are never
  read as sources either.
- `task generate` refuses to write when two bindings name the same plugin, when the
  rendering has no named `.claude-plugin/plugin.json`, or when the target directory
  already holds files and its manifest names a different plugin. A wrong `plugin` name
  in a profile therefore cannot delete another plugin or any other directory.

Include files carry no leading or trailing blank lines; the surrounding template
owns them. That is what keeps a rendered file byte-identical to a hand-written one.

## The handbook

`handbook/coding-rules.md` is the one core file that is not a plugin file: it is the
template of the standalone coding-rules document a team reads without the plugin,
rendered for every binding whose profile names a `handbook:` path (a clean relative
markdown path under the repository root, outside every plugin directory, such as
`coding-rules/go.md`). `task generate` writes it, `task check` compares it, and a
file at that path that does not open with the generator's marker comment is never
overwritten. The rendered document restates nothing: besides `{{include}}`, the
template has five extraction functions that read the rules the plugin already
carries, so the handbook cannot drift from the plugin. A handbook for any binding
other than Go is also a residue gate: the render fails on any hard or soft residue
token in the rendered text, except the decided asides `interface` and `struct`,
because a Principle that reads as Go with no same-language example beside it is a
core sentence that wants a neutral rewrite.

| Construct | Renders |
|---|---|
| `{{section "rules/R1-primitive-obsession.md" "Principle"}}` | the body of that `## ` section of the core file, through the binding, with `` `Rn-….md` `` references shortened to `Rn` |
| `{{moves "rules/R1-primitive-obsession.md"}}` | the bold leads of the rule's Fix-pattern bullets, joined with ` · `; a lead that is a sentence (opens with an article, carries a comma, ends in punctuation) is guidance, not a move, and is left out |
| `{{questions "rules/R1/falsifying-questions.md" 1 4}}` | the bold headlines of the numbered questions in that include — the binding's file, else the core default — for the numbers given, or all of them with none; a number the file lacks is an error |
| `{{maxim "Tell, don't ask"}}` | `**Tell, don't ask.**` followed by that maxim's `**Ask:**` paragraph from `maxims.md` |
| `{{reviews "handbook/house-rules.md"}}` | the `**Review:**` lines of that include, joined with ` · ` |
| `{{maximName "Tell, don't ask"}}` | digest only: `**Tell, don't ask.**`, after a check that `maxims.md` has that heading with an `**Ask:**` paragraph |
| `{{handbookPath}}` | digest only: the path of the binding's handbook relative to the directory of its digest, each segment percent-encoded, as the destination of the link from one to the other |

`handbook/coding-rules.digest.md` is the template of the implementer digest, rendered
for every binding whose profile names a `digest:` path beside its `handbook:` path
(such as `coding-rules/go.digest.md`). It may use the five constructs above and the
two digest-only ones. It renders no examples: per rule it reads one line from
`handbook/Rn/digest.md`, which has a core default under `core/includes/handbook/Rn/`
and a binding file only where a language needs other words. The digest has the same
marker, the same refusal to overwrite, the same drift check and the same residue gate
as the handbook. It also has a ceiling: a rendering over 8,000 bytes fails.

What the binding supplies, under `lang/<lang>/handbook/`: `R1/example.md` to
`R12/example.md`, one short before-and-after per rule with an optional aside on the
language's position (`> **In Go:** …`); `house-rules.md`, the rules that exist only
in that language, each a `### ` heading, a short principle and one `**Review:**`
line; and `mechanics.md`, extra rows for the mechanics table. The examples have a
core default under `core/includes/handbook/Rn/example.md`: the same before-and-after
in the pseudocode dialect of the canonical examples, closed by a `> **Spelling:**`
aside that names the per-language form of what the fence leaves abstract (failure,
absence, visibility, the spawn and the join). The generic binding renders those
defaults as they are; a language binding writes all twelve of its own. `house-rules.md`
and `mechanics.md` have no core default: a binding that names a `handbook:` path
writes both. The shared
house rules `H1…` are core: `core/includes/handbook/Hn/rule.md` states each once,
and `Hn/spelling.md` carries the language's aside and its `**Review:**` line, with a
neutral core default a binding replaces. How to read
and consume the result: `docs/handbook.md`.

## What stays in the binding

Some Go-owned files have no portable text worth extracting, or their seams are not
clear yet. They sit under `lang/go/passthrough/` and are copied into the plugin
unchanged. Promotion into `core/` happens when a second language needs the text:

- `skills/testing/reference.md` and `skills/testing/examples/`: a Go test-harness
  catalogue. The generic binding ships a short `skills/testing/reference.md` of its
  own that says so and points at the repository's test utilities; the Python binding
  ships a short pytest catalogue in the same shape, and the ts-react binding a
  Vitest, React Testing Library and MSW catalogue.
- `README.md`, `CHANGELOG.md`, `.claude-plugin/plugin.json`: describe or configure
  the Go plugin itself.

Three promoted pieces carry a note here because the Go plugin renders them
differently from the other bindings:

- `examples/*.md`, the six case studies, are core templates. Each keeps its title,
  section headings and doctrine — the verdicts, scorecards, decision questions and
  the skeptic's operating rule — in core, and renders every code section (a fence
  with the paragraphs that narrate its identifiers) from an include under
  `examples/<case>/`. The Go binding's sections are cut from the original text; the
  Python binding's are written in Python, the ts-react binding's in TypeScript and
  TSX. The generic binding declares
  `include_fallback: {from: go, under: examples/}` in its profile, so it reads the
  Go sections, and adds the demonstration note through
  `examples/language-note.md` — the one include that carries its own leading and
  trailing blank lines, because its default (and the Go and Python rendering) is
  empty and the template's line then becomes the paragraph break. These sections
  have no neutral default under `core/includes/`: a binding writes them or names
  a fallback, and the generator says so when it does neither.

- `skills/documentation/reference.md` is a core template. The Comment Value Toolbox
  and the templates after it are core; the doc-comment menus, the decoder-ring and
  runnable-example fences, the conventions-doc language sentence, the tail of the
  code-comments checklist and the bug-fix examples are includes, with the Go text
  under `lang/go/skills/documentation/reference/` and neutral defaults under
  `core/includes/`.
- `scripts/ldd-scope.sh`, `scripts/ldd-detect.sh`, `scripts/ldd-scope_test.sh` and
  `scripts/ldd-detect_test.sh`, the review's scope bundle, its detection pass and
  their fixture matrices, are core templates. The scripts read two includes with a
  core default: `scripts/ldd-langs.sh`, the language table (a file's language by
  its extension, the plugin written for a language, where an installed plugin lives)
  — the same in every plugin, so two plugins that split one scope agree on every
  file — and, in the tests, `scripts/ldd-mixed-fixture.sh`, the four-language (D, Python, Go, TypeScript)
  repository the routing cases build. They read two includes with no core default:
  `scripts/ldd-lang.sh`, the language block (the language ids the plugin reviews
  itself, and per id the test-file test, the suppression directive, the comment
  marker and its directive forms), and `scripts/ldd-fixture.sh`, the fixture rows
  the matrix runs and the ids of the mixed repository the plugin reviews itself.
  Every binding writes both; the generic binding's block carries one row per
  language the table names, so it reviews any of them when no plugin written for
  that language is installed. The split and the routing are core: a scope is grouped
  by the language of each file, a group goes to the plugin installed for its
  language, else to this plugin's block, else to the generic plugin, else it is
  excluded and every file of it named. The detection script knows five detect
  kinds; `Detect-script: <script> <subcommand> [--flag …]` runs a sibling script
  from an allowlist (today `ldd-lint`, with `file-length`, `package-size` or `error-text`) once
  per distinct line and records its findings as `script` rows. A script that
  exits other than 0 makes its counts row `inconclusive`, and the linter's
  threshold lines print under the `R9 gate:` line.
- `scripts/ldd-lint.sh` and `scripts/ldd-lint_test.sh`, the gap linter and its
  fixture matrix, are core templates. The linter measures lines per source file and
  source files per directory, where the repository's linter does not hold them. It
  reads the language table and the language block, and a third include with a core
  default, `scripts/ldd-lint-langs.sh`, the linter table: per language id, the
  comment syntax, the files a directory count leaves out, and whether the
  repository's own linter config names a file-length rule. For R13 the table also
  holds the pattern of `error-text` (a branch on an error's text), the check of
  `error-exposure` (an error's default text written into a response, a status or a
  view; a pattern for Go and TypeScript, a syntax-tree reader for Python that needs
  `python3`) and the import reader of `boundaries` (the import map that lint-setup
  classifies into layers), with the origin of each import. A named rule belongs to
  the linter, so by default the script reads no limit out of a config and measures
  none. With `file-length --measure-held`, which the review uses because it runs no
  linter, the script reads the rule's limit and its skip options from the config as
  text and counts as that linter counts, as far as the config says; a limit it cannot
  read is measured at the default, and the threshold line says so. The linter stays
  the enforcer. `package-size --over-limit` lists only the directories at or over
  the limit and leaves out the warning zone; the review uses it. The table also holds the doctor's part per linter: the commands that
  ask the installed linter which rules it runs (and, for ruff and ESLint, every
  setting), and the presence check for revive rules, which golangci-lint does not
  report. The table is the one place core
  names linters, and its `residue-exempt:` marker says so. The
  matrix reads the binding's `scripts/ldd-fixture.sh` for the source suffix, the
  comment forms, a test file's name and two linter configs per row: one that names the
  file-length rule and one that names a rule of a similar name. Its doctor cases read
  a fourth include, `scripts/ldd-lint-fakes.sh`, also `residue-exempt:`: a fake of
  each language's linter that prints the real one's output, so the cases run where
  no linter is installed; where one is, a case checks the doctor against it.
- `scripts/ldd-ledger.sh` and `scripts/ldd-ledger_test.sh`, the deferral ledger and
  its fixture matrix, are core templates with no includes. The ledger is one file for
  each branch, in the `ldd/` directory of the repository's common git directory. A
  row stays when a linked worktree is removed. Two runs of `add` or `clear` at the same
  moment take turns through a lock directory next to the file. A row is a deferred finding, a deferred
  prep move, or a mutation run that did not execute. The workflow calls `show` one
  time, at ship time, and prints its output before the `Stop check` block. The workflow skills and the prepare command run `add` and `show` with no
  permission prompt; the status command runs `show` only. The agent runs `clear` only
  when the user asks for it.
- `scripts/check-file-growth.sh` and `scripts/check-file-growth_test.sh`, the growth
  check for long files and its test matrix. The setup skill copies the script into a
  project, so the script needs nothing from the plugin. It counts code lines with the
  include `scripts/ldd-strip-comments.sh`, which `scripts/ldd-lint.sh` reads too, so both
  give one count.
- `setup/golangci.yaml`, `setup/ruff.toml` and `setup/eslint.config.ldd.mjs`, the
  recommended linter configurations, are core templates rendered into every plugin,
  so the generic plugin carries all three for the languages it reviews. Each enables
  the linter rules the bindings' routing tables route to a design rule, at the
  limits the rules name, and takes the file-length limit from `{{.FileMaxLines}}`.
  The profile's `lint_routing` block names a binding's config, and `task check`
  fails on a rule its routing tables, R10 page or house-rule asides rely on that the
  config leaves off (`docs/generator.md`, "The routing check").
  Each names its linter on purpose and carries a `residue-exempt:` marker. The gap
  linter's threshold line names the file and rule that would hold a limit, and the
  `ldd-lint` matrix checks that the file sets that rule at the scalar's value; when
  `golangci-lint`, `ruff` or `node` is on PATH, the matrix also has each tool check
  its file.
- `skills/lint-setup/` renders the same in every plugin but one file. Its `SKILL.md` names no
  linter; the per-linter recipes are in `golangci-lint.md`, `ruff.md` and
  `eslint.md` beside it, each with a `residue-exempt:` marker, so the generic plugin
  carries all three. Its `allowed-tools` list names the linters' check commands, so it
  is the include `skills/lint-setup/allowed-tools.md` under `core/includes/`, with its
  own marker. The `/<prefix>-setup` command reads the same include, so the command
  grants no tool that the skill does not. The trigger clause of its description is a binding include,
  `skills/lint-setup/description-scope.md`, with no core default. So is the body of
  `boundaries.md`, the reference of its step 3b (the error boundaries of R13):
  `skills/lint-setup/boundaries.md` holds the language's infrastructure packages,
  error libraries, wrappers and loggers, its edges, its leak patterns and each
  template rule filled in. The Go, Python and ts-react bindings write theirs from
  knowledge; the generic binding writes an instruction to classify by what a package
  does, with examples, and names the three template rules the configs carry.
- `scripts/check-repo-brain_test.sh` is a core template whose cases read one include,
  `scripts/repo-brain-fixture.sh`: the fixture rows (marker, code file, second
  package, sub-project) for every language the rendered gate's adapter serves. The
  Go binding keeps its previous matrix verbatim as the one override in this
  repository, `lang/go/overrides/scripts/check-repo-brain_test.sh`, so the Go plugin
  stays byte-identical; the override goes when a Go release adopts the promoted
  matrix with a Go fixture include. The Python and ts-react bindings each run one
  row of their own.

## Residue

`task lint-core` scans `core/` for language-specific text and rewrites this section.
Hard residue is a plugin-name or command-prefix literal, a `golangci` reference, a
source-file glob or a nolint directive: each has a profile scalar or an include, so a
hit is a missed substitution and fails the check. A file that names every language
on purpose and renders the same in every plugin — the language table, the
mixed-repository fixture, a test that names the sibling plugins it routes to —
carries `residue-exempt: <why>` in its first twenty lines and is scanned for soft
residue only. Soft residue is Go vocabulary that
reads fine in a Go plugin (`nil`, `ctx`, goroutines, `interface`, error tuples,
standard-library calls, linter and library names such as `exhaustive` or `testify`);
it is the list of words a second language binding must decide how to render, by
scalar, include or whole-file override. The decision per token is recorded in
`docs/language-residue.md`.

<!-- residue:begin -->
Hard residue: none. No plugin-name or command-prefix literal, golangci
reference, source-file glob, nolint directive, scalar word or retired Go idiom is
left in core/.

Soft residue by token (157 lines):

| Token | Lines | Files |
|---|---:|---:|
| interface | 89 | 26 |
| Go (the word) | 25 | 11 |
| Go stdlib | 13 | 7 |
| Go code fence | 12 | 1 |
| struct | 7 | 5 |
| func | 5 | 3 |
| Go linter name | 4 | 1 |
| go.mod | 4 | 3 |
| race detector | 2 | 2 |
| sync. | 1 | 1 |

Soft residue by file (157 lines):

| File | Lines | Tokens |
|---|---:|---:|
| `skills/documentation/reference.md` | 18 | 5 |
| `rules/R11-conditional-dispatch.md` | 13 | 1 |
| `rules/R6-test-only-interfaces.md` | 13 | 1 |
| `includes/scripts/ldd-mixed-fixture.sh` | 11 | 4 |
| `includes/scripts/ldd-lint-langs.sh` | 10 | 5 |
| `includes/rules/R6/falsifying-questions.md` | 8 | 1 |
| `maxims.md` | 7 | 4 |
| `examples/switch-to-polymorphism.md` | 6 | 2 |
| `includes/rules/R11/falsifying-questions.md` | 6 | 1 |
| `examples/anti-if-dispatch.md` | 5 | 1 |
| `skills/code-designing/SKILL.md` | 5 | 1 |
| `skills/lint-setup/golangci-lint.md` | 5 | 2 |
| `setup/golangci.yaml` | 4 | 2 |
| `skills/refactoring/reference.md` | 4 | 1 |
| `skills/testing/SKILL.md` | 4 | 1 |
| `includes/handbook/R6/example.md` | 3 | 1 |
| `includes/skills/documentation/reference/doc-comment-menus.md` | 3 | 1 |
| `includes/handbook/R11/example.md` | 2 | 1 |
| `includes/rules/R10/falsifying-questions.md` | 2 | 2 |
| `includes/scripts/ldd-doctor-skip-cases.sh` | 2 | 1 |
| `rules/R7-test-placement.md` | 2 | 1 |
| `scripts/ldd-lint.sh` | 2 | 1 |
| `skills/pre-commit-review/SKILL.md` | 2 | 1 |
| `skills/pre-commit-review/reference.md` | 2 | 1 |
| `agents/overabstraction-skeptic.md` | 1 | 1 |
| `examples/storify-leaf-type.md` | 1 | 1 |
| `includes/agents/lint-fixer/routing-table.md` | 1 | 1 |
| `includes/handbook/R6/digest.md` | 1 | 1 |
| `includes/rules/R1/canonical-example.md` | 1 | 1 |
| `includes/rules/R10/canonical-example.md` | 1 | 1 |
| `includes/rules/R11/canonical-example.md` | 1 | 1 |
| `includes/rules/R3/canonical-example.md` | 1 | 1 |
| `includes/rules/R6/canonical-example.md` | 1 | 1 |
| `includes/rules/R7/falsifying-questions.md` | 1 | 1 |
| `includes/rules/R8/falsifying-questions.md` | 1 | 1 |
| `includes/rules/R9/canonical-example.md` | 1 | 1 |
| `includes/skills/refactoring/routing-table.md` | 1 | 1 |
| `includes/skills/refactoring/testing-integration.md` | 1 | 1 |
| `rules/R10-concurrency-safety.md` | 1 | 1 |
| `rules/R2-self-validating-types.md` | 1 | 1 |
| `scripts/ldd-scope_test.sh` | 1 | 1 |
| `skills/linter-driven-development/SKILL.md` | 1 | 1 |
<!-- residue:end -->
