---
type: guide
description: how the plugin directories are generated from core/ and one binding under lang/, and the checks that keep them honest, including the one that every linter rule a routing table relies on is enabled in the binding's setup config, and the one source of the error invariants that R13 and the configs render from
---
# Plugin Generator

The four language plugin directories the marketplace serves,
`go-linter-driven-development/`, `python-linter-driven-development/`,
`ts-react-linter-driven-development/` and `linter-driven-development/`, are not
edited by hand. The marketplace also serves `ldd-pr-review/`, which is hand-written
and which the generator does not read. `tools/ldd-gen` renders each
from two sources: `core/`, the language-neutral text of the rules, skills, agents,
commands and the repo-brain gate, and one binding under `lang/` — `lang/go/` for the
Go plugin, `lang/python/` for the Python plugin, `lang/ts-react/` for the TypeScript +
React plugin, `lang/generic/` for the plugin that detects the language at run time. The
templating contract (the scalars, the include construct and its `core/includes/`
defaults, overrides, file-name templating) and the residue backlog live in
[core/README.md](../core/README.md); how a Go idiom in core prose is rendered for a
second language is decided in [language-residue.md](language-residue.md).

## Working on the plugins

1. Edit a file under `core/` or `lang/<binding>/`. Text that is the same for every
   language belongs in `core/`; text that names one language's tools, globs or
   idioms belongs in that binding as a `profile.yaml` scalar or an include file; the
   language-neutral default for an include slot belongs in `core/includes/`, where a
   binding without its own file picks it up. A binding may also declare
   `include_fallback` in its profile to read another binding's includes under one
   path prefix; the generic binding reads the Go case-study sections this way.
2. Run `task generate` for the Go plugin, `task generate BINDING=python` for the
   Python one, `task generate BINDING=ts-react` for the TypeScript + React one and
   `task generate BINDING=generic` for the generic one. Each renders
   its binding over its plugin directory: every file the generator owns is
   rewritten, and files it no longer produces are removed. A binding whose profile
   names a `handbook:` path also renders the standalone coding-rules document to
   that path, and a `digest:` path its implementer digest, both outside the plugin
   directory ([handbook.md](handbook.md)).
3. Commit the sources and the generated directories together. A binding without its
   rendered directory turns CI red for everyone, because `task check` renders every
   directory under `lang/`.

`task check` renders every binding to memory and compares it with the plugin
directory on disk, and the handbook and the digest with the files at their paths; any missing, extra or
changed file, or a changed executable bit, fails, and changed files print a unified
diff. The same run fails a binding whose routing text names a linter rule that its
recommended setup config does not enable (the routing check below). CI runs it on every pull request,
together with `task lint-core` (no hard residue in `core/`, the Residue section of
its README is current, and every falsifying question in `core/includes/rules/` and
`lang/*/rules/` carries exactly one well-formed detect line — the machine-readable
lead the review's detection script runs; the kinds and their shape are in
[token-budget.md](token-budget.md), "S8"), `task docs:check`, `task test-gate` (each
generated script passes its own fixture matrix — the repo-brain gate, the review's
scope bundle and its detection pass, the deferral ledger with one file for each branch, the Go, Python and TypeScript plugins on their
own row, the generic plugin once per language its block has a row for, and every
plugin on the mixed repository — D, Python, Go and TypeScript in one tree — that
proves the split by language), and the generator's unit tests and linter. `task test-gate` runs
the twenty test scripts (five scripts for each of the four plugins) at the same time. Each output line starts with
`[<plugin>/<script>]`, and the run fails when one script fails. The fixture matrix uses
GNU `sed`, so on macOS two of its cases fail while the same run passes on Linux.
Paths listed under `ignore` in the profile, such as eval cases copied under the
plugin's `evals/` directory at run time, are left alone by both `check` and
`generate`; a file the generator produces inside such a directory is still checked.

## The routing check

A routing table row that sends a linter rule's findings to a design rule, the R10
page that leaves the mechanical neighbors to the linter ("do not re-hunt them
here"), and a house rule's language aside in the handbook all tell the agent that
the linter reports that rule. When the recommended config under `setup/` leaves the
rule off, nothing reports it and nothing hunts it. `task check` therefore reads, for
every binding whose profile has a `lint_routing` block, the resolved text of
`agents/lint-fixer/routing-table.md` and `skills/refactoring/routing-table.md` (only
the rows whose route names a `rules/R…` file), `rules/R10/linter-neighbors.md` and
every `handbook/H*/spelling.md`, each from the binding or else its core default, and
the linter rules `core/invariants.yaml` lists for the binding's linter. Every
inline code span with the shape of the linter's rule names (a golangci-lint linter,
revive rule or govet analyzer; a ruff code or prefix; an ESLint rule id with a dash
or a slash) must be enabled by the rendered config the block names, read the way the
linter reads it: a golangci-lint linter in `enable` or the running default set and not
in `disable`, and a revive rule or govet analyzer only while its parent runs (a govet
analyzer only when `govet.enable` names it, even if `govet.disable` names it too: govet's
own default analyzers run unnamed, but they change with the version, so the check asks
for the name); a ruff
code whose most specific `select` or `extend-select` selector beats its most specific
`ignore` or `extend-ignore` one (a tie goes to the ignore; a selector matches by linter,
so `B` selects `B904` but not `BLE001`), the config read as TOML
from the root ruff reads (`[tool.ruff]` in a pyproject, else the top level) with each
`[lint]` option overriding its deprecated top-level twin,
and a preview-only code only under `preview = true` and, with
`explicit-preview-rules`, a selector naming that exact code; an ESLint rule whose last
severity, in its own `files` scope or in a config object for every file, is not off,
so an override for test files does not count against it. The ESLint config is
tokenized, not run: strings in every quote style with their escapes, both comment
kinds, and brackets balanced outside strings; a config object's `files` is compared as
its sorted list of globs, wherever in the object it sits, and a list holding `**/*` is
the every-file scope. A severity must be a literal (`'off'`, `'warn'`, `'error'`, 0, 1,
2): a constant or any other expression fails the check, since the config is not run. Mechanical and
escalation rows are not read: the configs leave style, naming and formatting to the
repository.

