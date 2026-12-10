---
type: guide
description: is linter-driven development worth its tokens: the twelve experiments that would answer it, the three-layer scorecard every run is graded on, the ISO 25010 framing that survives scrutiny, and the order to run them in
generated: 2026-11-30
status: draft
---
# Return Experiments

Two questions, twelve experiments, one scorecard, one ranking. First, is the plugin
worth its tokens: eight experiments that add the arm every baseline has been
missing, the same task without the plugin or with only its rules. Second, is the
code it leaves behind worth anything to the next agent: four experiments on a twin of the fixture that the plugin has refactored. This page is the design; nothing here has run yet. The evals
themselves are described in [eval-harness.md](eval-harness.md), their graders in
[eval-cases-and-graders.md](eval-cases-and-graders.md), and the way a run is
recorded and compared in [eval-baseline.md](eval-baseline.md).

**What the current evals prove.** The Python plugin's review finds the design
problems planted in py-mini: 218 of 222 known plants on the last three
whole-repository runs, control citations down to style disagreements, and clearly
better than the same rules rendered without Python knowledge.

**What they do not prove.** Nothing measures the code the plugin produces, nothing
compares it with a plain prompt, and the fixture is dense with the twelve diseases
by design. A review-full run costs about $11 and 35 minutes; a scoped review $1.50
to $5. Whether that buys anything a plain prompt would not is the open question.

Every budget on this page assumes five runs per cell.

## Part one: is the plugin worth its tokens?

| Experiment | Question it answers | What grades it | Budget |
|---|---|---|---|
| 1 · No-plugin control | Does the review earn its cost against a plain prompt? | Existing recall graders and judge | ~$65 |
| 2 · Refactor tier A/B | Is the code it produces better, per dollar? | Refactor oracles: gone, present, lint, tests | ~$120 |
| 3 · Cheaper model + plugin | Does it replace a stronger model on the refactor tier? | Same oracles as experiment 2, model swapped in the control. Runs only if 2 says the refactor skill matters and 7 leaves the model gap open. | ~$120 |
| 4 · Token accounting | Which rules pay for themselves? | Per-agent usage in existing traces, ablation | $0 then ~$50 |
| 5 · Repositories not built for it | Does recall survive a real codebase? | Historical refactoring PRs as the oracle | ~$60 |
| 6 · Acceptance rate | What does it do to your day? | Your accept / dismiss / wrong marks | $0 |
| 7 · Writing features, rules × models | Does the machinery prevent problems, or does a strong model, plain or with the handbook, write clean code alone? | Hidden tests, then a review-full on the result counting new plants | ~$310 first four cells, ~$885 the grid |
| 8 · Rules without the machinery | Is it the rules or the plugin? And which model needs which? | Same graders, 3 rule deliveries × 3 models | ~$160 for the cells that can surprise |

### 1 · The no-plugin control on the existing suite
Run review-full and the six scoped cases on py-mini with plain Claude Code and a
one-line prompt, five runs each, same model: *review this repository for design
problems, cite file and line*. The recall graders match filenames and survive any
report format; the categories judge reads the report as text and does too. Cluster
and precision graders lean on the plugin's report shape and are dropped for this
arm. You get recall, false positives, cost and minutes side by side. If plain
Claude finds 190 of 222 plants for $4 a run, the plugin's 218 for $11 is a number
you can argue about. If plain finds 120, the argument is over.

Grades: 74 recall graders, the categories judge. Arms: plugin (already recorded)
against plain prompt ×5. Budget: about $65, one day.

### 2 · The refactor tier, the test that grades code
The medium tier's six refactor cases have oracles that grep the tree after the fix:
the disease is gone, the type exists, lint and tests are green. That grades code,
not a report, and it has never been run on Python. Run each case with the plugin
and with a plain *fix this* prompt that names the problem, five runs each. Score
four things per run: oracle pass, cost, turns, diff size. Worth the tokens is
oracle passes per dollar. Diff size is the tiebreaker: a fix that passes the
oracle and touches twice the lines is a different kind of expensive.

Grades: the refactor oracles, unchanged. Arms: plugin ×5 against plain prompt ×5,
six cases. Budget: about $60 per arm.

### 3 · A cheaper model with the plugin against a stronger one without
The most persuasive shape a return can take. Same design as experiment 2 with the
model swapped in the control arm: Sonnet with the plugin against Opus without it.
If Sonnet plus plugin matches or beats Opus on the refactor oracles, the plugin
pays for itself in model cost alone. Record the price per run in both arms with
the same care as the pass rate. The result is a single sentence: *the plugin is
worth X dollars of model per task*, positive or negative. Experiment 7's first four
cells ask the same substitution question for writing features, and experiment 8's
Opus cell asks it for the review; neither grades a refactor against its oracle, so
this stays a separate arm. It runs only after experiment 2 shows the refactor skill
beats a plain fix prompt and experiment 7 leaves the model gap open.

### 4 · Where the tokens go, then ablate
Every trace already carries per-message usage and every hunter, skeptic and critic
call. Sum by agent across the six review-full runs on hand and you have a cost per
rule for free; for the Go baseline that accounting is done, with `scripts/spend-report.py`,
in [token-budget.md](token-budget.md). Then ablate: the generator renders a plugin with one rule removed,
and one five-run review-full cell measures the recall lost against the tokens
saved. A rule that costs 15 percent of a run and fires on two plants is a candidate
to fold into a cheaper neighbour. The twelve-rule structure has never been priced.

Budget: $0 for the accounting, about $50 per ablation.

### 5 · Repositories that were not built for the rules
py-mini and go-mini are dense with the twelve diseases on purpose. Take two or
three open-source Python and Go repositories with a public history of refactoring
pull requests, run the review on the commit just before those PRs, and count how
many of the refactors the review predicted. Precision is unknowable here, since
nobody planted the problems. Recall against what maintainers chose to fix is the
closest thing to a field test that does not involve shipping. Keep the
repositories public: no WEKA code leaves the approved connectors.

Data: 2 to 3 public repositories, 5 to 10 PRs each. Budget: about $60.

### 6 · Acceptance rate in your own work
For a month, every review the plugin produces on a real repository, mark each
finding accepted, dismissed, or wrong. Acceptance rate is precision in the wild.
The dismissed pile tells you which rules are noise on real code, which no fixture
can. Cheapest experiment on the list and the only one that measures what the
plugin does to your day rather than to a benchmark. Three columns in a text file
are enough.

### 7 · Writing features: the plugin against every model, plain and with the handbook
Experiment 8 asks whether the machinery matters for finding problems. This one
asks whether it matters for not creating them, and whether a strong model writes
clean code on its own, with nothing or with the handbook. It puts
the plugin's design-first and TDD skills on trial, not its review, and nothing
else on the page measures that half of the plugin.

