# R11 — Conditional Dispatch (Anti-IF)

## Principle

A conditional that asks what a value *is* — a type switch, or a switch/if-chain on a
kind/status/mode discriminator — may exist **once**. The second copy of that
discriminator is a missing polymorphic type: the variants want to be implementations
of an interface (or entries in a dispatch map), chosen once at the boundary, so
downstream code *tells* the value what to do instead of asking what it is. One
well-placed, exhaustive switch is not a defect; a duplicated one always is.

A variant holds only the answers that are its own. An answer that another module owns
stays in that module, in one table from variant to answer.

## Why

Every `if (new kind) { new code }` doubles the execution paths through the function —
five conditionals means 32 paths to reason about and test. Worse, kind-switches
replicate: the same `switch msg.Channel` appears in send, validate, format, and retry
code, and adding a variant means finding and editing every copy — the one you miss is
the bug that ships. The compiler cannot help: an if-chain has no notion of
completeness, so a forgotten variant falls through silently. Dispatching once —
constructing the right implementation at the boundary (`R2-self-validating-types.md`
owns "validate once at the edge"; this rule is its behavioral twin: *decide* once at
the edge) — collapses N switches into one construction site, makes each variant a
leaf that unit-tests in isolation, and turns "add a variant" into "add a type" with
zero edits to existing code. This idea comes from the Anti-IF movement (Cirillo,
2007): the enemy is not `if`, it is the duplicated kind-conditional.

## Canonical example

{{include "rules/R11/canonical-example.md"}}

## Design guidance

- **The trigger is duplication, not existence.** Count the sites that inspect the same
  discriminator. One site — keep the switch (make it exhaustive). Two or more —
  the variants are a type family; dispatch.
- **A duplicated two-way decision that produces a value is R1's, not this rule's.**
  When the repeated conditional does not *dispatch behavior* but *picks one of a fixed
  set of literals* — `scheme := "http"; if tls { scheme = "https" }` in two functions —
  the finding is R1 Q3 and the fix is Name enum strings (`type Scheme` with its
  constants and one constructor from the flag), never a helper that returns the same
  bare string. Route it to R1 and cite that move; this rule's Interface Dispatch and
  Strategy Map are for variants that behave differently, not values that spell
  differently.
- **Decide once, at the edge.** The one legitimate inspection of the raw discriminator
  is the constructor/parser that picks the implementation
  (`R2-self-validating-types.md` for the constructor discipline). Downstream code
  holds the chosen behavior and never re-asks. The corollary: a type switch over an
  interface the same package owns is always a re-ask — the decision was made when
  the value was constructed; cases that unpack the variants' fields are behavior
  asking to live on the interface (`../examples/switch-to-polymorphism.md`).
- **Ask who owns the answer before you choose the shape.** For each answer that differs
  per variant, ask: whose change would change it? The retry delay of Slack changes when
  Slack changes, so it is a method of the variant. The ticket queue of a build failure
  changes when the ticket process changes, so the ticket module owns it. The build
  failure does not know about tickets. This is the subject test of
  `R4-code-placement.md` for one member of a type family.
- **An answer of another owner is a table in that owner's module.** Use a map from
  variant to value, or one switch with one value per case. The owner decides the
  answer for a variant that the table does not name. When each variant must have an
  answer, let the compiler, the linter or one test prove that the table is complete.
  The owner chooses the shape of the fix; it does not remove the finding. When two or
  more modules inspect the same raw string or number, that is still a duplicated
  decision: parse it once into a closed type at the boundary. After that, each module
  that owns an answer keeps one complete table over that type.
- **Dispatch requires owning the output.** An interface method can only be written
  in the package that declares the interface, and it cannot reference another
  package's {{.Unexported}} types. When the switch's output format belongs to a consumer
  (a private wire request in a client package) and the variants live in a shared API
  package, the move is unavailable — and forcing it (exporting the wire type,
  per-consumer `fill<X>Request` methods on domain types) inverts the dependency.
  There the switch is the honest boundary tax: shrink it to pure dispatch (one
  converter call per case) and stop. Worked counter-case, including the fill-style
  method shape for when the move IS available:
  `../examples/switch-to-polymorphism.md`.
