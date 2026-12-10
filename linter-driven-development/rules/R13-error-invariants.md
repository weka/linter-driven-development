# R13 — Error Invariants

## Principle

A broken invariant is a bug: fail fast, and let one handler at the process edge log
it and answer generically. Expected failures are errors: handle each once and log it
once, with full detail, where it is handled. Inspect errors by identity, kind or
behaviour, never by their text. Nothing crosses a trust boundary but an explicit
public message, a generic fallback and a correlation ID. No code above an adapter
imports an infrastructure package to inspect its errors. Secrets redact themselves.
Catch narrowly; failure vocabulary belongs to the package that raises it. How a
codebase meets this is its own choice, recorded once.

## Why

Every failure has one owner and one audience. Code that cannot act on a failure
passes it upward untouched; the owner decides and logs once; only an explicit, safe
message leaves the system. Each invariant below closes one way that breaks:

| # | Invariant | Enforced by |
|---|---|---|
| I0 | A broken invariant inside the trusted code is a bug: it fails fast (a panic, an assertion, a throw) and is never returned as a domain error; one last-resort handler at the process edge logs it once and answers with the generic public message. | review: the bug versus expected-failure question; the edge's last-resort handler |
| I1 | No error's default text crosses a trust boundary (a client response, a message to another service or queue, text shown to a user); what crosses comes from a source written for that audience, with a generic fallback and a correlation ID. | eslint `@typescript-eslint/consistent-type-assertions`, `no-restricted-syntax`; review: the response source at each client-facing edge; the exposure check that the linter setup proposes for the edges it finds, left to the repository |
| I2 | No code above an adapter imports an infrastructure package to inspect its errors; the adapter classifies a foreign failure into domain terms and keeps the original only for the log, and the standard cancellation and timeout signals keep their meaning. | review: the layer that each error check sits in; the import ban that the linter setup derives from the layer map, left to the repository |
| I3 | A credential, token or connection string lives in a type that redacts its own text and log form, so it never reaches an error's text or a log line; logger redaction is the backstop. | review: the type of each value an error or a log line formats |
| I4 | An error is handled once and logged once, with full detail, where it is handled; everywhere else adds context and passes it on, and cancellation is not logged as an error. | eslint `preserve-caught-error`, `no-useless-catch`, `sonarjs/no-ignored-exceptions`; golangci-lint `nilerr`; ruff `B904`, `TRY002`, `TRY201`, `TRY203`, `TRY400`, `TRY401`; review: the owner of each failure |
| I5 | Errors are inspected by identity, kind or behaviour, never by their message text. | eslint `no-restricted-syntax`; golangci-lint `errorlint`; review: each branch on an error |

A codebase has three zones. The **core** holds the business rules and speaks only the
domain's language. An **adapter**, one per external dependency (a database, an SDK, a
transport, a queue), turns that dependency's failures into domain terms. The **edge**
is where a request enters and a response leaves: there a failure is decided, logged
and answered. A **trust boundary** is anywhere data leaves the system's control: a
client response, a message to another service, text shown to a user, a queue.

A failure is one of two kinds. A **bug** is a state the code's own types make
impossible: the programmer caused it, and it crashes early. An **expected failure**
(not found, conflict, invalid input, a dependency that is down, a timeout) is part of
the contract: the world caused it, and the program handles it as a value. A bug
returned as an error hides as an expected failure; an expected failure that crashes
takes the process down for a normal event.