Same three features as experiment 9, since they land on the rules' seams: a new
status with its transitions, a fourth region, a notification channel. Hidden tests
decide correctness. Then one review-full on each result, with the plugin, counting
findings. That second number is the one that matters: a feature that passes its
tests and adds four new plants is exactly what the plugin claims to prevent.

**One spec per feature, fixed before any run.** Every arm gets the same spec text
and the same one-line prompt, *implement this spec*, so all cells start from the
same orientation and the only variable is the model and what rules it carries. The
spec is written in the fixture's own vocabulary and says what the feature does, not
how: the new status, which transitions reach it and leave it, what a heartbeat in
the fourth region does, what the notification channel receives and when, and the
acceptance criteria as observable behaviour. The hidden tests are derived from that
spec and nothing else. Two things stay out of it: any mention of the twelve rules,
enums, exhaustive matches or where the change should land, since that would hand
the plain arms the design the plugin is supposed to supply; and any file or
function names beyond the ones a user of the system would know, since locating the
seam is part of the task. The specs are committed to the evals repository
alongside the cases and reused verbatim by experiment 9.

| Arm | Sonnet 5 | Opus 5 | Fable 5.1 |
|---|---|---|---|
| No rules (control) | first, the plugin cell's anchor | later | first, the model-upgrade reading |
| Handbook | second, if a Fable cell is clean | later | first, the cell that decides it |
| Handbook + lint gates | second, with the handbook cell | later | later |
| Handbook + loop, self-refereed | second, if the rule-check-refereed loop comes close | skip | skip |
| Handbook + loop, rule-check-refereed | first, beside the slim plugin cell | skip | skip |
| Handbook + loop, plugin review as referee | second, if the rule-check-refereed loop comes close | skip | skip |
| Handbook + loop, a separate Opus as reviewer | second, first of the second wave | skip | skip |
| Handbook + loop, a separate Sonnet as reviewer (control) | second, with the Opus row | skip | skip |
| Full plugin | first, the baseline | skip | skip |

Fifteen cells in the full grid, three features, five runs each. The five referee rows run on Sonnet only: the implementer is fixed by design, and the referee's model, where it has one, is part of the row, not a column. The plain row is the
baseline each rules-file cell is read against: without it a clean Fable result
cannot be credited to the file or to the model. The plugin column on the stronger
models is the same skip as in experiment 8: the skills are a scaffold, and the
graders cap what a stronger model inside them can show. The rules file is the handbook, as in experiment 8, and the handbook plus lint gates row is the same token-free delivery.

**The referee rows.** Between the handbook and the full plugin nothing on the grid
iterates, and the plugin's value may be nothing more than *check against the rules
and go again*. Five rows test that. Sonnet gets the spec and the handbook, implements, gets the project's tests and ordinary linters green, and only then hands the diff to a referee, which lists rule violations with file and line; Sonnet fixes them, gets tests and lint green again, and the loop repeats until a pass finds none, at most five referee passes, reporting the passes used. No skills, agents or commands for the implementing Sonnet; a referee row that names the plugin's review command or a separate reviewer invokes only that, outside the implementer's context. Tests and lint green is a precondition of every referee pass, not a rule of its own: a referee pass spent on broken code is wasted, and without it a loop could end on code that does not run. The loop is the same in all five rows; only the referee that ends it changes.

| Referee | What ends the loop | What it isolates |
|---|---|---|
| the model itself | its own verdict that no rule is violated | whether self-review is enough |
| the rule checks | the twelve rules' detection greps and the mechanical analyzer report clean; ordinary lint is already inside every loop | whether a deterministic signal is enough: the token-free delivery, in a loop |
| the plugin's review command | the review reports no findings | whether the hunters and skeptic are a better referee than the first two, with the implementation ceremony removed |
| a separate Opus instance, with the handbook, the diff and the touched files | it returns no findings | whether one strong reader beats the hunter fan-out as referee, with no machinery and no self-preference |
| a separate Sonnet instance, same brief (control) | it returns no findings | splits a second pair of eyes from a stronger model; without it a win cannot be credited to Opus |

The third row splits the plugin in two, review as referee against the design-first
and TDD choreography, which nothing else on the page does. The fourth is the
cheap-writer, expensive-judge shape the plugin cannot offer, since its hunters run
on the implementing model; if it matches the plugin-refereed row, the hunter fan-out
is not what makes the review work, and the slim plugin is the handbook plus a
two-agent loop. For the two reviewer rows the orchestrator is dumb: pass the diff
to the reviewer, pass the findings back, stop on no findings or the cap. The
reviewer writes its findings in the review's report contract, file and line, rule
number and falsifying question, so the recall graders read them; it is blind to
who wrote the code and which pass it is on, sees the diff with comments stripped,
and never edits. Pin the reviewer's model version in the run.

Beyond the scorecard, record referee passes used, inner iterations (the test and
lint fixes before each referee pass, which say something about the implementer
rather than the referee), the plant count and the diff size after each pass, and
whether the loop hit the cap. A loop that converges in two passes and one that hits
the cap at five tell different stories at the same final count, and a diff that
grows every pass is the churn signal: a reviewer that over-flags and an implementer
that over-abstracts to satisfy it, which the plugin's skeptic exists to stop and
these loops have nothing for. The cap counts referee passes. The fifth pass's findings are applied like any other, the implementer returns to green, and the loop ends, so the graded artefact is always a tree with tests and lint green, reached after a clean pass or after the fifth remediation. Each remediation has an inner cap of three test-and-lint iterations; a run that exhausts it stops where it is, with tests red, and that is the one way a referee row fails layer A, whatever the referee said. Loops multiply tokens, so a referee cell is about
$45 at five runs rather than $25 to $35, about $60 with Opus as reviewer. The
rule-check-refereed row runs first, beside the slim plugin cell in gate 1, because
it is the one arm that could replace the plugin outright; the Opus row leads the
second wave as the strongest challenger to the review machinery, with its control,
and the other two follow. Written down before any of it runs: the rule-check loop
should beat the self-refereed one, the Opus loop should land near the plugin-refereed
one at lower cost, and the only thing that would save the hunter fan-out is a recall
gap on the rules the rule checks cannot see, R1, R2, R6, R9, R10 and R12. One caution:
in the self-refereed row the model also grades its own stopping point, so its pass
or fail comes from the scorecard, never from its report that the rules are
satisfied.

**Start with four cells, not fifteen.** Fable plain, Fable with the handbook,
Sonnet with the plugin, and Sonnet plain. The two Fable cells put the strongest
model against the plugin directly. Sonnet plain is the cheapest cell on the grid
and it anchors the plugin cell: without it a clean Sonnet-with-plugin result proves
nothing, since Sonnet alone might have written the feature clean.

