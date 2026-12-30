1. **Is a symbol public only so tests can reach it?**
   Detect: judgment
   Detection: for each newly public function/class (no leading underscore, or newly
   listed in `__all__`),
   `grep -rn '<Symbol>' --include='*.py' . | grep -v 'test_\|_test.py\|conftest'` —
   count non-test references outside its defining module.
   Violation: zero production call sites outside its defining module while test
   files reference it — it was made public for tests; demote (rung 1) or promote
   (rung 2/3).
   A function that builds and returns an API type is that type's constructor, not a
   helper. Do not report it.

2. **Are `_private` helpers tested directly?**
   Detect-grep: `import _[a-z]|from [a-z_.]+ import .*\b_[a-z_]+|\._[a-z_]+\(` files=test
   Detection: an import of a `_private` name, or a call through `obj._helper(...)` in a test
   body. `monkeypatch.setattr(mod, "_helper", ...)` is the same reach with a
   different verb.
   Violation: any direct test of a private helper. The urge is a signal to score
   the helper on R1's scorecard. A score of 0–3 keeps it private: delete the direct
   test and cover the helper through the parent's public API (rung 1). A
   score of 4 or more gives a helper type its own package: a sub-package of the feature
   (rung 2), or a top-level package (rung 3). A private function stays
   private at any score: delete the direct test and cover it through the parent's public API. The underscore is a convention, not a
   wall: the test runs, and that is why the question is asked.

3. **Does a new shared package have a role name?**
   Detect-path: `(^|/)(util|utils|helpers|helper|common|shared|misc)(\.py|/__init__\.py)$`
   Detection: any scope path that is a role-named module or package.
   Violation: any hit — `utils.py` and `common.py` are the Python spelling of the
   role-named package; modules are named for a domain vocabulary, never a role.

4. **Is a new shared package a single noun rather than a vocabulary?**
   Detect: judgment
   Detection: `grep -cE '^class [A-Z]' <package>/*.py` and ask whether plausible
   domain siblings exist under the name.
   Violation: a package named after its one type (`kubeport/`) with no room for
   siblings — fold into a vocabulary package (`networking/`) or keep at rung 1/2.
   A rung-2 sub-package nested under its feature is not judged by this question.

5. **Did feature policy leak into a shared package?**
   Detect: judgment
   Detection: grep the shared package for feature-owned literals and constants, e.g.
   `grep -rn '"weka-' <shared package>/`.
   Violation: any feature-specific literal or preference decision inside a
   domain-generic package — policy stays in the feature (Stage 2 of
   `R1-primitive-obsession.md`).

6. **Does a changed function envy another type's data?**
   Detect: judgment
   Detection: for each changed function/method, count attribute accesses per value:
   `grep -oE '\bself\.[a-zA-Z_]+' <func body> | sort | uniq -c` versus the same
   count for its most-touched parameter (`grep -oE '\b<param>\.[a-zA-Z_]+'`). A
   parameter that is a `dict`, `list` or `tuple` is accessed by `[`, `.get(`, `in`,
   `len(` and `for … in` rather than by attribute; count those the same way.
   Violation: accesses on one foreign value outnumber accesses on `self` (or on all
   local data, for a free function) and the foreign type is yours to extend — Move
   Method to the Envied Type, then re-place via the ladder. A function that merely
   *reads* a foreign DTO once to adapt it at a boundary is not envy.

7. **Does added code fit its function, type, file and package name?**
   Detect: judgment
   Detection: list each function, class, constant, attribute and import that the diff
   adds. In a whole-repository review, list the names that each file declares. For
   each one, say its subject in one noun, then read the names of its function,
   class, module and package. Ask at each level: would a reader who sees only this name
   expect this code here? Strong leads: a name that
   contains the noun of another module (`_TICKET_SUMMARY_MAX` in `build.py`), a
   constant that copies a limit of another module, a class attribute that only another
   module's output reads, an import that only the added code uses.
   Violation: "no" at one level, and you can name the better place or the better name.
   Give the container's name, the code that does not fit, and that better place or
   name: the fix is Move to the Owner, Rename the Container or Split the Container.
   With no better place or name there is no finding. Report code of one subject in one
   file once, with all its lines. A private helper with no subject of its own is not a
   finding, and code that connects two sides in an entry point or in an adapter named
   for them is not one. A layer or role name is Q3's finding or R5 Q1's.
