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
