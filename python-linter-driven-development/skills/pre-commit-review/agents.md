# Pre-Commit Review — Agents

Step 2 reads this file whole, before it spawns the hunters. Steps 3 and 3b use it too.

## Waiting for agents

For every rule family with hits in the counts table, spawn one `python-linter-driven-development:rule-hunter` agent —
four at most — as **foreground** `Agent` calls (`run_in_background: false`) issued
together in one message, so the hunters run in parallel and every result comes back in
that same message. A foreground call
blocks until its hunter returns — a whole-repository hunter takes one to four minutes —
and the review never waits for one any other way: no `ReadNotifications`, `ListAgents`
or `Monitor` calls, no scheduled wake-up. One host differs: a Claude Code cloud session
(`CLAUDE_AUTO_BACKGROUND_TASKS` set) turns a foreground call still running after 120
seconds into a background task and answers "Async agent launched". That hunter is still
running and its result arrives by itself when it finishes; do not poll for it and do not
spawn it again — work through the results in hand, and when nothing is left but waiting,
end the message and let the delivery resume the review. The skeptic and the critic
(step 3) share one message of their own, spawned only once every hunter result is in
hand.

## Hunter output

Each hunter returns one block per finding:
`rule | file:line | evidence (falsifying-question answers) | proposed fix pattern | effort (S/M/L)`
plus one receipt line per falsifying question of each rule it was given, in rule
order — `R<N> Q<n>: <hits> hit(s) → <findings> finding(s)` with the counts table's
number for that question, `R<N> Q<n>: judgment → <findings> finding(s)` for a question
the table marks `judgment`, and `R<N> Q<n>: <judged> of <hits> hit(s) judged →
<findings> finding(s)` when its budget ended before every counted hit was read — and
one tally line per rule (`R<N>: <M> finding(s)` or that rule's hunted-clean line) — a
types hunter given R1, R2 and R11 returns three tallies. A rule file that did not read
has `R<N>: rule unreadable at <path>` in its tally's place, and the hunter hunts the
rest; that line is part of the report shape, never dropped and never a tally. A gate
or script row the table marks `inconclusive` has the receipt `R<N> Q<n>: inconclusive →
answered from the prose → <findings> finding(s)`. A gate verdict the hunter checked and found
false has one line of its own, `gate disproved: R9 Q<n> <file> — <what the repository
shows>`; it is not a finding, and it renders verbatim beside the R9 tally, because it
names a defect of the gate script. The
receipts are how a hunt is read against the table: the hunter ran no pattern of its
own (a capped question's remaining hits it read from `hits-all.tsv`), so a receipt's
number is the table's and the reconciliation in step 4 is mechanical — a question with
no receipt was not run, a receipt below the table's count is ground not covered. A hunter that spends the tool-call budget its agent definition
states returns the same shape plus one `not reached: …` line for the hunter, naming
the files or directories it did not read to judge, and the report header renders that
line verbatim beside the tallies of the rules it hunted (step 4), never as a clean
verdict.

**The report cap.** A hunter's report is its finding blocks, its receipts, its tallies
(or a rule's `rule unreadable` line in a tally's place), its `gate disproved:` lines
and its `not reached:` line — nothing else: no narrative of the hunt, no restating of
a rule, no code beyond the evidence excerpt inside a finding block. About 3k tokens.
The parent merges four of these into one report and keeps only those things, so
every other word a hunter writes is billed and dropped.

## Skeptic verdicts

Verdicts per finding: `CONFIRMED (score ≥4 + verified evidence)`, `CONFIRMED (score
2–3, judgment call) — alternative: …` (the type ships as the finding's fix with the
skeptic's cheaper move beside it; the user chooses), or `REFUTED (score 0–1 + reason) →
cheaper alternative`. Carry the verdict word and the score into the report verbatim, as
the report example shows. A refuted proposal does not ship; when its cheaper
alternative (better naming, private fields + accessors, or R11's Keep the Single
Exhaustive Switch) is still worth doing, report the alternative as 🟢 Polish. When R11
dispatch proposals are under review, additionally include the absolute paths of both
R11 case files — `../../examples/anti-if-dispatch.md` (Move 3 is the
juiciness rejection: the switch stays, goes exhaustive) and
`../../examples/switch-to-polymorphism.md` (the dependency-direction rejection: the
move is unavailable when the consumer owns the output format; the switch shrinks to
pure dispatch). The skeptic returns verdict lines only — one per finding, numbered
as sent, the evidence inside the parentheses, a cheaper alternative on at most one
more line, about 2k tokens for a dozen findings — and the parent keeps nothing else
of its report. A finding the skeptic's budget did not reach carries
`skeptic: not reached` in the verdict's place and ships as the hunter proposed it; a
report the skeptic's turn ceiling cut off before any verdict is the same for every
finding it was sent, and the Scope line reads `PARTIAL coverage`.
Only findings the skeptic cannot kill ship as extraction findings. Non-extraction
findings (R3, R5–R9, and R1/R2/R10/R11 findings that propose no new type) skip the
skeptic and go straight to the report — R9 findings (orphans,
broken edges, WHAT-comments, unwired root) propose no type extractions. R2's
construction mechanics — a validating constructor, underscore-prefixed fields, an options
type with its `With*` functions, a named Null Object default — are not extractions either
and never go to the skeptic: they close the holes of a type that already exists, and a
skeptic verdict on them would be scoring a guard, not a type. An R10 finding whose fix
is a lock taken, or a write moved under the lock that already exists, names no owner
type and goes straight to the report too; Extract Synchronized Owner goes to the
skeptic only when the finding names the new owner. What still arrives comes back as
`N/A (R2 mechanism)` or `N/A (no extraction)`, one line, never scored: the finding
ships as the hunter proposed it, and the verdict is not a refutation.

## Critic verdicts

It judges every comment line of the bundle's `comments.txt` (docstring, in-body,
test) against the three-test standard and returns one block per non-KEEP verdict (`TRIM / REWRITE / DELETE`, or
`DELETE → route R3` for in-body extraction candidates) with evidence and proposed
replacement text, and a tally whose KEEP count is the only trace of the comments it
passed — a KEEP is never a block, and the parent keeps nothing of the report but the
blocks and the tally. Non-KEEP verdicts land in the report as 🟡 Readability Debt;
`DELETE → route R3` verdicts merge with any R3 hunter findings on the same lines
(one finding, not two). The critic is advisory like everything else — accepted
verdicts are fixed by @documentation (the rung-1 fixer), except R3 routes, which
go to @refactoring.
