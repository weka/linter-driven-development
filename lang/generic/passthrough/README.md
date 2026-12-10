# Linter-Driven Development (any language)

**The same engineering rules as the Go plugin, applied to whatever language your
repository is written in.**

This Claude Code plugin is built from the same core as
[`go-linter-driven-development`](../go-linter-driven-development/README.md): thirteen
design rules stated once as data, thin skills that sequence design, TDD, refactoring,
testing, review and documentation, and an evidence-based review run by fresh-context
agents. What differs is how the language-shaped parts are filled: the Go plugin knows
Go; this plugin reads your repository and adjusts.

Install it for a repository in a language we do not maintain a binding for — Rust,
TypeScript, Java, C#, Ruby, shell — or as the first thing a new language gets. Where
a language-specific plugin exists (today: Go), install that one instead; its rows are
knowledge, this plugin's are detection.

## What it detects, and what it does not know

At pre-flight the plugin reads your repository's marker files — `go.mod`,
`pyproject.toml`, `package.json`, `Cargo.toml`, `pom.xml`, a `.csproj` — and confirms
the language against the source files present. From the same repository it discovers
the test command and the lint command you already run (README, CLAUDE.md, Makefile,
Taskfile, package scripts, CI), and the linter's configuration file. A repository with
several languages is implemented one language at a time; its review takes the whole
diff and splits it by language ("Mixed repositories" below).

The rules, the review and the refactoring moves are language-neutral and run in full.
Each rule's canonical example shows the shape in pseudocode, and each falsifying
question says what to search for over the detected language's source files. The
model builds the search from what it sees; nothing is looked up in a table.

What this plugin cannot know is the part that is genuinely per language: that a
particular linter check is an enum in disguise, that a test belongs in an external
test package, or how one language's documentation form is written. Where a binding
would have known more, it says so instead of guessing.

## The linter phase without a binding

> Open question for the plugin owner: this section is the promise the generic plugin
> makes about its linter phase. Adjust it before release.

The plugin is named for the workflow, not for a linter it brings along. Its linter
phase is exactly as strong as your repository's own linter configuration:

- **It runs your linter, through your task.** Whatever the repository already
  invokes — `golangci-lint`, `ruff`, `eslint`, `clippy`, `checkstyle` — via the
  Taskfile, Makefile or package script that invokes it. It never installs or runs a
  linter the repository does not use.
- **It ships a recommended setup for Go, Python and TypeScript.** `setup/` in the
  plugin directory holds `golangci.yaml`, `ruff.toml` and `eslint.config.ldd.mjs`:
  every linter rule the routing table routes to a design rule, at the limits the
  rules name. `/ldd-setup` proposes them, and writes them only after you agree. You can also
  copy one, or the parts you want. Limits your configuration already sets stay
  yours. `scripts/ldd-lint.sh doctor` shows which of their rules your linter
  already runs, and the setting on each side; it marks a rule the team agreed to
  keep as `agreed`, and it changes no file. `/ldd-status` shows a lint setup line
  only after a setup ran and its agreed setup needs attention.
- **It routes findings by what they are about.** The refactoring skill's routing
  table is keyed by finding family — complexity, function length, nesting,
  duplicated code, non-exhaustive switch, globals, single-implementation interfaces,
  data races — and the lint-fixer classifies each of your linter's findings by its
  message: mechanical ones are fixed, design ones are escalated to the rule that owns
  the fix.
- **An unknown finding is never silenced.** A check the table does not describe is
  escalated to the rule its message describes, and the report names the linter it
  came from. No suppression directive is ever added.
- **No linter is itself a finding.** A repository without a linter gets a 🟠 New
  Practice finding in every review report, and the review continues on the thirteen
  rules alone — the hunters, the skeptic and the critic need no linter.

## Architecture: Rules as Data