| Cell | Runs | Estimate |
|---|---|---|
| Fable plain | 15 | ~$125 |
| Fable with handbook | 15 | ~$125 |
| Sonnet with plugin | 15 | ~$35 |
| Sonnet plain | 15 | ~$25 |
| First round | 60 | ~$310 |

| If | Then it means | Next cell |
|---|---|---|
| Fable plain reviews as clean as Sonnet with plugin | the plugin is competing with a model upgrade; only price is left to argue | Sonnet with handbook and Sonnet with handbook plus lint gates, ~$55 together |
| Fable plain dirty, Fable with handbook clean | the rules matter on the strongest model; only the ceremony is on trial | Sonnet with handbook and Sonnet with handbook plus lint gates, ~$55 together |
| Fable with handbook dirty, Sonnet with plugin clean | the design-first ceremony earns its cost even on the strongest model | none needed; the Opus column can wait indefinitely |
| Sonnet plain as clean as Sonnet with plugin | the plugin cell shows nothing on these features; they are too easy or the review too coarse | harder features before any new cell |
| Rule-check-refereed loop as clean as Sonnet with plugin, and cheaper | the plugin's value is the loop, and the referee can be deterministic | the other referee rows, Opus and its control first, ~$200, to find the cheapest referee that holds the result |

Clean and dirty mean the scorecard below: the hidden tests first, then the
structural deltas in ISO 25010 terms, then the plant count and the pairwise judge.
A feature that fails its tests is not clean whatever it reviews as, and a feature
whose plant count is low but whose structural deltas are bad is the plugin passing
its own exam and failing the independent one. Five runs per cell is the floor the
literature uses. If the two Fable cells land within a plant or two of each other
after five runs, spend on five more of each before spending on any new cell.

### 8 · The rules without the machinery, across models
The plugin is two things: twelve rules, and the machinery that applies them
(hunter fan-out, skeptic, comment critic, the report shape). This design pulls them
apart. Deliver the twelve rules as the coding-rules handbook, the standalone document generated from the same rule sources (coding-rules/python.md for py-mini, about 4,700 words), imported from CLAUDE.md with no skills, agents or commands. It is what a team without the plugin would actually use, so it is the arm; [handbook.md](handbook.md) describes how it is generated and consumed. Then run the same review task four ways, none, handbook, handbook plus lint gates, full plugin, on three models. Handbook plus lint gates is the token-free delivery: the rules' detection greps wired into ruff and golangci-lint or hooks, enforced by CI at zero model cost, the shape that survives a model upgrade; the analyzer behind it is stage S6 of [token-budget.md](token-budget.md).

| Arm | Sonnet 5 | Opus 5 | Fable 5.1 |
|---|---|---|---|
| No rules (control) | ~$3 / run | ~$8 | ~$15 |
| Handbook | ~$4 | ~$10 | ~$20 |
| Handbook + lint gates | ~$4 | ~$10 | ~$20 |
| Digest + lint gates (optional) | ~$4 | not planned | not planned |
| Full plugin | $11 (measured) | ~$28 | ~$55 |

Costs are review-full per run, scaled from the measured Sonnet runs by list price;
the Opus and Fable figures are estimates until one run pins them. Five runs per
cell. The graders are the same recall set and judge as experiment 1; the
handbook arms may also take the precision graders.

Four readings fall out of the grid. Down a column: how much the machinery adds
over the rules alone on one model. Across a row: whether a stronger model closes
the gap that the machinery closes for Sonnet. The no-rules row is experiment 1's
control. And the cheapest cell that matches the plugin's Sonnet recall is the price
of the review in model terms; experiment 3 asks the same of the refactor skill,
against its oracles.

The digest row is optional and runs last. It replaces the handbook with its
implementer digest, `coding-rules/python.digest.md`, about 1,800 tokens, with the
same lint gates ([handbook.md](handbook.md), "The implementer's digest"). Run it only
when the handbook rows show that the rules change the result with the rules in the
implementer's context. Then it asks whether the shape decisions alone keep that
result at about a fifth of the fixed context. The handbook rows keep the full handbook as
generated.

Two cautions. Use the handbook as generated, not edited for the experiment: it comes from the rule sources, not from the fixture or the graders, so it cannot be a cheat sheet, and editing it would measure something nobody ships. And hold the report format
loose in the two lighter arms: the recall graders match filenames and the judge
reads prose, so a plain finding list scores fairly.

**Which cells can surprise.** Not the plugin column. The machinery is a scaffold,
and Sonnet already sits at 106 of 110; Opus with the plugin at 107 says nothing
worth $28 a run. The lighter rows are where a stronger model attacks the question
from the other side. If Opus with the handbook reaches what Sonnet reaches
with the plugin, the plugin is Opus-level review at Sonnet prices and its future is
tied to the price gap between models. If Opus with no rules finds 200 plants, the
twelve rules are mostly what a strong model already knows. So run the plugin
column on Sonnet only, the lighter rows on Sonnet first, then the handbook on Opus as the one cell that could rewrite the plan. Skip Fable unless Opus lands
within a few plants of the plugin.

Budget: about $110 for the Sonnet row, about $50 for the Opus cell, about $940 for the whole grid, and about $20 more for the optional digest cell.

## Part two: does the code LDD refactored pay off for the next agent?

The plugin rests on a bet: code the plugin has refactored is cheaper for an agent to read, change and extend than the code it started from. Nothing has measured
that. The plugin is out of the picture in every experiment below on purpose. What
is measured is the code it leaves behind, and a plain agent's cost of working in it.

**The twin fixture.** py-mini is the dirty codebase. Build py-mini-ldd: py-mini after one full plugin refactor pass, committed exactly as the plugin left it, no hand finishing. Record its review-full plant count as a property of the twin; if the refactor left plants or new shapes, the next agent lives with them, and that is part of the answer. The same tests pass
on both, so any task has the same oracle on both twins. Every experiment is then
*same agent, same task, same model, both twins, five runs each*. Building the twin costs about $60 in refactor runs and no hand work. A hand-finished py-mini-clean, with every plant fixed, is an optional third arm: it separates the rules from the plugin's execution of them, and earns its cost only if dirty and ldd come out close. One caution: a single refactor pass is one sample of the plugin's output. If experiment 2 shows the refactor oracles pass most of the time, one pass is representative; if it shows high variance, build the twin from the best of five passes and say so. The fixture itself is
described in [eval-fixture.md](eval-fixture.md).

What every run records, from the trace and the tree after the change:

| Metric | How | Answers |
|---|---|---|
| Tokens read | bytes returned by Read and Grep calls in the trace | is clean code cheaper to understand |
| Files opened | distinct paths in Read calls | does the story localize the change |
| Cost and turns | already in `result.json` | the price of the task |
| Oracle pass | hidden tests for the task | did it get it right |
| Regressions | existing tests broken after the change | did it break something else |
| Diff size | lines touched | did the change land where it belongs |

