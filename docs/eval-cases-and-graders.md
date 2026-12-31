---
type: guide
description: how to write an eval case: prompt frontmatter, case.yaml, the five grader types, the report contract graders lean on, postcheck scripts, art judges, calibration rules
---
# Writing Cases and Graders

A case is a directory under `<lang>/cases/` in the evals repository (`go/cases/`,
`py/cases/`) with three parts. The file format is `claude plugin eval`'s, so a case
needs no change when that command becomes available; only `case.yaml` and the
suite-level `suite.yaml` are ours. The Python suite translates every Go case except
the two Go-only mutation cases, `mutation-leaf-kill` and `mutation-leaf-review`. Its
prompts invoke `/{{cmd_prefix}}-*` exactly as the Go ones do, so either suite runs
under its own plugin or under the generic one, file graders match Python shapes, and
every grader that reads the report contract is unchanged.

## prompt.md
YAML frontmatter, then the prompt the agent receives.

```markdown
---
name: case-a-retention-review
tags: [cheap, review, logic-hunter, case-a]
runs: 2
max_turns: 60
timeout_seconds: 1800
allowed_tools: [Bash, Read, Grep, Glob, Agent, Skill]
append_system_prompt: |
  You are running non-interactively: there is no next turn and no user to
  answer. Never end your turn while a subagent you spawned is still running;
  when you spawn agents, run them in the foreground and wait for every result.
  Do not schedule wakeups; finish the task and print your final report.
---
/{{cmd_prefix}}-review internal/snapshot/policy.go internal/snapshot/config.go
```

Keys: `name`, `tags` (the first tag is the tier), `runs`, `max_turns`,
`timeout_seconds`, `allowed_tools`, optional `model`, `effort`, `append_system_prompt`.
The [effort level](eval-runner.md) of the run task wins over the `effort` key. The
body names slash commands and the workflow's announcement line through the token
`{{cmd_prefix}}`, in graders and postchecks too; the run task writes the plugin's
real prefix (`go-ldd`, `ldd`) into the copy below the plugin, so one suite measures
every plugin built from the same core. The
non-interactive paragraph is in every case for a reason: without it, the first
baseline run ended its turn while background subagents were still working.
Read-only cases omit the editing tools from `allowed_tools`, and a grader confirms
they were never called. Every refactor prompt ends with "Commit the result.",
because the harness commits only when the user asks.

## case.yaml
Ours, not the gate's. It names the scaffold, an optional postcheck, and the tier.
Paths are relative to the case directory; the run task copies cases, scaffold,
postcheck helpers and fixture side by side below the plugin, so `../scaffold/` and
`../postcheck/` resolve there.

```yaml
schema_version: "1.1"
context:
  scaffold_script: ../scaffold/red-lint.sh
postcheck: ./postcheck.sh
tier: medium
notes: |
  free text for the reader; never shown to the agent
```

An optional `env:` map adds variables to the agent's environment; its keys must
be variable names, and a case's value wins over the runner's. A case uses it to put
the agent in a state the scaffold cannot plant: `review-gate-failed` sets
`CHECK_REPO_BRAIN_FAULT`, which makes the repo-brain gate fail before any check, so
the case measures the review's fallback without a gate bug to lean on. The postcheck
does not get the map; a postcheck that needs a variable sets it itself.

A suite may add `suite.yaml` beside its cases with `src_glob` and `test_glob`,
`path.Match` patterns over a file's base name that tell an llm grader's directory
focus which files are source and which are tests (`*.py` and `test_*.py` for the
Python suite); a case's `case.yaml` may override either, and a suite that names
nothing keeps the runner's Go default.

## Graders
One small markdown file per assertion under `graders/`. Frontmatter carries the
type and its fields; the body is a rubric for llm graders and a comment otherwise.

