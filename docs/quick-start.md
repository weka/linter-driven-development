---
type: guide
description: how to start working with a linter-driven-development plugin — from setting up the linter, with the error-boundary rules it derives from the repository's layers, and the one-line prompt that runs the whole workflow, through reviewing and fixing code you already wrote, to feeding it a plan, running it from a subagent, and sharing a repository between two language plugins
---
# Quick Start

The scenarios below go from the easiest to the most involved. Start with the first
one. Move down only when your situation needs it.

Commands are shown for the Go plugin. Every plugin has the same commands with its
own prefix. A repository with two languages installs two plugins; section 7 says how
they share it.

| Plugin | Prefix | Example |
|---|---|---|
| go-linter-driven-development | `/go-ldd-` | `/go-ldd-autopilot` |
| python-linter-driven-development | `/py-ldd-` | `/py-ldd-autopilot` |
| ts-react-linter-driven-development | `/tsr-ldd-` | `/tsr-ldd-autopilot` |
| linter-driven-development (any other language) | `/ldd-` | `/ldd-autopilot` |

## Install once

```
/plugin marketplace add weka/linter-driven-development
/plugin install go-linter-driven-development@weka-ldd
```

No configuration to run. The plugin finds your test and lint commands in the
Taskfile, Makefile, README or CLAUDE.md. The plugin's `setup/` directory holds a
recommended linter configuration for Go, Python and TypeScript; the next section
shows how to adopt it. The first time the workflow starts, Claude asks for
permission to use the skill. Choose "Yes, and don't ask again for this directory".

## Set up the linter

Run `/go-ldd-setup` on a project before its first workflow run, or when you want a
tighter linter. The recommended linter configuration makes the design triggers
fire. The command does this:

1. It compares the linter setup of the project with the recommended one. It also
   checks the mutation testing tool that runs over each pure leaf type (gremlins for
   Go, mutmut for Python, StrykerJS for TypeScript).
2. It maps the error boundaries of R13 from the code. The gap linter's
   `boundaries` subcommand lists each package's imports; the command sorts the
   packages into the core, the adapters (they import a database driver, an HTTP
   client, a cloud SDK or a broker) and the client-facing edges. It reads the house
   convention: the error library, the wrapper, the logger and the failure policy
   (fail by default). It scans three leaks: an error's text sent to a client
   (`error-exposure`), an infrastructure error inspected above an adapter, and an
   error inspected by its text (`error-text`). A repository with no layers and no
   client skips this step and says why.
3. It shows each rule that needs a decision, with the recommended value, the
   project's value and the finding count at each. Each leak class is a row too: the
   rule that would catch it, filled with the repository's own paths (`depguard` for
   Go, an import-linter contract for Python, `no-restricted-imports` and
   `no-restricted-syntax` selectors for TypeScript), with examples and a count. The
   leaks that exist today are listed once, ranked, as work to track. When the
   mutation tool or its task is missing, a row recommends a `mutate` task that
   installs and runs it. When nothing stops an old long file from growing, a row
   recommends `check-file-growth.sh`: a small script that the project keeps and CI runs.
4. You agree per rule: take the recommended value, keep your own, give another
   value, turn the rule off, or leave the value to your organization.
5. It shows the edit plan as one diff per file, and the hooks that change for each
   teammate's commit.
6. It edits only after you say yes to the plan. Then it records the agreement in
   `.ldd-lint.yaml`, with the layer map and the house convention.

An agreed rule is not asked about again. The mutation tool row has no record, so
the command asks again while the tool is missing. `/go-ldd-status` shows a "Lint setup" line
only after a setup ran and the linter no longer matches what you agreed, or a core
package imports an infrastructure package that the layer map was agreed without. Run
`/go-ldd-setup` again to agree the change or to restore the agreed value. A repository
with more than one project takes a directory per project: `/go-ldd-setup web/ api/`.

## 1. A feature or a bug fix, from zero

Say what you want in plain words:

```
/go-ldd-autopilot fix the retry bug in client.go
/go-ldd-autopilot add rate limiting to the upload handler
```

The same words without the command also work: any request to implement, fix, add or
refactor code starts the workflow on its own. The command makes it explicit. Then:

1. **Design.** You get a DESIGN PLAN: the types, the behaviors, the tests. Read it.
   This is the cheapest moment to change direction. Say OK.
