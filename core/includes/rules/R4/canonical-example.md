From the Port case (`R1-primitive-obsession.md` carries the full three-stage study).
After extraction, `Port`/`Ports`/`firstNamed`/`first` say nothing about Kubernetes or
Weka: juicy (range validation, collection queries), domain-generic, and imported by a
second feature → rung 3, a shared `networking` package. The feature keeps a two-line
storified policy method:

```text
kubeService.managementPort():
    return self.ports.firstNamed(managementPortName) or self.ports.first()
```

Only the domain-generic parts were promoted: the `"weka-api"` constant is feature
policy and stays in the feature. A shared package that knows one feature's port names
is not shared vocabulary — it is leaked policy.

The rung-1 contrast — a trivial helper that stays put:

```text
# Trivial: one caller, no domain vocabulary, no rules of its own.
# Stays {{.Unexported}}; covered through the parent's public API.
parseArgument(arg):
    key, sep, value = arg.partition("=")
    if sep is empty: return absent
    return (key, value)
```

Its R1 score is 0–3, so it stays at rung 1, and its tests go through the public API
that calls it. An urge to test it directly does not change that (the promotion
signal, below).

The subject test: a build module gets the summary line of a ticket.

```text
# file "build": ❌ the limit and the format are about tickets
ticketSummaryMax = 255

BuildError:
    target, reason
    ticketSummary():
        return cut("build failed: " + target, ticketSummaryMax)
```

The file name says builds, so a reader does not expect the length limit of a ticket
there. The text changes when the ticket format changes, so the ticket file owns it:

```text
# file "build": ✅ only builds
BuildError:
    target, reason

# file "tickets": beside the limit that it already has
buildFailureSummary(error):
    return cut("build failed: " + error.target, summaryMax)
```
