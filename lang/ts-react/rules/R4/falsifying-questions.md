1. **Is a symbol exported only so tests can reach it?**
   Detect: judgment
   Detection: for each newly `export`ed function, hook or type
   (`grep -rn "export " <file>` lists the candidates),
   `grep -rln "import .*\b<Symbol>\b.* from '" --include='*.ts' --include='*.tsx' --exclude-dir=node_modules . | grep -v '\.test\.'`
   — count non-test importers outside its defining module.
   Violation: zero production importers while `*.test.ts`/`*.test.tsx` files import
   it — it was exported for tests; demote (rung 1) or promote (rung 2/3).
   `export function parseRetention` whose only importer is `parseRetention.test.ts`
   is the shape.
   A function that builds and returns an API type is that type's constructor, not a
   helper. Do not report it.

2. **Are module-private helpers tested directly?**
   Detect-grep: `__test|for test|@internal|^export \{|vi\.spyOn\(` files=all
   Detection: a non-exported name cannot be imported, so the reach leaves a trace:
   a re-export or a `__testing` bag added at the bottom of the module, a barrel
   `index.ts` that re-exports what the module kept private, and a `vi.spyOn` in a
   test on a module's internals through its namespace import — read what each
   `export {` block and each spy names.
   Violation: any direct test of a private helper. The urge is a signal to score
   the helper on R1's scorecard. A score of 0–3 keeps it private: delete the direct
   test and cover the helper through the parent's public API (rung 1). A
   score of 4 or more gives a helper type its own module (rung 2 or 3). A private function stays
   private at any score: delete the direct test and cover it through the parent's public API. The re-export is
   a convention the test runs through, and that is why the question is asked.

3. **Does a new shared module have a role name?**
   Detect-path: `(^|/)(util[^/]*|helpers|helper|common|shared|misc|lib)/|(^|/)(utils|helpers|common|constants)\.tsx?$`
   Detection: any scope path under a role-named directory, or a module of that
   name; a barrel `hooks/index.ts` that collects every hook is the same dumping
   ground with an `index` and is read by hand.
   Violation: any hit — `utils/strings.ts`, `utils/time.ts` and `common/constants.ts`
   are the TypeScript spelling of the role-named package; modules are named for a
   domain vocabulary, never a role.

4. **Is a new shared module a single noun rather than a vocabulary?**
   Detect: judgment
   Detection: `grep -cE '^export (interface|type|class|function|const) ' src/<name>/*.ts`
   and ask whether plausible domain siblings exist under the name.
   Violation: a module named after its one type (`src/kubeport/`) with no room for
   siblings — fold into a vocabulary module (`src/networking/`) or keep at rung 1/2.
   A rung-2 module nested under its feature is not judged by this question.

5. **Did feature policy leak into a shared module?**
   Detect: judgment
   Detection: grep the shared module for feature-owned literals and constants, e.g.
   `grep -rn "'weka-" <shared module>/`; a feature literal in a shared constants
   module (`common/constants.ts` holding `SNAPSHOTS_PAGE_SIZE`) is the same leak.
   Violation: any feature-specific literal or preference decision inside a
   domain-generic module — policy stays in the feature (Stage 2 of
   `R1-primitive-obsession.md`).

6. **Does a changed function envy another type's data?**
   Detect: judgment
   Detection: for each changed function or component, count property accesses per
   value: `grep -oE '\b<param>\.[a-zA-Z_]+' <function body> | sort | uniq -c` for its
   most-touched parameter or prop versus the same count for its own data (its
   state, its module's types). A parameter that is a `Record`, an array or a `Map`
   is accessed by `[`, `.get(`, `in`, `.length` and `for … of` rather than by
   property; count those the same way. A component reaching into another page's
   data shape — `pages/Alerts/AlertRow.tsx` walking
   `device.network.interfaces[0].addresses` from the Devices page's type — is the
   React form.
   Violation: accesses on one foreign value outnumber accesses on the function's
   own data and the foreign type is yours to extend — Move Method to the Envied
   Type (a function beside that type, or a selector on its hook), then re-place via
   the ladder. A component that merely *reads* a DTO once to render it at the
   boundary is not envy.

7. **Does added code fit its function, type, file and package name?**
   Detect: judgment
   Detection: list each function, hook, component, type, constant and import that the diff
   adds. In a whole-repository review, list the names that each file declares. For
   each one, say its subject in one noun, then read the names of its function,
   component, module and feature folder. Ask at each level: would a reader who sees only this name
   expect this code here? Strong leads: a name that
   contains the noun of another module (`TICKET_SUMMARY_MAX` in `build.ts`), a
   constant that copies a limit of another module, a prop or field that only another
   module's output reads, an import that only the added code uses.
   Violation: "no" at one level, and you can name the better place or the better name.
   Give the container's name, the code that does not fit, and that better place or
   name: the fix is Move to the Owner, Rename the Container or Split the Container.
   With no better place or name there is no finding. Report code of one subject in one
   file once, with all its lines. A private helper with no subject of its own is not a
   finding, and code that connects two sides in an entry point or in an adapter named
   for them is not one. A layer or role name is Q3's finding or R5 Q1's.
