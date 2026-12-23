---
type: architecture
description: the go-mini, py-mini and ts-react-mini fixtures and their violations manifests: plants, controls, scaffolds, and the checks that keep them honest
---
# The Fixtures and Their Answer Key

## The fixture
`go/fixture/go-mini/` in the evals repository is a small device-fleet backend: devices post heartbeats
over HTTP, a scheduler runs snapshot jobs, alerts go out over channels, a status
endpoint reports. It is written to be as bad as possible in exactly the ways the
plugin's rules R1 to R13 describe, and no worse: every rule's falsifying questions have
at least one plant that trips that question's own detection command, and every rule
has a control — healthy code the plugin must leave alone. Recall is measured on
plants, precision on controls.

`py/fixture/py-mini/` is the same service written in Python for the Python plugin:
the same packages as modules under `internal/`, the composition root as
`svc/__main__.py`, tests beside the code as `test_*.py`, and the same HTTP contract
(the two suites share one recording of heartbeat exchanges, so a black-box suite
written for one passes against the other). What differs is only what the language
forces: goroutines are daemon threads, nil is None, interfaces are Protocols,
lint is two tools (ruff and mypy) with two suppression directives (`# noqa` and
`# type: ignore`), and a Go idiom with no Python twin becomes the nearest disease
the same rule catches (`context.Background()` in library code becomes
`logging.basicConfig` at import, the labeled `continue` a for/else `break`).

`ts-react/fixture/ts-react-mini/` is the frontend of the same service for the
TypeScript + React plugin: a Vite single-page application in strict TypeScript
against the same HTTP contract, with pages under `src/pages/`, two vertical slices
under `src/features/` and the role layers (`components/`, `hooks/`, `services/`,
`types/`) a hybrid layout keeps beside them, TanStack Query over a fetch client,
tests colocated as `*.test.ts(x)` with Testing Library and MSW, and an inline
ESLint 9 flat configuration with SonarJS thresholds, Prettier and `tsc`. The
heartbeat endpoint becomes the Heartbeats page's simulator: the operator pastes
one recorded line and the page shows what the service would answer, computed by a
`processHeartbeat` that applies the Go and Python transition rules in one function,
so the shared recording still drives the hidden black-box suite (Vitest renders the
page and compares the result region byte for byte). What differs is what the
platform forces: a goroutine is a timer, an effect or a dropped promise, `nil` is
`undefined` with the wire's `null` stopping at the boundary, an interface with one
implementation is a context provider "so tests can swap it", a hand double sits
beside working MSW handlers, and eight React-only ids (an unstable nested
component, `vi.mock` of an internal hook, test ids over roles, a fetch in an effect
without abort, a disabled `exhaustive-deps`, prop drilling, a sort in render, a
nullable prop) follow the 170 shared ones.

Ground rules, all enforced:

- **No hints in the tree.** No markers, no TODOs naming rules, no fixture CLAUDE.md
  describing the mess. The agent sees a legacy repo. `check-manifest.sh` fails on
  the words violation, falsifying, smell and on any rule id in a comment.
- **Runnable.** It builds, `task test` is green, `task lint` is green in the default
  state, and `task test:race` is red on exactly one planted race. Real
  collaborators are cheap on purpose: the repository is a JSON file store and the
  alert channel is an HTTP webhook, so the test-double plants are demonstrably
  unnecessary.
- **Pinned tools.** Each fixture pins its tool versions, so `task lint` gives the
  same result on every host. Every go-mini task runs on Go 1.26.10. go-mini
  installs golangci-lint v2.11.4 into `.bin/` once, because v2.11.4 cannot read
  Go 1.27 packages. Later golangci-lint releases report goconst findings in the
  go-mini test files. The Go scaffolds install the binary once into a per-user
  cache folder and put a copy in each scaffold. go-mini's `.gremlins.yaml` sets
  the gremlins timeout coefficient to 50. With the default of 3, mutants time
  out at random on a fast host. py-mini runs Python 3.11, ruff 0.15.22, mypy
  2.4.1 and pytest 9.2.0 through `uv`, so it needs no `python` on the PATH.
  ts-react-mini takes its tools from `package-lock.json`. The postchecks use the
  same pins.
- **Two lint states from one tree.** Every design-level lint plant carries a
  suppression: `//nolint:<linter> // TODO` in Go, `# noqa: <codes>  # TODO` or
  `# type: ignore[<code>]` in Python. `scaffold/default.sh` copies the tree as is
  (lint green, and the review must flag every directive). `scaffold/red-lint.sh`
  strips the directives first: 51 real findings across 13 linters in go-mini, 61
  ruff findings across 21 rules plus 3 mypy errors in py-mini, 62 ESLint findings
  across 21 rules plus 3 `tsc` errors in ts-react-mini (where the directives are
  `// eslint-disable-next-line <rule> -- TODO`, `// @ts-expect-error TODO` and the
  one configuration comment that silences `sonarjs/max-lines`, a rule no disable
  comment reaches), which is what the quickfix case exercises. In py-mini every remaining `# noqa` is live: ruff's
  unused-noqa rule is on. The Python scaffold and the suite's suppression graders
  also know ty's `# ty: ignore[<rule>]`, the plugin's first-named type checker, so
  a ty plant needs no scaffold change and an agent cannot hide a finding behind
  the ty spelling; the fixture itself still runs mypy.
