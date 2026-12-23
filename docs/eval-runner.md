---
type: guide
description: how `ldd-eval` runs, regrades and resumes cases headlessly, and what to delete when `claude plugin eval` opens
---
# The Runner

`runner/` in the evals repository is a small Go module that builds `ldd-eval`. It exists because
`claude plugin eval`, the CLI's own command for this job, is early access and closed
for this organization. The cases do not depend on the runner; when the gate opens,
delete the directory and run the same cases with the CLI. The flag reference lives
in the module's own README; this page is the mechanism.

## What one run does
1. **Scaffold.** Run the case's scaffold script into a temp directory: a fresh git
   repo with the fixture and one base commit, so diff-based skills and git ratchets
   have a base.
2. **Execute.** Start `claude -p` in that directory with the plugin directory
   (`--plugin-dir`, required: a run always names the plugin it measures), the
   model, the effort level, the case's tool allowlist, turn and time limits, and the
   appended system prompt, in permission-bypass mode with stream-json output. Every event is written
   to `trace.jsonl` as it arrives.
3. **Grade.** Parse the trace, run each grader, run the postcheck if the case has
   one, and write `result.json` with the verdicts, cost, turns, model and effort level.
4. **Aggregate.** After all cases, write `aggregate-result.json` with per-case pass
   rates and total cost. Exit 0 when every case meets the threshold, 1 otherwise,
   2 when the cost cap tripped, 3 on a usage or infrastructure error.

    # in the evals repository
    task go:run TIER=cheap CAP=60 PLUGIN=/path/to/go-linter-driven-development
    task py:run TIER=cheap CAP=60 PLUGIN=/path/to/python-linter-driven-development
    # from this repository: clones the evals repository into .evals/ and runs the Go task
    bash scripts/evals.sh TIER=cheap CAP=1 CASE='trigger-*'

The task builds the runner, copies the suite below the plugin with the plugin's
command prefix written into the cases (`CMD_PREFIX`, read from the plugin's
`commands/` directory unless given), pins the model (`MODEL`, default
`claude-sonnet-5-6`) and the effort level (`EFFORT`, default `medium`), and sets the cost
cap (`CAP`). Output lands in
`results/<lang>-<timestamp>/<tier>/`, or under `OUT` when given. The runner is
language-neutral: the one thing it reads per suite is `suite.yaml`, the source and
test globs an llm grader's directory focus filters with, defaulting to Go's. Always pin the model
and the effort level, always set a cap, and smoke-test a new case with the trigger cases first: they cost
cents.

## Effort level
The runner passes `--effort` to every agent, because models differ in their default
level: `high` for `claude-sonnet-5`, `medium` for `claude-sonnet-5-6` and
`claude-opus-5-6`. Without the pin, a change of model also changes the effort. The
levels are `low`, `medium`, `high`, `xhigh` and `max`. The `--effort` flag wins, then the
`effort` key of the case, then `medium`. The run task always passes the flag, so
`EFFORT` wins over the case. The runner also removes the environment variables
that override the level. The judge always runs at `medium`.

`result.json` records the level in its `effort` field. Read the field with these limits:

- It holds the level that the runner requested. An organization's effort cap can lower
  the level, and the field does not show it.
- A skill or an agent of the plugin that sets its own `effort` runs at that level.
- A result without the field comes from a runner that did not pin the level.
- The same level name does not mean the same amount of reasoning on two models.

## CLI version
A run uses the `claude` on the PATH, and another version can change a result. The evals
repository's workflow pins the version in `CLAUDE_CODE_VERSION`
([evals.yml](https://github.com/weka/ldd-evals/blob/main/.github/workflows/evals.yml)). Use
the same version for a local run. An older version can fail to run the default model.

## Regrade
`task <lang>:regrade OUT=<previous run> TIER=<tier>` re-applies the cases' current
graders to the traces already recorded under `<previous run>/<tier>` and rewrites
each `result.json`. Agent cost, turns and
duration are re-read from the trace; the model and the effort level are carried over; only the llm judges spend anything. This is how
graders are calibrated without paying for agents again. Graders that read the tree
(files, `file_exists`, postcheck) need the scaffold, so runs you intend to regrade
must use `--keep-temp`, which records the scaffold path in the result. A run still in
flight (trace present, no result yet) is skipped; a run that hit its turn cap keeps
its synthetic execution failure.

## Resume
The container running headless evals is reclaimed when the session goes idle, and a
detached run dies with it. `task <lang>:run RESUME=1 OUT=<dir>` reuses every run
under the output directory that already has a `result.json`, counts its cost toward
the cap, and executes only the rest. It stops with exit 3 before any agent starts when
a selected case has a run recorded at another effort level, or at no level. It does not
compare models, so use a new `OUT` for each model and each effort level. The evals repository's manual CI workflow
uploads the results directory even when a run fails, for the same reason. Select the whole tier in one invocation when the
cap should be cumulative; with `--case` the ledger sees only that case.

## Segments
An agent that schedules its own wakeups makes headless Claude emit one result event
per segment, and the report can land in any of them. The trace parser sums turns and
duration across segments, keeps the final cumulative cost, records the count as
`segments` in the result, and defines the final message as every segment's final
text joined in order. Any value above 1 is the "waits badly" pathology the baseline
found, and is worth reading before trusting a cost figure.

## Parity with the gate
Same frontmatter keys (except `effort`, which only this runner reads), same five grader types, same output shape, and the llm judge
votes two of three as the gate does (two agreeing replies decide, so a unanimous
verdict costs two judge calls and a split one three; the grader's detail carries the
tally). Baselines up to go-2.10.0-5828c34 were graded by a single vote, which is why
a lone judge flip between a live run and a regrade there is noise. The one
difference left: `--ablation` (the with-and-without arm that measures the plugin's
own value) is not implemented, a reason to switch the day the gate opens.
