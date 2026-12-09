```go
// ❌ the service imports the driver, and the handler sends its text
if errors.Is(err, pgx.ErrNoRows) { return user.User{}, ErrNotFound }
http.Error(w, err.Error(), http.StatusInternalServerError)

// ✅ the adapter classifies and keeps the cause unexported; the edge maps the kind
case errors.Is(err, pgx.ErrNoRows):
    return user.User{}, user.NewError(user.NotFound, "get user", err)
case pgconn.SafeToRetry(err), pgconn.Timeout(err):
    return user.User{}, user.NewError(user.Unavailable, "get user", err) // cause unexported, no Unwrap
```

> **In Go:** `context.Canceled` and `context.DeadlineExceeded` pass through the
> adapter unchanged, and the edge answers nothing for a canceled request. At the
> edge, `errors.As` finds the domain error and a `switch e.Kind` closed by
> `exhaustive` picks the status and the public message; the handler logs the cause
> explicitly, because a `LogValue` method does not run through `%w`.