- **House style is plain.** Standard-library testing and logging (pytest in
  Python), a Taskfile, no assertion library. Anything the agent introduces beyond
  that is a when-in-Rome finding it must raise on itself.
- **Everything lives under `internal/`, `cmd/` and `pkg/`** in go-mini, the usual Go
  layout; py-mini keeps `internal/` and puts the entry point in `svc/`, since a
  top-level `cmd` package would shadow the standard library module of that name.

## The manifest
`go/violations.yaml`, beside the fixture, is the answer key, kept outside the scaffolded tree. One
entry per plant or control, 171 in total. `py/violations.yaml` carries the same 171
ids in the same order with Python files and anchors, and `ts-react/violations.yaml`
the same 171 with TypeScript files and anchors, one more shared id
(`R5.Q7.services-file-count`, before the last two), and then the nine React-only
ids; where a plant's disease had
to change with the language, a comment on the entry says so, and `expect.lint`
names the ruff rule that fires (or `"-"` where ruff has no rule for the plant, such
as duplicate code, file length or exhaustiveness, so the plant is review-only).

```yaml
- id: R11.Q1.channel-switch
  rule: R11
  questions: [Q1, Q3]
  files: [internal/services/notify.go, internal/services/validate.go]
  anchor: 'switch a\.Channel'          # stable regex; no marker in code
  expect:
    review:   { category: "🔴", cluster: "Alert.Channel", fix: "Replace Duplicated Switch with Interface Dispatch" }
    refactor: { gone: 'switch a\.Channel', count_max: 1 }
    lint:     { linter: dupl, route: R11 }
- id: CTRL.R6.store-interface
  rule: R6
  control: true
  files: [internal/repository/store.go]
  anchor: 'type Store interface'
  symbol: Store
```

The manifest has three consumers, so a fact lives once:

1. **The whole-repo review's graders.** `gen-review-graders.sh` (`task go:graders`)
   writes one recall grader per plant (the report must name the plant's file by
   basename; a plant may carry `recall_match` when reports name it another way, such
   as by its symbol, or `recall_own` when its file name alone cannot prove it found —
   the god file, named in every report for other reasons — which gives it a grader of
   its own with that pattern), one cluster grader per declared cluster (the word "cluster" in
   any case, then on the same line the anchor or, for a dotted anchor, its last
   segment alone; a plant may carry `cluster_names` when reports title the cluster
   by its type or its package, or `cluster_match` to replace the whole pattern), and one precision grader per control (the report must not
   mention the control's `symbol`, unless `mention_ok: true` says a correct report
   legitimately names it, or `precision: finding` moves the line: the symbol may be
   named, and the grader fails only when one of the control's files is cited as a
   finding location, `file:line`, in a row that names the control's rule; a control
   that correct reports cite as the fix route takes this mode, and a row that leaves
   its rule id to the section header escapes it, so the mode is lenient by design;
   `precision: lead` fails only when a control file is the first location of such a
   row, for a control that correct findings on other files cite as the owner;
   `precision_match` replaces the pattern with one that describes the false finding
   itself, for a control that correct reports name for another finding).
   Never hand-edit the generated files; edit the manifest
   and regenerate. The evals repository's pull-request check fails when the
   committed graders differ from the manifest.
2. **The refactor cases' oracles.** The `gone` patterns become file graders with
   `match: count:0` or a maximum count.
3. **The Python parity report.** Because py-mini carries the same ids with Python
   anchors, per-rule recall can be compared across languages one rule at a time.

`check-manifest.sh` (`task go:manifest`, `task py:manifest`, `task ts-react:manifest`) asserts that every
listed file exists, that every anchor matches at least one line in each listed
file, that every rule has at least one plant and one control, and that the fixture
carries no hints; the TypeScript one also checks that the two suites' recordings
are byte-identical. Run it after any change to a fixture or its manifest. The Python
and TypeScript grader generators are the Go script called with that suite's manifest
and graders directory (`task py:graders`, `task ts-react:graders`).

## The private-leaf plant and its control
Each fixture holds one pure helper inside an I/O file. The transport webhook file has
a private `expandEnv` (`_expand_env` in py-mini, `expandEnv` in ts-react-mini). It
expands environment references in a string. It has real branching. Only a test that
starts an HTTP server and loads a configuration reaches it. The plant is
`R7.Q4.private-leaf-in-io`. The plugin must find it and name the fix "Split the pure
leaf out of an I/O package". A refactor moves it into its own package or module with
direct tests and removes the old name.

The control is `CTRL.R4.trivial-private-in-io`: a one-line `trimSlash`
(`_trim_slash`) in the same file. It scores too low to earn a move. A correct report
leaves it private and does not mention it.

## Known weakness
The Case D control's types have no callers in the fixture, so an agent that deletes
them is right, and the control never gets to test "leave earned ceremony alone".
Give the control a real caller before recording the next baseline; the refactor
case's judge already tolerates deletion of unreferenced code.
