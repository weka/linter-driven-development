---
type: guide
description: why the linter-driven-development plugins guard error boundaries, as an article — the mindset of R13, what the linter, the review and the setup each hold, before-and-after examples of the leaks the rules stop, what setup changes in a repository, and the limits
---
# Errors Have Owners: How Linter-Driven Development Guards Error Boundaries

A failure in a service has two audiences. The engineer who fixes it needs every
detail. The client who sees it needs a short, safe message. Most error-handling
bugs come from one mistake: the wrong audience gets the wrong text.

This article explains how the linter-driven-development plugins prevent that
mistake. It shows the mindset, the tools, and code before and after the rules.

## The mindset: every failure has one owner

Rule R13 of the plugins gives a codebase three zones:

- **The core** holds the business rules. It speaks only the language of the
  domain: an order, an invoice, a device.
- **An adapter** talks to one external dependency: a database, an HTTP service, a
  queue, a cloud SDK. It turns the failures of that dependency into domain terms.
- **The edge** is where a request comes in and a response goes out: an HTTP
  handler, an RPC method, a view. The edge decides what the client sees.

A **trust boundary** is any place where data leaves the control of the system: a
response, a message to another service, text on a screen.

From these zones come the error invariants. Each invariant closes one way that
error handling breaks:

| Invariant | The promise |
|---|---|
| I0 | A bug crashes early. Code never returns a bug as a normal error. |
| I1 | An error's own text never crosses a trust boundary. The client gets a public message and a correlation ID. |
| I2 | No code above an adapter imports an infrastructure package to inspect its errors. |
| I3 | A secret lives in a type that hides its own text. |
| I4 | Code handles an error once and logs it once, where it handles it. |
| I5 | Code inspects an error by identity, kind or behaviour, never by its text. |

The result is simple. Code that cannot act on a failure adds context and passes
it up. The owner decides and logs once. Only a message that someone wrote for the
client leaves the system.

## Why we recommend it

**Security.** An error's own text tells an attacker about the inside of the
system. A database error can name a table, a column, a user or a host. A stack
trace can show file paths and library versions. CWE-209, "Generation of Error
Message Containing Sensitive Information", is a common finding in security
audits. I1 closes it.

**Change.** When the core reads the error types of a driver, the driver is part of
the domain. A new driver version, or a move from one database to another, then
breaks business code in places that no test covers. I2 keeps each dependency
behind one adapter, so a change to the dependency stays in one package.

**Correct behaviour.** Code that compares error text breaks when a library changes
a word in its message. The code still compiles. It now takes the wrong branch, and
no one sees it until production. I5 makes the branch depend on a stable identity.

**Operations.** An error that a service logs at each layer gives five log lines
for one failure. An error that no one logs gives none. I4 gives exactly one line,
with full detail, from the code that handled it.

## Three tools, three jobs

No single tool holds all the invariants. The plugins split the work:

| Tool | When it runs | What it holds |
|---|---|---|
| **The linter** (golangci-lint, ESLint, ruff, import-linter) | Every commit and every CI run | The mechanical rules: I5 by comparison (`errorlint`), I4 in part (`nilerr`), and I2 as an import ban on the core (`depguard`, `forbidigo`, ESLint `no-restricted-imports`) |
| **The review** (the R13 questions of the pre-commit review) | Every change that the plugin reviews | What no pattern sees: who owns a failure, which layer reads a foreign error, what text reaches a client, which value holds a secret |
| **The setup** (`/go-ldd-setup`, `/py-ldd-setup`, `/tsr-ldd-setup`) | Once, and again when the code changes its shape | The measurement: it maps the layers, finds the existing leaks, and writes the linter rules for this repository |

The setup is necessary because an I2 rule depends on the repository. "Ban the
database driver in the core" means nothing until someone says which directories
are the core. Setup reads the imports of each package, sorts the packages into
core, adapters and edges, and shows this layer map to the team. After the team
agrees, setup writes the rules with the real paths.

## The flow

