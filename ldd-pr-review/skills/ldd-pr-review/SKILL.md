---
name: ldd-pr-review
description: "Composed PR review — ONE round of parallel reviewers (the ldd pre-commit-review that matches each language in the diff, pr-review-toolkit agents, and the risk-triggered semantic reviewers), then fix, then ONE generic reviewer over the fixes, then push. Use when reviewing a branch, PR, or pending changes before pushing."
argument-hint: "[base-branch | PR number] (default: uncommitted changes vs HEAD)"
---

# Composed PR Review

Fixed four-phase flow. No loops. CI and other reviewers run after the push, so this
skill does not try to be the last gate.

Requires these plugins in the session:
- `pr-review-toolkit@claude-plugins-official` (the general review agents in step 4).
- The weka-ldd plugin for each language in the diff (step 2):
  `go-linter-driven-development`, `python-linter-driven-development`,
  `ts-react-linter-driven-development`, or `linter-driven-development`.

The five semantic reviewers in step 3 come with this plugin. Their agent names
carry the `ldd-pr-review:` prefix.

Before Phase 1, make sure the `pr-review-toolkit` agents are available. If they are
not, stop and tell the user to run
`/plugin install pr-review-toolkit@claude-plugins-official`. Phase 1 and Phase 3
both need them. A missing weka-ldd language plugin does not stop the review: step 2
has a fallback.

```
Phase 1  REVIEW   one round, all reviewers in parallel, whole PR diff
Phase 2  FIX      apply the Bugs (and cheap Design Debt), run the project gates
Phase 3  VERIFY   exactly one generic reviewer over the fix diff only
Phase 4  PUSH     commit and push
```

Hard rules:
- **One review round.** Never re-spawn Phase 1 agents after fixes, after a rebase,
  or because a finding "feels unresolved". Phase 3 is the only post-fix review.
- **Phase 3 is one agent.** Not the trigger table again, not the ldd skill again.
- If Phase 3 finds a real bug in a fix: fix it, run the gates, and go to Phase 4.
  Do not run Phase 3 a second time.

## 0. Prompt hygiene — applies to EVERY agent you spawn

These rules matter more than which agents you pick. A round of review once missed
four real bugs that an outside reviewer caught, and three of the four were failures
of the spawn prompt, not of the agent.

1. **Never describe what the diff does, or what you think it fixes.** Give the diff
   range, the file list, and the role. Your summary primes agreement even when you
   add "verify this" — the agent answers your framing instead of reading cold.
2. **Frame commit messages, code comments, and docs as the author's claims to
   falsify** — never as context or evidence.
3. **Require self-generated questions.** Every agent writes its own falsifying
   questions *before* it sees any hints, reports them, and ends with a
   "questions I could not answer" section.
4. **Do not supply your own question list as the agenda.** If you have specific
   worries, append them *after* demanding the agent's own list, and label them as
   possibly-irrelevant extras.
5. **Rule out "matches repo convention" as a defence.** The question is correctness
   under the contract *this diff* introduces.
6. **Say a clean report is a valid result**, so nobody pads a findings list.
7. **Quote the spec, the docstring or the doc for behavior; never the plan.** A
   plan's "order of checks" or "X wins" is the author's mechanism, and a reviewer
   handed a mechanism as the invariant verifies the mechanism. Hand it the promise
   ("a page miss keeps its answer whatever `section` says") and the plan only for
   shapes (names, fields, files, signatures). Every claim the diff's own prose
   makes about a value is a contract for the reviewer to falsify.

## 1. Determine scope — the WHOLE PR, always

- No arguments: `git diff --name-only HEAD` (staged + unstaged) plus untracked files.
- Base branch given: `git diff --name-only <base>...HEAD`.
- PR number given: `gh pr diff <n> --name-only`.

Never review only the staged slice, and never review hunk by hunk. The bugs this
skill exists to catch are **interaction bugs** — a write whose input differs on one
path, a reader that was not updated, a migration predicate that is wider than its
author's intent. None of them are visible in a single hunk.

Group changed files by language (by extension):

| Files in diff | Language bucket |
|---|---|
| `*.go` | Go |
| `*.py` | Python |
| `*.ts`, `*.tsx`, `*.js`, `*.jsx` | TypeScript/React |
| everything else: `*.md`, `*.sql`, `*.sh`, `*.yaml`, `Taskfile*`, `Dockerfile*`, `*.tf`, dashboard JSON, prompt builders | Other (never its own ldd run when a language bucket exists) |

Do **not** discard the non-code half: `SKILL.md` files, prompt builders,
output-contract files, docs SQL, and dashboard queries are programs that a database
or an agent executes.

If the scope is empty, say so and stop.

## Phase 1 — REVIEW (one round)

Run steps 2, 3 and 4 together. Spawn every Agent-tool reviewer in ONE message so
they run in parallel. The ldd skill invocations run in the main context; start them
first, then spawn the agents.

### 2. ldd rules review — one pre-commit-review per LANGUAGE bucket

Invoke one skill per Go / Python / TypeScript bucket present in the diff. The
generic skill runs **only when none of those three buckets exist** (a PR that is
only `.md`, `.sql`, `.yaml`...). Never run the generic skill next to a
language-specific one: the three plugins share the same R1–R12 rule set and the
same hunter agents, so a second run re-hunts the same rules and doubles the cost.

