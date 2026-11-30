# Pre-Commit Review — The merged report

Step 4 reads this file whole, once, before it writes the report.

## The merged report

**Cluster pass (before categorizing):** group *every* hunter finding — kept, refuted
by the skeptic, or never sent to it — by shared anchor. An anchor is the named thing a
finding is about, never its line: a type (a finding on one of its fields and a finding
on one of its methods share the type), a function, a discriminator, or a package (two
findings on files of one package share the package, and findings that name the same
two packages together share both as one anchor). List the anchors first, then count.
An anchor converges when ≥2 findings from *different* rules land on it, or ≥2
findings answering *different* falsifying questions of one rule — exported nilable
fields, a method that re-checks them and a {{.Nil}} handed to the constructor are three
questions of R2 answered on one type, and one missing constructor, not three lines.
Two findings of the same question on one anchor are a shared-shape line below, not a
cluster. The skeptic's verdict removes a proposed type from the fix column; it never
removes the convergence, which is the evidence. Each hunter owns one rule family and
is blind to the other families, each rule inside a hunter is hunted by its own
detection commands, and each falsifying question is blind to the next, so independent
convergence on one anchor is evidence that a domain concept is missing there — the
cluster is a juiciness scorecard that filled itself in (R1's questions see the raw
primitive, R11's the duplicated switch, R2's the ownerless validation: one disease,
four jurisdictions). Render each cluster as a first-class entry above the categories:

```
🔗 CLUSTER: Alert.Channel — R1, R11, R2, R7
   Convergence: 4 findings — R1, R11, R2, R7
   Hypothesis: missing domain concept — a Channel type wants to exist
   Skeptic: CONFIRMED (score 6: switched in 3 files, +2 unrepresentable — the
   unknown-channel default at notify{{.SrcExt}}:71 goes; +2 noun — Send/Deliver)
   Routing: design-first — @code-designing (cluster-scoped), then @refactoring
   implements; do NOT fix members independently (partial fixes undo each other)
```

**Several languages:** when step 1's scope script split the scope into language
groups, the report is still one message. Its `Scope:` line lists the groups and who
reviewed each — `Scope: --base main · d (this plugin) · go (<the Go plugin>) · python
(excluded: no language block matched (.py)) · Mode: FULL`. Then one section
per group, in `groups.txt` order, headed `## <language> — <plugin>`, each carrying
its own `Hunters:`, `Skeptic:` and `Critic:` lines and its own clusters and
categories exactly as below, anchors unchanged (a `file:line` already says which
language it is in). A group whose detection pass counted no hit renders as its
heading and one line, `no hits — <n> files, no hunter spawned`; a group the scope
script excluded renders as its heading and the script's reason. Clusters never
cross a group: a Go type and a Python class are different anchors. `BROADER CONTEXT`
and the closing `Caller decides` line come once, after the last group.

Render *every* cluster the pass finds, one `🔗 CLUSTER: <anchor> — <rules>` line per converged
anchor: two findings or twenty, the largest and the smallest alike. The title names the
anchor itself — the type, field, function or package name the findings share
(`🔗 CLUSTER: ProcessHeartbeat — R3, R11, R12`, `🔗 CLUSTER: Catalog.Find — R1, R2`,
`🔗 CLUSTER: internal/common, internal/utils — R4, R5`), never a description of the problem;
the description is the Hypothesis line beneath it. The rules after the dash are the ids
of the rules that converged on the anchor, on the title line itself, never on the
lines below. When the skeptic
reviewed an extraction at that anchor, the entry carries its verdict — a CONFIRMED
type routes design-first as above; a REFUTED one keeps the cluster (the convergence
is still real) and routes to the cheaper alternative, which ships as 🟢 Polish. When no
extraction was proposed at the anchor (a function three rules converged on, say) the
entry carries no verdict and routes to @refactoring. The example shows one cluster; a
whole-repository review commonly has six or more, and the pass is not done until each
anchor that two rules converged on has its own entry. Member findings still appear
under their categories below, each as its own line tagged `[cluster: <anchor>]`: the
cluster's Evidence line is an index, and a member that appears only there — a
production sleep named in the cluster's prose and nowhere under 🔴 — is a finding the
report dropped. Each member sits under the rule whose falsifying question its evidence
answers, never under the cluster's lead rule: the sentinel `0` a config reader returns
is R2's question even when R1 owns the cluster. Clustering is *reporting*
— this skill still never edits and never invokes fix skills; the caller routes.

