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

```go
package user // same package — can reach privates

func TestValidateEmailInternal(t *testing.T) { // testing a private
    assert.True(t, validateEmailInternal("test@example.com"))
}

func TestCreateUser(t *testing.T) { // doubles instead of collaborators
    mockRepo := &MockRepository{}
    mockRepo.On("Save", mock.Anything).Return(nil)

    svc := &UserService{Repo: mockRepo} // literal construction, no constructor
    err := svc.CreateUser("123", "test@example.com")
    assert.NoError(t, err)
    mockRepo.AssertExpectations(t) // asserts on the fake, not on behavior
}

func TestAsyncOperation(t *testing.T) {
    go doAsyncWork()
    time.Sleep(100 * time.Millisecond) // flaky
    assert.True(t, workCompleted)
}
```

### After — right rung, real collaborators, observable behavior

```go
package user_test // external package — public API only

func TestService_CreateUser(t *testing.T) {
    repo := user.NewInMemoryRepository() // real implementation, fake data
    emailer := user.NewTestEmailer()

    svc, err := user.NewUserService(repo, emailer)
    require.NoError(t, err)

    err = svc.CreateUser(context.Background(), testUser)
    require.NoError(t, err)

    retrieved, err := svc.GetUser(context.Background(), testUser.ID) // verify via public API
    require.NoError(t, err)
    assert.Equal(t, testUser.Email, retrieved.Email)
}

func TestAsyncOperation(t *testing.T) {
    done := make(chan struct{})
    go func() { doAsyncWork(); close(done) }()

    select {
    case <-done:
    case <-time.After(1 * time.Second):
        t.Fatal("timeout waiting for async work")
    }
}
```

Email validation itself is a leaf behavior — it belongs one rung down, as a unit
test on `ParseEmail` with literal strings, not inside the service test and not as a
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
- **Mutation mechanics**: `gremlins unleash --timeout-coefficient 50 ./path/to/leaf` (go-gremlins, a Go mutation
  tester that swaps comparison operators, negates conditions, flips arithmetic and
  removes statements) over the leaf package, after `go test` is green there and after
  each fix; its report's `LIVED` lines are the survivors to triage, `KILLED` the rows
  that hold. In CI, `--threshold-efficacy` with the same `--timeout-coefficient` on that package only, never on `./...`, so
  orchestrator packages are not mutated. `/go-ldd-setup` recommends the install:
  a `mutate` target beside `test` and `lint` in the repository's Taskfile or Makefile
  that runs `go install github.com/go-gremlins/gremlins/cmd/gremlins@v0.6.0` and then
  `gremlins unleash --timeout-coefficient 50 ./<leaf>`; with no task runner, that `go install` line for
  the developer to run. Never substitute a different invocation. When `gremlins` is
  not on `PATH` at the time of a check, do not install it and do not propose it: do
  the hand check, and write the `mutation-not-run` row with the cause `not installed;
  run /go-ldd-setup`. The flag is necessary: gremlins gives each mutant a timeout of
  three times the duration of the coverage run, and on a fast host a mutant's own
  compile takes longer. When the repository runs gremlins without the flag, propose
  this `.gremlins.yaml` at the module root, two lines: `unleash:`, then
  `  timeout-coefficient: 50` indented under it. One line is not valid YAML, and
  gremlins ignores an invalid file with no message.
  A `Timed out:` count above 0 makes the run inconclusive: run the leaf once more with
  `--timeout-coefficient 100`. A mutant that timed out in one run only takes its
  status from the other run. For a mutant that times out in both runs, open the
  `file:line:col` of its `TIMED OUT` line. In the condition or the post statement of
  a `for` header, for example `i--` for `i++`, the mutant makes the loop run with no
  end: count it as killed. Anywhere else, two timeouts do not prove a loop with no
  end. The mutant is unresolved: write a `mutation-not-run` ledger row that names its
  type and `file:line`.
  `LIVED` and `NOT COVERED` lines are findings in every run.
  A loop mutant waits its full timeout, so run gremlins in the background or give the
  call a time limit of 10 minutes. A call that a time limit stops gives no result:
  run it again in the background.
  The run did not execute when there is no summary line, when every count is 0, or
  when no mutant was killed in either run and every mutant that ran timed out in both
  runs.
  gremlins never mutates an equality
  (`==`, `!=`) or a literal constant, so it cannot ask for the row where an element
  sorts below the needle or the row on the far side of a limit; the hand check's row
  at each boundary and one past it covers those two on purpose, not by accident.
  A mutation run targets only a pure logic leaf. A pure logic leaf does no I/O
  (network, files, environment variables, clock), and its tests call it with literal
  inputs. Never run the tool over a package or module that does I/O. When a package
  holds a juicy pure type and I/O code, move that type and the code it calls to its
  own leaf first (R4). A private function that only the I/O code calls stays.
  The actor that tried the tool writes each run that did not execute to the deferral
  ledger, also when it did a hand check instead, and reads the exit code. That actor is the testing skill, or the main agent
  when it runs the tool itself on `/go-ldd-quickfix`. The call:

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
- **Mechanics**: named struct fields in every table (the linter reorders fields);
  no `time.Sleep` — channels or wait groups; testify suites only for real
  infrastructure setup, not plain unit tests; `package foo_test` so privates are
  unreachable; success and error cases in separate `TestX_Success`/`TestX_Error`
  functions, never one table with a `wantErr bool`.
- Full ladder, harness patterns, and dependency levels (in-memory → binary →
  containers): @testing.

## Fix pattern

- **Move the behavior down a rung**: rewrite the big-object test as a leaf unit test
  with literal inputs; if the leaf doesn't exist yet, that is an R1/R3 extraction
  first (`../examples/storify-leaf-type.md` shows the pair). When an
  unexported leaf with an R1 score of 4 or more is in a package that does I/O,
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

