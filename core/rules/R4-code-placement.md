# R4 — Code Placement

## Principle

Code lives in a function, the function in a type or a file, and the file in a package.
Each of these is a container, and its name states its subject. Code that does not fit
the name is in the wrong place, or the name is wrong. Ask at each level, from the
inside out: **would a reader who sees only this name expect this code here?**

The subject picks the container. The placement ladder then picks the package for a
helper type. Two axes decide the rung. One is juiciness: the scorecard in
`R1-primitive-obsession.md` (cite it, never re-derive it). The other is scope: does a second package import it?
There are three rungs: {{.Unexported}} in place, a sub-package nested under the
feature, and a shared domain package when a second package imports it. Never test
privates, and never export a helper into its parent package just so a test can reach
it. The ladder places helper types: types the feature would otherwise keep
{{.Unexported}}. A private function that fits its file stays there, juicy or not: its
tests go through the parent's public API. A
type that is part of the feature package's public API stays in that package, whatever
its R1 score.
{{include "rules/R4/api-type-home.md"}}

## Why

A reader finds code by name. When a build module holds the length limit of a ticket,
a reader who changes the ticket format does not look there. The limit then gets a
second copy, and the build module changes for reasons that are not about builds. The
file where the work started is the easy place for new code, and it is often wrong.

Wrong visibility rots in both directions. Helpers exported into the parent package for
testability pollute its API — callers see symbols that exist only for tests, and the
package's real surface becomes unreadable. Juicy helper types buried as {{.Unexported}} code
either go untested or push the team into testing privates, breaking the
public-API-only discipline (`R7-test-placement.md`). And role-named dumping grounds
(`util`, `helpers`, `common`) accrete unrelated code that nobody can find, name, or
own. Placement is what lets extraction deliver its promise: isolated, literal-input
unit tests against a legitimate public API.

## Canonical example

{{include "rules/R4/canonical-example.md"}}

## Design guidance

### The subject test

Do this test before you write the code, for each function, type, constant, field and
import. Start at the innermost container and go out:

{{include "rules/R4/containers.md"}}

1. Say the subject of the code in one noun.
2. Read the name of the container, and nothing else. Would a reader expect this
   subject here?
3. Yes → go to the next level. No → use one of the three moves in the Fix pattern:
   Move to the Owner, Rename the Container, Split the Container.

A name that cannot answer the question is itself the finding: `process`, `manager`,
`of`, a name with "and" in it.

**Code with two subjects** goes to the subject whose change would change the code. A
function writes the ticket summary for a build failure. It changes when the ticket
format changes, so it is ticket code. It reads the build error; the build error does
not know about tickets.

**Limits**:

- Use the smallest container that fits: a new file before a new package. The ladder
  below decides when a helper type gets a package.
- A private helper with no subject of its own (it trims a string, or walks a list)
  stays beside its caller. A limit, a format, a route or a name that another
  subject owns is a subject, however short the helper is.
- An entry point, or an adapter named for the two sides it connects, has the
  connection as its subject. Code that connects them fits there.
- A layer or role name (`services`, `utils`) is the question of
  `R5-vertical-slice.md`. In a layered layout, ask about the file name.

### The size check

Before you add a function, a type or a constant to a file, compare the length of the
file with the file-length limit (`R5-vertical-slice.md`, question 6). A file over the
limit gets no new code, also when the new code fits its name. So does a file that the
new code takes over the limit. Stop and design the split:

1. Do the subject test. Code of another subject goes to its owner, and the long file
   does not grow.
2. The code fits the name → the subject is too large for one file. List what the file
   holds, and group it by concern. Give each group one noun.
3. The name of the file becomes the name of a package, and each group becomes a file in
   it. A long `build` file becomes the package `build` with the files `errors`, `query`
   and `flags`. A group that is itself over the limit becomes a sub-package. A file that
   already has a package of its subject gives its groups to that package.
4. Put the new code in the file of its group. Show the user the full list of files. The
   old code moves in a separate change, and only when the user agrees.

{{include "rules/R4/split-shape.md"}}

When the list has one group only, the file holds one large type or long functions. Use
@refactoring: its routing for a long file has the steps.

### The placement ladder

1. **Trivial helper** (R1 score 0–3) → {{.Unexported}}, same package, tested only
   through the parent's public API.
{{include "rules/R4/ladder-rung-2.md"}}
3. **A juicy helper type, and a second package imports it** → a top-level shared package. Extend
   the domain package that fits it, or create one.
   Granularity: a package is a domain *vocabulary* (`networking`), not a single noun
   (`kubeport`), never a role (`util`/`helpers`/`common`).

{{include "rules/R4/rung-paths.md"}}

In a repository with a layered layout, a rung-3 package goes to the shared folder
that the repository uses, unless the architecture doc records another decision
(`R5-vertical-slice.md`). A role-named folder (`utils`, `common`) is never that place;
use the rung-3 path above. When the package does not go to the rung-3 path, the plan
or the report proposes that path to the user. A rung-3 package never goes inside the
feature package.

