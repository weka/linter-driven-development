---
name: linter-driven-development
description: |
  META ORCHESTRATOR for any code change that should end in a commit (features, bug fixes, refactors), when no language-specific linter-driven-development plugin covers the repository's language.
  WHEN: User requests code work (implement, fix, add, refactor, clean up, make readable, remove a global or a suppression), mentions "@ldd"/"ldd", or runs a /ldd-* command.
  Runs the five-phase workflow (PREPARE is an autonomous sub-phase, 1.5): DESIGN → PREPARE → IMPLEMENT (per-behavior TDD loop) → FULL LINT (lint-fixer agent) → REVIEW (per slice) → SHIP.
allowed-tools:
  - Skill(linter-driven-development:code-designing)
  - Skill(linter-driven-development:testing)
  - Skill(linter-driven-development:refactoring)
  - Skill(linter-driven-development:pre-commit-review)
  - Skill(linter-driven-development:documentation)
  - Agent
  - Bash(bash *ldd-ledger.sh add *)
  - Bash(bash *ldd-ledger.sh show)
---

<objective>
Top-level protocol for any-language implementation work: five phases plus the autonomous
PREPARE sub-phase (1.5), where Phase 2 is a per-behavior TDD loop. Rule knowledge lives once in `../../rules/` — this skill never
restates it; it sequences the thin skills (which dispatch into the rules) and the
`linter-driven-development:lint-fixer` agent, at the cadence each check's economics demand.
</objective>

<triggers>
- User requests any-language code work (implement, fix, add, refactor, clean up, update, change) and the
  project is any-language (`the language's project manifest` or `.<ext>` files present)
- User mentions "ldd" or "@ldd"
- A `/ldd-*` command invokes this skill
- @refactoring hands over a request that reached it first (its `<entry>`)
On trigger, announce: **"Using ldd workflow for this any-language code work"** and run pre-flight.
</triggers>

<skill_invocation>
"Invoke @skill-name" means: call the **Skill tool**. Never just mention the skill,
never read its file directly.

| Notation | Skill Tool Call |
|----------|-----------------|
| @code-designing | `Skill(linter-driven-development:code-designing)` |
| @testing | `Skill(linter-driven-development:testing)` |
| @refactoring | `Skill(linter-driven-development:refactoring)` |
| @pre-commit-review | `Skill(linter-driven-development:pre-commit-review)` |
| @documentation | `Skill(linter-driven-development:documentation)` |

The `linter-driven-development:lint-fixer` agent is spawned with the **Agent tool**:
`subagent_type: "linter-driven-development:lint-fixer"`. This skill spawns two agents and no others:
the lint-fixer here, and the over-abstraction skeptic in PREPARE gate 4. The review
agents belong to the skills that own them — @pre-commit-review's hunters, skeptic and
critic, @refactoring's comment critic. Refactoring itself is a skill invoked in this
thread, never handed to a general-purpose or any other subagent, however many
escalations there are: a subagent applying refactorings runs unbounded in a context
nobody reads, and is the single most expensive thing this workflow can do. The phases
stay in this thread too: never hand the remaining phases to a background agent or a
fork, and never end the turn before the ship summary.
</skill_invocation>

<flow>
```
1 DESIGN   @code-designing → DESIGN PLAN → user OK
1.5 PREPARE   survey plan's touch points → four gates decide autonomously →
     (@refactoring, preparatory mode) → prep commit(s) · PREPARATION LOG (record, no stop)
2 IMPLEMENT — per behavior:
     ┌─> RED      one failing test, lowest rung        (@testing)
     │            test resists? → prep signal → @refactoring (preparatory) → re-enter RED
     │   GREEN    minimum code to pass — no design work
     │   REFACTOR pkg-scoped lint + rule greps; hits → (@refactoring)
     └── next behavior until all done
3 FULL LINT   ONE run via `linter-driven-development:lint-fixer` agent (Agent tool)
     mechanical → FIXED · design → ESCALATED → back to 2's REFACTOR
4 REVIEW   per completed slice: @pre-commit-review → fix → INCREMENTAL re-run,
     two rounds at most → what remains is open
5 SHIP     @documentation → commit (tests and lint green, tree dirty) → ship summary

Refactor-only request (no new behavior): 1.5 via @refactoring → 3 → 4 → 5
```
</flow>