Category mapping:

- 🐛 **Bugs** — will fail at runtime regardless of rule ({{.Nil}} returned as a value,
  cancellation severed by a manufactured root context, R10 {{.Task}} leaks and
  unguarded concurrent writes): fix immediately.
- 🟠 **New Practice (when in Rome)** — the when-in-Rome check's findings: a
  mechanism, dependency, framework, or convention the host repo does not already
  use, introduced without discussion. Advisory like everything else, but flag it
  loudly: reviewers reject these threads hardest, and the fix (owner buy-in or a
  separate PR) is cheap before pushing and expensive after.
- 🔴 **Design Debt** — R1, R2, R4, R6, R7, R8, R10's non-crash findings (production
  sleeps, fire-and-forget ownership, mutex placement), R11 (duplicated discriminators,
  boundary leaks), R12 (leaked mutable internals, unvalidated setters), and R5
  (advisory — never blocks; the user may have valid reasons): fix before commit
  recommended.
- 🟡 **Readability Debt** — R3, R9, unclear naming, and the comment-critic's
  non-KEEP verdicts (trash or over-budget or hard-to-read comments): improves
  maintainability.
- 🟢 **Polish** — minor idiomatic improvements, the skeptic's cheaper alternatives.

**One line per finding, anchored and answered.** Every finding a hunter returned and
the skeptic did not kill, every cheaper alternative the skeptic shipped in a refuted
type's place, and every non-KEEP verdict the comment critic returned renders as its
own line in the hunter's shape, `file:line | evidence | fix | effort` (a critic line's
evidence is its verdict and reason, its fix the REWRITE text or DELETE, and its effort
S — a comment edit is always small; a `DELETE → route R3` verdict merges into the R3
finding on those lines and takes that finding's effort), as the report example below shows:

- The line opens with the `file:line` anchor the hunter cited. A finding without its
  anchor is a claim, not a finding.