1. **Does any `t.Run` body contain a conditional?**
   Detect-grep: `\bwantErr\b|^\s*(} else )?if (tt|tc|c|tst|test)\.|^\s*switch (tt|tc|c|test)\.` files=test
   Detection: a `wantErr` field, or a conditional on the table case inside a `t.Run`
   body.
   Violation: any conditional inside a case, or a `wantErr bool` field — success and
   error cases are fused; split the functions.

2. **Is any test in the internal package?**
   Detect-grep: `^package [a-z][a-z0-9]*$` files=test
   Detection: a test file's `package` line without the `_test` suffix.
   Violation: a test package without the `_test` suffix — it can reach privates;
   move to `pkg_test` and test the public API.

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
   Detect-grep: `^type [a-z]`
   Detection: the hits are the unexported types of the
   scope's non-test files.
   Score each hit with R1's scorecard. Read the scorecard in the same Bash call as
   the hits: `sed -n '/^### Juiciness scoring/,/^### The over-abstraction trap/p'`
   over `R1-primitive-obsession.md` in this rule file's directory. A hit with a score
   of 3 or less is not a finding. Old unexported types in a touched file are in scope. A private
   function is not a hit: it is fine where it is.
   An in-package test that calls a hit is a Q2 finding, not a direct test.
   For each new public method on a leaf type, run
   `grep -rn '<Method>' --include='*_test.go' .` and look for a direct test.
   When the budget ends before every hit is scored, use the partial receipt:
   `R7 Q4: <judged> of <hits> hit(s) judged → <findings> finding(s)`. The
   `not reached:` line then names the three directories with the most hits that
   were not scored, each as `R7 Q4: /go-ldd-review <dir>`.
   Violation: a new public method of a leaf type with no direct test. Also, an unexported type with a score of 4 or
   more and no direct test. This applies in any package. A test above it does not
   count. The usual test above it builds a server, files or a database.
   Fix a public method: add the rung-0 test. The orchestrator test keeps only the seam.
   Fix an unexported leaf in a package that does I/O: use R4's "Split the pure leaf out of an
   I/O package". Fix one in any other package: use "Promote to feature sub-package
   (rung 2)". Move only the type and the code that it calls.
   Name the type alone in the finding. A private function that only the I/O code calls
   stays private in the parent. Then add the rung-0 test.

5. **Does a test assert on a fake's internals rather than observable behavior?**
   Detect-grep: `AssertExpectations|AssertCalled|\.calls\b` files=test
   Detection: also flag assertions reading fields of a test double instead of querying the
   system under test.
   Violation: the test verifies the double — assert on real state via the public API
   (and the double itself is likely an R6 finding).

6. **Does any test sleep to synchronize?**
   Detect-grep: `time\.Sleep` files=test
   Violation: any hit — replace with channels/wait groups.

7. **Does a mutant survive a leaf type's tests?**
   Detect-grep: `(<=?|>=?) *('.'|-?[0-9]+|[a-zA-Z_.]*[Ll]en\b)|\b[Ll]en\([^)]*\) *(<=?|>=?|==|!=)` exclude-path=(^|/)cmd/,(^|/)main\.go$,(^|/)handlers/
   Detection: in a review, never run the mutation tool, also when it is installed. A
   review runs no tests. Do the hand check: list the leaf's comparisons and
   boolean conditions, check the table for a row at each boundary value and on each
   side of each condition, and name the row that is missing.
   Outside a review, run the tool for each new or changed leaf package:
   `gremlins unleash --timeout-coefficient 50 ./path/to/leaf | grep -E '^[[:space:]]*(LIVED|NOT COVERED|TIMED OUT)|Killed:|Not covered:|Timed out:'`;
   skip orchestrators, the top rung and any package that does I/O. Judge a private type
   inside such a package with Q4. Do not skip it. A private function there gets no run and no finding. Code that does I/O gets no
   mutation run, no `did not execute` line and no finding. `gremlins` not on `PATH`: the run
   did not execute; do the hand check, and name `/go-ldd-setup` for the
   install. An empty `LIVED` list from a run that did not execute is not a pass. A `Timed out:` count above 0 makes the run
   inconclusive: run the leaf once more as the mechanics bullet says, and read each
   `TIMED OUT` mutant from the two runs as it says. A
   `NOT COVERED` mutant is a finding, the same as a `LIVED` one: a missing test row.
   The run did not execute only when there is no summary line, when every count
   (`Killed:`, `Lived:`, `Timed out:`, `Not covered:`) is 0, or when neither run
   killed a mutant and every mutant that ran timed out in both runs. A mutant that
   times out in both runs outside a `for` header is unresolved, not killed.
   When the tool run did not execute for a leaf, the receipt says so on its own line:
   `R7 Q7: mutation run did not execute — <leaf>`. A hand check does not replace the tool: when the
   language has a mutation tool and it did not run, the line and the
   `mutation-not-run` ledger row are written, also after a hand check. Only a language
   with no mutation tool takes the hand check alone, with no such line.
   On a whole-repository review this question is not judged: a mutation run or a
   hand check over every leaf does not fit a hunter's budget. The receipt reads
   `R7 Q7: <hits> hit(s) → per-leaf, not judged`, R7's tally takes the partial form,
   and the `not reached:` line names the three leaf directories with the most hits,
   each as the review that judges it: `R7 Q7: /go-ldd-review <dir>`. On a
   scoped review the question is judged in full.
   Violation: any `LIVED` or `NOT COVERED` line on a leaf package that is not
   recorded as an equivalent mutant — a missing table row or dead logic; name the mutant (file,
   line, mutation) and the row that would kill it.
