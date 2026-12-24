# R7 — Test Placement

## Principle

Every behavior is tested at the lowest rung of the composition ladder that contains
it: rung 0 is pure leaf types (unit tests with literal inputs, 100% coverage, public
API only, imported as a consumer would); each rung above adds exactly one real production
layer; only the true external boundary is ever faked. Orchestrating types get
integration-style tests that cover the seams between their real collaborators — some
overlap with leaf coverage is fine; leaf behavior tested *only* from above is not. On
a leaf type, coverage is the floor and the mutation score is the claim: a leaf's
tests must fail when its logic is changed, and a mutant that survives them is a
missing row, dead logic or an equivalent mutant. An I/O type reads or writes a data source: a database, a
file, a server. It gets 100% coverage at the rung that adds its layer, error paths
included, and no mutation run.

## Why

A behavior tested above its lowest rung pays for machinery the behavior doesn't
need: big-object construction, harnesses, fakes — and when it fails, the failure
points at the orchestration, not at the leaf that owns the bug. Tested at its rung,
the same behavior is a table of literals that pinpoints its owner. The placement
rule is also the enforcement arm of the design rule: if a leaf behavior *cannot* be
tested with literals, the logic is trapped in an orchestrator and R1/R3 extraction
is owed (`R1-primitive-obsession.md` Stage 3 shows the payoff — a K8s fixture test
collapsing into a slice-literal test). Discipline inside the tests matters for the
same reason: a conditional inside a table case means one case is really two, and a test
asserting on a fake's internals verifies the double, not the system. Line coverage
cannot tell either of those apart from a real test: a table that runs every line and
asserts nothing scores 100%. Mutation testing checks the claim coverage only
implies — flip a comparison, negate a branch, drop a statement, and rerun the suite;
a mutant the suite lets live marks logic no test pins down. It is worth its
runtime exactly where the logic is: rung 0, where the tests are literal tables and
the suite is fast. Orchestrators are not mutated; their seams are covered by wiring,
and a mutation run over them pays the harness cost per mutant for findings that
belong to a leaf anyway. I/O types are not mutated either. Each mutant reruns a
suite that starts a real database or server, so one run takes seconds per mutant
and times out more often. Most of their mutants sit on error branches, and the tools
do not mutate query text or config strings. Coverage of each error path is the check
there. The full
composition ladder and harness patterns live in @testing; this rule is the placement
and review contract.

## Canonical example

### Before — anti-patterns stacked

```text
# same module as the code under test — can reach privates
testValidateEmailInternal():                 # testing a private
    assert validateEmailInternal("test@example.com")

testCreateUser():                            # doubles instead of collaborators
    mockRepo = Mock()
    mockRepo.save.returns(ok)
    service = UserService(repo = mockRepo)   # literal construction, no constructor
    service.createUser("123", "test@example.com")
    mockRepo.save.assertCalled()             # asserts on the fake, not on behavior

testAsyncOperation():
    startAsyncWork()
    sleep(100 ms)                            # flaky
    assert workCompleted
```

### After — right rung, real collaborators, observable behavior

```text
# imported as a consumer would — public API only
testService_CreateUser():
    repo = user.newInMemoryRepository()      # real implementation, fake data
    emailer = user.newTestEmailer()
    service = user.newUserService(repo, emailer)   # fails → the test fails here

    service.createUser(testUser)
    retrieved = service.getUser(testUser.id) # verify via public API
    assert retrieved.email == testUser.email

testAsyncOperation():
    done = an event the work signals when it finishes
    startAsyncWork(then: done.set())
    assert done.wait(timeout = 1 s)          # a timeout, never a fixed pause
```

Email validation itself is a leaf behavior — it belongs one rung down, as a unit
test on `parseEmail` with literal strings, not inside the service test and not as a
private-function test.

## Design guidance

- **Leaf types (rung 0)**: 100% unit coverage; constructed only through their public
  constructors; inputs are literals; imported as a consumer would, so privates are
  unreachable.
  Most of the codebase's logic should live here (`R1-primitive-obsession.md`).
