1. **Can the type exist in an invalid state?**
   Detect: judgment
   Detection: for each new/changed type with invariants,
   `grep -rn '<Type>{' --include='*.go' . | grep -v _test.go` for literal
   construction outside its own file; check whether invariant-bearing fields are
   exported.
   Violation: any literal-construction site or exported invariant-bearing field
   gives callers a path around the constructor.

2. **Do methods re-check what the constructor should guarantee?**
   Detect-grep: `if [a-z][a-zA-Z]*\.[a-zA-Z]+ == nil|if len\([a-z][a-zA-Z]*\.[a-zA-Z]+\) == 0`
   Detection: hits inside method bodies.
   Violation: a method validating its own receiver's fields — the check belongs in
   the constructor. Decide which fix by asking whether the field is required or
   optional: a required collaborator is rejected in the constructor (Hoist method
   checks); an optional one (logger, sink, clock, metrics) gets a Null Object
   default there instead (Introduce Null Object, R11) — name both moves in the
   finding when the code does not say which the field is.

3. **Does a constructor re-validate a composed self-validating type?**
   Detect: judgment
   Detection: read each `NewX`/`ParseX` in the diff; for every parameter whose type
   has its own constructor, grep the body for checks on that parameter.
   Violation: re-validating a value that could only ever exist valid.

4. **Does the type rely on upstream validation?**
   Detect-grep: `[Cc]aller must|[Aa]ssumes valid|[Aa]lready validated|[Dd]efensive|[Rr]e-?check` files=all
   Detection: also flag exported fields consumed by logic in a package that defines no
   constructor for the type.
   Violation: any invariant enforced — or merely documented — outside the type
   itself; a value re-validated after the point that validated it (a "defensive
   re-check") is the same finding, the invariant living in two places and in neither
   type.

5. **Does anything return or accept nil as a value?**
   Detect-grep: `return nil$|return nil, nil|return ([[:alnum:]_.]+[{][}]|nil|""|0), false$`
   Detection: exempt `return nil, err` and `return val, nil`. A zero value with `false`
   is a lead for the check of the callers below, not a finding on its own.
   Also read the callers of each function that builds or classifies a value from its
   argument and returns `nil` or `false` when the argument does not qualify. One caller
   skips the `false` and another caller turns it into an error: this is a finding, even
   when the signature declares the absence. Name both callers. The fix is Separate
   Failure from Absence: a predicate for the caller that skips, and a constructor that
   fails for the caller that needs the value. A lookup in stored data (a map, a store) is exempt.
   Violation: nil returned for a non-error value, or a function nil-checking a
   parameter instead of the value being guaranteed by construction.

6. **Does any call site pass a nil literal as a non-error argument?**
   Detect-grep: `\(nil[,)]|, nil[,)]`
   Detection: exempt error
   positions (`return X, nil`), comparisons (`== nil`, `!= nil`), and stdlib
   idioms where nil is the documented sentinel (`http.NewRequest(..., nil)` for
   a bodyless request, marshaling a nil slice/map).
   Violation: nil passed where a value is expected. Q5 catches the return side
   and Q2 catches the callee that defends; this catches the caller when the
   callee does neither and simply panics later. Fix on the callee's side: make
   nil unrepresentable — a concrete non-pointer parameter, a validating
   constructor that rejects nil (see the UserService example above), or, for an
   optional collaborator, a Null Object default so the caller never has a reason
   to pass nil (`NewReporter(sink, nil, nil)` is the smell; R11).
