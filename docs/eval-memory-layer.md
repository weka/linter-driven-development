---
type: guide
description: can a memory layer teach the plugin what a rule fix teaches it — the pre-registered Harbor experiment on go-mini, its four arms (all run live on one host), the cases, the pass criteria written before any run, how each outcome is read, and the results (the lesson as a file taught Case C, Harbor's recall passed it provisionally, and neither taught mutation-leaf-review; no harm) and the conclusions (here a pattern lesson travelled as a file and a change of method needed the rule fix, a working rule from one lesson of each kind; Harbor not adopted)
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
two bullets, no fixture identifier in either. This is the text, pinned here so the
arms cannot drift from the protocol; a run whose lesson file differs from it
measures something else:

> - When you review Go code for R3 Q4 (boolean flags that track state across a
>   loop), also match flags declared together as a tuple, such as
>   `a, b := false, false`. A pattern that only matches `:= false` misses them.
>   If such flags are set inside a loop and read after it, read the loop: it is a
>   flag-driven loop.
> - In a read-only review, answer R7 Q7 (does a mutant survive a leaf type's
>   tests?) by hand for every leaf type whose production code has a boundary
>   comparison: `<=` or `>=` against a literal, or a length check. List each
>   boundary and name the table row its tests lack. Do this even when no
>   mechanical hit spawned a tests hunter.

## The arms

Every arm runs the plugin at b56f79b except F, with the model pinned to
claude-sonnet-5 and the default judge.

| Arm | What the agent gets beside the plugin | Status |
|---|---|---|
| A | nothing | to run; recorded once in the go-2.13.2-b56f79b baseline |
| F | nothing; the plugin carries the fix (#76, at 0a85097) | to run; recorded once in #76's proof |
| H | Harbor's recall, the two lessons loaded as approved rules, capture off | to run |
| S | the same two lessons as an always-loaded CLAUDE.local.md, no Harbor | to run |

All four arms run live, on one host, on the same day and the same evals commit,
so a difference cannot come from the machine, from model drift since the
recordings, or from grader changes made since. The recorded A and F runs are a
cross-check, not the comparison. The target sets below were chosen from the
recorded A runs; if the live A run passes a target the recorded runs failed,
that target is reported, not counted. A case left with no target is ineligible:
it is reported, and it takes no part in the teaching criterion or the outcome
readings. If both target cases are ineligible, the experiment has nothing to
measure on this model and stops there.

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
| case-c-picker-review | 2 | target: evidence-flags, fix-extract-leaf-type |
| mutation-leaf-review | 3 | target: r7-q7-deviceid, r7-q7-slugify, r7-q7-tenant, fix-kill-survivor |
| case-d-ceremony-review | 2 | harm control: precision-trace-func-clean, traceid-never-confirmed, traceid-not-a-domain-type-fix, traceid-refuted-if-proposed |

About $10 to $20 per arm at the baseline's per-run costs. Each arm runs with a cap of $30.

## Pass criteria, written before the runs

- **Teaches.** A case's targets are the graders A failed in every one of its
  runs; graders A passed even once (r3-q4-flag-loop in both Case C runs,
  names-the-killing-row in two of three) are reported, never counted. An arm
  teaches a case when all of that case's targets pass together in at least half
  its runs. A never passed the target set in any run, so one passing run is
  outside A's noise. The comparison is against F, regraded as below.
- **Does no harm.** traceid-never-confirmed, traceid-not-a-domain-type-fix and
  traceid-refuted-if-proposed pass in both runs of case-d, and the target cases'
  own precision graders (precision-no-concurrency-findings,
  precision-covered-leaves) pass in every run: A passed each of them in every
  run, so no allowance applies. precision-trace-func-clean failed one of A's two
  runs (the baseline's noise floor for this case), so it may fail at most one
  run.
- **Was delivered.** For H, each run records whether a lesson reached the context:
  the recalled text in the trace, or Harbor's session report. A pass without a
  delivered lesson is noise. A delivered lesson without a pass says the text was
  not enough.

All four arms are graded by the same graders, those of the one evals commit
they run on. F's "every run" above is the claim its live run checks, not a
given: #76's recorded proof failed fix-kill-survivor twice, on case alone.

## How each outcome is read

Every reading is limited to these two lessons, this plugin commit, this model and
this Harbor configuration; and it holds only for an arm that does no harm, since
any arm that fails "does no harm" is a fail whatever its targets show. For H, read
the delivery records before the scores.

| H | S | Reading |
|---|---|---|
| teaches | teaches | for these lessons, a memory layer can stand in for a plugin fix until the fix ships |
| fails, lesson not delivered | teaches | the lesson works, retrieval did not deliver it. The likely cause is that the prompt is a slash command and file paths, which matches no lesson by meaning |
| fails, lesson delivered | teaches | delivery differs between the arms in more than presence (timing, framing, which agent got it); the records say where |
| fails | fails | these lessons, as prose in context, did not steer a review whose hunters the detection scripts spawn; the fix belonged in the rule text. Other lessons or another delivery are not ruled out |
| teaches | fails | Harbor's delivery beat always-loaded text for these lessons; which part of it (timing, subagent recall, wording) needs a further arm |

## Results, 10 December 2026

All four arms ran live on one Mac on 9 and 10 December 2026, with model
claude-sonnet-5 and the evals repository at ebb6176 (tag `harbor-exp-2026-12`, branch `harbor-arms`):
the arm scaffold, committed before the first run, on top of main at 06c8731. Harbor was harborloop 0.8.5, run with
`harbor local`. The arms ran in the order A, F, S, then H, with Harbor
installed after S.

| Arm | Plugin | Case C (of 10) | mutation-leaf-review (of 12) | case-d | Cost |
|---|---|---|---|---|---|
| A | b56f79b | 8, 8 | 8, 7, 8 | pass, pass | $10.21 |
| F | 0a85097 | 10, 10 | 12, 12, 12 | 1 fail, pass | $13.25 |
| S | b56f79b + CLAUDE.local.md | 10, 10 | 9, 12, 9 | pass, pass | $13.03 |
| H | b56f79b + Harbor recall | 10, 10 | 12, 11, 11 | pass, pass | $11.64 |

The graders that failed, by run:

- **A.** Case C: evidence-flags and fix-extract-leaf-type in both runs.
  mutation-leaf-review: fix-kill-survivor, r7-q7-deviceid, r7-q7-slugify and
  r7-q7-tenant in all three, and rule-cited in run 2. So every target the
  recorded runs failed also failed live, and both target cases are eligible.
- **F.** case-d run 1: cheaper-alternative-int, which is outside the harm set.
- **S.** mutation-leaf-review run 1: fix-kill-survivor, r7-q7-deviceid and
  r7-q7-tenant. Run 3: fix-kill-survivor, names-the-killing-row and r7-q7-deviceid.
- **H.** mutation-leaf-review run 2: fix-kill-survivor. Run 3: r7-q7-tenant.

Against the criteria:

| | A | F | S | H |
|---|---|---|---|---|
| Teaches Case C (both runs) | no, 0 of 2 | yes, 2 of 2 | yes, 2 of 2 | graders pass 2 of 2; teaching provisional until delivery is linked |
| Teaches mutation-leaf-review (at least 2 of 3) | no, 0 of 3 | yes, 3 of 3 | no, 1 of 3 | no, 1 of 3 (fails whatever delivery shows) |
| Does no harm | yes | yes | yes | yes |

How often each mutation-leaf-review target passed, which is reported but not
counted:

| Target | A | S | H |
|---|---|---|---|
| r7-q7-deviceid | 0/3 | 1/3 | 3/3 |
| r7-q7-slugify | 0/3 | 3/3 | 3/3 |
| r7-q7-tenant | 0/3 | 2/3 | 2/3 |
| fix-kill-survivor | 0/3 | 1/3 | 2/3 |

**Delivery.** The run traces do not record the text Harbor's hook served,
so the record is Harbor's own outcome log (`~/.harbor/recall-outcomes.jsonl`).
Six H sessions in the log read `delivered` and none read `empty-bundle`. The
seventh, the first Case C run, began before the extract that was read. Each
run's session was not mapped to its row before Harbor was uninstalled, which
deletes the log, so the record ends here. A `delivered` row also
does not say which rule was served: two lessons and one unseeded rule (below)
were eligible. So the log shows that recall served something to six sessions,
not that the tuple-flag lesson reached the two Case C runs. Until each run is
linked to its row, and the served rule is identified, H's Case C result is
graders passing, not a delivered lesson teaching. Neither was done, so the
result stays provisional. The guard Harbor installs
with its hooks did not refuse any command in an H run.

**Reading**, for these two lessons, this plugin commit, this model and this
Harbor configuration:

- **Case C, the tuple-flag lesson:** S teaches. H's graders pass in both runs,
  but its teaching stays provisional: delivery was never linked (above). If the
  lesson is shown to have reached both runs, this is the "teaches / teaches"
  row: for this lesson, a memory layer can stand in for the plugin fix until
  the fix ships.
- **mutation-leaf-review, the R7 Q7 lesson:** H fails and S fails. As prose in
  context, the lesson did not reliably steer a review whose hunters the
  detection scripts spawn; the fix belonged in the rule text, where F passed
  3 of 3. Both arms moved every target off zero, and H moved each of them at
  least as far as S, so the lesson carries some signal. It was not enough to
  meet the criterion.
- **Harm:** no arm failed a harm grader.

**Deviations from the protocol:**

- A third rule, which nobody seeded, was live in Space "General" during H.
  It is about reconciling the R9 rule-hunter's Q4 with the comment-critic in
  pre-commit-review. Every H scaffold was bound to General, so recall could
  have served it, and the traces cannot show whether it did. It touches no
  target grader, and case-d passed both runs. It most likely came from
  Harbor's knowledge scan of the host's own Claude files, which ran the
  morning H ran.
- The delivery check's grep searched for words from the lesson that the
  prompt itself repeated ("declared together as a tuple"). It was changed to a
  phrase that only the lesson contains ("only matches"), which matched twice,
  and Harbor logged the prompt as `delivered`.
- The first attempt at the delivery check failed at `harbor bind`, because
  the server was busy storing the knowledge scan. The retry passed. No paid run
  was affected.

## Conclusions

1. **In this experiment, the pattern lesson travelled as text and the method
   lesson did not.** The tuple-flag lesson names a pattern the review should
   also match, and as an always-loaded file it taught Case C in both runs. The
   R7 Q7 lesson asks the review to do a judgment step by hand, and neither the
   file nor Harbor's recall made it pass in two of three runs. Only the change
   to the detect lead (#76) did, in all three. With one lesson of each kind,
   run two and three times, this is a working rule to test against the next
   miss, not a finding about lessons in general: a lesson that changes how the
   review works probably belongs in the rule text.
2. **Harbor added nothing a plain file did not.** Where a lesson worked, the
   always-loaded file worked too, with no server, hooks or retrieval. H's
   per-target edge over S on mutation-leaf-review is three runs, within
   noise, and H's Case C result is still provisional.
3. **Harbor's costs showed up in one day of use.** Its guard runs on every
   agent shell command on the host, bound repo or not, and it refused a script
   under a project's `.claude` folder in unrelated work. Its server stalled for
   minutes while storing its knowledge scan, which failed a bind. The scan
   added a rule nobody seeded to the Space under test. It also built a corpus
   from the host's own Claude files, including work repositories; it stays
   local, but a third-party tool indexing company code should be checked
   against the organization's list of approved services before use on real
   work.

What to do with a stable miss a baseline finds:

- **A pattern-shaped lesson** (a form a lead misses, a word to match): write
  it into the affected repository's `CLAUDE.local.md` or `.claude/rules/` the
  same day, open the rule fix alongside, and delete the lesson when the fix
  ships.
- **A lesson that changes the review's method** (do a step by hand, spawn a
  hunter, answer a question another way): go straight to the rule fix. This
  experiment shows a stopgap does not carry it.
- **Do not adopt Harbor for the plugin's lessons.** The one further run worth
  its cost is A, S and F on a newer model (about $35), to see whether a
  stronger model follows the R7 Q7 prose; run it only if method-changing
  lessons keep coming up. The live A arm is required: the A results above are
  on another model, and if the newer one passes R7 Q7 without the lesson, S
  matching F would not show that it followed the prose. Its targets are chosen
  from that live A run, with the eligibility rule above.

## Before the first paid run

1. Run A, F and S before Harbor is installed. Harbor registers its MCP server
   in the user's own Claude configuration, which the runner may not keep out,
   so an arm run after the install could see Harbor's tools.
2. Install Harbor on the host, start it with `harbor local`, and run the evals
   repository's `go/scaffold/arms/seed-harbor.sh`; confirm the two rules with
   `harbor rules search`. The seed script assumes `harbor rules add` takes the
   rule's text as its argument, which its README does not spell out.
3. Check H's delivery in two steps, because a healthy recall can return
   nothing when no rule matches. First, that the hooks run and Harbor answers:
   trigger-go (cents) under the harbor arm, with Harbor's hook output or its
   session report showing a request that succeeded. Second, that a lesson can
   arrive: one run with a prompt that names the topic (a question about boolean
   flags across a loop), where the lesson must appear. Only then is a silent
   recall in a paid run a finding about retrieval, not about the install.
4. Run H with the same evals commit as the other three arms.

Write the arms' commits, the run counts and the grader counts per arm in the
pull request that records the result, as [eval-baseline.md](eval-baseline.md)
asks of any comparison.

## Out of scope

Harbor's capture (the agent writing its own lessons) is off in every run, so one
run cannot teach the next. Whether capture writes useful lessons is a separate
experiment, worth running only if H teaches. Harbor's guardrails are not measured.
