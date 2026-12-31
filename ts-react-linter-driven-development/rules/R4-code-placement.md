# R4 — Code Placement

## Principle

Code lives in a function, the function in a type or a file, and the file in a package.
Each of these is a container, and its name states its subject. Code that does not fit
the name is in the wrong place, or the name is wrong. Ask at each level, from the
inside out: **would a reader who sees only this name expect this code here?**

The subject picks the container. The placement ladder then picks the package for a
helper type. Two axes decide the rung. One is juiciness: the scorecard in
`R1-primitive-obsession.md` (cite it, never re-derive it). The other is scope: does a second package import it?
There are three rungs: internal in place, a sub-package nested under the
feature, and a shared domain package when a second package imports it. Never test
privates, and never export a helper into its parent package just so a test can reach
it. The ladder places helper types: types the feature would otherwise keep
internal. A private function that fits its file stays there, juicy or not: its
tests go through the parent's public API. A
type that is part of the feature package's public API stays in that package, whatever
its R1 score.
A type is part of the API when the public entry takes or returns it. A function that
builds and returns an API type is that type's constructor, not a helper. It stays
beside the type in the feature package. It is public, so its tests call it directly.
A juicy constructor that nothing public on its type calls is never internal. A
internal constructor that a public factory of the same type calls is covered
through that factory, so it is not a finding. A juicy helper type that the constructor
uses follows the ladder; a private function that it calls stays where it is.

## Why

A reader finds code by name. When a build module holds the length limit of a ticket,
a reader who changes the ticket format does not look there. The limit then gets a
second copy, and the build module changes for reasons that are not about builds. The
file where the work started is the easy place for new code, and it is often wrong.

Wrong visibility rots in both directions. Helpers exported into the parent package for
testability pollute its API — callers see symbols that exist only for tests, and the
package's real surface becomes unreadable. Juicy helper types buried as internal code
either go untested or push the team into testing privates, breaking the
public-API-only discipline (`R7-test-placement.md`). And role-named dumping grounds
(`util`, `helpers`, `common`) accrete unrelated code that nobody can find, name, or
own. Placement is what lets extraction deliver its promise: isolated, literal-input
unit tests against a legitimate public API.

## Canonical example

From the Port case (`R1-primitive-obsession.md` carries the full three-stage study).
After extraction, `Port`/`Ports`/`firstNamed`/`first` say nothing about Kubernetes
or Weka: juicy (range validation, collection queries), domain-generic, and imported
by a second page → rung 3, a shared `src/networking/` module. The feature keeps a
two-line storified policy function:

```typescript
const WEKA_API_PORT = 'weka-api'

export function managementPort(ports: Ports): Port | undefined {
  return ports.firstNamed(WEKA_API_PORT) ?? ports.first()
}
```

Only the domain-generic parts were promoted: the `WEKA_API_PORT` constant is feature
policy and stays in the feature. A shared module that knows one feature's port names
is not shared vocabulary — it is leaked policy.

The rung-1 contrast — a trivial helper that stays put:

```typescript
// One caller, no domain vocabulary, no rules of its own: stays non-exported.
function parseK3sArgument(arg: string): readonly [key: string, value: string] | undefined {
  const [key, ...rest] = arg.split('=')
  return rest.length === 0 ? undefined : [key, rest.join('=')]
}
```

Its R1 score is 0–3, so it stays at rung 1, and its tests go through the public API
that calls it. An urge to test it directly does not change that (the promotion
signal, below). The rungs in TypeScript: rung 1 is a non-exported
function at module scope beside its only caller (never inside the component body,
where it is re-created every render), covered through the module's exports; rung 2
is the page folder's own module named for its vocabulary
(`pages/Cluster/managementPort.ts`, `pages/Cluster/hooks/`), imported by relative
path; rung 3 is a shared `src/<domain>/` module named for a vocabulary, reached
through the path alias, when a second page imports it. There is no `internal/`
convention — `export` is the wall, and a barrel `index.ts` that re-exports a
module's private names tears it down.
Extract Function (here, a custom hook) climbs the same ladder: beside its only
caller, then the page's `hooks/`, then `src/hooks/` only when two pages share it.