- **Mutation score on leaf types only**: once a pure logic leaf's tests cover it, run
  the mutation tool over that leaf's package — never over orchestrators, the top rung or
  the whole module — and triage every survivor: a *missing row* (add the literal that
  tells the mutant from the original), *dead logic* (you can delete the mutated code
  and no result changes — delete it), or an *equivalent mutant* (the code is
  necessary, but the mutant gives the same result for every input — note it in the
  test file, once, with the reason). An equivalent mutant stays alive, and that is a
  correct end state. Never rewrite production code to remove it: the rewrite
  changes good code for the tool, and the tests prove nothing more. No survivor is
  left untriaged; scope the run to the leaf packages the change touched so it
  stays as fast as the tables it checks.
- **Mutation mechanics**: the repository's mutation testing tool, configured once
  and pointed at leaf packages only; run it after the leaf's tests are green and
  after each fix that kills a survivor; a threshold in CI, where the repository has
  one, is set per leaf package, never module-wide. The tool is installed the way the
  repository installs its other tools: a target in the task runner the repository
  already has (Taskfile, Makefile) installs a pinned version and runs it over one
  leaf package; where there is no task runner, the developer runs the local install
  command. `/ldd-setup` recommends this install. When the tool is not installed at the time of a check, do not install it and do
  not propose it: do the hand check, and write the `mutation-not-run` row with the
  cause `not installed; run /ldd-setup`.
  Never read a run that did not execute as a pass.
  When the language has no maintained mutation tool, or the tool is not installed,
  the check is done by hand and stays cheap because a
  leaf is small: for every comparison in the leaf the table holds a row at the
  boundary value and one just past it, for every boolean condition a row on each
  side, and a suspected gap is confirmed by flipping the operator, running the
  leaf's tests, and putting it back — green tests mean a survivor.
  A mutation run targets only a pure logic leaf. A pure logic leaf does no I/O
  (network, files, environment variables, clock), and its tests call it with literal
  inputs. Never run the tool over a package or module that does I/O. When a package
  holds a juicy pure type and I/O code, move that type and the code it calls to its
  own leaf first (R4). A private function that only the I/O code calls stays.
  The actor that tried the tool writes each run that did not execute to the deferral
  ledger, also when it did a hand check instead, and reads the exit code. That actor is the testing skill, or the main agent
  when it runs the tool itself on `/ldd-quickfix`. The call:

```bash
bash <this rule file's directory>/../scripts/ldd-ledger.sh add mutation-not-run <<'ROW'
<leaf> — <why the run did not execute>
ROW
```

- **I/O types**: a type that reads or writes a data source (a database, a file, a
  server) gets 100% coverage at the rung that adds its layer, through its public API,
  against the real layer in-process: an embedded database, a temp directory, an
  in-process server. Each error path that the type handles gets its own case, and the
  real fake makes the fault: a server that returns 500, a closed connection, a file
  that is missing. A branch that no real fake can reach (a failed row scan, a failed
  commit) stays uncovered, with a one-line comment at the branch that says why. Never
  add a test-only interface to reach it (`R6-test-only-interfaces.md`). No mutation
  run: put the logic that needs one in a leaf.
- **Error paths of an adapter and an edge**: each translation an adapter makes (a
  foreign failure into a domain kind) and each row of the edge's kind-to-response
  mapping has its own case. The adapter's cases assert the kind and that the foreign
  error cannot be matched; the edge's cases assert the status and the public message,
  and that the error's text is not in the response (`R13-error-invariants.md`).
- **Orchestrating types**: integration-style tests wiring real collaborators — real
  store over an embedded DB, real client against an in-process HTTP server — never
  interface-injected doubles (`R6-test-only-interfaces.md`). They cover the seams;
  overlapping a leaf's happy path while doing so is acceptable.
- **Fake only the true external boundary** — the API you don't control — and fake it
  with a real server speaking the real protocol, wired via URL/config.