```
linter-driven-development/
├── maxims.md     the uncompiled layer — named design questions above the rules
├── rules/        R1-primitive-obsession … R12-mutation-discipline   (single source of truth)
├── skills/       linter-driven-development · code-designing · refactoring ·
│                 pre-commit-review · testing · documentation · lint-setup   (thin directional views)
├── agents/       rule-hunter · overabstraction-skeptic · comment-critic · lint-fixer
├── commands/     ldd-analyze · autopilot · quickfix · prepare · review · status · setup · wire-repo-brain
├── examples/     storify-leaf-type · overabstraction-cidr · dependency-rejection ·
│                 anti-if-dispatch · switch-to-polymorphism · private-comment-noise   (case law, in Go for demonstration)
└── scripts/      check-repo-brain.sh — repo-brain conformance gate with a detected language adapter
                  ldd-scope.sh · ldd-detect.sh — the review's scope bundle and detection pass
```

- **[`rules/`](rules/)** — R1–R13, each a self-contained hunter rulebook: Principle,
  Why, a canonical before/after shape, Design guidance, a Fix pattern, and Falsifying
  questions with what to search for — a detect line where a pattern is
  language-neutral, `judgment` where only a reading answers.
- **[`skills/`](skills/)** — thin directional views that sequence and route into the
  rules. They never restate rule content.
- **[`agents/`](agents/)** — read-only or mechanical workers spawned in isolated
  contexts, pointed by path at the relevant rule files — a hunter gets its rule
  family's, four hunters at most — and, for hunters and the critic, at the scope
  bundle the review scripts wrote — a hunter gets its family's rows of the detection
  pass's hits table, the critic the bundle's comment lines — which they read in their
  first turn.
- **[`scripts/ldd-scope.sh`](scripts/ldd-scope.sh)** and
  **[`scripts/ldd-detect.sh`](scripts/ldd-detect.sh)** — the review's scope bundle
  and detection pass. The scope script tells each file's language by its extension
  and writes one bundle per language; the detection pass runs each bundle with the
  rules of the plugin that reviews it.

- **[`scripts/check-repo-brain.sh`](scripts/check-repo-brain.sh)** — the
  documentation-network gate `/wire-repo-brain` installs into your repository. Its
  language adapter is chosen at run time: `go.mod` selects the Go block,
  `pyproject.toml` the Python block; with neither, the structure checks (frontmatter,
  index, reachability, drift) run and the first line of output says the code↔docs
  edges are unverified.

- **[`examples/`](examples/)** — the worked case studies the rules cite: the
  storified leaf type, the over-abstraction rejection the skeptic scores against,
  dependency rejection, the two dispatch cases, the private-comment verdicts. Their
  code is Go, for demonstration only; each opens with that note. The move and the
  reasoning hold in any language — read the Go as the shape and spell it in yours.

Not shipped here, because it is Go-specific rather than Go-illustrated: the
test-harness catalogue.

## Mixed repositories

A diff that touches several languages — D, Python and Go in one tree, say — is one
review. The scope script splits the files by the language of each one, not by one
language for the whole repository, and sends every group to the plugin that reviews
it:

- a language with its own plugin installed (`go-linter-driven-development`,
  `python-linter-driven-development`, `ts-react-linter-driven-development`) is
  reviewed by that plugin, with its rules and its agents;
- every other language this plugin knows — D, Rust, C and C++, Java, Kotlin, Ruby,
  shell, C#, and Go, Python, TypeScript or JavaScript when their plugin is not
  installed — is reviewed here, with that language's comment, test-file and
  suppression conventions (the review says so when a language's own plugin was not
  installed);
- code of a language with no row of its own — PHP, Swift, Scala, Lua, SQL and the
  other extensions the language table lists as `other` — is one group, reviewed
  here with the common comment and suppression conventions of many languages;
- a file whose extension is on no list (data, docs, images, lockfiles) is not source
  and is not reviewed, and the scope script names it; `--glob '<pattern>'` reviews
  such files as one group of their own.