2. **Implement.** The plugin runs alone: a preparatory refactor when needed, then one
   failing test, the code that passes it, and a lint pass, per behavior. Do not
   interrupt. `/go-ldd-status` tells you where it is.
3. **Review.** You get an advisory report. Nothing in it blocks the commit. Fix 🐛
   Bugs now. The report recommends fixing 🔴 Design Debt before the commit; you may
   commit as is. 🟡 and 🟢 are your call: say "fix all" or "defer the yellow ones".
   After the fixes, the review runs again over the changed files, two times at most. A
   finding that remains after that is open, and the deferral ledger lists it.
4. **Ship.** Documentation and a commit. You get the hash and the deferral ledger:
   each deferred or open finding, each deferred prep move, and each mutation run that did not
   execute. The ledger is one file for each branch, and it stays when you remove a worktree. When each row is fixed or accepted
   as debt, ask: "clear the ledger". The plugin clears it only when you ask.

A bug fix differs only in the first step: the plan is short, and the first failing
test is the reproduction.

## 2. Review before a commit or a pull request

```
/go-ldd-review
```

Read-only. It runs the rule hunters, the over-abstraction skeptic and the comment
critic over a diff and reports 🐛 Bugs, 🔴 Design Debt, 🟡 Readability Debt and
🟢 Polish. It never edits and never commits. The scope is the first of these that
applies:

- **A path**: `/go-ldd-review ./pkg/foo/` reviews those files.
- **A dirty tree**: your uncommitted changes. This is the pre-commit review.
- **A clean tree**: every change since the branch left its base, the diff a pull
  request shows. This is the branch review. Check out the branch, commit everything,
  run the command.

It reviews code against the rules and reports bugs. It does not read a pull request's
description and does not post comments on it. To fix what it finds, run
`/go-ldd-quickfix` over the same scope.

## 3. Code you already wrote

```
/go-ldd-quickfix
```

One command, until green: tests, lint, the review from the previous section, the
fixes, and the commit. It skips design and the test-first loop. The scope follows
the same rules as the review: a path fixes that package, a dirty tree fixes your
changes, a clean tree fixes the branch. It never touches the whole repository
unless you pass `--all`.

The commit is part of the command. Nothing to run before or after it.

## 4. A repository that never ran the plugin

```
/go-ldd-analyze --all
```

Read-only. Shows the size of the debt before you fix anything. Then fix one package
at a time with `/go-ldd-quickfix ./pkg/x/`. A whole-repository `--all` fix is a long
run; start it on purpose, not by accident.

## 5. You already have a plan

Many people plan first, with plan mode, a brainstorming skill or a design document.
Keep doing that. The plan and the DESIGN PLAN answer different questions:

- **Your plan says what**: the behaviors, the scope, the acceptance criteria.
- **The DESIGN PLAN says how the code is shaped**: the types, their constructors,
  the package layout, where each helper lives.

Save the plan where git does not track it: outside the repository, for example
under `~/.claude/plans/`, or in a directory your repository ignores. A plan
directory inside the repository is only safe once it is listed in the ignore file;
check before the first commit. Then start the workflow and point at it:

```
implement .planning/rate-limit.md with ldd
```

The design phase reads your plan and skips the questions it already answers. Check
the DESIGN PLAN against your plan before you approve it. Your plan is the authority.
A DESIGN PLAN line that contradicts a sentence of your plan is a conflict to settle
now, before the first test is written.

Things to watch:

- **Your plan already says how.** The design phase still produces its own shape. When
  the two disagree, pick one. Do not let both ship half.
- **Your plan has many steps.** One run of the workflow is one coherent set of
  behaviors that commits green. Run it once per step, not once over the whole plan.
  Each step gets its own review and its own commit.
- **Another skill wants to execute the plan.** Two drivers on one task collide. For
  code steps, name the plugin: "execute step 3 with ldd".
- **The plan delivers no new behavior** ("clean up module X"). There is no failing
  test to write. The workflow runs the refactoring skill over the files you name,
  then lint, review and ship.

## 6. Running the plugin from a subagent

Some plans are executed by subagents, one per step, often on a cheaper model. The
plugin works there, with one limit: **a subagent cannot spawn subagents.** The
workflow spawns agents in several places: the preparatory refactor's skeptic, every
refactoring step's comment critic, the full lint pass and the review. Inside a
subagent those steps lose their isolated context. The review degrades to a
self-review, which is weaker: a fresh context is what makes the review's findings
trustworthy.