<pre_flight>
1. **Detect the language** from the repository's marker files, and treat the row it
   implies as an example to confirm against the files present, not a table to trust:
   `go.mod` → Go (`*.go` sources, `_test.go` tests, `//` comments, `//nolint`);
   `pyproject.toml`, `setup.cfg` or `setup.py` → Python (`*.py`, `test_*.py`, `#`,
   `# noqa`); `package.json` → TypeScript or JavaScript (`*.ts`/`*.js`, `*.test.ts`,
   `//`, `eslint-disable`); `Cargo.toml` → Rust (`*.rs`, `#[cfg(test)]` modules, `//`,
   `#[allow(...)]`); `pom.xml` or `build.gradle` → Java or Kotlin (`*.java`/`*.kt`,
   `src/test/`, `//`, `@SuppressWarnings`); a `.csproj` → C# (`*.cs`, `*.Tests`
   projects, `//`, `#pragma warning disable`). Several markers → implement one
   language at a time, each with its own row; the review (Phase 4) takes the whole
   diff, splits it by the language of each file and sends each group to the plugin
   installed for that language. No marker and no source files → say so and stop;
   there is no code for the workflow to work on. Where a language-specific
   linter-driven-development plugin is installed for the detected language, hand
   over to it: its rows are knowledge, these are detection.
2. **Discover commands** (README.md, CLAUDE.md, Makefile, Taskfile.yaml, `package.json`
   scripts, the CI workflow, in that order): the test command and the lint command the
   repository already runs, plus the linter's configuration file (`.golangci.yaml`,
   `ruff.toml` or `[tool.ruff]`, `eslint.config.js`, `clippy.toml`). Report-only runs
   strip the fix flag; the fix loop adds it back. There are no fallbacks: a command the
   repository does not define is never invented and a linter it does not use is never
   brought along. No test command found → ask before continuing. No linter found → the
   lint phases are skipped and say so, the ship summary says so, and every review
   report carries a 🟠 New Practice finding ("no linter configured"); the review
   continues on the rules alone.
3. **List the behaviors** this change delivers — each becomes one Phase 2 TDD cycle.
   No plan or unclear scope → Phase 1 produces the plan; unclear intent → ask.
4. **A request that delivers no behavior is a refactor**, and this skill never
   reshapes code by hand. "Fix the design of", "make X readable", "remove the
   global", "drop the nolint": zero Phase 2 cycles. Route it as Phase 1.5 in its own
   right — the survey runs over the files the request names, the MULTIPLY gate reads
   "the request itself names the violation", and every move is applied by invoking
   @refactoring, which owns the moves, the six-step stopping criteria and the
   commit of each green step. Then Phases 3, 4 and 5 as for any slice. Editing the
   code inline from this skill skips the stopping criteria, which is how a green
   linter ends up shipping with the second global still in place.
</pre_flight>

<test_schedule>
Run the tests at these points, with the commands from pre-flight:

| Point | Tests to run |
|---|---|
| RED | the new test: it fails for the right reason |
| GREEN, and each REFACTOR move | the packages that the edit touches |
| Each PREPARE move | the full suite |
| Before Phase 3 | the full suite |
| After Phase 3, when the lint-fixer or @refactoring changed code | the full suite |
| After the fixes of a review round | the packages that the fixes touch |
| Before the commit of Phase 5 | the full suite |

A scoped command replaces "the full suite" with the tests of its scope. Do not repeat a
run when no file changed after the last green run of the same tests: that result stands.
</test_schedule>

<agent_verdicts>
The report of an agent is a claim, not an instruction. Before you act on a finding or a
verdict, open the `file:line` that it cites and check the evidence:

- **The code shows what the agent says** → act on it as the phase says. Your
  disagreement with the rule, the size of the fix or the age of the code does not
  disprove a finding.