- The evidence cell names the rule and the falsifying question the finding answers,
  by number and in the question's own words — `R1 Q5: host, port and tls travel
  together across three signatures` — so the reader can open the rule and check.
  When the question asks about text in the code — a block comment, a docstring, a
  suppression directive — the cell quotes that text, not its line number alone:
  `R3 Q3: three section comments name unextracted blocks — "# parse the line" (101),
  "# look up or create device" (129), "# transitions" (149)`. The quoted comment is
  the evidence and the name of the function to extract. The same for a function, a
  signature or a call the finding is about: the cell quotes it as the code writes it
  — `dial(host string, port int, tls bool)`, `dial(c.host, c.port, c.tls)` — never the
  bare name, so a reader can grep the report for the call.
- The fix cell names the move exactly as the rule's **Fix pattern** section spells it
  (`Introduce Parameter Object`, `Name the Container`, `Name enum strings`,
  `Extract Leaf Type`, `Introduce Null Object`); a paraphrase of the move belongs in the evidence, never in
  its place. The skeptic's verdict and score follow the move when one applies.
- Effort carries over from the hunter (S/M/L).

A count is never a finding. `R9 (46 findings)` or `R1 (8 findings): highlights …`
drops the anchors a reader needs to act on and is forbidden as a rendering, whatever
the scope. The unit that must never be lost is the anchor: every finding's `file:line`
appears in the report, heading its own line, or — when several findings share one
shape (thirty restating comments, say) — listed on one shared-shape line that names
every anchor and the shared evidence and fix once. Either way the anchors rendered
equal the findings returned. Length is never a reason to roll up: a whole-repository
review with a hundred and thirty findings renders a hundred and thirty anchors,
grouped under their categories and rules.

**Reconcile before emitting.** Every hunter ends with one tally per rule it was given
(`R<N>: <M> finding(s)`). The report header carries, per rule, that tally beside the
number of its anchors rendered below (own line or shared-shape line alike) —
`Hunters: R1 8/8 · R7 7/7 · R9 53/53 · R4–R6 skipped` — and the two numbers agree for
every rule before the report is emitted; a rendered count below the tally means a
finding was dropped in the merge, and the fix is to render it, never to adjust the
tally. A finding the skeptic refuted still counts as rendered when its
cheaper alternative is on the page. The receipts are reconciled the same way, against
the counts table step 1 printed: for every rule a hunter was given, each question
with a pattern or a script has a receipt carrying the table's number, and each `judgment` row a
`judgment` receipt. A receipt that reads `<judged> of <hits> hit(s) judged`, a receipt
below the table's count, or a question with no receipt is coverage the review did
not have: the header renders it beside that rule's tally — `R1 8/8 (Q1: 40 of 44
judged)` — and the Scope line reads `PARTIAL coverage`, whatever the hunter's own
`not reached:` line says. A hunter, the skeptic or the critic that returned
a `not reached:` line has it rendered verbatim in the header beside its tally — a
family hunter's beside the tallies of the rules it hunted —
`R9 12/12 (not reached: internal/store, internal/api)`, `Skeptic: 3 CONFIRMED · 1 not
reached` — and the Scope line then reads `Mode: FULL · PARTIAL coverage`. A hunter's
`R<N>: rule unreadable at <path>` line renders the same way, verbatim in that rule's
place in the header — `R4: rule unreadable at <path>` — never as `R4 skipped` and never
as a tally, and the Scope line reads `PARTIAL coverage`: a rule with hits that no hunter
read is ground the review did not cover. A header without those words asserts that
every agent covered the whole scope.
Fix routing is each rule file's **Fix pattern** section; cite it, don't restate it.
Issues noticed outside the diff scope go in a BROADER CONTEXT section, not as findings.

**The report is the message.** The report is emitted as the text of the message that
ends the review — never written to a file, never attached, never replaced by a summary
that points at a file or at "the report I sent". Length is no reason: a
whole-repository report of thirty kilobytes is the normal size and goes in the message
whole, under its categories. Besides the scope bundle the scripts write, this skill has
nothing to write to disk; a Write call during a review is the report leaving the page.

## Report example

```
📊 CODE REVIEW REPORT
Scope: user/service{{.SrcExt}}, user/auth{{.SrcExt}} (+ tests) · Mode: FULL
Hunters: R1 2/2 · R2 1/1 · R3 1/1 (findings returned/rendered) · R4–R8 skipped
         (a hunter's not-reached line, when it returned one, follows its tally here)
Skeptic: 1 extraction CONFIRMED, 1 REFUTED (score 1 → rename instead)
Critic: 14 comments reviewed — 11 KEEP · 2 REWRITE · 1 DELETE

🔴 DESIGN DEBT                       (one finding per line, never wrapped)
user/service{{.SrcExt}}:67 | R1 Q1: the session token is validated inline as a raw string, no ParseX owns it; Q2: the same emptiness predicate at user/auth{{.SrcExt}}:41 — two owners | Replace Primitive with Domain Type: SessionToken — skeptic CONFIRMED (score 5) | M
user/auth{{.SrcExt}}:34 | R2 Q1: Authenticator.HashCost is exported, so a literal builds an invalid Authenticator; Q2: Verify re-checks the range at auth{{.SrcExt}}:52 | Add validating constructor: NewAuthenticator | S

🟡 READABILITY DEBT
user/auth{{.SrcExt}}:89 | R3 Q2: Authenticate mixes the auth flow with bcrypt byte handling in one body; Q3: the block comment `{{.CommentPrefix}} compare password` names the section | Extract Function named after the comment: comparePassword | S
user/service{{.SrcExt}}:15 | critic: the {{.DocForm}} restates the name ("UserService provides user services") — toolbox-value floor, no toolbox item delivered | REWRITE → wider context: "Every user mutation flows through this service — auth, quota, and audit hooks attach here." | S

🟢 POLISH
user/auth{{.SrcExt}}:12 | ComparePasswordWithHash → PasswordMatches — skeptic's cheaper alternative to REFUTED PasswordHash wrapper (score 1: only method unwraps) | S

📝 BROADER CONTEXT
user/service{{.SrcExt}}:23 — email still a raw string (outside diff scope; same R1 pattern).

Caller decides: commit as-is · fix 🔴 first · fix all. Findings are advisory.
```
