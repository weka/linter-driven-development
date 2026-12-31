Build each search over the language's source files (`{{.SrcGlob}}`); "test files"
means the files the repository's test runner picks up (`*{{.TestGlob}}`, a `tests/`
directory, or whatever the repository uses).

1. **Is a symbol public only so tests can reach it?**
   Detect: judgment
   Detection: for each newly public function/type, search the non-test source files
   for references outside its defining file — count them.
   Violation: zero production call sites outside the package or module while test
   references exist — it was made public for tests; demote (rung 1) or promote
   (rung 2/3).
   A function that builds and returns an API type is that type's constructor, not a
   helper. Do not report it.

2. **Are {{.Unexported}} helpers tested directly?**
   Detect: judgment
   Detection: find test files that can reach non-public symbols (an in-package test,
   an import of a private module, a test that reaches past the public surface), then
   search those files for calls to the package's non-public functions.
   Violation: any direct test of a private helper. The urge is a signal to score
   the helper on R1's scorecard. A score of 0–3 keeps it private: delete the direct
   test and cover the helper through the parent's public API (rung 1). A
   score of 4 or more gives a helper type its own package (rung 2 or 3). A private function stays
   private at any score: delete the direct test and cover it through the parent's public API.

3. **Does a new shared package have a role name?**
   Detect-path: `(^|/)(util|utils|helpers|helper|common|shared|misc)(/|\.[a-z]+$)`
   Detection: list the shared-library directories and match their names against
   `util`, `utils`, `helpers`, `helper`, `common`, `shared`, `misc`.
   Violation: any hit — packages are named for a domain vocabulary, never a role.

4. **Is a new shared package a single noun rather than a vocabulary?**
   Detect: judgment
   Detection: count the public types the new package declares and ask whether
   plausible domain siblings exist under the name.
   Violation: a package named after its one type (`kubeport`) with no room for
   siblings — fold into a vocabulary package (`networking`) or keep at rung 1/2.
   A rung-2 package nested under its feature is not judged by this question.

5. **Did feature policy leak into a shared package?**
   Detect: judgment
   Detection: search the shared package for feature-owned literals and constants
   (a product or feature name inside a string literal, say `"weka-`).
   Violation: any feature-specific literal or preference decision inside a
   domain-generic package — policy stays in the feature (Stage 2 of
   `R1-primitive-obsession.md`).

6. **Does a changed function envy another type's data?**
   Detect: judgment
   Detection: for each changed function/method, count field/method accesses per
   value (occurrences of `<receiver>.` versus occurrences of `<parameter>.` in the
   body), for the receiver and for its most-touched parameter or field. A parameter
   that is a built-in container is accessed by index, lookup, membership test and
   loop rather than by field; count those the same way.
   Violation: accesses on one foreign value outnumber accesses on the receiver (or
   on all local data, for a free function) and the foreign type is yours to extend —
   Move Method to the Envied Type, then re-place via the ladder. A function that
   merely *reads* a foreign DTO once to adapt it at a boundary is not envy.

7. **Does added code fit its function, type, file and package name?**
   Detect: judgment
   Detection: list each function, type, constant, field and import that the diff
   adds. In a whole-repository review, list the names that each file declares. For
   each one, say its subject in one noun, then read the names of its function,
   type, file and package. Ask at each level: would a reader who sees only this name
   expect this code here? Strong leads: a name that
   contains the noun of another file (`ticketSummaryMax` in `build`), a constant that
   copies a limit of another file, an import that only the added code uses.
   Violation: "no" at one level, and you can name the better place or the better name.
   Give the container's name, the code that does not fit, and that better place or
   name: the fix is Move to the Owner, Rename the Container or Split the Container.
   With no better place or name there is no finding. Report code of one subject in one
   file once, with all its lines. A private helper with no subject of its own is not a
   finding, and code that connects two sides in an entry point or in an adapter named
   for them is not one. A layer or role name is Q3's finding or R5 Q1's.