Split the work by where agents can be spawned:

**In the subagent**: the design, and the failing test and the code that passes it,
per behavior. This is the token-heavy part. A cheaper model does it well. The
subagent does not refactor: the preparatory refactor and the refactoring step after
each green test spawn agents, so they move to the main session. Paste this into
each plan step:

```
Implementation: invoke the skill go-linter-driven-development:linter-driven-development.
Run the design phase, then for each behavior only the failing test and the code
that passes it. The DESIGN PLAN is pre-approved by this step; do not wait for user
OK. Skip the preparatory refactor and the refactoring step. Do not spawn agents, do
not run the lint, review or ship phases, do not commit. Report the files touched
and the behaviors delivered.
```

**In the main session**, after each step returns:

1. `/go-ldd-quickfix <files from the report>`. Lint, review, the refactoring moves
   the lint and the review call for, and the commit, with the agents in their own
   contexts.
2. "Use the documentation skill to document <the step's behavior>", then commit.
   The quickfix command does not write feature documentation; the full workflow
   does this in its ship phase, so the main session does it here.

Give the commit one owner: the step text above tells the subagent not to commit,
and your plan executor must not commit either, because the quickfix command does.

At the end of the whole plan, with a clean tree, `/go-ldd-review` runs the branch
review from section 2.

## 7. A repository with more than one language

A Go backend and a TypeScript + React frontend in one repository: install both
plugins. They live side by side; nothing in their names collides.

```
/plugin install go-linter-driven-development@weka-ldd
/plugin install ts-react-linter-driven-development@weka-ldd
```

Each plugin sees only its own files. The Go plugin scopes, lints and reviews `*.go`
files; the TypeScript plugin scopes `*.ts` and `*.tsx` files. A command never
touches the other language. The consequences:

- **Use the prefixed command, not the plain prompt.** Both plugins match a mixed
  repository, so a plain "fix the retry bug" has two candidates. The prefix leaves
  no doubt:

  ```
  /go-ldd-autopilot fix the retry bug in the API client
  /tsr-ldd-autopilot add the upload progress bar
  ```
- **Review the branch twice.** On a clean tree, `/go-ldd-review` reviews the
  backend half of the branch and `/tsr-ldd-review` the frontend half. The same for
  `/go-ldd-quickfix` and `/tsr-ldd-quickfix`: each fixes and commits its own files.
- **A feature that crosses the boundary is two slices.** Agree on the contract first,
  the endpoint and its payload, in your plan. Then run the backend slice with the Go
  plugin and the frontend slice with the TypeScript plugin, each with its own review
  and commit. One plan step per language keeps the subagent flow from section 6
  unchanged.
- **Start where the markers are.** Each plugin looks for its project marker, the Go
  module file or a package manifest that names React, in the working directory or a
  parent. When
  the backend and the frontend live in sibling directories, open the session in the
  directory you work on, or add it to the session, so the plugin finds its marker.
- **Wire the documentation from both plugins.** Each plugin's `/wire-repo-brain`
  wires the repository's documentation structure, plus the code-to-docs edges and
  the sub-project doc roots of its own language only. It reports the other
  language's sub-projects instead of wiring them. Run the Go plugin's pass and the
  TypeScript plugin's pass; the structure work is the same, so the second run has
  little left to do there.

## Rules of thumb

- Let a phase finish. Stopping in the middle of implementation leaves a tree that is
  half green.
- The review is advisory. It never blocks a commit. You decide what to fix.
- Reshape before a big change: `/go-ldd-prepare "<the change>"` refactors what the
  change will touch, so the change itself lands by adding code, not by rewriting it.
- One expert at a time is fine: "use the code-designing skill for the payment
  types", "use the refactoring skill on the request handler", "use the testing skill
  to structure the tests for the client". The refactoring skill alone runs no review:
  run `/go-ldd-review <the files it changed>` after it. A request that names no skill, such as "make the
  request handler readable", runs the whole workflow, with the review.
- The ship summary has a line for the review. When you told the plugin to skip the
  review, that line says so.
- The ship summary also has a line for the documentation. It names the doc files that
  changed, or it gives the reason why no doc file changed. Quickfix has no
  documentation step, so its summary has no such line.