| Diff contains | Skill to invoke |
|---|---|
| Go | `go-linter-driven-development:pre-commit-review` |
| Python | `python-linter-driven-development:pre-commit-review` |
| TypeScript/React | `ts-react-linter-driven-development:pre-commit-review` |
| none of the above | `linter-driven-development:pre-commit-review` |

Pass the FULL scope from step 1 as args: the diff range (for example `main...HEAD`)
and the **whole changed-file list**, including the Other files. The rule set's
repo-brain rule already covers docs, and the ldd skill filters to the files it
cares about. Never let it fall back to its default staged-changes scope. Mode is
always `FULL`.

Each invocation spawns its own single-obsession rule hunters, over-abstraction
skeptic and comment critic. Let it complete. A PR with Go and Python gets two
invocations. If a bucket's plugin is not installed in this session, fall back to the
generic skill and say so in Coverage.

The Other files are still reviewed: the semantic reviewers in step 3 and the
pr-review-toolkit agents in step 4 receive the whole diff.

### 3. Risk triggers — the semantic reviewers

Check the diff against this table and spawn every agent whose trigger fires. These
are the roles whose absence let real bugs through.

| Trigger in the diff | Agent | Bug class it owns |
|---|---|---|
| A new or changed DB write, persisted mutation, or file write | `ldd-pr-review:write-dataflow-reviewer` | Write correct on the happy path only; replace-vs-merge data loss |
| A value given new meaning: presence/absence asserting a fact, a sentinel, a new enum, a validated type | `ldd-pr-review:invariant-reviewer` | A swallowed failure turning a missing record into a confidently wrong one |
| Any new or changed field, column, or API property | `ldd-pr-review:consumer-reviewer` | A reader — including a `SKILL.md` — that was never updated |
| Any row-mutating migration (`UPDATE`/`DELETE`/backfill) | `ldd-pr-review:migration-reviewer` | An over-broad predicate rewriting an unknown value into a plausible lie |
| Any non-trivial PR | `ldd-pr-review:cold-adversary` | Whatever nobody enumerated |

### 4. General review agents (pr-review-toolkit)

Spawn these, each told exactly which files and which diff range:

- `pr-review-toolkit:code-reviewer` — always.
- `pr-review-toolkit:silent-failure-hunter` — always.
- `pr-review-toolkit:pr-test-analyzer` — always.
  Scope it to **coverage gaps only**: which new branches, edge cases, and error
  paths have no test, and whether each new assertion would fail if the behavior
  it guards were reverted. Tell it test placement, test doubles, `wantErr`
  tables, and sleeps are out of scope (the ldd test-placement rule owns them).

Not spawned, on purpose:
- `comment-analyzer` — the ldd comment critic covers the same comments with a
  stricter standard (value toolbox, line budget, plain English, 5-year reader)
  and forbids "add more context" verdicts that the analyzer would produce. Two
  reviewers with opposite doctrines on one comment is noise.
- `type-design-analyzer` — the ldd primitive-obsession, self-validating-types
  and mutation-discipline hunters, plus the over-abstraction skeptic, own type
  design. Every language bucket runs an ldd review, so there is no gap.

### 5. Merge findings into ONE report

Deduplicate: a finding surfaced by several sources appears once, attributed to all
of them. Every finding needs file:line, evidence, and its source (rule ID or agent
name).

```markdown
# Review: <scope>

## Coverage
| Bucket / Trigger | Fired? | Skill or Agent | Result |

## Bugs (must fix)
- [source] finding — file:line — evidence — failure scenario

## Design Debt
## Readability Debt
## Polish Opportunities

## Unanswered questions
- <question nobody could settle> — what would settle it

## Strengths
```

**The unanswered-questions section is not filler** — it is where the next bug lives.
Never drop it.

## Phase 2 — FIX

- Fix every item under **Bugs**. Fix Design/Readability Debt only when the fix is
  local and cheap; otherwise list it in the final summary as deferred.
- Do not chase Polish Opportunities.
- Run the project's own gates (lint, tests, `task check:*` or equivalent). Cite the
  command's **real exit code**. `task check | tail -10` reports `tail`'s status, so a
  piped green tail can hide a failed gate.
- Record the fix diff range: note the commit before fixing (`git rev-parse HEAD`)
  or the Phase 1 file list, so Phase 3 reviews only what changed since.

## Phase 3 — VERIFY the fixes (one agent)

Fixes are the highest-risk code in the PR: written fast, under a "satisfy the
reviewer" frame, after the careful review already ran. A snapshot-write bug once
entered a PR exactly this way.

Spawn exactly ONE `pr-review-toolkit:code-reviewer` with:

- the fix diff only (range or file list from Phase 2),
- the Phase 1 **Bugs** list as the author's claims to falsify: for each one, did the
  fix remove the failure scenario, and did it add a new path that is wrong,
- the prompt-hygiene rules from section 0.

Outcome handling:
- Clean, or only polish: go to Phase 4.
- A real bug in a fix: fix it, re-run the gates, go to Phase 4. No second Phase 3.
- A fix that cannot be made safe without a design change: leave the original
  finding open, say so in the summary, and still go to Phase 4.

## Phase 4 — PUSH

- Commit the fixes with a plain-English message (what the product does now, not
  review history).
- Push to the branch's upstream. If the branch has no upstream, push with `-u` to
  `origin/<branch>`.
- Do not force-push. Do not open or merge the PR; CI review runs after the push.

End with a short summary: coverage table, bugs fixed, findings deferred, gates with
exit codes, and the pushed commit.