### 9 · Add a feature, with hidden tests
Tasks that land on the seams the rules are about: add a maintenance status and its
transitions, add a fourth region, add a notification channel. In the dirty twin
each of these touches the duplicated switches R11 names; in the ldd twin it touches whatever the plugin's refactor left there, which is the point. The specs are experiment 7's, verbatim,
so both twins and every arm of 7 implement the same document. Hidden tests decide
the oracle; the existing suite decides regressions. If the plugin's code is easier to extend, this is where it shows first: fewer files opened, a smaller diff, no
regressions, less cost.

Arms: 3 to 4 features × 2 twins × 5 runs. Budget: about $80.

### 10 · Fix an injected bug, with a failing test
Inject the same bug at the same behavioural point in both twins, hand the agent
the failing test, and measure tokens to locate it and whether the fix is local. A
bug in a storified function should be found by reading the story and descending
into one helper; in the monolith it means reading the body. Choose bugs that live
in the plants' territory: a wrong transition, a region code accepted that should
not be, a retry that gives up one attempt early. The interesting number is tokens
read before the first edit.

Arms: 3 bugs × 2 twins × 5 runs. Budget: about $60.

### 11 · Answer a comprehension question
The storified-code question in its purest form. *What happens to a heartbeat whose
region tag is unknown? Which thread writes the last-seen field? What does the
scheduler do when the queue is empty at boot?* Each has a reference answer; grade
with a regex on the key facts plus a judge. Measure tokens consumed before the
answer arrives. Two cautions. Storified code may have more tokens in total, since
it has more names and signatures; the saving, if it exists, is in what the agent
does not read, so measure what is read, not file size. And agents often read whole
files regardless of structure, so the effect may be small on py-mini's file sizes.
Grep-ability is part of the answer: a named parsing helper is found by one Grep,
an inline block is not.

Arms: 8 questions × 2 twins × 5 runs. Budget: about $40, these runs are short.

### 12 · Five features in sequence, and what decays
The one that answers "long term". Apply five features one after another to each
twin, each run starting from the previous run's result, no plugin. Plot cost per
feature and regressions per feature across the sequence. Dirty code should decay
under AI maintenance: each change costs more than the last and breaks more. If the ldd twin's curve is flat and the dirty one's climbs, that is the payoff in one
chart. Run review-full on both end states and count findings: the plugin's code should stay clean under a plain agent longer than dirty code stays merely dirty.

Arms: 5 features × 2 twins × 5 sequences. Budget: about $250.

**What would convince.** Comprehension tokens down by a third and regressions down
by half on the ldd twin would say the plugin's refactor pays for itself within a few
maintenance cycles. Equal tokens and equal regressions would say the plugin is a
review tool, not an investment, and its cost has to be justified per review, which
is part one's question.

## How to measure: the scorecard every run is graded on

Every experiment above grades code that an agent wrote or changed. Today the grade
comes from two places: the plugin's own review counting plants, and a Haiku judge
answering PASS or FAIL against a rubric. Both are the plugin measuring itself with
its own ruler. A reader outside the project will ask for a yardstick that does not
belong to the plugin. What follows is from a survey of the standards and of the
2023 to 2026 literature on grading agent-written code; the sources are listed at
the end.

**The ISO answer.** ISO/IEC 25010 is a vocabulary, not an instrument. It names
maintainability's five sub-characteristics (modularity, reusability,
analysability, modifiability, testability) and its companion ISO/IEC 25023 gives
abstract ratio formulas, of which only two are computable from source. ISO/IEC
5055, the CISQ automated measures, is concrete but has no open-source
implementation and its detection patterns are prose, so two tools do not count the
same. Any "ISO 25010 score" is a vendor's own metrics under ISO's names.

**The operationalisation worth adopting** is the Software Improvement Group's
maintainability model: TÜViT-certified, mapped explicitly onto the 25010
sub-characteristics, with published thresholds, and reimplementable with the
complexity tools the postcheck already runs plus a few additions named below. It
reports *risk profiles*, the share of code in the high-risk bands, never averages.

| 25010 sub-characteristic | SIG property and bands | Tools the postcheck runs today | Tools to add |
|---|---|---|---|
| Analysability | unit size: lines per function, bands 15 / 30 / 60; duplication: blocks of 6+ lines | radon (raw counts) | lizard or funlen for Go unit size; jscpd with one config for both languages |
| Modifiability | unit complexity: McCabe per function, bands 5 / 10 / 25; duplication; module coupling | radon cc, complexipy / gocyclo, gocognit | jscpd; the import-graph script below |
| Testability | unit complexity, unit size, component independence | as above; test placement read from the tree, as the postcheck already does | none beyond the above |
| Modularity | module coupling: fan-in; component balance; component independence; cyclic dependencies | none | an import-graph script over pydeps output and go list -deps, with a cycle count |
| Reusability | unit size; unit interfacing: parameter count | ruff and golangci-lint argument-count limits | lizard for parameter counts per function |

Rules visible to structural metrics: R3, R4, R5, R7, R8 and R11. Size, complexity,
coupling and duplication cover R3, R4, R5, R8 and R11; R7 is test placement, which
the tree shows directly and the postcheck already reads. The other six, R1, R2, R6,
R9, R10 and R12, are about types, test seams, documentation, concurrency and
encapsulated state, and no structural metric sees them. Only the review or a judge can. That boundary belongs
in every write-up: it is exactly what an international standard can and cannot say
about this plugin.

**Avoid, on the evidence.** The Maintainability Index in any tool: fitted on a
handful of 1990s C and Pascal systems, it penalises extract-method refactoring,
which is the plugin's main move. SonarQube's A to E letter and debt minutes:
remediation times are guesses and the grade depends on which rules are active.
TIOBE's TQI: proprietary, unvalidated weights. Cyclomatic or cognitive complexity
on their own: modest predictors, largely collinear with size. Normalising anything
by lines of code when arms write different amounts: volume added is itself one of
the strongest predictors of structural decay.

**Best evidence for predicting maintenance effort:** function size, and composite
smell scores such as CodeScene's Code Health, where low-health files took about
twice as long to change and carried many times the defects. Coupling and nesting
next. Process metrics such as churn beat all product metrics for defect
prediction, which is why part two's downstream-task measures matter more than any
static number.

### The three layers, per run

