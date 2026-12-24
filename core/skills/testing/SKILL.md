---
name: testing
description: |
  Use when creating leaf types, after refactoring, during implementation, or when testing advice is needed.
  Automatically invoked to write tests for new types, or use as testing expert advisor.
  Covers the composition ladder from rung-0 unit tests to whole-system tests, with emphasis on real in-memory dependencies.
  Ensures 100% coverage on leaf types with public API testing.
allowed-tools:
  - Bash(bash *ldd-ledger.sh add *)
  - Bash(bash *ldd-ledger.sh show)
---

<objective>
Principles and patterns for writing effective {{.Lang}} tests.
Writes tests autonomously based on code structure and type design, and serves as testing expert advisor.

**Reference**: See `reference.md` for comprehensive testutils patterns and DSL examples.
</objective>

<quick_start>
{{include "skills/testing/quick-start.md"}}
</quick_start>

<when_to_use>
<automatic_invocation>
- **Automatically invoked** by @linter-driven-development in Phase 2's RED step — one failing test per behavior, placed by the composition ladder
- **Automatically invoked** by @refactoring when new isolated types are created
- **Automatically invoked** by @code-designing after designing new types
- **After creating new leaf types** - Types that should have 100% unit test coverage
- **After extracting functions** during refactoring that create testable units
</automatic_invocation>

<manual_invocation>
- User explicitly requests tests to be written
- User asks for testing advice, recommendations, or "what to do"
- When testing strategy is unclear (table-driven vs suites)
- When choosing between dependency levels (in-memory vs binary vs test-containers)
- When adding tests to existing untested code
- When user needs testing expert guidance or consultation
</manual_invocation>
</when_to_use>

<philosophy>
**Test only the public API**
- Import the package as a consumer would, so privates are unreachable
- Test types through their constructors
- No testing private methods/functions — the urge to unit-test an {{.Unexported}} helper directly is a signal to score the helper: with an R1 score of 0–3, test it through the parent's public API; with 4 or more, a helper type gets its own package, nested under the feature by default; a private function is always tested through the parent's public API (`../../rules/R4-helper-placement.md`). Never test privates.

**No mocks — and a type that only satisfies a production interface in a test IS a mock**
- A "fake" is a *real implementation with fake data* (embedded DB, in-process HTTP server, fake binary, temp dir) — NOT a type written to satisfy a dependency interface, and NOT a patched-in stand-in.
- Terminology: the banned "mock" is an interface-injected or patched-in double. The "in-memory mock servers" elsewhere in this skill are fakes in this sense — real servers speaking the real protocol with configurable fake data — and remain the recommended stand-in for external APIs you don't control (wired via URL/config, never via a production interface).
- Use in-memory implementations (fastest, no external deps), in-process HTTP test servers, temp files/directories, or the real dependency.
- **Orchestrators are tested by wiring their real collaborators** (real Store/Evaluator over embedded DB + in-process external services), never by injecting doubles.
- If you are tempted to add an interface so a test can inject a fake, stop — that interface is a test-only smell. Depend on the concrete type instead (see @code-designing and `../../rules/R6-test-only-interfaces.md`).

**Coverage targets**
- Rung 0 (leaf types): 100% unit test coverage, and no untriaged survivor when the
  mutation tool runs over the leaf's package, when the leaf is pure logic with no I/O
  (`../../rules/R7-test-placement.md`,
  Mutation score on leaf types only) — coverage is the floor, the mutation score the claim.
  A mutant that gives the same result for every input is equivalent. Note it beside the
  tests with the reason, and leave the production code as it is, also when the request
  says that no mutant may survive.
  When the mutation tool is not installed, never install it, not even to reach this
  bar: `/{{.CmdPrefix}}-setup` is the one place that recommends the install. Do the
  hand check R7's mutation mechanics describe instead (a row at each boundary and one
  just past it, a row on each side of each condition), and write the ledger row with
  the cause `not installed; run /{{.CmdPrefix}}-setup`.
  A run that did not execute is not a pass. Write it to the ledger, and read the exit
  code. Write each line of this call at the start of its line, with no indent:

```bash
bash <this skill dir>/../../scripts/ldd-ledger.sh add mutation-not-run <<'ROW'
<leaf> — <why the run did not execute>
ROW
```

- I/O types (a type that reads or writes a database, a file or a server): 100% coverage
  at the rung that adds their layer, each handled error path made by the real fake. A
  branch that no real fake can reach stays uncovered, with a comment that says why. No
  mutation run (`../../rules/R7-test-placement.md`, I/O types).
- Higher rungs (orchestrating types): cover the delta each rung adds — its seams and emergent behaviors
- Critical workflows: top-rung (system) tests

{{include "skills/testing/assertions.md"}}
</philosophy>

<composition_ladder>
Tests sit on a ladder of real composition, not a pyramid of layer percentages.

**Rung 0 — pure leaf types.** No I/O, no {{.Task}}s, no production dependencies.
Tests are plain constructions plus assertions: slice literals, value tables.
100% coverage is expected here — leaf types own most of the logic.

**Each rung above adds exactly one real production layer** — the real
implementation, never a mock. In-memory/in-process infrastructure counts as the
real layer: {{include "skills/testing/real-layer-examples.md"}}.

**Fake only the true external boundary** — the thing you genuinely cannot run
in-process (a third-party SaaS API, a hardware device). Everything inside the
boundary composes real.

**Placement rule: test each behavior at the lowest rung that contains it.** A
behavior expressible at rung 0 never gets tested through a rung-2 harness.

**Each rung tests its delta plus emergent behaviors**: the wiring/seams that rung
adds and behaviors that only exist through composition — not a re-test of
lower-rung logic (some overlap with leaf coverage is acceptable for orchestrators,
per `../../rules/R7-test-placement.md`).

The **top rung** is the whole system composed: black-box tests from `tests/` via
CLI/API, only the external boundary faked.

**Obligation table** — a template; adapt the rows per project and keep the adapted
table in the project docs:

| Kind of change | Owes a test at |
|---|---|
| New leaf type, or new behavior on one | Rung 0 |
| New seam between components X and Y | Rung 1 — the first rung containing the seam |
| New wiring through an infrastructure layer (queue, DB, RPC) | The rung that adds that layer |
| New externally observable behavior | Top rung |

The ladder is defined here; the placement review contract (falsifying questions)
lives in `../../rules/R7-test-placement.md`.
</composition_ladder>

<reusable_infrastructure>
{{include "skills/testing/reusable-infrastructure.md"}}
</reusable_infrastructure>

<workflow>

<unit_tests_workflow>
{{include "skills/testing/unit-tests-workflow.md"}}
</unit_tests_workflow>

<integration_tests_workflow>
{{include "skills/testing/integration-tests-workflow.md"}}
</integration_tests_workflow>

<system_tests_workflow>
{{include "skills/testing/system-tests-workflow.md"}}
</system_tests_workflow>

</workflow>

<key_patterns>
{{include "skills/testing/key-patterns.md"}}
</key_patterns>

<output_format>
{{include "skills/testing/output-format.md"}}
</output_format>

<testing_checklist>
{{include "skills/testing/checklists.md"}}
</testing_checklist>

<success_criteria>
{{include "skills/testing/success-criteria.md"}}
</success_criteria>
