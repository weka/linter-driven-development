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

```python
from app.user.service import _validate_email_internal, UserService   # private import


def test_validate_email_internal() -> None:                # testing a private
    assert _validate_email_internal("test@example.com")


@patch("app.user.service.Repository")                      # a double instead of the collaborator
def test_create_user(repo_cls: MagicMock) -> None:
    svc = UserService(repo_cls.return_value)
    svc.create_user("123", "test@example.com")
    repo_cls.return_value.save.assert_called_once()        # asserts on the fake, not on behaviour


@pytest.mark.parametrize(
    ("raw", "expect_err"),                                  # success and error fused
    [("a@b.io", False), ("", True)],
)
def test_parse_email(raw: str, expect_err: bool) -> None:
    if expect_err:                                          # a conditional inside a case
        with pytest.raises(ValueError):
            Email.parse(raw)
    else:
        assert Email.parse(raw).domain == "b.io"


def test_async_operation() -> None:
    threading.Thread(target=do_async_work).start()
    time.sleep(0.1)                                         # flaky
    assert work_completed
```

### After — right rung, real collaborators, observable behaviour

```python
from app import user                                       # imported as a consumer would


def test_service_create_user(tmp_path: Path) -> None:
    repo = user.FileRepository(tmp_path / "users.json")    # real implementation, fake data
    emailer = user.RecordingEmailer()

    svc = user.UserService(repo, emailer)
    svc.create_user(TEST_USER)

    assert svc.get_user(TEST_USER.id).email == TEST_USER.email   # verify via the public API


@pytest.mark.parametrize(
    ("raw", "domain"),
    [pytest.param("a@b.io", "b.io", id="plain"), pytest.param("A@B.IO", "b.io", id="lower-cased")],
)
def test_parse_email_success(raw: str, domain: str) -> None:
    assert user.Email.parse(raw).domain == domain


@pytest.mark.parametrize("raw", [pytest.param("", id="empty"), pytest.param("no-at", id="no-at")])
def test_parse_email_error(raw: str) -> None:
    with pytest.raises(ValueError):
        user.Email.parse(raw)


def test_async_operation() -> None:
    done = threading.Event()
    threading.Thread(target=lambda: (do_async_work(), done.set())).start()

    assert done.wait(timeout=1.0), "timeout waiting for async work"
```

