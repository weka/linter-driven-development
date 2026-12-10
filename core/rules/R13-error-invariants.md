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

{{invariantTable}}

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

{{include "rules/R13/canonical-example.md"}}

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
{{include "rules/R13/design-guidance-mechanics.md"}}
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
{{include "rules/R13/fix-mechanics.md"}}

## Falsifying questions

Answer each with evidence (`file:line`, command output) — never a bare verdict.

{{include "rules/R13/falsifying-questions.md"}}