- **The code does not show it** → do not act on it. It is not a finding: do not fix it
  and do not write it to the ledger. Write one `Disproved:` line in the ship summary:
  the finding, and what the code shows.
- **The agent objects and cites no evidence** → continue. Such an objection does not
  stop the work, and it is not a question for the user.
</agent_verdicts>

<phase_1_design>
Invoke @code-designing. It runs the architecture scan, scores candidate domain types,
records an R4 placement decision for every helper/type, with the file and its subject,
and presents a DESIGN PLAN
for user OK. **Do not start Phase 2 until the user approves the plan** — the RED
tests target this designed public API, which is how the design reaches GREEN.
</phase_1_design>

<phase_1_5_prepare>
Preparatory refactoring (Fowler: "make the change easy, then make the easy change"):
reshape what the approved plan is about to touch, BEFORE the first RED, so the
feature lands as add-only. Runs **autonomously** — the four gates below decide;
this phase never asks the user.

**Survey**: for each file/package the DESIGN PLAN touches (integration points,
functions it extends, packages receiving new code), run the rule detection greps from
the `../../rules/R*.md` Falsifying questions, scoped to those files only. Same
commands as the REFACTOR step, different premise: this code is probably lint-green
and can still be hostile to the plan.

**Four gates per finding — all mechanical, no user questions:**

1. **MULTIPLY** — would landing the plan add an instance of this violation or force a
   workaround (a new case in an already-duplicated switch, R11; new behavior on a raw
   primitive, R1; a new step in an at-limit function, R3; new code testable only by
   mutating a global, R8)? No → not preparation; leave it for Phase 4's advisory
   report.
2. **SAFE** — are the paths to reshape covered (the coverage report for the touched
   packages)? Uncovered → write characterization tests through the public API first
   (@testing); they are the move's safety net and keep their value after. When the
   missing test seam IS the finding (globals block testing), the prep move creates
   the seam — R8's Extract Clean Island exists for exactly this.
3. **BOUNDED** — effort S/M (hunter scale) → proceed. L → defer to Phase 4's report
   as `PREP-DEFERRED`, UNLESS gate 2 showed the feature cannot be tested at all
   without it — then it is not preparation but a design-plan gap: return to Phase 1.
   Write each deferred item to the ledger at once as a `prep` row (`<deferral_ledger>`).
4. **SKEPTICIZED** — any prep move that creates a type/interface/package is judged by
   the `linter-driven-development:overabstraction-skeptic` (Agent tool; spawn prompt per @pre-commit-review step 3), with
   one sharpening in the spawn prompt: the justification is the approved plan in
   hand, not an imagined future — score the extraction as if the feature already
   existed. REFUTED → apply the cheaper alternative or defer. Write each deferral here
   to the ledger at once as a `prep` row, as in gate 3. R2's construction
   mechanics — a validating constructor, internal fields, an options type and its
   `With*` functions, a named Null Object default — are not extractions and skip this
   gate: apply R2 as written.

**Apply** the survivors via @refactoring (`<preparatory_mode>`); full test suite and
lint green after every move; land the prep work as its own commit(s) before the first
RED — the Two Hats at commit granularity, and the reviewer sees reshaping and feature
separately.

**Emit a PREPARATION LOG** — a record, not a question; the loop continues:

```
PREPARATION LOG
Touch points surveyed: [files] · findings: N
Applied: [rule → move → commit] (gates: multiply ✓ safe ✓ bounded ✓ skeptic ✓/n-a)
Deferred to Phase 4: [finding — failed gate]
Feature landing shape after prep: [add-only / near-add-only / unchanged]
```

Zero findings passing the gates is the common case — say so in one line and move on.

Inverse trap: reshaping files the plan does not touch is litter-pickup wearing prep's
clothes — a different activity on a different budget; pre-building abstractions this
plan does not need is speculative generality — gate 4 exists to kill it.
</phase_1_5_prepare>

<phase_2_implement>
One TDD cycle per behavior:

**RED** — write ONE failing test for the behavior. Place it by the composition
ladder — the lowest rung that contains the behavior (@testing,
`<composition_ladder>`). Run it; confirm it fails for the right reason.

If the test *resists* — fixture surgery, mutating globals to reach the behavior,
driving three layers to observe one seam — do not force it: that friction is a prep
signal Phase 1.5's survey missed. Suspend the cycle, route the friction through the
same four PREPARE gates, apply via @refactoring (`<preparatory_mode>`), land the prep
commit, re-enter RED. Autonomous, like Phase 1.5 — no user question.

**GREEN** — minimum code to pass, in the file that the plan names for it. Explicitly
allowed to be ugly; no design polish in this step. **Never invoke @code-designing from GREEN**: the design already happened
in Phase 1 and reaches GREEN through the RED test's shape. If GREEN reveals the
design is wrong (a type doesn't fit, a hidden concept emerges): finish the cycle,
then route through REFACTOR → @refactoring → its escalation to @code-designing.
Design revision is a deliberate checkpoint, never a mid-GREEN detour.

**REFACTOR (linter-driven)** — on the code just written:
1. Package-scoped lint (fast): the discovered lint command in report mode, narrowed
   to the package or directory just written — never the whole repository here.
2. Cheap rule greps: run the detection commands from the **Falsifying questions**
   sections of the `../../rules/R*.md` files relevant to what was written.
Any hit → invoke @refactoring: its `<routing_table>` routes each failure to the
owning rule's Fix pattern. The linter says WHAT to refactor; the rules say HOW.
Fix now — these findings are mechanical and local: cheapest at this moment,
compounding if deferred.

Loop to the next behavior until all behaviors are done.
</phase_2_implement>

<phase_3_full_lint>
Delegate ONE lint run to the `linter-driven-development:lint-fixer` agent (Agent tool, isolated context — the
fix loop's token noise stays out of this conversation). Its scope is the workflow's:
the whole repository for a feature slice, where the full run catches what
package-scoped runs cannot (cross-package issues, whole-file and whole-package rules
such as file-length-limit and package-size zones); the packages a caller resolved when
the entry was a scoped command (`/ldd-quickfix` names the rung and the files).
Name the scope in the agent's spawn prompt; it lints nothing wider.

The agent returns `FIXED` (mechanical — done) and `ESCALATED` (design-level, each
with a rule route from its embedded routing table). An `ESCALATED: … → mechanical,
budget spent` line is mechanical work the agent's budget did not reach, not design:
spawn the lint-fixer again, fresh, over the packages it names — at most three times
per scope, and never after a fresh lint-fixer reports `FIXED: none` over the same
packages. What is left at that cutoff, and every `mechanical, no progress` line, is
unresolved mechanical lint with no rule route: Phase 3 stops there, and the ship
summary lists each `file:line` under `LINT STATUS: escalations pending` — never handed
to @refactoring, which has no rule for it, never to a subagent. An `ESCALATED: … →
setup` line says that no task runs the agreed lint config: Phase 3 stops there too,
and the ship summary names the line and `/ldd-setup`. Route every design
escalation back through the Phase 2 REFACTOR step — invoke @refactoring, in this
thread, with the routes; **never auto-redesign here, and never delegate the
escalations to a subagent** (`<skill_invocation>`). Package-size escalations follow
`<package_decomposition>` in @refactoring's `reference.md`
(`sed -n '/^<package_decomposition>/,/^<\/package_decomposition>/p; /^### Package decomposition/,$p'`; decomposition
lands in its own commit). Repeat Phase 3 until the agent reports `LINT STATUS: green`,
or until the respawn ceiling ends it with that list.
</phase_3_full_lint>

<phase_4_review>
**This phase runs for every slice that changed code**: also for a refactor with no new
behavior, for one file, and for code that @refactoring already committed. Green tests,
green lint and the `Stop check` block do not replace it: @refactoring checks its own
moves, and the hunters read the slice with a fresh context. Skip the review only when
the user, or the prompt that started this run, says to skip it. When a part of
the slice is already committed, commit the rest of it first (the lint fixes of Phase 3),
because a range holds only commits. Then give the review the range of the slice:
`--base <the commit before the slice>`.

Per completed vertical slice (multi-slice work reviews each slice as it completes),
invoke @pre-commit-review — it orchestrates parallel rule hunters plus the
over-abstraction skeptic; it spawns agents and reports, **never edits**. A slice
whose files are written in several languages is still one review: the review's scope
script splits the diff by the language of each file and sends each group to the
plugin installed for that language, and the report has a section per language.

NOT mid-implementation (its `<timing>` contract): GREEN-step code is supposed to
look under-designed, so reviewing it produces false positives — and the hunters'
fresh-context value only pays on finished work. The REFACTOR-step greps are the
mid-implementation net; this pass is the verification net.

Findings return categorized (Bugs / Design Debt / Readability Debt / Polish), all
advisory. Fix bugs and user-accepted findings via @refactoring — except accepted R9
(documentation-network) findings, whose fixer is @documentation — then re-invoke
@pre-commit-review in INCREMENTAL mode until the delta reports clean, for two rounds
at most (**Round limit** below). The report of
@refactoring does not end the turn, even when it holds a commit and a `Stop check`
block: after it, run the INCREMENTAL review, then Phase 5. The turn ends only with
the ship summary.

**Round limit**: a slice gets at most two INCREMENTAL rounds after its full review. One
round is one INCREMENTAL run of @pre-commit-review, whichever skill starts it. Fix the
bugs and the accepted findings of the full review and of round 1. After round 2, fix
only the bugs that it reports: for each bug, one failing test and the minimum code that
passes it (RED and GREEN of Phase 2). Do not invoke @refactoring for these bugs: its
stopping criteria also change the design, and no review reads that change. Then run
one lint-fixer pass, and run the tests after it. Do not review again. Do not route a design
escalation of that pass: list its `file:line` in the ship summary under
`LINT STATUS: escalations pending`, and never call the lint green. Each other finding
that remains is open: write it to the ledger as a `finding` row that ends in
`(open: round limit)`. In the ship summary, name each bug fix that no review read.

Defer a finding only when the user says to defer it. Write each deferral to the
ledger at once (`<deferral_ledger>`) as a `finding` row. When the prompt or the system
says that no user can answer, fix every finding up to the round limit and defer none.
In that run, fix a
finding that the skeptic REFUTED with the skeptic's cheaper alternative. An R5
proposal about the shape of new code is not such a finding: report it, and write no
decision. When the user answers it, write the decision to the architecture doc
(`../../rules/R5-vertical-slice.md`) in the same change. Never decide
yourself that no user can answer.

**Cluster routing**: report entries marked 🔗 CLUSTER (≥2 hunters converging on one
anchor) are fixed design-first, never member-by-member — partial fixes undo each
other (R1 names an enum that R11's move then replaces; R2 places validation that
R11's move relocates). Invoke @code-designing in cluster-scoped mode (it skips the
architecture scan and the user-OK gate — acceptance was inherited when the cluster's
findings were accepted; output is a mini DESIGN PLAN for the one concept the cluster
names), then @refactoring implements that plan; the member findings resolve as
consequences of one design. Singleton findings route directly to @refactoring.
</phase_4_review>

<phase_5_ship>
1. Invoke @documentation (FEATURE mode), except on `/ldd-quickfix`: doc comment + feature docs, wired into the
   documentation network (index line, edges both directions, root import), plus its
   R9 self-check over the diff and its comment-critic critique loop (the critic
   reviews every comment in the diff against R9's three-test standard;
   @documentation applies the verdicts and re-critiques once — R3 routes from the
   critic go back through @refactoring like any R3 finding).
2. Commit. When Phase 4 ran, or the user or the prompt said to skip it, and tests
   (`the repository's test command`) and lint (Phase 3) are green and the tree is dirty, commit the slice with the ship summary as the message. Call
   `ldd-ledger.sh show` one time, when you write the ship summary, also when no commit
   occurs (`<deferral_ledger>`); the commit message and the ship summary both use that
   output. A green slice left
   uncommitted "for the user" is the one state this workflow never ends in: the user
   can amend, split or revert a commit; an uncommitted tree evaporates with the
   session. Prep commits (Phase 1.5) stay separate.
3. Present the ship summary in this order: the commit hash, tests green, lint green,
   review (Phase 4: the full review and each INCREMENTAL round with its finding counts,
   or `Review: not run — <who said to skip it>`), the `Documentation:` line, except on
   `/ldd-quickfix`, the `Disproved:` lines (`<agent_verdicts>`), files changed, the BROADER CONTEXT and STATUS lines of
   @refactoring, the ledger (`<deferral_ledger>`), then — when @refactoring ran in this session — its
   `Stop check` block verbatim. The block is the end of the summary: write nothing
   after it.
   The `Documentation:` line has one of these forms:
   - `Documentation: <the doc files that @documentation wrote or changed>`
   - `Documentation: no doc change — <why no doc needs a change>`, when
     @documentation ran and changed no doc file
   - `Documentation: not run — <the reason>`, when you did not invoke @documentation

   The `Stop check` block is six labelled lines (`1 gates` … `6 commit`), not a prose account of
   them. The block is a precondition of the summary, not an ornament: no block, or
   fewer than six lines, means the refactoring did not finish — run its
   `<stopping_criteria>` now, render the block, then present. The ship summary is the
   final message of the turn. User decides only about the deferred and open advisory findings:
   fix them now or later.
</phase_5_ship>

<deferral_ledger>
The ledger is one file for each branch. It keeps deferred work when Claude Code
compacts the conversation. Write a row with one of these calls. Put the text on the
line between `<<'ROW'` and `ROW`:

```bash
bash <this skill dir>/../../scripts/ldd-ledger.sh add finding <<'ROW'
<rule and question> <file:line> — <the fix>
ROW
bash <this skill dir>/../../scripts/ldd-ledger.sh add prep <<'ROW'
<the prep move> — <the gate that failed>
ROW
bash <this skill dir>/../../scripts/ldd-ledger.sh add mutation-not-run <<'ROW'
<leaf> — <why the run did not execute>
ROW
```

Call `add` only when you defer an item or the round limit leaves it open, once for each
item. Read the exit code of
each `add`. When it is not 0, list the row by hand under
`Deferred (not in the ledger):` with the error line. Then never print `Deferred: none`
in that session.

Call `ldd-ledger.sh show` one time: when you write the ship summary (Phase 5).
Never call it to check a row or between phases: the exit code of `add` is the receipt.
Paste its output into the ship summary, before the `Stop check` block. A PR body that
you write in the same turn copies that output; it does not call `show` again. Never write that all
items are closed while the ledger has rows. When the ledger has rows, tell the user,
under the ledger output: "When each row is fixed or accepted as debt, ask: clear the
ledger." Run `ldd-ledger.sh clear` only when the user asks for it.
</deferral_ledger>

<success_criteria>
- [ ] Design plan user-approved before the first RED
- [ ] PREPARE ran its survey over the plan's touch points; every applied prep move
      passed all four gates and landed in its own commit; PREPARATION LOG emitted
- [ ] Every behavior completed a RED → GREEN → REFACTOR cycle
- [ ] Package-scoped lint + rule greps clean after each cycle
- [ ] lint-fixer reported `LINT STATUS: green`; all escalations resolved via @refactoring
- [ ] @pre-commit-review ran over the slice, or the ship summary names who said to skip
      it; its INCREMENTAL delta is clean, or each remaining finding is a ledger row: the user said to defer it, or the round limit left it open
- [ ] @documentation (FEATURE mode) done, except on `/ldd-quickfix` — docs wired into the network, R9 self-check
      clean, comment-critic critique loop applied and confirmed clean (or remainder
      reported); the green slice committed and the ship summary presented with its
      hash, the `Documentation:` line (except on `/ldd-quickfix`), the `ldd-ledger.sh show` output from one call, and the `Stop check`
      block last when @refactoring ran
</success_criteria>
