- **The mechanics in Go.** An adapter returns one domain `*Error` with a `Kind`, an
  `Op` and an unexported `cause` with no `Unwrap`, and passes `context.Canceled` and
  `context.DeadlineExceeded` through. Callers use a predicate (`user.IsNotFound(err)`)
  or a small interface (`RetryAfter() time.Duration`), not the concrete type. The edge
  uses `errors.As` and a `switch Kind` closed by `exhaustive`, logs the cause
  explicitly (a `LogValue` method does not run through `%w` wrappers), and a recover
  middleware is the last-resort handler for panics. The default string may carry the
  cause's text, for the server log only. Wrap with the style the package already uses
  (`fmt.Errorf("…: %w")`, `oops`, `cockroachdb/errors`), never a second one.