- **Complexity 1 inside every test case**: no if/else, no switch. A success-or-error
  flag in one table is the canonical violation — it folds success and error cases
  into one table and pays with a conditional. Split into a success function and an
  error function.
- **The urge to test a private is a placement signal**, never a license. With an R1
  score of 0–3, test the helper through the parent's public API. With 4 or more, the
  helper deserves its own package (`R4-helper-placement.md`), where its public API is
  legitimately testable.
- **Mechanics**: name every table field; no fixed pauses — wait on the event; test
  suites and fixtures only for real infrastructure setup, not plain unit tests; the
  repository's own test framework, never a second one.
- Full ladder, harness patterns, and dependency levels (in-memory → binary →
  containers): @testing.

## Fix pattern

- **Move the behavior down a rung**: rewrite the big-object test as a leaf unit test
  with literal inputs; if the leaf doesn't exist yet, that is an R1/R3 extraction
  first (`../examples/storify-leaf-type.md` shows the pair). When an
  internal leaf with an R1 score of 4 or more is in a package that does I/O,
  apply "Split the pure leaf out of an
  I/O package" (`R4-helper-placement.md`) first.
- **Split Success and Error Tables**: one function asserting values, one asserting
  errors — complexity 1 in both.
- **Kill the surviving mutant**: add the table row whose literal input distinguishes
  the mutant from the original. When no input can, delete the mutated code only if no
  result changes without it: it was dead. In all other cases the mutant is
  equivalent: leave the production code as it is, and record why beside the tests.
- **Replace doubles with real collaborators**: delete the mock, wire the real
  dependency over fake data (`R6-test-only-interfaces.md`; @testing for harnesses).
- **Replace sleep with synchronization**: an event, channel or wait primitive with a
  timeout, never a fixed pause.
- **Delete private-function tests**: cover the function through the parent's public
  API. A juicy private type moves instead (`R4-helper-placement.md`).

## Falsifying questions

Answer each with evidence (`file:line`, command output) — never a bare verdict.

Test files are the ones the repository's test runner picks up (`*<test-file suffix>`, a
`tests/` directory, or whatever the repository uses); build each search over them.

1. **Does any test case body contain a conditional?**
   Detect-grep: `\b[Ww]ant_?[Ee]rr(or)?\b|\b[Ee]xpect_?[Ee]rr(or)?\b|\b[Ss]hould_?[Ff]ail\b` files=test
   Detection: search the test files for `if`/`switch`/`match` inside a test function
   or a parametrized case, and for a success-or-error flag in a case table
   (`expectError`, `shouldFail`, `raises` as a boolean column).
   Violation: any conditional inside a case, or a boolean expect-error field —
   success and error cases are fused; split the functions.

2. **Does any test reach past the public surface?**
   Detect: judgment
   Detection: find test files that import or declare themselves inside the package
   under test rather than importing it as a consumer would (an in-package test, an
   import of a private module or an internal name).
   Violation: a test that can reach privates — move it to the consumer's side and
   test the public API.

3. **Does a test construct a big object to exercise a leaf behavior?**
   Detect: judgment
   Detection: read each new/changed test — compare the setup (fixtures, services,
   servers) against the assertion's subject; count setup lines vs. the one predicate
   actually checked.
   Violation: heavyweight construction whose assertions target logic a leaf type
   owns (or should own) — move the test down a rung, extracting the leaf if needed. When the leaf is a
   private type, it is Q4's finding: the fix moves the type to its own package (R4),
   not only the test. A private function that the moved type does not
   call stays where it is, pure or not: the test above covers it.