Email validation itself is a leaf behaviour — it belongs one rung down, as a unit
test on `Email.parse` with literal strings, not inside the service test and not as a
private-function test. The two `parametrize` tables are the split the rule asks for:
one function asserts values, one asserts the raise, and neither case body branches.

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
- **Mutation mechanics**: `mutmut run` with `[tool.mutmut]` in `pyproject.toml` listing
  the leaf packages under `paths_to_mutate` — never the whole `src/` tree — after the
  leaf's tests are green there and after each fix; `mutmut results` lists the
  survivors to triage and `mutmut show <id>` prints one mutant's diff. Mutation runs
  reuse the repository's pytest, never a second runner. `/py-ldd-setup`
  recommends the install: `mutmut` in the dev dependency group `pyproject.toml`
  already uses (`uv add --dev mutmut`, or the project's equivalent) and a `mutate`
  target beside `test` and `lint` in the repository's Taskfile or Makefile that runs
  `mutmut run && mutmut results`; with no task runner and no dev group,
  `pipx install mutmut` for the developer to run. When `mutmut` is not installed at
  the time of a check, do not install it and do not propose it: do the hand check,
  and write the `mutation-not-run` row with the cause `not installed; run
  /py-ldd-setup`. Never read a run that did not execute as a clean one.
  A mutation run targets only a pure logic leaf. A pure logic leaf does no I/O
  (network, files, environment variables, clock), and its tests call it with literal
  inputs. Never run the tool over a package or module that does I/O. When a package
  holds a juicy pure type and I/O code, move that type and the code it calls to its
  own leaf first (R4). A private function that only the I/O code calls stays.
  The actor that tried the tool writes each run that did not execute to the deferral
  ledger, also when it did a hand check instead, and reads the exit code. That actor is the testing skill, or the main agent
  when it runs the tool itself on `/py-ldd-quickfix`. The call:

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
- **Mechanics**: `pytest.param(..., id=...)` on every row so a failure names its
  case, and named tuple fields rather than positional tuples when a row carries more
  than two values; no `time.sleep` — `Event.wait(timeout)`, `Queue.get(timeout)` or an
  awaited future; fixtures only for real infrastructure setup (a temp directory, a
  fake server, a database), never to hide the literal a test should show; import the
  package as a consumer would (`from app import user`), never a `_private` name;
  success and error cases in separate `test_x_success`/`test_x_error` functions,
  never one table with an `expect_err` column and a branch on it.
- Full ladder, harness patterns, and dependency levels (in-memory → binary →
  containers): @testing.

## Fix pattern

- **Move the behavior down a rung**: rewrite the big-object test as a leaf unit test
  with literal inputs; if the leaf doesn't exist yet, that is an R1/R3 extraction
  first (`../examples/storify-leaf-type.md` shows the pair). When an
  underscore-prefixed leaf with an R1 score of 4 or more is in a package that does I/O,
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

1. **Does any test case body contain a conditional?**
   Detect-grep: `\b(expect_err|expect_error|should_fail)\b|raises: (bool|type)|pytest\.raises\(\w+\) if |^\s+(if|match) ` files=test
   Detection: a conditional inside a test function or a parametrized body, or a
   success-or-error column in the parameter table.
   Violation: any conditional inside a test function or a parametrized body, or a
   success-or-error column in the parameter table (an `expect_err` boolean, an
   expected exception type beside an expected value) — success and error cases are
   fused; split the functions.

2. **Does any test reach past the public surface?**
   Detect-grep: `^(from|import) .*\b_[a-z_]+|import _[a-z]|\._[a-z_]+\(` files=test
   Detection: imports of `_private` names, and calls through a private attribute.
   Violation: a test that imports or calls a `_private` name — the underscore is
   the package boundary in Python, and the test crossed it; import the package as
   a consumer would (`from app import user`) and test the public API.

3. **Does a test construct a big object to exercise a leaf behavior?**
   Detect: judgment
   Detection: read each new/changed test — compare the setup (fixtures requested
   in the signature, `conftest.py` fixtures, services, servers) against the
   assertion's subject; count setup lines vs. the one predicate actually checked.
   A fixture that builds the literal the test should show (`@pytest.fixture def
   port(): return Port("api", 8080)`) hides the input; a fixture for a temp
   directory or a fake server is real infrastructure.
   Violation: heavyweight construction whose assertions target logic a leaf type
   owns (or should own) — move the test down a rung, extracting the leaf if needed. When the leaf is a
   private type, it is Q4's finding: the fix moves the type to its own package (R4),
   not only the test. A private function that the moved type does not
   call stays where it is, pure or not: the test above covers it.

4. **Does a private leaf or a new public behavior have no direct test?**
   Detect-grep: `^\s*class _[a-zA-Z]`
   Detection: the hits are the underscore-prefixed classes of
   the scope's non-test files.
   Score each hit with R1's scorecard. Read the scorecard in the same Bash call as
   the hits: `sed -n '/^### Juiciness scoring/,/^### The over-abstraction trap/p'`
   over `R1-primitive-obsession.md` in this rule file's directory. A hit with a score
   of 3 or less is not a finding. Old underscore-prefixed types in a touched file are in scope. A private
   function is not a hit: it is fine where it is.
   A test that imports a hit is a Q2 finding, not a direct test.
   For each new public method on a leaf type, run
   `grep -rn '<method>' --include='test_*.py' --include='*_test.py' .` and look for a
   direct test.
   When the budget ends before every hit is scored, use the partial receipt:
   `R7 Q4: <judged> of <hits> hit(s) judged → <findings> finding(s)`. The
   `not reached:` line then names the three directories with the most hits that
   were not scored, each as `R7 Q4: /py-ldd-review <dir>`.
   Violation: a new public method of a leaf type with no direct test. Also, an underscore-prefixed class with a score of 4 or
   more and no direct test. This applies in any module. A test above it does not
   count. The usual test above it builds a server, files or a database.
   Fix a public method: add the rung-0 test. The orchestrator test keeps only the seam.
   Fix an underscore-prefixed leaf in a module that does I/O: use R4's "Split the pure leaf out of an
   I/O package". Fix one in any other module: use "Promote to feature sub-package
   (rung 2)". Move only the type and the code that it calls.
   Name the type alone in the finding. A private function that only the I/O code calls
   stays private in the parent. Then add the rung-0 test.

5. **Does a test assert on a fake's internals rather than observable behavior?**
   Detect-grep: `assert_called|assert_any_call|assert_has_calls|\.call_count|\.call_args|\.mock_calls|\.calls\b` files=test
   Detection: also flag assertions reading attributes of a fake instead of querying the
   system under test.
   Violation: the test verifies the double — assert on real state via the public API
   (and the double itself is likely an R6 finding: a `MagicMock` standing in for a
   collaborator that should have had a real in-memory implementation).

6. **Does any test sleep to synchronize?**
   Detect-grep: `time\.sleep\(|await asyncio\.sleep\([0-9.]*[1-9]` files=test
   Violation: any hit — replace with `Event.wait(timeout)`, `Queue.get(timeout)`,
   `Thread.join(timeout)` or an awaited future; an `await asyncio.sleep(0)` that
   yields the loop once is scheduling, not synchronization, and stays.

7. **Does a mutant survive a leaf type's tests?**
   Detect-grep: `(<=?|>=?) *('.'|-?[0-9]+|[a-zA-Z_.]*len\b)|\blen\([^)]*\) *(<=?|>=?|==|!=)` exclude-path=(^|/)handlers/,(^|/)__main__\.py$,(^|/)main\.py$,(^|/)cli\.py$
   Detection: in a review, never run the mutation tool, also when it is installed. A
   review runs no tests. Do the hand check: list the leaf's comparisons
   and boolean conditions, check the parametrize table for a row at each boundary
   value and on each side of each condition, and name the row that is missing. Open
   the leaf's test file for this, also when the file is outside the review's scope.
   Then read each error assertion of each leaf in scope, once per leaf file and not
   only where a hit row points. An assertion that matches only a word all the
   leaf's errors share (`match="tenant"`) cannot tell one error path from another, so
   a removed check or a changed message survives.
   Outside a review, run the tool for each new or changed leaf package, with `paths_to_mutate` under
   `[tool.mutmut]` naming that package only, `mutmut run` then `mutmut results`;
   skip orchestrators, the top rung and any module that does I/O. Judge a private type
   inside such a module with Q4. Do not skip it. A private function there gets no run and no finding. Code that does I/O gets no
   mutation run, no `did not execute` line and no finding. `mutmut` not installed: the run did
   not execute; do the hand check, and name `/py-ldd-setup` for the
   install. No survivors from a run that did not execute is not a pass.
   When the tool run did not execute for a leaf, the receipt says so on its own line:
   `R7 Q7: mutation run did not execute — <leaf>`. A hand check does not replace the tool: when the
   language has a mutation tool and it did not run, the line and the
   `mutation-not-run` ledger row are written, also after a hand check. Only a language
   with no mutation tool takes the hand check alone, with no such line.
   On a whole-repository review this question is not judged: a mutation run or a
   hand check over every leaf does not fit a hunter's budget. The receipt reads
   `R7 Q7: <hits> hit(s) → per-leaf, not judged`, R7's tally takes the partial form,
   and the `not reached:` line names the three leaf directories with the most hits,
   each as the review that judges it: `R7 Q7: /py-ldd-review <dir>`. On a
   scoped review the question is judged in full.
   Violation: any surviving mutant on a leaf module that is not recorded as
   equivalent — a missing parametrize row, an assertion on part of the message, or
   dead logic; name the mutant (`mutmut
   show <id>`) and the row that would kill it.
