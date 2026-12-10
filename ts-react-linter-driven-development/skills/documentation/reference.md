# Documentation Reference

Menus, templates, checklists, and worked examples for the @documentation skill.
Normative policy — the documentation ladder, network invariants, comment policy, edge
policy, index policy, root wiring, doc-root discovery — lives ONCE in
`../../rules/R9-repo-brain.md`; nothing here overrides it.

## Contents

- [Comment Value Toolbox](#comment-value-toolbox) — the growable catalog of ways a comment delivers value
- [JSDoc Menus](#jsdoc-menus) — module, component, hook, type, function menus; `@example` blocks
- [Frontmatter Templates (OKF Bundle)](#frontmatter-templates-okf-bundle) — content doc, root index
- [Feature Doc Template](#feature-doc-template) — frontmatter, symbol-cited key players
- [The Index and Root Wiring](#the-index-and-root-wiring) — index.md, map of maps, CLAUDE.md import, AGENTS.md routing block
- [Conventions Doc (Self-Hosting)](#conventions-doc-self-hosting) — the `conventions.md` template bootstrap installs
- [Doc Roots and Monorepos](#doc-roots-and-monorepos)
- [Bootstrap Classification](#bootstrap-classification) — feature / architecture / guide / stale; frontmatter migration; rung-2 gap criterion; upward-edge anchor heuristic
- [Checklists](#checklists) — feature docs, code comments, quality gates
- [Guidelines](#guidelines) — bug-fix documentation, managing documentation size
- [Examples](#examples) — good vs bad worked examples

> The former "Documentation Layers" section (layer tables, decision tree, overlap
> rules, cross-reference conventions) now lives normatively in
> `../../rules/R9-repo-brain.md` — see its Design guidance (rung table, placement
> rule, edge conventions).

---

## Comment Value Toolbox

The catalog behind R9's toolbox-value test. The normative list of kinds lives in
R9's comment policy; **this catalog is the growable half** — when a new kind of
valuable comment proves itself, add it here with a worked example. Two consumers:
the writer picks from this toolbox when composing a comment (step 3), and the
`comment-critic` cites the specific toolbox item a rewrite should deliver ("swap
narrated implementation for the boundary contract this parsing constructor
needs").

Each entry: when it earns its place, and what it looks like.

### WHY, not WHAT

Rationale, incident, or constraint the code cannot carry. The default value — when
in doubt, this is the one to reach for.

```go
// ❌ ParseAddress parses an address string.            (restates the name)
// ✅ ParseAddress rejects ports below 1024: the collector runs unprivileged.
```

### Wider context

Where this sits architecturally; what depends on it. Earns its place on crossroads
symbols — the reader landing here from a grep needs to know what they're standing
on.

```go
// ❌ Queue is a queue used by the system.               (generic filler)
// ✅ Every exporter ships through this queue — backpressure starts here.
```

### Important use cases / flows

When to reach for this symbol instead of its neighbors. Earns its place when the
choice is not obvious from the names alone.

```go
// ✅ Use Snapshot for reads during a rebalance; direct reads block until it ends.
```

### Boundary contract

Dos/don'ts, valid inputs, error behavior. Earns its place on parsing constructors
and any API whose caller needs the contract before the first call.

```go
// ✅ Accepts "3x100ms"-style specs. Zero attempts and negative delays are rejected.
```

### Guarantees

Thread safety, undefined handling, invariants — promises the signature cannot express.

```go
// ✅ Safe for concurrent use; callbacks run outside the lock.
```

### Network edge

The `See docs/<feature>.md` line wiring a critical point into the repo brain.
Near-constant: keep it whenever a feature doc exists (R9 edge policy). Free under
the budget.

```go
// ✅ See docs/retry-policy.md for the incident and the cap math.
```

### What never earns a line: provenance and decoder-ring references

The anti-toolbox. PR numbers, review items, "the previous behavior" narration,
"matching what <old system> did" — change history, not behavior. The 5-year
reader test (R9's floor): a reader five years out cares how the product behaves
NOW, never which PR or review round produced it. Rewrite history as
present-tense rationale; keep an incident/ticket reference only when it IS the
rationale for a constraint.

```go
// ❌ ...must be rejected, matching the legacy backend ("more than one TLS
//    option passed"), REST v2 (which forwarded the conflict), and the CLI's
//    own client-side mutual exclusion. Silently resolving by precedence —
//    the previous behavior — picks a TLS mode the caller didn't ask for
//    (PR #481 review item 5a).

// ✅ Passing more than one TLS option is rejected (422): silently picking
//    one of them could apply a TLS mode the caller did not ask for.
```

**Decoder-ring references** are the same failure in a different costume:
plan/decision/test-plan IDs ("T-04-02", "D-07"), requirement tags
("REQ-SVC-01"), spec section refs ("spec §4"). They fail even when the token
resolves inside a repo doc — a reader without the decoder ring gets nothing.
The fact goes in the comment as plain prose; the doc gets ONE trailing
See-edge; the ID stays in the doc.

```typescript
// ❌
/**
 * The flat REST response shape for a user account (spec §4).
 *
 * It deliberately has NO field for the password hash — the response
 * omission is structural (T-04-02), not a default-value coincidence ...
 * additive to the {uid} addressing scheme (D-06/D-07).
 */
export interface UserResponse {
  readonly uid: string
}

// ✅
/**
 * The flat REST response shape for a user account.
 *
 * It has no field for the password hash or the API token, so a response
 * can never leak them.
 * See docs/accounts-api.md.
 */
export interface UserResponse {
  readonly uid: string
}
```

### What never earns a line: restated repo idiom

A comment justifying a convention the repo already applies everywhere: a
pointer field meaning "omitted vs explicit zero", the standard error-wrapping
style, the usual table-driven test shape. Each use site inherits the
convention silently; the explanation lives once at rung 2 (coding standards).
If every site carried it, the real content would drown — and the one genuine
WHY nearby would read as more boilerplate.

```go
// ❌ // Enabled is a pointer so an omitted field is distinguishable from an
//    // explicit false.
//    Enabled *bool `json:"enabled,omitempty"`

// ✅ Enabled *bool `json:"enabled,omitempty"`
```

Test before crediting a WHY: grep the repo for the same pattern. If it appears
across packages with no comment, this comment restates an idiom — cut it.

### What never earns a line: review-defense narration

The writer arguing with an imagined reviewer: defending a design choice nobody
at the code line asked about, or promising the code is safe instead of letting
the code show it. These lines are written for the PR review round; five years
later they read as noise. A design choice that genuinely needs defending is
defended in the feature doc.

```go
// ❌ Named as a single constant — not a table: a third wire format would
//    earn its own narrow check, not a generalized alias registry.
// ❌ Bounds-checked: it never indexes an empty slice.

// ✅ (nothing — the code shows the bounds check; the design defense moves
//    to the feature doc if it is worth keeping at all)
```

### The visibility default: private symbols get no comment

Not an anti-entry — the existence rule the whole toolbox sits under (normative
in R9). The toolbox and tier menus price comments on **exported** API. An
internal symbol defaults to **zero** comment lines; its name is the
documentation. The special case is one line carrying a very high-value toolbox
item: an ordering constraint, an external library quirk, the WHY of a magic
number, the package's one real policy. Case file with nine worked verdicts:
`../../examples/private-comment-noise.md`.

```go
// ❌ trimUTF8BOM strips a leading UTF-8 BOM from data, returning data
//    unchanged when no BOM is present. Used both to classify a reply's
//    byte verdict (detectReplyCodec) and, for a JSON verdict, to decode
//    it (Client.ParseResponse)...
func trimUTF8BOM(data []byte) []byte { return bytes.TrimPrefix(data, utf8BOM) }

// ✅ (nothing — the name says it)

// ✅ special case, one high-value line:
// A BOM's lead byte (0xEF) is above the floor, so strip it before the leading-byte check.
var utf8BOM = []byte{0xEF, 0xBB, 0xBF}
```

---

## JSDoc Menus

**These are MENUS, not forms** (normative: R9's tiered comment-budget policy —
**1–5 prose lines** scaled to the symbol's role; blank ` *` lines, the See-edge,
`@param`/`@returns`/`@throws` tags that add what the signature cannot, and short
`@example` blocks of 2–4 lines are free). The menus price **exported** API only —
non-exported symbols default to no JSDoc at all (R9's visibility default; special
case: one very-high-value line), and carry no `jsdoc/require-jsdoc` obligation. The
WHY is the default content; the type system carries the WHAT, so a line that
restates a type (`/** The cluster id */` on `clusterId: string`, a `@param id - the
id`, a `@type` tag) is never ordered. The tier caps how much of a menu any one
symbol can order:

- **Helper** (small function, plain constructor, obvious accessor, a presentational
  component whose props say it all) → 0–1 line, or nothing; a tiny `@example` only
  if it clarifies.
- **Contract** (`parseX` factory, self-validating type, a query hook, ordinary
  exported API) → 2–3 lines; a dos/don'ts `@example` is free and often earns its
  place.
- **Crossroads** (route component, page front door, provider, orchestrating hook,
  state machine) → up to 5 lines: WHY, architectural context, use cases.

Overflow never stays inline — it moves to the feature doc; the
`See docs/<feature>.md` edge (kept whenever the doc exists) carries the pointer. A
crossroads that deserves more than 5 lines inline gets an expand recommendation in
the FEATURE report instead of extra lines — a human decides (R9's escape hatch).

What fills the chosen menu lines comes from the [Comment Value Toolbox](#comment-value-toolbox)
above — every prose line must deliver one of its values, in plain English (R9's
three-test standard).

**The summary line is the contract, not a restatement.** The first line of the
block — one sentence, ending in a period — states what the symbol promises
(`/** A named, validated service port; it cannot exist out of range. */`). It is
exempt from the critic's restatement verdict when it does that, and a finding when
it repeats the name (`/** Gets the user. */` on `getUser`). The body, after one
blank ` *` line, is where the WHY budget applies. `@param` and `@returns` appear
only when they add what the signature cannot — units, ownership, what a valid value
is — never to restate a type. Where the repository's `jsdoc/require-jsdoc` requires
a block, a WHAT-comment is rewritten, never deleted; on a non-exported name it is
deleted.

### Module JSDoc Menu

Pick only the lines this module or package needs — one block at the top of the file,
before the first import:

```typescript
/**
 * [High-level purpose of the module, one line].          <- always (one line)
 *
 * [1-2 sentences: what problem this solves]              <- usually
 *
 * Main data flow:                                        <- only if non-obvious
 *   Response -> parse -> Domain type -> Component
 *
 * Core types:                                            <- multi-type modules only
 *   - Type1: [key responsibility]
 *
 * Design decisions:                                      <- only where rationale exists
 *   - [Key decision and why]
 *
 * See docs/[feature].md for architecture and usage.      <- whenever the doc exists
 */
```

**The `index.ts` hatch (R9):** when a package (a page or feature folder) genuinely
earns more than the standard budget — flow sketch, core-types list, and design
decisions all pulling their weight — the package doc lives at the top of its
`index.ts`, the public surface, bounded at ~20–30 lines, and the modules inside keep
to the standard tier budget.

### Component JSDoc Menu

The props type carries the WHAT; a prop gets a line only for what its type cannot say:

```tsx
interface SnapshotsTableProps {
  /** Newest first; the table does not sort. */            // <- ordering the type cannot say
  readonly snapshots: readonly Snapshot[]
  /** Milliseconds; 0 disables polling. */                 // <- units
  readonly pollInterval: number
  /** The page owns navigation; the table only reports. */ // <- ownership: who acts on it
  readonly onOpen: (id: SnapshotId) => void
  readonly clusterId: ClusterId                            // <- nothing: name and type say it
}

/**
 * [One-line domain meaning: what it renders, for whom].  <- always
 *
 * [WHY it has this shape: the state it does not own,     <- the default content
 *  the constraint behind a prop, the page that owns it]
 *
 * See docs/[feature].md for the full picture.            <- whenever the doc exists
 */
export function SnapshotsTable(props: Readonly<SnapshotsTableProps>) {
  // ...
}
```

### Hook JSDoc Menu

The return type is the WHAT; the block is the contract behind it:

```typescript
/**
 * [What the hook owns, one line].                        <- always
 *
 * [The contract of its return shape: what `data` is      <- the default content
 *  before the first fetch, when it refetches, what
 *  invalidates it]
 *
 * @throws {Error} outside `<ClusterProvider>`            <- context hooks: the failure contract
 *
 * See docs/[feature].md#section for the detailed flow.  <- whenever the doc exists
 */
export function useSnapshots(clusterId: ClusterId) {
  // ...
}
```

### Type JSDoc Menu

Pick per symbol kind (hints above):

```typescript
/**
 * [One-line domain meaning].                             <- always
 *
 * [WHY it exists: rationale, incident, constraint —      <- the default content
 *  context the code cannot carry]
 *
 * Invariant:                                             <- self-validating types:
 *   [what every value satisfies; only `parsePolicy`         what holds, and who builds it
 *    builds one]
 *
 * Use cases / flow:                                      <- logic-heavy types only
 *   [when to reach for it, or a short flow sketch]
 *
 * @example                                               <- parse functions:
 * parsePolicy('3x100ms').maxAttempts // => 3                 dos/don'ts inputs
 * parsePolicy('0x100ms') // throws PolicyError: zero attempts
 *
 * See docs/[feature].md for the full picture.            <- whenever the doc exists
 */
export interface Policy {
  readonly maxAttempts: number
  readonly baseDelayMs: number
}
```

### Function JSDoc Menu

Only for non-obvious behavior; a small function or plain constructor gets one line,
or nothing:

```typescript
/**
 * [Does what] for [purpose].                             <- always, if documented at all
 *
 * [Non-obvious behavior, performance characteristics]    <- only when non-obvious
 *
 * @param raw - [what a valid value is, not its type]     <- when a parameter needs more
 *                                                           than its name and type
 * @throws {ApiError} [when]                              <- the failure contract,
 *                                                           when callers must handle it
 * See docs/[feature].md#section for the detailed flow.  <- whenever the doc exists
 */
export function parseSnapshot(raw: unknown): Snapshot {
  if (!isSnapshotResponse(raw)) throw new ApiError('snapshot: unexpected shape')
  return { id: parseSnapshotId(raw.id), takenAt: new Date(raw.taken_at) }
}
```

### Runnable Example Template

```typescript
/**
 * A validated user id.
 *
 * @example
 * parseUserId('usr_123') // => 'usr_123'
 * parseUserId('') // throws RangeError: empty user id
 */
export type UserId = string & { readonly __brand: 'UserId' }

export function parseUserId(raw: string): UserId {
  assertUserId(raw)
  return raw
}

function assertUserId(raw: string): asserts raw is UserId {
  if (raw === '') throw new RangeError('empty user id')
}
```

Nothing runs an `@example`; the colocated `userId.test.ts` makes the same two calls
(`expect(parseUserId('usr_123')).toBe('usr_123')`,
`expect(() => parseUserId('')).toThrow(RangeError)`) and keeps it honest. Examples
show happy-path usage plus the one rejection that defines the contract. Keep simple —
complex scenarios belong in feature docs.

---

## Frontmatter Templates (OKF Bundle)

Content docs start with YAML frontmatter (R9's bundle policy — the one non-menu
part of any template: the required keys are not optional). A doc's index line IS
its `description`, so write the description as the index line you want.

**Content doc** (feature / architecture / guide):

```yaml
---
type: feature
description: why retries use capped full jitter; `Policy` API
# optional:
# title: Retry policy               # the H1 is the title; this key never replaces it
# generated: 2026-08-20T00:00:00Z   # OKF provenance: last substantive update
# tags: [resilience, retry]
# status: stable                    # draft | stable | deprecated
# stale_after: 2027-01-01           # past this date the index line gets the ⚠️ flag
---
```

**Indexes carry no frontmatter** (OKF keeps reserved `index.md` bare). The one
exception is the root index (`<docroot>/index.md`), which carries the bundle
version — and nothing else:

```yaml
---
okf_version: "0.2"
---
```

---

## Feature Doc Template

The sections are a menu too: a small feature may need only Problem & Solution and
Entry Points. The frontmatter block is the exception — its required keys always
ship (Frontmatter Templates above). All code citations follow R9's edge policy: exported symbols
first — the shortest token that greps uniquely, package-qualified only on ambiguity;
package or directory paths when a location is genuinely needed (directories for
symbol-less artifacts like examples/, paired with the symbols they demonstrate);
file paths and line numbers never.

```markdown
---
type: feature
description: [the index line — one line, what and why; key symbols]
---
# [Feature Name]

## Problem & Solution
**Problem**: [What user/system problem does this solve?]

**Solution**: [High-level approach taken]

## Entry Points
Where execution begins — the front door to this feature, cited by symbol:
- `POST /api/users` → `UserHandler.Create` — creates new user
- `UserCreatedEvent` → `NotificationListener.OnUserCreated` — triggers welcome email
- `cli user create` → `CreateUserCommand.Run` — CLI entry point

## Key Players
The main actors that make this feature work (entry points + key players only — the
doc maps the front doors, per R9's edge policy):

| Symbol | Role | Package |
|--------|------|---------|
| `UserService` | Orchestrates user operations | `user/` |
| `UserRepository` | Persists user data | `user/` |
| `UserID` | Self-validating identifier | `user/` |

## Architecture

### Design Decisions
- **Why [decision]**: [Rationale — connects to coding principles]
- **Why [pattern]**: [Rationale]

### Data Flow
[Step-by-step description]
Input → Validation → Processing → Storage → Output

### Integration Points
- **Consumed by**: [What uses this feature]
- **Depends on**: [What this feature uses]

## Usage

### Basic Usage
[Common case with real, runnable code]

### Advanced Scenarios
[Edge cases — only if they exist]

## Testing Strategy
- **Unit tests**: [What's covered, approach — cite the test package or its suite
  entry point, never individual test functions (R9 edge policy)]
- **Integration tests**: [What's covered, approach]

## Future Considerations
- [Known limitations, potential extensions]
```

Lateral doc→doc links go inline, in the sentence that explains the relationship
(R9 edge policy). There is no `## Related` section — a relationship that cannot
find a sentence in the body is not worth an edge.

---

## The Index and Root Wiring

### index.md Template

A short reference guide: grouped by topic, ONE line per doc (size and style are
normative in R9's index policy). Each line IS the linked doc's `description` —
copied verbatim, and the conformance gate fails when the copy drifts; the ⚠️ flag
rides in from the doc's lifecycle keys or a stale classification (R9's
drift-check rule):

```markdown
---
okf_version: "0.2"
---
# Repo Map

- [conventions.md](conventions.md) — how to maintain this doc root (read before editing docs)

**Resilience**
- [retry-policy.md](retry-policy.md) — why retries use capped full jitter; `Policy` API

**Users**
- [user-management.md](user-management.md) — user lifecycle; `UserService`, `UserID`
- [notifications.md](notifications.md) — welcome and alert delivery; `Notifier`
```

### Map of Maps (past ~300 lines)

The split is directory-shaped: each topic becomes a subdirectory with its own
bare `index.md`, and the root index shrinks to one short authored line per
sub-index (a bare sub-index has no `description` to copy — R9). The split moves
files — it lands in the same commit as the rewrite of the code-side
`See docs/...` paths:

```markdown
- [Resilience](resilience/index.md) — retries, circuit breaking, timeouts
- [Users](users/index.md) — identity, sessions, notifications
```

Each sub-index follows the one-line-per-doc form above, with no frontmatter
(`okf_version` is the root's alone).

### CLAUDE.md Wiring Snippet

CLAUDE.md never restates the routing prose — it embeds AGENTS.md (the single
authored routing block, below) and imports the map:

```markdown
## Documentation
@AGENTS.md
@docs/index.md
```

The `@` imports put the routing block and the map in context at session start.

### AGENTS.md Routing Block

The routing block is authored once, here — for every tool that reads AGENTS.md,
with CLAUDE.md embedding this file rather than duplicating it. At the repo root
and, in a monorepo, nested per sub-project (agents use the closest file, so each
sub-project's block names its own doc root):

```markdown
## Documentation
Docs live in docs/ — start at docs/index.md, the map of all repo docs.
Before adding or editing anything under docs/, read docs/conventions.md
(frontmatter, link rules, what never to do).
When you change exported API behavior, update the doc that cites it and its
index line. Check your work: bash scripts/check-repo-brain.sh
```

---

## Conventions Doc (Self-Hosting)

`<docroot>/conventions.md` is the network's own maintenance manual, written for a
contributor without this plugin — the ONE content file bootstrap generates (network
infrastructure, not a content doc). Listed FIRST in the index. Template:

```markdown
---
type: guide
description: how to maintain this doc root (read before editing docs)
---
# Doc Conventions

This directory is the repo's documentation network — an OKF bundle. Markdown files
with YAML frontmatter; `index.md` is the map; links form the graph. Rules:

## Frontmatter
Every content doc here starts with frontmatter (copy-paste, fill in):

    ---
    type: feature            # feature | architecture | guide
    description: <one line — this IS the doc's line in index.md>
    ---

The `description` value is one line: plain, or in single or double quotes. The
conformance gate does not read a block scalar (`|` or `>`).

Optional on content docs: `title`, `generated` (ISO 8601, last substantive
update), `tags`, `status: draft|stable|deprecated`, `stale_after: <date>`.
Index files carry NO frontmatter — except the root `index.md`, which carries
only `okf_version`.

## Links
- The index line for a doc IS its `description` — the description is the single
  source: update it in the doc's frontmatter, copy it to `index.md`, and the
  conformance gate fails when the two drift.
- Cite code by exported symbol (`<Type>` or `<Type>.<Method>`), never by file
  path or line number. Backticks are a promise: a backticked symbol must grep in
  this repo (mark future ones *(planned)* and write them without backticks).
  An UPPER_SNAKE constant is a symbol too; an initialism with no underscore,
  such as API, is not.
- Link related docs inline, in the sentence that explains the relationship.
  Links are one-way: never add a link back to `index.md` or a parent.
  Use inline links only — `[name](path.md)`; reference-style links are not
  checked by the conformance gate. There is no `## Related` section.

## Never
- No `log.md`, no changelog sections — docs describe current behavior, not history.
- No `related:` key in frontmatter — links live in the body.
- No frontmatter on index files (the root's `okf_version` is the one exception).
- No file paths or line numbers as code references.

## Check your work
Run `bash scripts/check-repo-brain.sh` from the repo root — it verifies the rules
above mechanically and points at this file when something breaks.
`--fix` rewrites drifted index lines from each doc's `description`.
Code↔docs checks cover TypeScript files; docs about other languages get the structure
checks (reachability, frontmatter, index drift) but no symbol verification.
```

---

## Doc Roots and Monorepos

- Discovery order is normative in R9: `.ai/` → `.ainav/` → `docs/` (create `docs/` if
  none exists).
- `.ai/` and `.ainav/` are AI-navigation conventions — when a repo already uses one,
  it IS the doc root; do not create a parallel `docs/`.
- Monorepo: each sub-project (own `package.json` or equivalent boundary) gets its own doc
  root + `index.md`; the repo-root index links the sub-indexes (map-of-maps form
  above).
- Nesting inside a doc root is allowed as long as the index (or a sub-index) covers
  every file — R9's reachability invariant.

---

## Bootstrap Classification

Classify each inventoried doc; the class decides its index line, grouping, and
frontmatter `type` (stale is a lifecycle, not a type — it keeps the class it would
otherwise have, expressed via `status`/`stale_after` plus the flagged line):

| Class | Signals | Index treatment | Frontmatter `type` |
|-------|---------|-----------------|--------------------|
| **feature** | describes one capability's behavior; cites its symbols | group under its topic | `feature` |
| **architecture** | cross-feature structure, system-wide patterns | its own "Architecture" group | `architecture` |
| **guide** | setup, how-to, onboarding, runbooks | "Guides" group | `guide` |
| **stale** | cites symbols/packages that no longer resolve; describes removed behavior | index with a FLAGGED line (below); the flag is the advisory finding | its underlying class |

**Stale never means unindexed** — R9's Q1 reachability invariant always wins. A stale
doc gets a flagged index line naming the unresolved symbol:

```markdown
- [auth.md](auth.md) — ⚠️ stale: cites unresolved `TokenVerifier`
```

The flag names the unresolved symbol; it cannot tell an aspirational doc (written
ahead of the code) from a doc for deleted code — choosing refresh (FEATURE mode) /
remove / keep-as-roadmap is the user's call, made from the advisory report.
Bootstrap never decides.

When unsure between feature and architecture: one capability → feature; the seams
between capabilities → architecture.

### Frontmatter Migration (Brownfield)

An existing network without frontmatter — wired by hand, or by a plugin version
before the OKF layer — is just another brownfield state. **Verify-or-add, never
duplicate**: a doc that already has conformant frontmatter is left alone; a doc
without gets the required keys, with `description` written as its index line
(add optional `generated` from the doc's last substantive git touch when
evident). An index
carrying frontmatter (written by hand, or by an older plugin version) gets it
stripped — the root keeps only `okf_version`. A `type` the
classification table cannot settle goes to the advisory report
(`type?: <doc> — class not inferable`) — never guessed silently. Same for
`conventions.md` and the check script: create or verify, and report a diverged
script rather than overwriting it.

### Rung-2 Gap Criterion (BOOTSTRAP)

FEATURE mode anchors R9 Q5 on the diff; bootstrap has no diff. Report a rung-2 gap
on exactly two greppable signals — nothing fuzzier:

- **(a) Dangling intent**: a live code→docs edge points at a missing doc — the edge
  is evidence a doc was intended (surfaces from the Q2 code→docs grep).
- **(b) Undocumented front door**: a package with entry points has no doc citing any
  of its exported symbols.

### Upward-Edge Anchor Heuristic (BOOTSTRAP step 5)

Each indexed doc gets at most ONE upward edge (low density — R9 edge policy). The
anchor is the doc's front door, chosen in this order:

1. **The doc's central exported symbol** — the type or constructor the doc most
   centrally describes: usually the first symbol its index line cites, or the type
   in the doc's title (`spanlogger-api.md` → the `SpanLogger` type).
2. **The package JSDoc** — when the doc spans a whole package rather than one
   symbol (`versioning.md` → `package version`'s doc comment).
3. **No confident anchor** → do not guess. Report the doc as `unwired` in the
   advisory findings; a wrong edge is worse than a missing one (it survives Q2 —
   it resolves — while pointing readers somewhere unhelpful).

Mechanics: append the edge as the final line of the anchor's EXISTING doc comment —
`// See <docroot>/<file>.md for <three-to-six-word reason>.` Never restructure the
comment around it; never create a doc comment solely to host an edge (a naked symbol
is a Q5 finding for FEATURE mode, not a wiring target); confirm the package still
vets after the edit.

---

## Checklists

### Feature Documentation Checklist

- [ ] Frontmatter present with the required keys (`type`, `description` — R9's
      bundle policy); `description` reads as the index line
- [ ] Clear problem statement and high-level solution approach
- [ ] Entry points listed, cited by symbol (e.g. `POST /users` → `UserHandler.Create`)
- [ ] Key players table with Symbol, Role, and Package — no file paths, no line numbers
- [ ] Design decisions explained with rationale, connected to coding principles
- [ ] Data flow and integration points documented
- [ ] Usage examples are runnable and copy-pasteable
- [ ] Lateral doc links are inline, each in a sentence stating the relationship —
      no `## Related` section
- [ ] Doc has its one line in `index.md` — copied from its `description` — and at
      least one code-side edge names it
- [ ] No `log.md`, no changelog sections, no `related:` frontmatter key

### Code Comments Checklist

- [ ] Every comment survived the placement test: would a rename or extraction make it
      unnecessary? (R9 placement rule)
- [ ] Every prose line delivers a Comment Value Toolbox item (floor), and the comment
      carries the highest-value items for its symbol's tier (ceiling) — R9's
      toolbox-value test
- [ ] Plain English throughout: everyday words, short sentences, no unexplained
      acronyms or insider jargon — written for a fresh graduate whose first
      language may not be English (R9's plain-English/empathy test)
- [ ] Every comment is self-standing: understandable BEFORE reading the code, no
      forward references to other comments (R9's empathy test, second half)
- [ ] No repo-idiom restating: a convention the repo applies everywhere is never
      re-justified at a use site (documented once at rung 2)
- [ ] No review-defense narration: design choices are not defended at the code
      line ("bounds-checked", "deliberately narrow — not a table")
- [ ] Symbols outside the public surface carry no comment — except the special case of ONE line
      with a very high-value toolbox item (R9's visibility default)
- [ ] No decoder-ring references: no plan/decision/test-plan IDs, requirement
      tags, or spec section refs — facts as prose, the doc via one See-edge
- [ ] Exported symbols carry WHY — rationale, incident, constraint — never a restated
      identifier
- [ ] Every JSDoc fits its tier budget — helper 0–1 / contract 2–3 /
      crossroads ≤5 prose lines (R9's tiered comment policy); a `@param`,
      `@returns` or `@throws` tag that adds what the signature cannot is the
      contract's shape and is free, one that restates a type is deleted; overflow
      moved to the feature doc, the package's `index.ts` block (~20–30 lines) used
      for package docs that earn it
- [ ] Menu sections included only where they earn their place for that symbol,
      within the tier budget
- [ ] Crossroads that deserve a richer inline JSDoc got an expand
      recommendation in the report — never extra lines beyond budget
- [ ] `See docs/<feature>.md` edge present wherever a feature doc exists — on its
      own trailing line (the last line of the JSDoc block, or a `// See` line
      directly under it), never woven into the summary line
- [ ] Runnable examples: at least one `@example` per complex/core type; kept honest
      by the colocated `*.test.ts`/`*.test.tsx` that runs the same lines; happy path
      only; the result on a `// =>` comment at the end of the line

### Quality Gates

**Clarity Test**
- Can someone unfamiliar with the code read this and understand the feature?
- Are design decisions explained, not just described?

**AI Test**
- Can AI use this to fix a bug without reading all implementation code?
- Are integration points, invariants, and assumptions explicit?

**Maintenance Test**
- If the feature needs extension, is it clear where to add code?
- Are limitations and future considerations noted?

**Example Test**
- Can examples be copy-pasted and run with minimal setup?
- Do they demonstrate real-world usage patterns?

---

## Guidelines

### Bug Fix Documentation

Bug fixes should NEVER add changelog-style entries. Instead, update existing docs to
reflect correct behavior.

**Approach:**
1. Find the existing documentation for the affected behavior
2. Update it to describe the CORRECT behavior
3. If no docs exist, write behavior docs as if the bug never happened

**Example — Email Validation Bug:**
```
❌ DON'T ADD:
## Bug Fixes
- Fixed: Email validation now correctly rejects addresses without TLD

✅ DO UPDATE existing "Validation" section:
## Validation
Email addresses must include a valid TLD (e.g., .com, .org).
Invalid formats throw InvalidEmailError with a descriptive message.
```

**Example — Parser Edge Case:**
```
❌ DON'T ADD:
## v1.2.3 Changes
- Fixed edge case where empty input threw TypeError

✅ DO UPDATE existing "Input Handling" section:
## Input Handling
Empty input throws EmptyInputError. All inputs are validated before parsing.
```

**Why this matters:** someone reading docs in 5 years wants to know "How does
validation work?" — they don't care that it was broken once.

### Managing Documentation Size

Two distinct size rules — don't conflate them:
- **A single doc past ~500 lines** → split it into a folder (below).
- **`index.md` past ~300 lines** → map of maps (R9's index policy; form above).

**Split signals:** doc exceeds ~500 lines; multiple distinct topics competing for
attention; hard to find specific information.

**Folder structure for a large feature:**
```
docs/
├── index.md               # root map — links feature-name/index.md
└── feature-name/
    ├── index.md           # sub-index: one line per sub-doc
    ├── architecture.md    # detailed architecture, diagrams
    └── usage.md           # examples and patterns
```

The sub-index follows the same one-line-per-doc form; the root index links it, so
every sub-doc stays two hops from CLAUDE.md (R9's reachability invariant).

**When NOT to split:** the feature is cohesive and flows logically; splitting would
create orphaned fragments; sub-docs would be too thin to stand alone.

---

## Examples

### Anti-Patterns

#### ❌ Changelog-Style Entries
```markdown
## v1.2.3 Changes
- Fixed bug where validation allowed empty strings
- Updated error messages for clarity
```
*Why bad?*: readers need current behavior, not history.

#### ✅ Behavior-Focused Documentation
```markdown
## Validation
- Input must be non-empty string matching pattern `^[a-z]+$`
- Invalid input returns ErrInvalidInput with descriptive message
- Empty input is explicitly rejected (not silently ignored)
```

---

#### ❌ Over-Budget Godoc (depth at the wrong rung)
```go
// Scheduler coordinates periodic report generation across tenants.
// It was introduced after the v2 incident where per-tenant cron jobs
// drifted and overlapped, causing duplicate report emails.
// The scheduler holds a min-heap of next-run times and wakes on the
// earliest deadline. Each tick it drains all due tenants, submits
// them to the worker pool, and re-heaps with jittered next-run times.
// Jitter is +/-10% to avoid thundering herd on shared storage.
// Thread safety: all public methods lock the internal mutex; callbacks
// run outside the lock. Do not call Schedule from inside a callback.
// See docs/report-scheduling.md.
type Scheduler struct { /* ... */ }
```
*Why bad?*: nine prose lines — the heap mechanics and tick flow are implementation
narration (rung-2 material at best) drowning the two facts a reader at this symbol
actually needs. Reviewers scroll past comments like this, then miss the one that
matters.

#### ✅ Trimmed to Tier (crossroads: ≤5 prose lines)
```go
// Scheduler coordinates periodic report generation across tenants.
// It exists because independent per-tenant cron jobs drifted and overlapped
// (duplicate report emails — the v2 incident); one coordinator with jittered
// next-run times replaced them.
// Do not call Schedule from inside a callback — callbacks run outside the lock.
// See docs/report-scheduling.md for the tick flow and jitter math.
type Scheduler struct { /* ... */ }
```
*The overflow moved, not died*: tick flow, heap mechanics, and jitter math now live
in `docs/report-scheduling.md`; the comment keeps the WHY, the one caller-facing
constraint, and the edge that points at the depth.

---

#### ❌ Implementation Details Without Context
```markdown
## Implementation
The CreateUser function calls validateEmail and then repo.Save.
It returns an error if validation fails.
```
*Why bad?*: describes WHAT code does without WHY.

#### ✅ Context-Rich Explanation
```markdown
## Design Decision: Validation Before Persistence
CreateUser validates email format before database operations to:
1. Fail fast — avoid unnecessary database round-trips
2. Provide clear error messages — users get immediate feedback
3. Maintain data quality — only valid emails in database

Email validation is separate from UserID validation because emails
may need external verification (MX record checks) in the future,
while UserIDs are purely format-based.
```

---

#### ❌ Feature List Without Purpose
```markdown
## Components
- UserID type
- Email type
- UserService
```
*Why bad?*: no explanation of relationships or rationale.

#### ✅ Purpose-Driven Structure
```markdown
## Architecture

### Type Safety Layer (Primitive Obsession Prevention)
- **UserID**: self-validating identifier (prevents empty/malformed IDs)
- **Email**: self-validating email (prevents invalid formats, RFC 5322)

These types ensure validation happens once at construction, not repeatedly
throughout the codebase.

### Business Logic Layer
- **UserService**: orchestrates user operations — depends on Repository for
  persistence and Notifier for communication; contains no infrastructure code.

This vertical slice structure keeps all user logic contained in one package:
"group by feature and role, not technical layer."
```

---

#### ❌ Code Dump as "Example"
```markdown
## Usage
See the user package tests for usage examples.
```
*Why bad?*: forces the reader to hunt through test code.

#### ✅ Inline Runnable Example
```typescript
// Create validated types — each throws RangeError on invalid input
const userId = parseUserId('usr_12345')
const email = parseEmail('alice@example.com')

// Create and use the service
const service = new UserService({ repo, notifier })
await service.createUser({ id: userId, email, name: 'Alice' })
```
In a JSDoc the same lines are an `@example` block; nothing runs it, so the colocated
test that executes the same calls (or the Storybook story, where the repository
already has Storybook — the plugin never adds it) is what keeps it honest.

### Common Documentation Scenarios

**New domain type** — document why it exists (what primitive obsession it prevents),
what it validates, how to construct it, where it's used.

**New service/orchestrator** — document what business operations it provides, what
dependencies it requires (and why), integration points.

**New integration point** — document what external system is integrated and why, how
data flows in/out, error handling and retry/fallback behavior.

**Refactored architecture** — document what problem the refactor solved, what changed
architecturally, why this approach was chosen.

### AI-Friendly Documentation Patterns

**For feature extensions** — established patterns, natural extension points,
constraints to maintain:
```markdown
## Extension Points
- **New validation rules**: add to the NewUserID constructor
- **New storage backends**: implement the Repository interface
- **New notification channels**: implement the Notifier interface
```

**For understanding data flow** — entry points, transformation steps, outcomes:
```markdown
## Data Flow
1. HTTP handler receives POST /users → CreateUserRequest
2. Request validation → NewUserID, NewEmail (self-validating types)
3. UserService.CreateUser → validates business rules
4. Repository.Save → persists to database
5. Notifier.SendWelcome → sends welcome email (async)
6. Returns: User struct or validation/business error
```

**Design invariants** — document invariants that must be maintained:
```markdown
## Design Invariants
- UserID must always be non-empty after construction
- Email validation follows RFC 5322
- UserService assumes repository is never undefined (validated in constructor)
```
