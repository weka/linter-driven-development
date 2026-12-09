### Before — the service matches the driver, the handler sends its text

```go
func (s *Service) User(ctx context.Context, id user.ID) (user.User, error) {
    u, err := s.repo.User(ctx, id) // returns pgx's error as it is
    if errors.Is(err, pgx.ErrNoRows) { // the service imports the driver
        return user.User{}, ErrNotFound
    }
    if err != nil {
        log.Printf("get user %s: %v", id, err) // logged here, and again by the caller
        return user.User{}, err
    }
    return u, nil
}

func (h *Handler) GetUser(w http.ResponseWriter, r *http.Request) {
    u, err := h.svc.User(r.Context(), user.ID(r.PathValue("id")))
    if err != nil {
        http.Error(w, err.Error(), http.StatusInternalServerError) // the driver's text reaches the client
        return
    }
    writeJSON(w, u)
}
```

Three defects: the service inspects a `pgx` error, so the business layer knows the
driver (I2); the failure is logged twice, once by a layer that does not own it (I4);
and the client reads the driver's message (I1).

### After — the adapter keeps behaviour and hides identity; the edge maps the kind

```go
func (r *pgRepo) User(ctx context.Context, id user.ID) (user.User, error) {
    u, err := r.q.GetUser(ctx, id)
    switch {
    case err == nil:
        return toDomain(u), nil
    case errors.Is(err, context.Canceled), errors.Is(err, context.DeadlineExceeded):
        return user.User{}, err // stdlib behaviour, not infrastructure identity
    case errors.Is(err, pgx.ErrNoRows):
        return user.User{}, user.NewError(user.NotFound, "get user", err)
    case pgconn.SafeToRetry(err), pgconn.Timeout(err):
        return user.User{}, user.NewError(user.Unavailable, "get user", err) // keeps err unexported, no Unwrap
    default: // a bad query or a broken constraint: a bug, not a domain failure
        return user.User{}, fmt.Errorf("get user: %v", err) // %v: the edge sees no pgx identity
    }
}

func (h *Handler) GetUser(w http.ResponseWriter, r *http.Request) {
    u, err := h.svc.User(r.Context(), user.ID(r.PathValue("id")))
    if err != nil {
        h.fail(w, r, err) // the edge: log once, answer from the kind table
        return
    }
    writeJSON(w, u)
}

func (h *Handler) fail(w http.ResponseWriter, r *http.Request, err error) {
    if errors.Is(err, context.Canceled) {
        return // the client is gone: nothing to answer, and not a failure to log
    }
    ref := requestID(r)
    var e *user.Error
    if !errors.As(err, &e) {
        h.log.Error("unexpected failure", "ref", ref, "err", err)
        http.Error(w, "internal error (ref "+ref+")", http.StatusInternalServerError)
        return
    }
    h.log.Error("request failed", "ref", ref, "op", e.Op, "kind", e.Kind, "cause", e.LogCause())
    switch e.Kind { // closed by exhaustive
    case user.NotFound:
        http.Error(w, "user not found (ref "+ref+")", http.StatusNotFound)
    case user.Unavailable:
        http.Error(w, "service unavailable, retry later (ref "+ref+")", http.StatusServiceUnavailable)
    }
}
```

`user.NewError` stores the cause in an unexported field with no `Unwrap`;
`LogCause()` hands it to the log line only. The name is not `Cause()`, because
`pkg/errors` and `cockroachdb/errors` unwrap through a `Cause()` method.

Callers that already match `pgx.ErrNoRows` move by Parallel Change. First,
`user.Error` gets a temporary `Is` method: `return e.Kind == user.NotFound &&
target == pgx.ErrNoRows`, so every existing branch still fires. Then each caller
switches to the domain predicate in its own commit. Last, the `Is` method goes, and
no caller can match the driver's error any more.