| Layer | Measures | Why this | Have / add |
|---|---|---|---|
| A · Correctness | hidden tests pass; existing suite regressions; a differential check of behaviour against a reference implementation; pass^k across the k runs of a cell, not pass@1; mutation score of the tests the arm wrote, gremlins for Go and mutmut for Python, budgeted, and required in every arm of an experiment that changes code because verified volume reads it | around 30 percent of "plausible" agent patches on public benchmarks behave differently from the reference under differential testing; a single run correlates weakly with true reliability | have tests and postcheck; add the differential check, pass^k and mutation testing |
| B · Structure, as ISO 25010 via SIG | deltas against the pre-change tree: share of LOC in units over 30 and over 60 lines; share in units with McCabe over 10 and over 25; *erosion*, new complexity landing in functions already over the band; duplicated blocks; module fan-in and cycle count; unused code and hard-coded literals; volume added, reported raw | correctness-independent and owned by nobody in the project; erosion and verbosity rose in 80 and 90 percent of agent trajectories in one 2026 benchmark even when tests passed | have radon, complexipy, gocyclo, gocognit; add lizard or funlen, jscpd, the import-graph script and a pre/post diff script, none of which exists yet |
| C · Design | the plugin review's plant count, kept and labelled *rules conformance*; plus an independent judge: pairwise between two arms' diffs, position randomised and swapped, provenance blinded, comments and model names stripped, repo-grounded rubric, calibrated on about 30 pairs labelled by hand and reported with chance-corrected kappa | the plugin review is the plugin grading its own homework; absolute-scale PASS/FAIL judging is the weakest judge design in the literature, pairwise with position swaps holds up; superficial cues alone move judge accuracy by up to 27 points | have the review and the art judge; convert the art judge to pairwise |
| Always alongside | cost per passing feature; tokens in and out; turns; diff size; verified volume, below | quality without price is not a return; volume without verification reads every extraction as cost | have cost, tokens, turns and diff size in `result.json`; add verified volume |

### Volume against verification

The plugin's rules add code on purpose. R1 and R2 turn primitives into types, R3
splits long functions, R4 moves helpers onto the type that owns their data. A raw
volume count reads every one of those moves as cost. The plugin claims something
else: an extraction moves logic out of a large function into a leaf, where a table
test and a mutation run check it in isolation. The code grows, and the share of it
that tests check grows faster. That claim can be measured, and the scorecard should
measure it instead of leaving volume as a charge against the plugin with no
counterweight.

The same measure tells checked growth from unchecked growth, which a line count
cannot. Extracted logic was already in the code and becomes checkable, so it raises
the verified share. Code that nothing reaches (an option nothing sets, a branch no
input takes) has no test and no killed mutant, so it lowers the share, and layer B's
unused-code count finds the part of it that has no caller. Neither figure says
whether growth was asked for: a feature nobody requested can have callers and tests
that kill every mutant, and a leaf with no production caller can be fully tested.
Whether the growth belongs to the feature is layer C's question, read against the
feature spec.

**Which lines count.** The measure is taken over eligible lines: production lines
that the language's coverage tool counts as statements. Test files, comments,
imports and declarations are not eligible, because no coverage or mutation
criterion can verify them; adding more table rows for logic that is already
checked must not lower a share. They are reported as test volume and
non-executable volume, counts beside raw volume.

**Units are classed by what they do, not by what they import.** R7 defines a pure
logic leaf as code that does no I/O (network, files, environment variables, clock).
Importing an I/O-capable library is not I/O: a Go leaf that parses durations
imports the clock's package without reading the clock. So the classifier works per
function, seeded by calls to effectful operations from a list written into the case
before the first run: for Go, opening or writing files, reading the environment,
dialling the network, serving or calling HTTP, the database driver, and reading or
waiting on the clock; the Python and TypeScript lists name the same effects in
their libraries.

| Function | Does | A changed eligible line in it is verified when | Tool |
|---|---|---|---|
| Pure | calls no effectful operation, directly or through functions of the module | it sits in a leaf package, a test covers it and no mutant on it lived | gremlins for Go, mutmut for Python, StrykerJS for TypeScript, scoped to the touched leaf packages |
| I/O | calls an effectful operation | a test at the rung that adds its layer covers it | coverage |
| Orchestrating | calls no effectful operation itself, but calls a function of the module that does | an integration-style test covers it | coverage |

Code that runs when a module or package is loaded (module-scope assignments in
Python and TypeScript, package-level initializers and init functions in Go) is
classed like a function: a module that reads the environment at import time does
I/O even when none of its functions do. A leaf package is one whose functions are
all pure and whose load-time code calls no effectful operation. Every other changed eligible
line is unverified: no test covers it, or a mutant on it lived.

Two counts sit beside verified volume and are never part of it:

- **Exempt volume.** A branch in an I/O function that no real fake can reach, and
  that carries R7's one-line comment saying why. R7 lets it stay uncovered, and that
  exemption is not test evidence, so an arm cannot raise its verified volume by
  writing comments.
- **Mixed volume.** A pure function outside a leaf package, whether beside I/O code
  or beside orchestration. R7 holds pure logic to a mutation run and never runs the
  tool over a package that does I/O, so coverage cannot stand in, and moving logic
  out of a leaf must not raise an arm's score. R7 lets a private function that only
  the I/O code calls stay beside it; those helpers are left out of the count.

**The classification is a script's, not the plugin's.** The import-graph script
that layer B already needs builds the call graph and applies the table. The plugin's
own classification is never used, or the arm under test would choose which of its
lines count.

**What a run reports**, beside the raw volume layer B already reports and never
instead of it:

- verified volume: the changed eligible lines that are verified, as a count, with
  exempt, mixed, test and non-executable volume as counts beside it;
- the verified share of the change: verified volume over all changed eligible lines.
  This is the figure that says whether the arm's additions are checked;
- the verified share of the eligible lines in the touched files before and after the
  change, from the same classification run on the pre-change tree. This is
  aggregate evidence: it moves with the additions, with new tests of code that was
  already there, and with unchecked code that was deleted, so it never says on its
  own whether the additions are checked.

High and low, for the verified share of the change, are thresholds written into the
case before the first run, like the other thresholds on this page.

Nothing is divided by lines of code across arms. The shares are properties of each
arm's own change, read next to its raw volume, so the warning above against
normalising by size still holds.

**Reading it.** Read the two shares together, with raw volume beside them. A
touched-file share that is already near 100% stays flat when every addition is
checked, so flat is not a failure there.

| Verified share of the change | Touched-file share, before to after | Reading |
|---|---|---|
| high | up | the extraction claim holds: the additions are checked, and the touched code is more checkable than before |
| high | flat | the additions are checked; the touched code was as checkable before, or already near 100% |
| low | up | the additions fall short of the threshold; the aggregate rose because they are still checked at a higher rate than the code before them, or because code that was already there gained tests, or because unchecked code was deleted |
| low | flat or down | the additions are unchecked; layer B's unused-code count says which of them have no caller |