The mechanical slips (an ignored error, a raise that drops its cause, a catch that
holds only a comment, a branch on an error's text) belong to the linter: the setup
config names each rule with the invariant it enforces. This rule hunts what no
linter sees: where a failure is owned, which layer reads a foreign error, and what
text reaches a client.

## Canonical example

### Before — a driver error leaks up, and its text reaches the client

```text
UserRepo.get(id):
    return db.query("select … where id = ?", id)     # the driver's error goes up as it is

UserService.get(id):
    user, err = repo.get(id)
    if err is db.NoRows: return NotFound             # the service imports the driver
    if err: log(err); return err                     # logged here, and again by the caller

handleGetUser(request):
    user, err = service.get(request.id)
    if err: respond(500, err.text)                   # the driver's text crosses to the client
```

Three defects: the service inspects a database error, so the business layer knows the
driver (I2); the failure is logged twice, once by a layer that does not own it (I4);
and the client reads the driver's message, which can name tables, hosts or input
(I1).

### After — the adapter classifies, the edge decides and logs once

```text
UserRepo.get(id):                                    # the adapter, one per dependency
    row, err = db.query(…)
    cancelled or deadline → return err               # standard signals keep their meaning
    db.NoRows             → return Error(NotFound, op="get user")
    other err             → return Error(Unavailable, op="get user", cause=err)  # cause: log only
    return toDomain(row)

UserService.get(id):
    return repo.get(id)                              # not the owner: no log, no inspection

handleGetUser(request):                              # the edge, the owner
    user, err = service.get(request.id)
    if err:
        log once(err, full detail, request.id)
        respond(status(err.kind), message(err.kind), request.id)   # public text only
```

The client sees `404 "User not found (ref 7f3a)"` or `503 "Service unavailable, retry
later (ref 7f3a)"`; the log line under `7f3a` holds the operation, the kind, the
driver's full error and the stack. The domain error keeps the cause for the log but
does not expose it to matching, so no caller above the adapter can branch on the
driver again.

## Design guidance

The invariants are mandatory; how a codebase meets them is its own choice. The
guidance below is the default for new code, and a suggestion on existing code only
where the change already edits it.

- **Five questions before error-handling code.** Is this a bug or an expected
  failure (a bug crashes)? Am I the owner, the code that can act on it (if not, add
  context and pass it on)? If I am an adapter, did I turn the foreign failure into a
  domain kind? If I am the edge, is the response built only from a public source,
  and is the failure logged exactly once? Can a secret or a raw message reach a log
  or a client from here?
- **A small, closed set of edge kinds.** Not found, conflict, invalid, unauthorized,
  unavailable (transient, so retryable) and timeout, used only by one exhaustive
  mapping at the edge, by any means the codebase has (`R11-conditional-dispatch.md`:
  one switch, at the boundary).
- **Adapters classify; callers act on behaviour.** An adapter turns a foreign failure
  into one of the kinds and keeps the original only for the log; the standard
  cancellation and deadline signals pass through unchanged. A caller asks a question
  of the error (is it a conflict? when can I retry?), not its concrete type.
- **Validation returns a notification.** A list of field problems, each with a public
  message, is the one error payload meant for the client.
- **An expected absence is a value.** A lookup that can find nothing returns a
  declared absence, not an error (`R2-self-validating-types.md`: separate failure
  from absence).
- **Cleanup runs on every error path, and async failures are collected.** A
  rollback, a close or a release happens whether the operation fails or not; no
  background failure is lost (`R10-concurrency-safety.md`).
- **Retrying belongs to one layer.** The adapter retries, and only when the recorded
  failure policy says so; the default policy is to fail.
- **Error paths have tests.** Each adapter translation and each edge mapping has a
  test (`R7-test-placement.md`).
- **One house convention.** The codebase picks one wrapping style, one error shape
  (one type per category or one type with a kind), one logger and one wire format,
  and new code follows them. Each accepted alternative is fine; two at once are not.
  Where `.ldd-lint.yaml` records the convention (its `error_convention` key, which
  the linter setup writes), new code that uses a second style is a must finding.
- **The mechanics follow the repository's error model.** Name the error type, the
  wrapping form, the logger and the edge handler the repository already uses, and
  never introduce an error library the repository does not already depend on.
- Forward design of the domain error type and the redacting secret type:
  @code-designing. Failure as a value: `R2-self-validating-types.md`.

## Fix pattern

A change to which branch a caller takes is a refactoring sequence with
characterization tests first, never a one-line mechanical fix.

- **Parallel Change**: to move an infrastructure error behind its adapter, first
  make the adapter's error match both the old identity and the new domain one;
  then switch each caller to the domain identity, one caller per commit; then drop
  the old identity. No caller changes its branch at any step.
- **Move Function into the adapter**: a check on a foreign error above the adapter
  (a driver error, an error's text) moves into the adapter, which matches the
  driver's error code and classifies the failure.
- **Extract Gateway**: a client of a foreign service returns the domain error with
  its kind; its callers and the views above them never see the foreign error.
- **Introduce a Redacting Type**: a credential, token or connection string becomes a
  type whose text and log form are redacted, so no format call can leak it.
- **Map at the Edge**: a response built from an error's text becomes one built from
  the kind-to-message table, with a generic fallback and the correlation ID; the
  detail goes to the one log line.
- **Replace Error with Crash**: an error returned for a state the code's own types
  make impossible becomes a crash: an assertion, a throw or an abort; the edge's last-resort
  handler covers it.
- **Log at the Owner**: a log line beside a return or a re-raise is deleted once the
  caller that handles the failure is confirmed to log it.
- **The moves in the repository's language.** Use its error type for the domain
  kind, its cause-chaining form to keep the original for the log, and its
  last-resort handler at the edge; the canonical example above shows the shape.

## Falsifying questions

Answer each with evidence (`file:line`, command output) — never a bare verdict.

Build each search over the language's source files (`detected-language source`). "Edge" means
where a request enters and a response leaves; "adapter" means the code that talks to
one external dependency.

1. **Is a bug returned as an error?** (I0)
   Detect: judgment
   Detection: in the changed files, read each new error value, raise or throw. Ask
   whether the state it reports can happen when the code's own constructors and
   callers are correct. The common case is a method that raises for a state its own
   constructor already rejects. Where a grep lists hits, each hit marks a validated
   type, not a finding: its constructor's check is correct. Read that type's other
   methods for a raise that repeats the check.
   Violation: an error returned or raised for a state the code's own types make
   impossible (a negative total from a constructor that forbids it, an unknown kind
   after an exhaustive parse). The caller cannot act on it, and the bug hides as an
   expected failure.

2. **Can an error's text cross a trust boundary?** (I1)
   Detect: judgment
   Detection: find the client-facing edges in the changed files (request handlers, RPC
   servers, queue publishers, rendered error text). Follow each error that reaches a
   response, a published message or rendered text back to where its text comes from.
   Violation: a response, message or rendered text built from an error's default
   string, its arguments or its serialized form. A log line is not a trust boundary.

3. **Does code above an adapter inspect an infrastructure error?** (I2)
   Detect: judgment
   Detection: for each error check in the changed files outside an adapter (an
   identity test, a type test, a catch clause), name the package the matched error
   comes from.
   Violation: business or edge code that imports a database, SDK or transport package
   to match its error. The adapter, not its callers, decides what the failure means.

4. **Can a secret reach an error's text or a log line?** (I3)
   Detect: judgment
   Detection: for each new error message and log call in the changed files, list the
   values it formats. Trace each one that holds a credential, a token or a connection
   string back to its type.
   Violation: a secret formatted into an error or a log line as plain text, or a
   secret held in a plain string where the code formats it.

5. **Is an error both logged and passed on, swallowed, or cancellation logged as a failure?** (I4)
   Detect: judgment
   Detection: for each catch, error check and log call in the changed files, find the
   owner of the failure: the one place that decides what happens next. Read what the
   other places do with it.
   Violation: an error logged and then returned or re-raised, an error dropped without
   a decision, a re-raise that loses its cause, or a cancelled operation logged as a
   failure.

6. **Is an error inspected by its text?** (I5)
   Detect-script: ldd-lint error-text
   Detection: search the changed files for a test on an error's message: a substring
   check, an equality, a regular expression or a prefix test on its text.
   Violation: any branch that depends on an error's message text. A reworded message
   then changes which branch runs, and no test or type check sees it.

7. **Inverse — is a NEW translation or error kind ceremony?**
   Detect: judgment
   Detection: for each new error kind, error type or adapter translation in the
   diff, search for a caller or an edge mapping that decides on it.
   Violation: a kind nobody maps, a type nobody matches, or a translation of a
   failure no caller inspects. Delete it: failure vocabulary is public only when a
   caller decides on it.