The subject test: a build module gets the summary line of a ticket.

```typescript
// build.ts: ❌ the limit and the format are about tickets
const TICKET_SUMMARY_MAX = 255

export function ticketSummary(failure: BuildFailure): string {
  return `build failed: ${failure.target}`.slice(0, TICKET_SUMMARY_MAX)
}
```

The file name says builds, so a reader does not expect the length limit of a ticket
there. The text changes when the ticket format changes, so the ticket file owns it:

```typescript
// build.ts: ✅ only builds
export interface BuildFailure { readonly target: string; readonly reason: string }

// tickets.ts: beside the limit that it already has
export function buildFailureSummary(failure: BuildFailure): string {
  return `build failed: ${failure.target}`.slice(0, SUMMARY_MAX)
}
```

## Design guidance

### The subject test

Do this test before you write the code, for each function, type, constant, field and
import. Start at the innermost container and go out:

the function or hook, the component or type, the module (a file), the feature folder,
and the package.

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

In TypeScript, the long module `build.ts` becomes the folder `build/` with `errors.ts`
and `query.ts`. The old file moves to `build/index.ts`, so callers still import `./build`.
In the same commit, change the relative imports of the moved file (`./tickets` becomes
`../tickets`), and run the type check and the tests. A long component file becomes the folder of the component, with its
parts, its hooks and its types in their own files. When the user does not agree to the
folder now, or cannot answer, make a module beside the long one, such as
`buildErrors.ts`. A later split moves this module as it is.

When the list has one group only, the file holds one large type or long functions. Use
@refactoring: its routing for a long file has the steps.

### The placement ladder

1. **Trivial helper** (R1 score 0–3) → internal, same package, tested only
   through the parent's public API.
2. **A juicy helper type, and no second package imports it** → a package nested under the feature
   package, or a module inside the feature package. Its names are public there, and
   the feature's public surface does not expose them. The feature needs no minimum
   size for it. See `R5-vertical-slice.md`.
   The constructor of an API type is not a helper and does not move.
3. **A juicy helper type, and a second package imports it** → a top-level shared package. Extend
   the domain package that fits it, or create one.
   Granularity: a package is a domain *vocabulary* (`networking`), not a single noun
   (`kubeport`), never a role (`util`/`helpers`/`common`).

The rung paths in TypeScript: rung 2 is a module in the page folder, with exported
names that the folder's `index.ts` does not re-export (`pages/Cluster/managementPort.ts`). Rung 3 is a shared `src/<domain>/` module.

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
internal at rung 1, and its tests go through the parent's public API. With a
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
- **Promote to feature sub-package (rung 2)**: a juicy helper type that no second package
  imports, with or without a test above it → move it into a rung-2 package or
  module, export it there, test its public API directly.
- **Split the pure leaf out of an I/O package**: a juicy pure private type sits in
  a package that does I/O (network, files, environment variables). Only tests through
  that I/O reach it. Move it to a rung-2 package or module and export it there. Give
  it leaf unit tests (rung 0 of `R7-test-placement.md`) with 100% coverage and a
  mutation run. Move only that type and the code it calls. A private function that
  only the I/O code calls is not part of the leaf: it stays private in the parent.
  The I/O code stays in the parent and calls the leaf. This applies also
  when the leaf is internal.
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

1. **Is a symbol exported only so tests can reach it?**
   Detect: judgment
   Detection: for each newly `export`ed function, hook or type
   (`grep -rn "export " <file>` lists the candidates),
   `grep -rln "import .*\b<Symbol>\b.* from '" --include='*.ts' --include='*.tsx' --exclude-dir=node_modules . | grep -v '\.test\.'`
   — count non-test importers outside its defining module.
   Violation: zero production importers while `*.test.ts`/`*.test.tsx` files import
   it — it was exported for tests; demote (rung 1) or promote (rung 2/3).
   `export function parseRetention` whose only importer is `parseRetention.test.ts`
   is the shape.
   A function that builds and returns an API type is that type's constructor, not a
   helper. Do not report it.