**Cost and scope.** It needs layer A's mutation run in every arm of the experiments
that change code (2, 7, 9, 10, 12), not only in the plugin's arms. Without the
no-plugin arm's figure there is nothing to compare against. The before-share needs
its own run over each distinct pre-change tree, cached by the commit of that tree,
code and tests together. In 2, 7 and 9 every run starts from the fixture, so one
baseline per fixture serves them. In 10 each run starts from a tree with an injected
bug and the failing test that exposes it, so each injected-bug tree gets its own
baseline. R7 runs mutation only over a green suite, so that baseline is taken with
the supplied failing test left out, and the run records that it was. In 12 each feature starts from the previous
feature's result, so every step of every sequence gets its own baseline. The run is
scoped to the touched leaf packages, as R7 scopes it, so it stays as fast as their
tables. A run where the tool is missing or times out is recorded as not run, never
as zero survivors, the same rule R7's `mutation-not-run` ledger row follows.

**What would convince.** In experiment 2, the plugin arm's verified share of the
change is high, and its verified share of the touched files rises by more than the
noise floor while the control's does not, with the plugin's raw volume growing and
its mixed volume not. That would answer the critic who says the plugin makes code
bigger: bigger, and checked. If the plugin's volume grows and the verified share of
its change is low, its extractions are cost, and the over-abstraction skeptic's
scorecard is where to look.

### Method rules the literature agrees on

| Rule | Reason | What it changes here |
|---|---|---|
| Five independent runs per cell, not three | the common floor in agent evaluation; three cannot separate two arms a plant apart | every budget on this page assumes five |
| Paired tests across features, with a bootstrap interval | features differ more than arms do; pair by feature and use McNemar or a permutation test, cluster-robust by feature | the baseline compare reports means; add the paired test |
| Learn the noise floor first | a no-change baseline run twice tells you how far two identical arms drift | the noise floor in [eval-baseline.md](eval-baseline.md) covers the review; do the same for the scorecard |
| Pin the harness | holding a model fixed across 35 CLI releases moved quality by tens of points from harness changes alone | one Claude Code version for every arm of a round, recorded in the run |
| Report structure as deltas and distributions, pre-registered | SIG stars and Sonar grades are relative to moving populations; the raw bands and thresholds are what a reader can check | write the thresholds into the case before the first run |
| Keep the rules file human-authored | human-written instruction files added about 2.4 percent to success in one study; generated ones slightly hurt and raised cost by a fifth | the handbook is generated from rule sources a person wrote; do not condense it further by machine for the experiment |
| Expect small, fading rule-file effects | a 1,650-session factorial found file size, position and nesting had no detectable effect; the only real effect was decay within a session | a rules-file arm that reviews clean on a short feature and dirty on a long one is the expected shape, not noise |
| Measure the downstream task, not only the artefact | the best-validated maintainability measure for agent code is whether the next task on top of it succeeds | part two is the load-bearing evidence; a clean-versus-dirty minimal-pair study found pass rate flat, tokens down 7 to 8 percent, file revisits down 34 percent, which is the effect size to expect from 9 and 11 |
| Re-run gate 1 on each major model release | the value of choreography decays as models improve; a dated result from one model generation says nothing about the next | gate 1's four cells, about $310 per release, dated and read against the previous run; the handbook plus lint gates arm is the one expected to hold its value |

### Jev as the layer C scorer
TypeSafe's Jev, in waitlisted early access since 15 September 2026, answers typed
questions about a supplied state: a choice, a score or a boolean, each with a
calibrated probability, no text, in under half a second at $0.042 per million
input tokens. State plus the longest question must fit in 32k tokens. Layer C's
pairwise judge is a set of exactly such questions, so Jev is a candidate for its
scoring half. It is not a candidate for layers A or B, where tests and static tools
are already deterministic and free.

| Property | What is published | What it means here |
|---|---|---|
| Repeatability | variance on repeated scoring 92 to 913 times lower than GPT, Claude and Luna judges in LangChain's test | the Haiku judge's weakest property, gone; both position orders on every pair become affordable |
| Cost | one LangSmith evaluation run at $0.34 against $28 for Claude | every pair, every rule, every run, both orders |
| Accuracy | matched human pass/fail on a corpus of five agent runs and one reviewer; TypeSafe's own evals use labels averaged from two other frontier models | unproven on design judgments; the 30 hand-labelled pairs decide, reported as kappa |
| Reasoning depth | TypeSafe's limitations page names counting, arithmetic, multi-step indirection and noisy state | surface-shaped rules should work (R1, R8, R11); rules that follow code across functions (R3, R10, R12) are the expected misses |
| Evidence | returns a probability, never a rationale | the art judge's quoted line per criterion cannot come from Jev; keep an LLM for the quote on contested pairs |
| Adversarial state | documented susceptibility to instructions inside the supplied material | strip comments and docstrings before judging |
| Question shape | one write-up found single overall verdicts had 25 times the false positives of per-dimension scores | one question per rule per pair, never one verdict per pair |

**How to use it, if at all.** Gate on calibration: run the 30 hand-labelled pairs
through Jev and through the existing Haiku judge, both orders, and keep Jev only if
its kappa against the labels is at least Haiku's. Then, per pair of diffs for the
same feature and run index: state is the spec plus both diffs with comments
stripped, limited to the touched files so it fits 32k; questions are one Choice
per rule (A, B or tie) and one boolean per rule per diff; run both orders and keep
the probability, not the argmax. Route pairs with a probability near one half, or
in disagreement with the layer B deltas, to an LLM for a quoted line.

**Two constraints outside the technical ones.** Jev is not on WEKA's approved
connector list, so nothing from a WEKA repository is sent to it; that excludes
experiment 6. py-mini and go-mini are public fixtures in a public repository and
may go, with an explicit go-ahead first. And early access is a waitlist, so it
cannot be on the critical path: the plan works with the Haiku judge alone and Jev
is an upgrade to try, not a dependency.

**What this changes in the plan.** Layer B is new work before the first paid run:
a pre/post script over the tree that emits the SIG bands, erosion, duplication,
fan-in and volume, run in every arm of every experiment that changes code (2, 7,
9, 10, 12). The same script builds the call graph that classes functions as pure, I/O
or orchestrating for verified volume, and layer A's mutation run moves from optional to every arm of
those experiments. Layer C's pairwise judge replaces the art judge's PASS/FAIL, with Jev
as its scorer if it passes calibration. Layer A's differential check needs a
reference implementation of each of the three features, which the specs already
imply. None of it is expensive; all of it is what makes a result quotable outside
the project.

## The ranking: decisions changed per dollar

Budgets are the cells that can surprise, not the full grids. Two of the top three
are free. The paid work concentrates in four experiments that each answer a
different question: 8's Sonnet row, 7's first four cells, 11 and 2, about $580 together.

