From the Port case (`R1-primitive-obsession.md` carries the full three-stage study).
After extraction, `Port`/`Ports`/`first_named`/`first` say nothing about Kubernetes
or Weka: juicy (range validation, collection queries), domain-generic, and imported
by a second feature → rung 3, a shared `networking` package. The feature keeps a
two-line storified policy method:

```python
def management_port(self) -> networking.Port | None:
    return self.ports.first_named(WEKA_API_PORT) or self.ports.first()
```

Only the domain-generic parts were promoted: the `WEKA_API_PORT` constant is feature
policy and stays in the feature. A shared package that knows one feature's port names
is not shared vocabulary — it is leaked policy.

The rung-1 contrast — a trivial helper that stays put:

```python
def _parse_k3s_argument(arg: str) -> tuple[str, str] | None:
    """One caller, no domain vocabulary, no rules of its own: stays private."""
    key, sep, value = arg.partition("=")
    return (key, value) if sep else None
```

Its R1 score is 0–3, so it stays at rung 1, and its tests go through the public API
that calls it. An urge to test it directly does not change that (the promotion
signal, below). The rungs in Python: rung 1 is a leading-underscore name
in the same module, covered through the module's public API; rung 2 is a sub-package
(a folder with `__init__.py`) nested in the feature package, with public names
(`alerts/vectorenv/__init__.py`); rung 3 is a top-level package under the project's
source root, named for a domain vocabulary, when a second package imports it.
There is no `internal/` convention — the underscore and `__all__` carry visibility.

The subject test: a build module gets the summary line of a ticket.

```python
# build.py: ❌ the limit and the format are about tickets
_TICKET_SUMMARY_MAX = 255

class BuildError(Exception):
    def ticket_summary(self) -> str:
        return f"build failed: {self.target}"[:_TICKET_SUMMARY_MAX]
```

The file name says builds, so a reader does not expect the length limit of a ticket
there. The text changes when the ticket format changes, so the ticket file owns it:

```python
# build.py: ✅ only builds
class BuildError(Exception):
    target: str

# tickets.py: beside the limit that it already has
def build_failure_summary(error: BuildError) -> str:
    return f"build failed: {error.target}"[:SUMMARY_MAX]
```