4. **Does a private leaf or a new public behavior have no direct test?**
   Detect: judgment
   Detection: for each new public method on a leaf type, search the test files for
   its name — is it exercised directly, or only through an orchestrator's test?
   Then search the changed source for internal types. Score each one with R1's scorecard. Read the scorecard in the same Bash call
   as the search: `sed -n '/^### Juiciness scoring/,/^### The over-abstraction trap/p'` over
   `R1-primitive-obsession.md` in this rule file's directory. Do not judge or report
   a helper with a score of 3 or less. A test that calls an internal name is a
   Q2 finding, not a direct test. Old internal types in a touched file are in
   scope. A private function is not a finding: it is fine where it is.
   Violation: leaf behavior with no direct test, in any package or module. This
   applies to a public method of a leaf type and to an internal type
   with a score of 4 or more. The usual test above it builds a server, files, a
   database or a rendered tree. Fix a public method: add the rung-0 test; the
   orchestrator test keeps only the seam. Fix an internal leaf in a package that
   does I/O with R4's "Split the pure leaf out of an I/O package". Fix one in a package
   with no I/O with "Promote to feature sub-package (rung 2)". Move only the type and
   the code that it calls. Name the type alone in the finding. A private function that
   only the I/O code calls stays private in the parent. Then add the rung-0 test.

5. **Does a test assert on a fake's internals rather than observable behavior?**
   Detect-grep: `[Aa]ssert(_?[Cc]alled|_?[Ee]xpectations|_?[Aa]ny_?[Cc]all|_?[Hh]as_?[Cc]alls)|\.call_count|\.mock_calls|\.calls\b` files=test
   Detection: search the test files for the mocking library's verification calls
   (`assertExpectations`, `assertCalled`, `assert_called_with`, `.calls`); also flag
   assertions reading fields of a test double instead of querying the system under
   test.
   Violation: the test verifies the double — assert on real state via the public API
   (and the double itself is likely an R6 finding).

6. **Does any test sleep to synchronize?**
   Detect-grep: `\b[Ss]leep\(` files=test
   Detection: search the test files for the language's sleep call (`time.Sleep`,
   `time.sleep`, `setTimeout`, `Thread.sleep`).
   Violation: any hit — replace with an event, channel or wait primitive with a
   timeout.

7. **Does a mutant survive a leaf type's tests?**
   Detect-grep: `(<=?|>=?) *('.'|-?[0-9]+)|\b[Ll]en\([^)]*\) *(<=?|>=?|==|!=)`
   Detection: in a review, never run the mutation tool, also when it is installed. A
   review runs no tests. Do the hand check: list the leaf's comparisons and
   boolean conditions, check the table for a row at each boundary value and on each
   side of each condition, and name the row that is missing. Flip no operator.
   Outside a review, for each new or changed leaf type, run the repository's mutation
   testing tool over that leaf's package only (the mechanics bullet names the tool
   and the command) and read its list of survivors; skip orchestrators, the top
   rung and any package that does I/O. Judge a private type inside such a package
   with Q4. Do not skip it. A private function there gets no run and no finding. Code that does I/O gets no
   mutation run, no `did not execute` line and no finding. A tool the language has but the machine
   lacks is not installed and not proposed: the run did not execute, the hand check
   applies, and the finding names `/ldd-setup` for the install. Outside a review without any tool, do the
   same hand check, and hand-flip any operator whose rows are missing
   (`<` to `<=`, `>` to `>=`, a condition negated), run the leaf's tests, revert.
   When the tool run did not execute for a leaf, the receipt says so on its own line:
   `R7 Q7: mutation run did not execute — <leaf>`. A hand check does not replace the tool: when the
   language has a mutation tool and it did not run, the line and the
   `mutation-not-run` ledger row are written, also after a hand check. Only a language
   with no mutation tool takes the hand check alone, with no such line.
   On a whole-repository review this question is not judged: a mutation run or a
   hand check over every leaf does not fit a hunter's budget. The receipt reads
   `R7 Q7: <hits> hit(s) → per-leaf, not judged`, R7's tally takes the partial form,
   and the `not reached:` line names the three leaf directories with the most hits,
   each as the review that judges it: `R7 Q7: /ldd-review <dir>`. On a
   scoped review the question is judged in full.
   Violation: any survivor on a leaf type that is not recorded as equivalent — a
   missing table row or dead logic; name the mutant (file, line, operator) and the
   row that would kill it.
