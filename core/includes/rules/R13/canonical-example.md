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
