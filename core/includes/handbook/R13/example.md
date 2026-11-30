```text
# ❌ the service matches the driver's error, and the handler sends its text
UserService.get(id):  user, err = repo.get(id); if err is db.NoRows: return NotFound
handleGetUser(req):   if err: respond(500, err.text)

# ✅ the adapter classifies; the edge logs once and answers from the kind table
UserRepo.get(id):     db.NoRows → Error(NotFound); other → Error(Unavailable, cause=err)
handleGetUser(req):   if err: log once(err, req.id); respond(status(err.kind), message(err.kind), req.id)
```

> **Spelling:** the domain error is the language's error or exception type with a
> kind; the adapter keeps the cause for the log without letting a caller match it.
> The edge's mapping is one exhaustive switch over the kinds, and its last-resort
> handler answers every other failure with a generic message and the correlation ID.
