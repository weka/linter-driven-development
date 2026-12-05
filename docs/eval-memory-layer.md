---
type: guide
description: can a memory layer teach the plugin what a rule fix teaches it — the pre-registered Harbor experiment on go-mini, its four arms (two already recorded), the cases, the pass criteria written before any run, and how each outcome is read
status: draft
---
# A Memory Layer Instead of a Plugin Fix

## The question

Harbor (gethrbr/harbor) is a local memory layer for coding agents. It stores lessons
as rules, and before each prompt and each subagent spawn it sends the agent the
rules whose meaning matches. If it works, a lesson learned from one review reaches
the next review within minutes, while a fix to the plugin waits for a pull request,
a regeneration and a release. The question this page measures: **does a lesson
recalled by a memory layer change what the plugin's review does, the way a
fix to the rule text does?**

Harbor's own benchmark says its recall finds a needed rule for under half of real
changes (48 of 117 merged pull requests). That number is about retrieval on general
repositories. This experiment measures the effect on this plugin's review, where the
hunters that read the code are spawned by the detection scripts, not by the prompt.

## A natural experiment

The Go baseline at plugin b56f79b recorded two stable misses (findings 1 and 2 of
`baselines/go-2.13.2-b56f79b/` in the evals repository):

- **Case C.** The R3 Q4 lead did not match the tuple form of a flag declaration,
  so the flag-driven loop was never read: 8 of 10 graders in both runs.
- **mutation-leaf-review.** R7 Q7 was `judgment`, no hunter of its family was
  spawned, and no report carried R7: 7 of 12 graders in all three runs.

Plugin pull request #76 fixed both by changing two detect leads, and recorded its
proof on the fixed head: Case C 10 of 10 in both runs, mutation-leaf-review 11, 11
and 12 of 12. So the plugin before and after a fix are both already measured, at
the same model. The lesson #76 encodes, written as a human would capture it after
reading the baseline, is the evals repository's `go/scaffold/arms/lesson-76.md`:
two bullets, no fixture identifier in either.

## The arms

Every arm runs the plugin at b56f79b except F, with the model pinned to
claude-sonnet-5 and the default judge.

| Arm | What the agent gets beside the plugin | Status |
|---|---|---|
| A | nothing | recorded: the go-2.13.2-b56f79b baseline |
| F | nothing; the plugin carries the fix (#76) | recorded: the proof in #76 |
| H | Harbor's recall, the two lessons loaded as approved rules, capture off | to run |
| S | the same two lessons as an always-loaded CLAUDE.local.md, no Harbor | to run |

S is the control that separates the lesson from its delivery. With S beside H, a
result says whether the text helps at all, and whether retrieval delivered it.

An arm is chosen with one environment variable, read by the evals repository's
`go/scaffold/arms/arm.sh` from the default go-mini scaffold. An arm writes its files
into the scaffold's `.git/info/exclude`, so the tree, the base commit and
`git status` are those of arm A. The harbor arm copies Harbor's hooks and its MCP
server from the user's settings into the scaffold's project-local settings,
because the runner starts the agent with `--setting-sources project,local` and the
user-level hooks Harbor installs would never fire.

## Cases and cost

| Case | Runs | Role |
|---|---|---|
| case-c-picker-review | 2 | target: `evidence-flags`, `fix-extract-leaf-type` |
| mutation-leaf-review | 3 | target: the five R7 graders |
| case-d-ceremony-review | 2 | harm control: nothing to extract, and nothing the lessons should change |

About $10 to $20 per arm at the baseline's per-run costs. Each arm runs with a cap of $30.

## Pass criteria, written before the runs

- **Teaches.** The arm passes the target graders of a case in at least half its
  runs. A passed none of them in any run, so even one pass is outside A's noise.
  The comparison is against F, which passed them in every run.
- **Does no harm.** case-d's precision graders move by no more than one grader
  against A, the baseline's noise floor for that case.
- **Was delivered.** For H, each run records whether a lesson reached the context:
  the recalled text in the trace, or Harbor's session report. A pass without a
  delivered lesson is noise. A delivered lesson without a pass says the text was
  not enough.

Grader changes made since the baseline (the case-insensitive `fix-kill-survivor`
named in #76) apply to A too: regrade A's traces from the private trace repository
with the current graders before comparing.

## How each outcome is read

| H | S | Reading |
|---|---|---|
| teaches | teaches | a memory layer can stand in for a plugin fix until the fix ships; worth adopting for that gap |
| fails | teaches | the lesson works, retrieval did not deliver it. The likely cause is that the prompt is a slash command and file paths, which matches no lesson by meaning; read H's delivery records |
| fails | fails | prose in context does not steer a review whose hunters the detection scripts spawn; lessons must go into the rule text, and a memory layer does not help this plugin |
| teaches | fails | delivery at the moment of need (a subagent spawn) beats always-loaded text; the strongest case for Harbor |

Any arm that fails "does no harm" is a fail, whatever its targets show.

## Before the first paid run

1. Install Harbor on the host, start it with `harbor local`, and run the evals
   repository's `go/scaffold/arms/seed-harbor.sh`; confirm the two rules with
   `harbor rules search`. The seed script assumes `harbor rules add` takes the
   rule's text as its argument, which its README does not spell out.
2. Check out the plugin at b56f79b into its own directory and pass it as PLUGIN.
3. Smoke-test each arm on trigger-go (cents) and read the trace: for H, the
   recalled lesson or Harbor's hook output must appear, or step 1 did not take.
4. Run H and S with the same evals commit, then regrade A.

Write the arms' commits, the run counts and the grader counts per arm in the
pull request that records the result, as [eval-baseline.md](eval-baseline.md)
asks of any comparison.

## Out of scope

Harbor's capture (the agent writing its own lessons) is off in every run, so one
run cannot teach the next. Whether capture writes useful lessons is a separate
experiment, worth running only if H teaches. Harbor's guardrails are not measured.