| # | Experiment | Cost | What it can change | Why here |
|---|---|---|---|---|
| 1 | 6 · Acceptance rate | $0 | which rules stay in the plugin | free, measures real code, only accrues with time |
| 2 | 4 · Token accounting | $0 | where the next token cut goes | free from existing traces; makes every other result interpretable |
| 3 | 8 · Sonnet row | $110 | whether the plugin is rules, machinery or a linter | twenty runs answer the question the design rests on, and contain experiment 1 |
| 4 | 7 · Writing features, first four cells | $310 | whether the implementation skills are worth their ceremony | the only test of the half of the plugin that writes code |
| 5 | 11 · Comprehension | $40 + twin | whether storified code is cheaper to read | cheapest test of the rules' own claim about agents |
| 6 | 2 · Refactor A/B | $120 | whether to keep building the plugin at all | most convincing to outsiders; grades code without interpreting prose |
| 7 | 8 · Opus summary cell | $50 | whether the plugin is priced against the model gap | one cell, one clear reading |
| 8 | 9 · Add a feature | $80 + twin | whether the plugin's code is cheaper to extend | direct and well-oracled, but the ldd twin has to be built first |
| 9 | 12 · Five in sequence | $250 | the long-term claim | the one chart that would sell the rules, the widest error bars; only after 9 shows a gap |
| 10 | 10 · Injected bug | $60 | whether bugs localize in the plugin's code | overlaps 9 and 11 |
| 11 | 5 · Real repositories | $60 | generalization | soft evidence; only once 2 and 8 say there is something to generalize |
| 12 | 3 · Cheaper model + plugin | $120 | whether the refactor skill is worth a model tier | the refactor-tier substitution question; only after 2 says the skill matters and 7 leaves the model gap open |
| 13 | 8 · Fable column, plugin column on Opus | $500+ | nothing the cheaper cells do not show | the scaffold caps what a stronger model can add |

## What to run first: a gated order

The most important experiment runs first, with its pass criterion written down
before it starts, and nothing further is spent on a fail. The ranking above says
what a dollar buys; this order says what has to be true before the next dollar is
spent.

| Gate | Runs | Cost | Pass means | On fail |
|---|---|---|---|---|
| 0 | the scorecard's structure script and pairwise judge, a noise-floor run, experiment 6 started | $0 | the yardstick exists and two identical arms land within a known distance | nothing runs until it does |
| 0.5 | the mechanical token diet, stages S1 to S4 of [token-budget.md](token-budget.md), proven in two pairs; in parallel, gate 1's three plugin-free cells | ~$100 for the proofs, ~$275 for the three cells | both pairs pass the token budget's two gates: no grader moves beyond the noise floor and billed tokens fall beyond the run-to-run swing | the plugin stays as it is and gate 1 runs on it, where the cost bound fails for a reason the spend report already gave |
| 1 | experiment 7's slim plugin cell and its rule-check-refereed loop cell, both Sonnet, against the three cells recorded at gate 0.5 | ~$80 | Sonnet with plugin beats Sonnet plain on the layer B deltas and the plant count by more than the noise floor, with hidden tests equal or better, and cost per passing feature within a stated multiple of the Sonnet plain cell, 2× unless the case says otherwise | stop spending on evals; the plugin needs fixing, not measuring, and a quality win at 3× the cost is a fail on cost |
| 2 | experiment 8, Sonnet row, four cells | ~$110 | the plugin beats the handbook, with and without lint gates, on recall by more than the noise floor | the next work is tokens, not experiments; part two waits |
| 3 | experiment 2, refactor A/B | ~$120 | more oracle passes per dollar than the plain fix prompt | the review is worth keeping, the refactor skill is not; experiment 3 is off |
| 4 | part two: the ldd twin, then 11, then 9, then 12 only if 9 shows a gap | ~$60 for the twin, then $40, $80, $250 | comprehension tokens and regressions down on the ldd twin by more than the noise floor | the plugin's refactor is a review aid, not an investment |
| 5 | fine tuning: 4's ablations, 8's Opus summary cell, 3, 5, 10 | as each says | as each says | pick and choose |

### Gate 0.5: the mechanical diet, proven in pairs

Gate 1 carries a cost bound, and the spend report in [token-budget.md](token-budget.md)
already says the plugin bills roughly ten times what a plain session does,
most of it choreography re-billing itself. Running gate 1 on the plugin as it
stands would fail on cost for a reason already known and already planned for.
So the four diet stages that change how the choreography spends without changing
what the rules say go first, and the plugin cell of gate 1 is measured on the
result. The three cells that do not involve the plugin, Fable plain, Fable with
the handbook and Sonnet plain, run in parallel with the diet, since nothing in
the diet can change them, and they give the noise floor, the harness pin and the
dated model baseline. Stages S5 and S6, which change the plugin's shape, wait for
gate 1.

| Stage | What changes | Behaviour risk |
|---|---|---|
| S1 | hunters read the scope once from a bundle, with a tool budget and a stated exit | real: a hunter that reads once may skim and drop recall |
| S2 | the spawn payload carries the rule's path, not its text | none: the hunter reads the same text |
| S3 | the Agent tool is for the lint-fixer only; the lint-fixer states a budget | none to review; removes the improvised-agent class of run |
| S4 | the review and refactoring skills move examples into their reference files | low: a step that leaned on an inlined example, caught by the art judges |

Each proof runs only the new arm against the recorded baseline, at the token
budget's convention: the cheap tier at the baseline's run counts and the medium
tier once, then regrade and the spend report. The proofs are paired because S2
and S4 add almost no behaviour risk of their own:

| Pair | Proof | Cost | Why paired |
|---|---|---|---|
| S1 with S2 | both tiers | ~$58 | same skill; S1 is the one proof that matters, and the refactor tier's ship path exercises the review, so a recall drop would show there too |
| S3 with S4 | both tiers | ~$42 | cheaper because S1 has already halved the review tier |

If the first pair fails the behaviour gate, bisect by running S1 alone on the
review tier, about $20. Four separate proofs would cost about $150 to $205 and
buy attribution that is unlikely to be needed; a single proof after all four
would cost about $40 and could not say which stage moved a grader. Development
and proof are separable: the four stages can be written and left on branches at
no model cost, and proven whenever the spend is wanted. If the proofs run at the
five runs per cell the value experiments use rather than the baseline's counts,
the first pair is about $115.

Gate 1 has a partial pass. If Fable plain matches Sonnet with plugin, the plugin
works but is competing with a model upgrade, so the sequence continues on the price question only, gate 2 and then 8's Opus summary cell, and part two waits. Gate 1's own cost is now two Sonnet cells, the slim plugin and the rule-check-refereed loop, since the three plugin-free cells were recorded at gate 0.5. If the loop cell matches the plugin cell on the scorecard at lower cost, the plugin's value is the loop and the other two referee rows run next to find the cheapest referee.
Experiment 4's accounting is free, but its result matters only once the plugin has
passed gate 1, so it sits in gate 5 rather than running alongside. Each gate's pass
number is written into the case before its runs start, which is the
pre-registration the method rules call for.

## Sources

Figures in the measurement section were read from abstracts and search snippets;
verify a number against the paper before quoting it externally.