- **Interface vs strategy map.** Variants with several behaviors or state → interface
  with one type per variant. Variants that differ by a single function → a map
  from kind to function — a map lookup whose missing-key case is a declared absence
  is a dispatch, not a conditional. Either way the decision has one
  owner.
- **Null object over {{.Nil}}-checks.** A scattered "if the logger is set, log" is
  the same disease with two variants. Construct a do-nothing value once; delete every
  guard. The shape follows the collaborator's type: when an interface already exists,
  a no-op implementation; when the collaborator is a concrete type, a value of that
  type doing nothing — a sink over the standard no-op writer, a clock that is the
  real clock — and **no new interface** for the sake of the no-op
  (`R6-test-only-interfaces.md`). The standard library's no-op writer is the pattern:
  a real writer that honors the contract by reporting every byte written, so a logger
  built over it needs no guard anywhere. Fits *optional* collaborators only; a required one is rejected in the constructor
  (`R2-self-validating-types.md`, "absence is a value too").
- **Flag arguments are two functions.** A boolean flag parameter — `Render(alert,
  short)` — forces every caller through a conditional the callee then unpicks. Split into `Render` and
  `RenderShort`, or make the variant a type.
- **A kept switch must be exhaustive.** When one switch over a closed enum stays
  (single site, trivial variance), name the enum (`R1-primitive-obsession.md`,
  "Name enum strings"), drop the `default`, and let the linter's exhaustiveness
  check prove completeness — the linter then does what the if-chain never could: fail the build
  when a variant is added but not handled.
- **The over-abstraction trap, dispatch edition.** An interface with one production
  implementation is R6's territory; two trivial implementations behind one switch at
  one site score LOW on R1's juiciness scorecard — keep the conditional. Conditionals
  on *state/values* (`if n > threshold`, an error check, guard clauses per
  `R3-storifying.md`) are healthy control flow, not dispatch — this rule never
  touches them.

## Fix pattern

- **Replace Duplicated Switch with Interface Dispatch**: first make sure that the
  variants own the answers (Design guidance). Then define the interface from the
  union of what all copies of the switch do (one method per switching site is a
  starting point, then collapse); one type per variant; move each `case` body into
  its variant; introduce `ParseX(raw)` as the single decision point and
  migrate call sites to method calls. When the dispatch produces an output that
  carries fields the variants don't own (shared name/TLS on a wire request), give
  the interface a fill-style method (`fillUpdate(req *T)`) instead of a constructor —
  the caller owns the shared fields, each variant fills its own
  (`../examples/switch-to-polymorphism.md`).
- **Replace If-Chain with Strategy Map**: single-behavior variance → a package-level
  map from kind to function (or a field), the missing-key case handled at the
  boundary only.
- **Move the Answer to Its Owner**: the variants declare a value or a method that only
  another module's rules decide → build one table from variant to answer in that
  module, point the readers at it, and delete the member and its import from every
  variant. Never add such a member to remove a switch in the owner's module.
- **Introduce Null Object**: absent-collaborator {{.Nil}}-checks → a do-nothing value
  substituted by the constructor when none is given; delete the guards. A no-op
  implementation when an interface already exists, otherwise a value of the concrete
  type composing the standard no-op — never a new interface with one
  real implementation (R6). Optional collaborators only; required ones are rejected
  in the constructor (R2).
- **Split Flag Argument**: boolean/enum parameter that selects behavior → two named
  functions, or a variant type chosen by the caller's constructor.
- **Keep the Single Exhaustive Switch**: one site, closed enum → named enum type (R1),
  no `default`, the linter's exhaustiveness check enforcing completeness. This is the rule's
  sanctioned form — record it as the decision, not a TODO.
- New types this creates must pass R1's juiciness scorecard, land per
  `R4-code-placement.md`, and never become test-only interfaces
  (`R6-test-only-interfaces.md`). Rejection case law — juiciness (the switch stays,
  goes exhaustive): `../examples/anti-if-dispatch.md`; dependency direction (the
  move is unavailable across the package boundary):
  `../examples/switch-to-polymorphism.md`.

## Falsifying questions

Answer each with evidence (`file:line`, command output) — never a bare verdict.

{{include "rules/R11/falsifying-questions.md"}}
