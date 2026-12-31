1. **Is a symbol exported only so tests can reach it?**
   Detect: judgment
   Detection: for each newly exported func/type,
   `grep -rn '<Symbol>' --include='*.go' . | grep -v _test.go` — count non-test
   references outside its defining file.
   Violation: zero production call sites outside the package while `*_test.go`
   references exist — it was exported for tests; demote (rung 1) or promote
   (rung 2/3). An exported helper of the feature package that no code outside the
   package calls is the same finding, with or without test references. Score it: 4
   or more → a nested package (rung 2); 0–3 → unexport it (rung 1). A constructor
   of an API type, a function that builds and returns it, is not a helper.

2. **Are unexported helpers tested directly?**
   Detect-grep: `^package [a-z][a-z0-9]*$` files=test
   Detection: a test file whose package line lacks the `_test` suffix is an internal
   test package; grep those files for calls to lowercase functions
   defined in the package. An `export_test.go` file with a `var X = x` alias of a
   private name is a direct test of a private name too.
   Violation: any direct test of a private helper. The urge is a signal to score
   the helper on R1's scorecard. A score of 0–3 keeps it private: delete the direct
   test and cover the helper through the parent's public API (rung 1). A
   score of 4 or more gives a helper type its own package (rung 2 or 3). A private function stays
   private at any score: delete the direct test and cover it through the parent's public API.

3. **Does a new shared package have a role name?**
   Detect-path: `(^|/)(internal/)?pkg/(util|utils|helpers|helper|common|shared|misc)/`
   Detection: any scope path inside a role-named shared package.
   Violation: any hit — packages are named for a domain vocabulary, never a role.

4. **Is a new shared package a single noun rather than a vocabulary?**
   Detect: judgment
   Detection: `grep -c '^type [A-Z]' internal/pkg/<name>/*.go` and ask whether
   plausible domain siblings exist under the name.
   Violation: a package named after its one type (`kubeport`) with no room for
   siblings — fold into a vocabulary package (`networking`) or keep at rung 1/2.
   A rung-2 package nested under its feature is not judged by this question.

5. **Did feature policy leak into a shared package?**
   Detect: judgment
   Detection: grep the shared package for feature-owned literals and constants, e.g.
   `grep -rn '"weka-' internal/pkg/`.
   Violation: any feature-specific literal or preference decision inside a
   domain-generic package — policy stays in the feature (Stage 2 of
   `R1-primitive-obsession.md`).

6. **Does a changed function envy another type's data?**
   Detect: judgment
   Detection: for each changed function/method, count field/method accesses per
   value: `grep -o '<recv>\.[a-zA-Z]*' <func body> | sort | uniq -c` versus the same
   count for its most-touched parameter or field. A parameter that is a map or
   slice is accessed by `[`, comma-ok lookup, `len(` and `range` rather than by
   field; count those the same way.
   Violation: accesses on one foreign value outnumber accesses on the receiver (or
   on all local data, for a free function) and the foreign type is yours to extend —
   Move Method to the Envied Type, then re-place via the ladder. A function that
   merely *reads* a foreign DTO once to adapt it at a boundary is not envy.

7. **Does added code fit its function, type, file and package name?**
   Detect: judgment
   Detection: list each func, type, const, field and import that the diff
   adds. In a whole-repository review, list the names that each file declares. For
   each one, say its subject in one noun, then read the names of its function,
   receiver type, file and package. Ask at each level: would a reader who sees only this name
   expect this code here? Strong leads: a name that
   contains the noun of another file (`ticketSummaryMax` in `build.go`), a const that
   copies a limit of another file, an import that only the added code uses.
   Violation: "no" at one level, and you can name the better place or the better name.
   Give the container's name, the code that does not fit, and that better place or
   name: the fix is Move to the Owner, Rename the Container or Split the Container.
   With no better place or name there is no finding. Report code of one subject in one
   file once, with all its lines. A private helper with no subject of its own is not a
   finding, and code that connects two sides in an entry point or in an adapter named
   for them is not one. A layer or role name is Q3's finding or R5 Q1's.