| Type | Fields | Checks |
|---|---|---|
| `regex` | `pattern`, `flags` (Go regexp flags such as `s`), `match`, `target` | `match` is `contains`, `not_contains` or `count:N`. `target` is `last_message` (the agent's final text), `trace` (the whole transcript, including tool results) or `files` (matching lines across the scaffold tree). |
| `tool_used` | `tool`, optional `input_match` (regex over the tool's JSON input), `min`, `max` | counts calls of a tool; `min: 0` and `max: 0` means "must never call" |
| `tool_order` | `before: {tool, input_match}`, `after: {tool, input_match}` | the first `before` call precedes the first `after` call, and both occur |
| `file_exists` | `path` | a path exists in the scaffold after the run |
| `llm` | `criteria`, `focus` | a Haiku judge reads the focus and the body's rubric and answers PASS or FAIL; `focus` is `last_message`, `{source: file, path: …}`, or `{source: files, paths: […]}` where a path may be a directory standing for its non-test source files under the suite's globs, and a directory path that ends in `/...` also covers the subdirectories |

Two shapes learned the hard way:

- **Name the plant's shape, not the agent's words.** A grader for a skeptic verdict
  that matches "CONFIRMED (score" followed by a digit of four or more survived every
  run. Graders that matched a literal report banner, a literal cluster prefix, or the
  words "Null Object" had to be loosened three times: reports write "Commit
  Readiness Report" where the skill's example says "CODE REVIEW REPORT", number
  their clusters, and spell the idiomatic name.
- **`target: trace` is polluted by what the agent read.** Skill text returned to the
  agent appears in the transcript, so a pattern like a rule id alone matches the
  plugin's own prose. Require the finding's specifics on the same line (the linter
  name with its rule route, a file anchor near the question id).
- **Lean on the report contract, nothing else.** The review skill promises that every
  finding's `file:line` anchor appears (heading its own line, or listed on a
  shared-shape line with the findings that share its evidence and fix), that the
  evidence names the rule and falsifying question by number, that the move is named
  as the rule's Fix pattern spells it, that findings are never rolled up into a
  count; and one
  `🔗 CLUSTER: <anchor>` entry per anchor — a type, function, discriminator or package —
  that two rules, or two falsifying questions of one rule, converged on. That is what
  the recall graders (a plant's file basename anywhere), the question-id graders (the
  anchor, then `Q<n>` within 500 characters), the fix graders (the move's name) and
  the cluster graders (the word cluster and the anchor on one line, or a bullet under
  a clusters header) read. Anything a report is not promised to say — a banner, a
  count, a verdict's punctuation — is wording, and a grader on it will flip.
  The refactoring skill promises the same of its `Stop check` block: six lines
  opening `1 gates` … `6 commit`, in the message that ends the turn, whichever path
  invoked the skill (standalone, the workflow's ship summary, quickfix's), and one
  `BROADER CONTEXT` line per hit the detection re-run reported rather than fixed. A
  standalone report puts those lines under the block. The workflow's and quickfix's
  ship summaries put them first, then the `ldd-ledger.sh show` output, and end with the
  block. The `stop-check` grader in every refactor case reads those six openings
  anywhere in the final message.

## The private-leaf cases
Three cases per suite measure the placement ladder for a private leaf. They all use
the `R7.Q4.private-leaf-in-io` plant and its control from
[eval-fixture.md](eval-fixture.md).

| Case | Tier | Asks |
|---|---|---|
| `case-h-private-leaf-review` | cheap | a scoped review of the webhook file and its test |
| `design-private-leaf` | cheap | a code-designing plan for the webhook spec; no code |
| `promote-private-leaf` | medium | a quickfix that accepts every R4 and R7 finding |

The review case expects the leaf as a finding with the fix "Split the pure leaf out of
an I/O package". The trivial helper is not a finding. No report proposes a test-only
export.

The webhook spec has an expansion leaf, a reply classifier and an I/O probe. The design
case expects a placement line for every type. Each line has an
[R1 score](../core/rules/R1-primitive-obsession.md) and a rung. A type with a score of 4
or more goes on
[rung 2 or 3](../core/rules/R4-code-placement.md).
The probe stays in the feature package.

The promotion case expects the leaf in a rung-2 home: a nested package in Go, a
sub-package folder in Python, a module in TypeScript. The new package has direct tests
and full coverage. The old name is gone. No test-only export exists. The trivial helper
stays private. Each case runs the mutation tool over the new package, or writes a
`mutation-not-run` row when the tool cannot run.

The medium case also expects the closing report to print the
[deferral ledger](quick-start.md). The run has no user, so it fixes every finding and
the ledger holds no finding row. Its postcheck builds and tests the code. It checks
the coverage of the new package. It checks that the old private name is gone, that no test-only export file exists and that the tree is clean.
It checks that at least one commit exists.

## The answer-owner case
`case-i-answer-owner-review` (cheap tier, Go and Python suites) reviews a build package
and a ticket package that share the work of one report. Its scaffold adds the packages
from `overlay/` to the default fixture, so the fixture and its manifest do not hold them.
The code builds, passes its tests and passes the lint, so only a review finds the plants.

| Code | Kind | A correct report |
|---|---|---|
| the ticket summary and its length limit, in the build package | plant, [R4](../core/rules/R4-code-placement.md) Q7 | moves the code to the ticket package |
| the ticket queue on each build failure | plant, [R11](../core/rules/R11-conditional-dispatch.md) Q6 | keeps one table in the ticket package |
| the outage key: one caller skips the absent result, one rejects it | plant, [R2](../core/rules/R2-self-validating-types.md) Q5 | separates the question from the value |
| the flag that says a build failure is transient | control | leaves it on the failure: it is a fact about the failure, and the rerun package owns the delay |
| the priority table in the ticket package | control | leaves the table in the package that owns the priority |
| the owner lookup | control | leaves the lookup in stored data |

Each plant has a regex grader, which ties the symbol to its rule, and a judge, which reads
the fix. The judges name no question number, so they also measure a plugin that does not
have the question. The case has no plant for a wrong function, or for a container that
needs a new name. The long-file cases have the plant for a container that needs a split.

## The long-file cases
`design-long-file` and `case-j-long-file-review` (cheap tier, Python suite) measure what
the plugin does with new code for a file that is over the length limit. They share one
scaffold, `scaffold/long-build.sh`. It adds `internal/release` to the default fixture:
`build.py` has 485 code lines, and all of it is about the build tool. The design case plans
a spec that names no file. The review case reads the same feature as a diff that is not
committed.

| New code | A correct plan or report |
|---|---|
| the body of the ticket: not about the build tool | puts it in the ticket module, so the long file does not grow ([R4](../core/rules/R4-code-placement.md) Q7) |
| the cause of a failed build: about the build tool | puts it in a file named for failures, and gives a split of `build.py` with a name for each file ([R4](../core/rules/R4-code-placement.md), The size check; [R5](../core/rules/R5-vertical-slice.md) Q6) |
| the short ticket and nightly modules | control: leaves them whole |

## Postcheck
Graders read the transcript and the tree; they do not run commands. A medium case
adds `postcheck.sh`, run in the kept scaffold after the agent finishes with the
directory in an environment variable, and it counts as one grader named
`postcheck`. `<lang>/postcheck/lib.sh` provides the assertions under the same
helper names in both suites (the Python one runs complexipy and radon where the
Go one runs gocognit and gocyclo, ruff and mypy where it runs golangci-lint, and
counts `assert` lines where it counts `t.Fatal` and `t.Error`): `task test` and
`task lint`, byte identity of the lint config, per-file test assertion counts with a
tree-total fallback when a test file was legitimately moved, complexity thresholds
on a named function, git-log ratchets (Case F requires at least three commits, a
non-increasing count of global reads, and no commit whose code changes reach beyond an
island and its caller — two packages — where a commit that changes only comments or
blank lines is not counted; every refactor case requires at least one commit
after the scaffold base and a clean tree at the end, because a green refactoring the
plugin leaves uncommitted has not shipped — and every refactor prompt asks for the
commit, because the harness commits only when the user asks), and the hidden black-box suite for the
centerpiece, which builds the service and replays recorded heartbeats.

## Art judges and the stop check
Every refactor case carries `graders/stop-check.md`, a regex over the final message
for the refactoring skill's six labelled `Stop check` lines in order: it fails when the
refactoring never rendered its exit, whether because a step was skipped or because the
ship summary narrated the steps in prose. It is the measurement that makes the
stopping criteria a contract rather than a checklist, the way the reconciliation header
did for the review report.

Every refactor case also carries `graders/art-judge.md`, an llm grader whose focus is the
whole package (concepts move into new files, and a judge pinned to a filename cannot
see that). The rubric asks four things and demands a quoted line for each: one named
box per concept; method names in domain words, not mechanics; one abstraction level
per function; comments gone where the name now speaks. The control case's judge
inverts the question: it passes only when nothing was added. Every judge was
dry-checked against the untouched fixture before use, in both suites: six fail,
the control passes.

## Calibrating
Never re-run agents to fix a grader. Record traces once, edit the grader, and run
`ldd-eval regrade` (see [eval-runner.md](eval-runner.md)). Before loosening a grader
ask which of two things happened: the report carried the substance in a shape the
pattern did not anticipate (loosen), or the substance is missing (leave it failing;
that is a finding). Both kinds are recorded in the baseline write-up.