```
            repository code
                  |
     +------------+-------------+
     |            |             |
 boundaries  error-exposure  error-text      (setup measures, with ldd-lint.sh)
 layer map    I1 leads        I5 leads
     |            |             |
     +------------+-------------+
                  |
        setup proposes rows: map, rules, counts, file:line examples
                  |
        the team agrees, row by row
                  |
     +------------+---------------------+
     |                                  |
 .golangci.yaml                    .ldd-lint.yaml
 depguard + forbidigo on the core  the layer map and the decisions
     |                                  |
 golangci-lint: every commit       doctor: later sessions report drift
```

The plugin works at setup time and in later sessions. Only the linter checks
each commit.

## Before and after

### An error's text in a response (I1)

Before: the handler sends the error's own text to the client.

```go
func (h *Handler) GetInvoice(w http.ResponseWriter, r *http.Request) {
	inv, err := h.invoices.Find(r.Context(), r.PathValue("id"))
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}
	writeJSON(w, inv)
}
```

The client can now read text like this:

```
find invoice: pq: password authentication failed for user "billing_rw"
```

The response names the driver, the database user and the failure. An attacker
learns that the service uses PostgreSQL, the name of a role, and that the
credentials are wrong.

After: the edge maps the kind of the error to a message that someone wrote for
the client. It logs the detail once, with a correlation ID that the client also
gets.

```go
func (h *Handler) GetInvoice(w http.ResponseWriter, r *http.Request) {
	inv, err := h.invoices.Find(r.Context(), r.PathValue("id"))
	if err != nil {
		h.fail(w, r, err)
		return
	}
	writeJSON(w, inv)
}

func (h *Handler) fail(w http.ResponseWriter, r *http.Request, err error) {
	id := requestID(r.Context())
	status, msg := publicMessage(err) // not found -> 404, "invoice not found"; else 500, "internal error"
	h.log.Error("request failed", "request_id", id, "err", err)
	writeJSON(w, status, map[string]string{"error": msg, "request_id": id})
}
```

The engineer finds the full error in the log by the request ID. The client sees
"internal error" and the ID.

**Who catches it.** Go linters have no rule for this leak. Setup runs
`ldd-lint.sh error-exposure` and lists each existing leak once, as tracked work.
The review asks the I1 question on every change to an edge. In TypeScript, the
ESLint entry that setup writes also stops `{error.message}` in JSX.

### A view that keeps an error's message in state (I1, TypeScript)

Before:

```tsx
} catch (error) {
  setErrorMessage(error instanceof Error ? error.message : 'Could not create the key')
}
```

For a failed HTTP call, the user now reads "Request failed with status code 500",
or a message that the server wrote for its own logs. The text passes through
state, so no JSX rule sees it.

After:

```tsx
} catch (error) {
  setErrorMessage(publicMessage(error)) // "Could not create the key. Try again."
}
```

**Who catches it.** Setup's `error-exposure` scan reports the conditional form
`error instanceof Error ? error.message : '...'` as a lead. The review reads each
lead.

### The core reads a driver's error (I2)

Before: business code imports the driver to check a unique-key violation.

```go
package billing // the core

import "github.com/jackc/pgx/v5/pgconn"

func (s *Service) Register(ctx context.Context, c Customer) error {
	err := s.repo.Insert(ctx, c)
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) && pgErr.Code == "23505" {
		return ErrCustomerExists
	}
	return err
}
```

The billing rules now depend on PostgreSQL and on one of its error codes. A move
to another store, or a test with an in-memory repository, changes the behaviour
of the service without a compile error.

After: the adapter classifies the failure. The core asks a domain question.

```go
package store // the adapter

func (r *CustomerRepo) Insert(ctx context.Context, c billing.Customer) error {
	_, err := r.db.Exec(ctx, insertCustomer, c.ID, c.Email)
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) && pgErr.Code == pgerrcode.UniqueViolation {
		return fmt.Errorf("insert customer %s: %w", c.ID, billing.ErrCustomerExists)
	}
	return err
}
```

```go
package billing // the core

func (s *Service) Register(ctx context.Context, c Customer) error {
	return s.repo.Insert(ctx, c) // errors.Is(err, ErrCustomerExists) works for every caller
}
```

**Who catches it.** After setup, `depguard` fails the lint when a core package
imports the driver:

```yaml
depguard:
  rules:
    core-no-infrastructure:
      list-mode: lax
      files: ["**/internal/billing/**", "!$test"]
      deny:
        - pkg: "github.com/jackc/pgx"
          desc: "R13 I2: the adapter classifies database failures; the core sees domain errors"
```

