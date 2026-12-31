Build each search over the language's source files (`{{.SrcGlob}}`).

1. **Is the same discriminator inspected in more than one place?**
   Detect-grep: `\b(switch|match) [a-zA-Z_.]+\.([Tt]ype|[Kk]ind|[Ss]tatus|[Mm]ode|[Cc]hannel|[Ff]ormat|[Ll]evel)\b|\bif [a-zA-Z_.]+\.([Tt]ype|[Kk]ind|[Ss]tatus|[Mm]ode|[Cc]hannel|[Ff]ormat|[Ll]evel) ==`
   Detection: list discriminators in the diff — switch, match or if-chain statements
   on a field named like `type`, `kind`, `status`, `mode`, `channel`, `format` or
   `level` (`switch x.Kind`, `match self.kind`, `if alert.channel ==`); then count
   each across the package: every switch or equality comparison on the same field.
   Violation: ≥2 sites inspecting one discriminator — the decision has no single
   owner; route to Interface Dispatch or Strategy Map.

2. **Does a type switch dispatch on concrete types outside a boundary?**
   Detect-grep: `\bisinstance\(|\binstanceof |\.\(type\)|\bcase [A-Z][A-Za-z]*\(`
   Detection: search for the language's runtime type test in a branching position
   (a type switch, `isinstance` chains, `instanceof` chains, `match` on a class) —
   for each hit, is it in a `ParseX`/decoder/boundary adapter, or in business
   logic?
   Violation: a type switch in domain logic whose cases call variant-specific
   behavior or unpack the variants' fields — the behavior belongs on the variants.
   A switch over an interface the *same package* owns is a violation even at a
   single site and even in a converter: the decision was already made at
   construction, and interface satisfaction gives the completeness proof a
   switch can't. The boundary exemption applies only when the output format
   belongs to a *different* package than the cased types — there, the finding is
   limited to shrinking the switch to pure dispatch, or to one value per case.
   Error-type matching and decode/unmarshal of foreign types are not this pattern.

3. **Does a default branch (or trailing `else`) handle "unknown kind" away from the boundary?**
   Detect: judgment
   Detection: for each switch found in Q1, check the default arm for an error or
   exception carrying an unknown-kind message.
   Violation: unknown-kind errors deep in the call graph — the maybe-unknown concept
   leaked past construction; dispatch should have been chosen at `ParseX`.

4. **Does a boolean parameter select between behaviors?**
   Detect-grep: `\b(is|use|with|enable|skip)[A-Za-z_]*:? (bool|boolean)\b|\b(bool|boolean) (is|use|with|enable|skip)[A-Za-z_]*\b`
   Detection: in the changed files, find function signatures with a boolean
   parameter named like `is*`, `use*`, `with*`, `enable*`, `skip*`; check whether
   the function branches on it near the top.
   Violation: a flag argument whose branches share little code — Split Flag Argument.

5. **Inverse — is a NEW dispatch abstraction in the diff unearned?**
   Detect: judgment
   Detection: for each new interface/strategy map in the diff, count production
   implementations/entries and the number of sites the old conditional occupied
   (`git log -p` or the pre-diff file).
   Violation: one switching site with trivial variance replaced by an interface —
   score it (R1 scorecard); if LOW, the finding is the *extraction*, and the fix is
   Keep the Single Exhaustive Switch. An interface whose second implementation exists
   only in tests is an R6 violation, not a dispatch win.

6. **Do the variants hold an answer that another module owns?**
   Detect: judgment
   Detection: for each type family in the scope (types that share a base, an interface
   or a union, error types too), list the fields, properties and methods that two or more
   variants set to different answers. A default on the base counts as one. For each,
   find the readers and ask: whose change would change this answer? Strong leads: the
   name contains the noun of another module (`ticketQueue` on a build failure),
   all readers are in one other file or package, or an import exists only for this member.
   Violation: another module's rules decide the answer, and you can name that module.
   The fix is Move the Answer to Its Owner. Report the family once, with all its lines.
   An answer that changes with the variant is not a finding, also when only another
   module reads it. A finding of Q1 or Q2 must pass the same test: never propose a
   member that this question would report. One table over a closed type in the owner's
   module, with the default that the owner chose, is not a finding of Q1, Q2 or Q3.
   Two or more sites that inspect a raw string or number stay one Q1 finding: list
   every site, and parse the value once at the boundary.