The block names the config path inside the plugin and the linter, and five lists
the profile documents entry by entry in its comments:

- `default_set` — rules the linter runs with no line in the config: golangci-lint's
  standard set. It counts only while the config runs the default set (golangci-lint's
  `linters.default` is `standard` or unset; ruff has no `select` key); a binding
  that lists it under a config that does not fails. The Python binding lists none,
  because ruff's default set changes between releases and a repository's own
  `select =` replaces it, so the config names every code.
- `left_to_repository` — rules the docs name that the config leaves off on purpose,
  such as `cyclop` beside the enabled `gocyclo`, or ESLint's `no-restricted-syntax`,
  whose settings name a module path only the repository knows.
- `not_rules` — spans of a rule's shape that name something else: a config key, a
  suppression directive, a subcommand of the gap linter.
- `wildcards` — for each wildcard rule name the docs use, such as
  `@typescript-eslint/no-unsafe-*`, the members the config must enable. One enabled
  match is not enough, and the config cannot say which members exist, so a wildcard
  with no entry, or an empty one, fails.
- `preview_rules` — ruff codes the docs name that run only in preview mode, such as
  `PLR1702`; ruff only.

An entry of `left_to_repository` the config enables, or an entry of any of the last
four lists that no source names any more, fails too, so the lists cannot go stale.
A code span with a rule's shape that is not a rule, such as `ctx` in a Go aside or
`SQL` in a Python one, fails the check. Write the word without backticks, or add it to
`not_rules` with its reason. The generic binding has no block: its tables route by finding family and name
no linter rule. The check lives in `routing.Check`; `routing.Parse` reads the enabled
rules from a golangci-lint, ruff or ESLint config.

Because the check reads the configs without running the linters, its reading is
tested against theirs. The differential tests in `internal/routing` feed the
recommended configs and edge-case variants to each linter and to `routing.Parse` and
require the same answer: golangci-lint's enabled linters for every linter it knows,
its revive rules and govet analyzers by behavior (a probe module trips each one, and a
sub-rule is on when golangci-lint reports it; every sub-rule the setup config
configures must have a probe),
ruff's `linter.rules.enabled` for every stable and preview rule (the default set read
from ruff itself for each preview setting), and, for ESLint, every rule entry, scope
and severity as node evaluates the config with its plugin imports stubbed. A test skips
when its tool is not on PATH; CI installs ruff and golangci-lint at the versions the
eval fixtures pin and sets `LDD_REQUIRE_LINTERS`, so there a missing tool fails. The
check does not read `linters.default: all` or `fast`, whose sets only the installed
linter knows: a config that uses one fails.

## The error invariants source

`core/invariants.yaml` is the one source of R13's invariants. Each record has an id
(`I0`…), a short name, the invariant's sentence, the falsifying question, its detect
line (a default, and one per linter where the languages differ), how a reviewer finds
a violation, what a violation is, and under `enforced_by` the rules of each linter
that really check it, plus the checks only a reader does. The file is data: the
generator never renders it into a plugin, and three template functions read it.

- `{{invariantTable}}` renders the invariant table of the rule's Why section. The
  enforcing column names the rules of the binding's `lint_routing.linter`, or every
  linter's rules for a binding without one.
- `{{invariantQuestions}}` renders one numbered falsifying question per invariant,
  with the binding's detect line. The detect-line lint (`task lint-core`) expands the
  call once per linter and lints each rendering.
- `{{invariantLabel "nilerr"}}` renders the invariants a linter rule enforces, as
  `I4 (handle once, log once)`, for a comment in a setup config. A rule the source
  does not list fails the render, so a comment cannot claim an invariant the source
  dropped.

The routing check holds every listed rule to the binding's setup config, and a listed
name without the shape of the linter's rule names fails it.

## The generator

`ldd-gen` is a small Go module under `tools/ldd-gen` with its own `go.mod`, so the
repository root stays free of any Go module or workspace file, and Go modules
checked out below the root (the evals clone, the eval fixture) build normally. The tasks run the tool from its own
directory and pass the repository root with `-root`. Inside, `Profile` parses and validates the binding's scalars, `Binding` resolves
includes, overrides and passthrough files, `Render` produces the plugin tree in
memory, `Compare` and `Write` sync that tree with the directory on disk, and
`routing.Check` holds the routing check.