### The core reads a transport error (I2)

Before: the core checks for a network timeout itself.

```go
func (a *Alerts) Notify(ctx context.Context, e Event) error {
	err := a.webhook.Send(ctx, e)
	var urlErr *url.Error
	if errors.As(err, &urlErr) && urlErr.Timeout() {
		return a.queue.Retry(e)
	}
	return err
}
```

A ban on the whole `net/url` package would also ban `url.Parse`, which the core
can use for good reasons. So the rule bans only the type:

```yaml
forbidigo:
  analyze-types: true
  forbid:
    - pattern: ^url\.Error$
      pkg: ^net/url$
      msg: "R13 I2: the adapter classifies transport failures; the core sees domain errors"
```

After: the webhook adapter returns a domain error that says if a retry can help.
The core asks that question and knows nothing about HTTP.

```go
if errors.Is(err, ErrUnavailable) {
	return a.queue.Retry(e)
}
```

### A branch on an error's text (I5)

Before:

```go
order, err := s.orders.Get(ctx, id)
if err != nil && strings.Contains(err.Error(), "not found") {
	return s.create(ctx, id)
}
if err == ErrOrderLocked { // a wrapped error never matches
	return nil, ErrBusy
}
```

The first check breaks when someone changes the text of the message. The second
breaks when any layer wraps the error with `%w`.

After:

```go
order, err := s.orders.Get(ctx, id)
switch {
case errors.Is(err, ErrOrderNotFound):
	return s.create(ctx, id)
case errors.Is(err, ErrOrderLocked):
	return nil, ErrBusy
}
```

**Who catches it.** `errorlint` fails the lint on the `==` comparison. Setup's
`error-text` scan lists the existing `strings.Contains` checks, and the review
asks the I5 question on each change.

## What changes in a repository after setup

Setup shows an edit plan and changes nothing before the team agrees. After a yes,
a Go repository typically gets these changes:

- **The linter config** gets the agreed rule values and the boundary rules:
  `depguard` and `forbidigo` with the real core paths. In a vertical slice, where
  one feature package holds its domain, store and handler files side by side, the
  rule covers the slice packages and leaves out the store and handler files by
  their names.
- **A new record, `.ldd-lint.yaml`**, keeps each decision: the agreed values, the
  layer map, the infrastructure modules and the tracked leaks. It also keeps the
  house error convention: the error package, the wrapper, the logger and the
  failure policy.
- **The coding standards** (`CLAUDE.md` or `AGENTS.md`) get one line that points
  to the house error convention in the record.
- **Tracked work** gets the existing leaks, but only when the team agrees.

Setup changes no application code. The existing findings stay. The team fixes them
with `/go-ldd-quickfix`, or the linter checks only new code (ladder step 2).

From then on:

- A commit fails when new core code imports an infrastructure package or matches
  a transport error type.
- The doctor reports drift in later sessions. Drift is a new infrastructure
  import in a core path, or a change to the agreed linter config.

## The limits

- **A pattern is a tripwire, not proof.** The exposure scan reads one line at a
  time. A message that goes through two variables before it reaches a response is
  for the review to find.
- **No linter holds I1 in Go.** The scan at setup and the review question hold it.
- **One rule for all infrastructure.** The I2 row covers every infrastructure
  module of the map together. The team accepts it, turns it off, or gives it to
  the organization. It cannot pick a subset of modules in the table.
- **The ban sees imports, not wrapping.** The I2 rule checks that the core does
  not read a foreign error. It does not check that the adapter translates the
  error. The review checks that.
- **A vertical slice needs a file name convention.** The I2 rule of a slice names
  the adapter and edge files by their names, such as `store*.go`. A store file
  with another name is reported until the team renames it or adds its name.
- **The map is a proposal.** Setup sorts packages by their names, their imports and
  their callers. The team must read the map and correct it before it agrees.

## Try it

Install the plugin for your language and run the setup command in the root of
the repository:

```
/go-ldd-setup
```

Read the layer map first. Then read the boundary rows and their examples. The
[quick start](quick-start.md) shows the rest of the workflow.