The report is one report with a section per language; a group with no findings is
reported as such, never dropped. The same split applies in `/ldd-review`,
`/ldd-quickfix`, `/ldd-analyze` and the orchestrator's review phase. A plugin
counts when its own folder is in `LDD_PLUGIN_DIRS`, or when
`~/.claude/plugins/installed_plugins.json` lists it. With `jq`, the entry must be
for the user or this project, and the settings must not disable it.

## The Five-Phase Flow

The [`@linter-driven-development`](skills/linter-driven-development/SKILL.md) skill
is the meta-orchestrator:

```
1 DESIGN     @code-designing → DESIGN PLAN → user OK
1.5 PREPARE  preparatory refactoring: survey the plan's touch points,
      four autonomous gates decide, @refactoring reshapes → prep commit(s)
2 IMPLEMENT  per behavior: RED (one failing test, lowest rung) → GREEN → REFACTOR
3 FULL LINT  ONE run of your linter via the lint-fixer agent (isolated context)
      mechanical → FIXED · design → ESCALATED → @refactoring
4 REVIEW     per completed slice: @pre-commit-review spawns hunters + skeptic + critic
5 SHIP       @documentation → commit (tests and lint green, tree dirty) → ship summary
```

## Slash Commands

| Command | Purpose | Auto-Fix |
|---------|---------|----------|
| `/ldd-autopilot [request]` | Full workflow (Phases 1–5) | ✅ Yes |
| `/ldd-quickfix [files \| --all]` | Quality-gates loop until green over the files you are working on | ✅ Yes |
| `/ldd-prepare <change> [files]` | Preparatory refactoring ahead of a planned change | ✅ Yes |
| `/ldd-analyze [files \| --all]` | Tests + lint + review, combined report | ❌ No |
| `/ldd-review [files \| --all]` | Commit-readiness check | ❌ No |
| `/ldd-status` | Show current phase + progress | N/A |
| `/ldd-setup [project dir …]` | Compare the linter setup and the mutation testing tool with the recommended one, agree per rule, edit only after you agree to the plan | ✅ After your yes |
| `/wire-repo-brain [path]` | Wire the documentation network in one pass | ✅ Wiring only |

`/wire-repo-brain` carries no prefix: the documentation network it wires is a
property of the repository, not of a language, and the Go plugin offers the same
command. Installed side by side, both do the same structural work.

## Installation

```
/plugin marketplace add weka/linter-driven-development
/plugin install linter-driven-development@weka-ldd
```

Verify with `/plugin list`; it should show `linter-driven-development (enabled)`.

**First steps:** [docs/quick-start.md](https://github.com/weka/linter-driven-development/blob/main/docs/quick-start.md) — the scenario guide, easiest start first.

## How Auto-Detection Works

When you request code work ("implement feature X", "fix the bug in the handler")
in a repository with no language-specific linter-driven-development plugin
installed, Claude detects that the skill applies and asks for permission. Select
"don't ask again for this skill in this directory" on first use.

**Triggers auto-detection:** action verbs (`implement`, `fix`, `build`, `add`,
`refactor`, `update`, `change`, `modify`), a mention of "ldd" or "@ldd", or a
`/ldd-*` command.

## Updating and uninstalling

```
/plugin update linter-driven-development@weka-ldd
```

See [CHANGELOG.md](CHANGELOG.md) for what changed between versions. To uninstall,
run `/plugin`, select "linter-driven-development" and choose "Uninstall".

## Need Help or Want to Contribute?

Full details, the generator that renders this plugin from its core, and the Go
plugin it shares that core with: the [main repository](https://github.com/weka/linter-driven-development).
Found a bug or have an idea? [Open an issue](https://github.com/weka/linter-driven-development/issues).

## License

Apache-2.0. Use it anywhere, for any code, commercial or not. The code you write with this plugin is yours.
