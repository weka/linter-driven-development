### H2 — Errors carry the context of the layer that saw them

Handle an error once: add the context of the boundary it crossed and pass it on, or
handle it, never both log it and pass it on. Catch narrowly, the failure you can
handle, never everything. Failure vocabulary belongs to the package that raises it:
one named error per thing that can go wrong, made public only when a caller decides
on it. R13 holds the invariants behind this rule: bugs crash, foreign errors stop at
the adapter, and only an explicit public message crosses a trust boundary.