"Juicy" is an R1 score of 4 or more — `R1-primitive-obsession.md` is the scorecard's
only home.

### The promotion signal

**The urge to unit-test a helper directly is a signal to score the helper.** Never
act on that urge by testing privates, and never by exporting the helper into the
parent. The R1 score decides the home. With a score of 0–3, the helper stays
{{.Unexported}} at rung 1, and its tests go through the parent's public API. With a
score of 4 or more, with or without the urge, the helper deserves its own package: a
real home where a test can call its exported API with literal inputs. This is for a
helper type; a private function stays at rung 1 at any score. Use rung 2 by
default, and rung 3 on the trigger the ladder gives.

### The reuse objection

"Nobody else uses it, so it can't justify a package." Wrong premise: reuse is not the
only justification for extraction — isolated testability and readability count on
their own. And the pollution worry it hides is solved by *placement*, not by inlining
the logic back: a helper in its own package pollutes nothing. Reuse decides only
between rung 2 and rung 3.

### Granularity

Name shared packages after a domain vocabulary with room for siblings: `networking`
can grow `Port`, `Ports`, addresses, CIDRs. A single-noun package (`kubeport`) is a
vocabulary of one — fold it into the vocabulary it belongs to. A role name (`util`,
`helpers`, `common`) describes no domain at all and is never acceptable. A rung-2
package nested under its feature can hold a single type.

## Fix pattern

- **Move to the Owner**: the code is wrong for the name → move it to the container
  that owns its subject. When none exists, create one named for the subject. The code
  that only the moved part uses goes with it: its constants, imports and tests. When
  the owner already has the rule, call that and delete the copy.
- **Rename the Container**: the name is wrong for the code → give the container the
  name that covers all that it holds. For a function, this is Honest Rename
  (`R3-storifying.md`).
- **Split the Container**: no honest name covers all → give each subject its own
  container. For a function, this is Extract Function (`R3-storifying.md`). For a
  package, use the names from `R5-vertical-slice.md`. A file over the length limit gets
  the same move, although its name is honest: the size check gives the steps.
- **Demote (rung 1)**: a helper exported from its parent only so tests can reach it →
  unexport it, delete the direct tests, cover it through the parent's public API.
{{include "rules/R4/promote-rung-2.md"}}
- **Promote to domain package (rung 3)**: a juicy helper type that a second package
  imports → create or extend the shared domain package; move the generic types; leave feature policy home as a thin
  storified method (see Stage 2 of `R1-primitive-obsession.md`'s canonical example).
- **Split policy from vocabulary during promotion**: feature constants and preference
  logic stay in the feature; only the domain-generic types and queries move.
- **Move Method to the Envied Type** (Fowler: Feature Envy → Move Function): a
  function that reads another type's data more than its own belongs on that type —
  move it there, then place the enriched type on the ladder as usual. If the envied
  type is foreign (another module's DTO) or a built-in container (a map of strings
  the function keeps looking things up in), wrap it first
  (`R1-primitive-obsession.md`, Name the Container) and hang the behavior on the
  wrapper.
- **A message chain is a placement signal, not a wrapper order** (Fowler: Message
  Chains). Before "fixing" `order.Customer().Address().City()` by adding a
  `CustomerCity()` forwarder, ask what the caller *does* with the endpoint (Tell,
  Don't Ask — `../maxims.md`): a decision or computation → that behavior moves onto
  the chain's owner (Move Method to the Envied Type, above), where the chain
  collapses into a one-hop walk of the type's own composition — which was never the
  problem. Only data egress at a boundary (rendering, serialization, wire mapping)
  legitimately keeps the chain, and there it lives as a one-shot mapping inside the
  adapter, not scattered through domain code.
- **A type speaks for its parts only when it has something to add** (Fowler: Middle
  Man). A method whose entire body is `return o.x.Method()` — no decision, no
  combination, no invariant — is R1's ceremony verdict applied per method: the
  indirection owns nothing, so it goes. A type whose surface is mostly such forwards
  is a worse copy of its field's API — delete the forwards and hand callers the part
  (`o.Customer()`), keeping only delegations that carry a rule (`ShippingAddress()`
  choosing gift recipient over buyer earns its place; `CustomerEmail()` does not).
  The accelerant: embedding or inheriting a domain type manufactures this smell in
  one line by promoting the entire foreign API onto the outer type — embed or inherit
  for genuine is-a, never to save typing `o.customer.`.
- Multi-rule extraction sequencing: `../skills/refactoring/reference.md`. Forward
  design of the promoted package: @code-designing.

## Falsifying questions

Answer each with evidence (`file:line`, command output) — never a bare verdict.

{{include "rules/R4/falsifying-questions.md"}}