2. **Are module-private helpers tested directly?**
   Detect-grep: `__test|for test|@internal|^export \{|vi\.spyOn\(` files=all
   Detection: a non-exported name cannot be imported, so the reach leaves a trace:
   a re-export or a `__testing` bag added at the bottom of the module, a barrel
   `index.ts` that re-exports what the module kept private, and a `vi.spyOn` in a
   test on a module's internals through its namespace import — read what each
   `export {` block and each spy names.
   Violation: any direct test of a private helper. The urge is a signal to score
   the helper on R1's scorecard. A score of 0–3 keeps it private: delete the direct
   test and cover the helper through the parent's public API (rung 1). A
   score of 4 or more gives a helper type its own module (rung 2 or 3). A private function stays
   private at any score: delete the direct test and cover it through the parent's public API. The re-export is
   a convention the test runs through, and that is why the question is asked.

3. **Does a new shared module have a role name?**
   Detect-path: `(^|/)(util[^/]*|helpers|helper|common|shared|misc|lib)/|(^|/)(utils|helpers|common|constants)\.tsx?$`
   Detection: any scope path under a role-named directory, or a module of that
   name; a barrel `hooks/index.ts` that collects every hook is the same dumping
   ground with an `index` and is read by hand.
   Violation: any hit — `utils/strings.ts`, `utils/time.ts` and `common/constants.ts`
   are the TypeScript spelling of the role-named package; modules are named for a
   domain vocabulary, never a role.

4. **Is a new shared module a single noun rather than a vocabulary?**
   Detect: judgment
   Detection: `grep -cE '^export (interface|type|class|function|const) ' src/<name>/*.ts`
   and ask whether plausible domain siblings exist under the name.
   Violation: a module named after its one type (`src/kubeport/`) with no room for
   siblings — fold into a vocabulary module (`src/networking/`) or keep at rung 1/2.
   A rung-2 module nested under its feature is not judged by this question.

5. **Did feature policy leak into a shared module?**
   Detect: judgment
   Detection: grep the shared module for feature-owned literals and constants, e.g.
   `grep -rn "'weka-" <shared module>/`; a feature literal in a shared constants
   module (`common/constants.ts` holding `SNAPSHOTS_PAGE_SIZE`) is the same leak.
   Violation: any feature-specific literal or preference decision inside a
   domain-generic module — policy stays in the feature (Stage 2 of
   `R1-primitive-obsession.md`).

6. **Does a changed function envy another type's data?**
   Detect: judgment
   Detection: for each changed function or component, count property accesses per
   value: `grep -oE '\b<param>\.[a-zA-Z_]+' <function body> | sort | uniq -c` for its
   most-touched parameter or prop versus the same count for its own data (its
   state, its module's types). A parameter that is a `Record`, an array or a `Map`
   is accessed by `[`, `.get(`, `in`, `.length` and `for … of` rather than by
   property; count those the same way. A component reaching into another page's
   data shape — `pages/Alerts/AlertRow.tsx` walking
   `device.network.interfaces[0].addresses` from the Devices page's type — is the
   React form.
   Violation: accesses on one foreign value outnumber accesses on the function's
   own data and the foreign type is yours to extend — Move Method to the Envied
   Type (a function beside that type, or a selector on its hook), then re-place via
   the ladder. A component that merely *reads* a DTO once to render it at the
   boundary is not envy.

7. **Does added code fit its function, type, file and package name?**
   Detect: judgment
   Detection: list each function, hook, component, type, constant and import that the diff
   adds. In a whole-repository review, list the names that each file declares. For
   each one, say its subject in one noun, then read the names of its function,
   component, module and feature folder. Ask at each level: would a reader who sees only this name
   expect this code here? Strong leads: a name that
   contains the noun of another module (`TICKET_SUMMARY_MAX` in `build.ts`), a
   constant that copies a limit of another module, a prop or field that only another
   module's output reads, an import that only the added code uses.
   Violation: "no" at one level, and you can name the better place or the better name.
   Give the container's name, the code that does not fit, and that better place or
   name: the fix is Move to the Owner, Rename the Container or Split the Container.
   With no better place or name there is no finding. Report code of one subject in one
   file once, with all its lines. A private helper with no subject of its own is not a
   finding, and code that connects two sides in an entry point or in an adapter named
   for them is not one. A layer or role name is Q3's finding or R5 Q1's.