**Standards.** ISO/IEC 25010:2023 and the changes from 2011, summarised at
[arc42](https://quality.arc42.org/articles/iso-25010-update-2023); ISO/IEC 25023
applicability study, [arXiv 2108.02921](https://arxiv.org/abs/2108.02921);
ISO/IEC 5055:2021, [ISO](https://www.iso.org/standard/80623.html) and the
[CISQ standards page](https://www.it-cisq.org/standards/code-quality-standards/);
SIG maintainability model, Heitlager, Kuipers, Visser 2007,
[A Practical Model for Measuring Maintainability](https://www.softwareimprovementgroup.com/wp-content/uploads/APracticalModelForMeasuringMaintainability.pdf),
and the [SIG/TÜViT evaluation criteria](https://www.softwareimprovementgroup.com/wp-content/uploads/SIG-TUViT-Evaluation-Criteria-Trusted-Product-Maintainability-Guidance-for-producers.pdf);
SonarQube [metric definitions](https://docs.sonarsource.com/sonarqube-server/9.9/user-guide/metric-definitions);
Maintainability Index critique, [van Deursen 2014](https://avandeursen.com/2014/08/29/think-twice-before-using-the-maintainability-index/);
OWASP AISVS Appendix C, [GitHub](https://github.com/OWASP/AISVS/blob/main/1.0/en/0x92-Appendix-C_AI_for_Code_Generation.md).

**Which metrics predict effort and defects.** Chowdhury, Uddin, Holmes, MSR 2022,
[arXiv 2205.01842](https://arxiv.org/abs/2205.01842); Tornhill, Borg, Code Red,
[arXiv 2203.04374](https://arxiv.org/abs/2203.04374), with follow-ups
[arXiv 2401.13407](https://arxiv.org/abs/2401.13407) and
[arXiv 2408.10754](https://arxiv.org/abs/2408.10754); Lavazza et al., JSS 2023,
[ScienceDirect](https://www.sciencedirect.com/science/article/abs/pii/S0164121222002370);
Wyrich et al. 2023, [arXiv 2303.07722](https://arxiv.org/abs/2303.07722);
Majumder et al., EMSE 2022, [Springer](https://link.springer.com/article/10.1007/s10664-021-10068-4);
Nagappan, Ball, ICSE 2005, [Microsoft Research](https://www.microsoft.com/en-us/research/publication/use-of-relative-code-churn-measures-to-predict-system-defect-density/).

**Grading agent-written code.** SlopCodeBench, [arXiv 2603.24755](https://arxiv.org/abs/2603.24755);
SWE-CI, [GitHub](https://github.com/SKYLENAGE-AI/SWE-CI); chained tasks,
[arXiv 2606.21804](https://arxiv.org/abs/2606.21804); code cleanliness and Claude
Code, [arXiv 2605.20049](https://arxiv.org/abs/2605.20049); Code for Machines,
[arXiv 2601.02200](https://arxiv.org/abs/2601.02200); Chen, Jiang, SANER 2025,
[arXiv 2410.12468](https://arxiv.org/abs/2410.12468); design issues in AI IDE
projects, [arXiv 2604.06373](https://arxiv.org/abs/2604.06373); differential
testing of plausible patches, [arXiv 2503.15223](https://arxiv.org/abs/2503.15223);
UTBoost, [ACL 2025](https://aclanthology.org/2025.acl-long.189/); Debt Behind the
AI Boom, [arXiv 2603.28592](https://arxiv.org/abs/2603.28592); AI IDEs or
Autonomous Agents, [arXiv 2601.13597](https://arxiv.org/abs/2601.13597); agent
refactoring, [arXiv 2511.04824](https://arxiv.org/abs/2511.04824) and
[arXiv 2601.20160](https://arxiv.org/abs/2601.20160).

**LLM judges.** Wang et al., ISSTA 2025, [arXiv 2502.06193](https://arxiv.org/abs/2502.06193);
TOSEM review, [arXiv 2510.24367](https://arxiv.org/abs/2510.24367); Don't Judge
Code by Its Cover, [arXiv 2505.16222](https://arxiv.org/abs/2505.16222); Bias in
the Loop, [arXiv 2604.16790](https://arxiv.org/abs/2604.16790); TRACE,
[arXiv 2603.24586](https://arxiv.org/abs/2603.24586); Reliability without
Validity, [arXiv 2606.19544](https://arxiv.org/abs/2606.19544); multi-judge
co-creation, [arXiv 2604.27727](https://arxiv.org/abs/2604.27727).

**Method.** Miller, Adding Error Bars to Evals, [arXiv 2411.00640](https://arxiv.org/abs/2411.00640);
evalci, [arXiv 2607.04429](https://arxiv.org/abs/2607.04429); Beyond Pass@k,
[arXiv 2608.14711](https://arxiv.org/abs/2608.14711); tau-bench,
[arXiv 2406.12045](https://arxiv.org/abs/2406.12045); harness drift,
[arXiv 2607.03691](https://arxiv.org/abs/2607.03691); AI Agents That Matter,
[arXiv 2407.01502](https://arxiv.org/abs/2407.01502); HAL,
[arXiv 2510.11977](https://arxiv.org/abs/2510.11977); Coding Agents Have
Converged, [arXiv 2609.17394](https://arxiv.org/abs/2609.17394).

**Rules files.** ETH Zurich, Impact of AGENTS.md, [arXiv 2601.20404](https://arxiv.org/abs/2601.20404);
instruction adherence factorial, [arXiv 2605.10039](https://arxiv.org/abs/2605.10039);
Show and Tell, [arXiv 2511.13972](https://arxiv.org/abs/2511.13972); static
analysis as a feedback loop, [arXiv 2508.14419](https://arxiv.org/abs/2508.14419).

**Jev.** TypeSafe, [Introducing System One Models and Jev](https://typesafe.ai/blog/introducing-system-one-models-and-jev);
[The Register](https://www.theregister.com/ai-and-ml/2026/09/16/typesafe-ai-debuts-model-for-machines-that-plays-doom/5296711);
Arize, [Can decision models replace LLM judges](https://arize.com/blog/typesafe-jev-llm-judge/);
LangChain, [Can Jev be a better agent evaluator](https://www.langchain.com/blog/jev-agent-evals-langsmith);
Agent Journal, [one judge call or twelve dimension scores](https://agentjournal.dev/blog/llm-judge-vs-feature-extraction/);
limits per [OpenTweet](https://opentweet.io/jev/limits).

The numbers cited for the current plugin: python-0.2.2 review-full at 106 · 106 ·
104 of 110, recall 218/222, $35 for three runs; scoped reviews $1.38 to $5.75 per
run in the 0.2.0 baseline. Experiment 7's budget scales the Sonnet cells by list
price: Opus cells about 2.5×, Fable cells about 5×.
