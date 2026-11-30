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
   Score each hit with R1's scorecard. In the same Bash call as
   the hits, print the heading lines of `R1-primitive-obsession.md` in this rule file's
   directory with `grep -n '^### '`. Then read the scorecard with the Read tool, from
   `### Juiciness scoring` to the line before `### The over-abstraction trap`. A hit with a score
   of 3 or less is not a finding. Old underscore-prefixed types in a touched file are in scope. A private
   function is not a hit: it is fine where it is.
   A test that imports a hit is a Q2 finding, not a direct test.
   For each new public method on a leaf type, run
   `grep -rn '<method>' --include='test_*.py' --include='*_test.py' .` and look for a
   direct test.
   When the budget ends before every hit is scored, use the partial receipt:
   `R7 Q4: <judged> of <hits> hit(s) judged → <findings> finding(s)`. The
   `not reached:` line then names the three directories with the most hits that
   were not scored, each as `R7 Q4: /{{.CmdPrefix}}-review <dir>`.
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
   Detection: for each new or changed leaf package, with `paths_to_mutate` under
   `[tool.mutmut]` naming that package only, `mutmut run` then `mutmut results`;
   skip orchestrators, the top rung and any module that does I/O. Judge a private type
   inside such a module with Q4. Do not skip it. A private function there gets no run and no finding. Code that does I/O gets no
   mutation run, no `did not execute` line and no finding. `mutmut` not installed: the run did
   not execute; take the hand check below, and name `/{{.CmdPrefix}}-setup` for the
   install. No survivors from a run that did not execute is not a pass. In a read-only review,
   where no tests may run, take the hand check instead: list the leaf's comparisons
   and boolean conditions, check the parametrize table for a row at each boundary
   value and on each side of each condition, and name the row that is missing. Open
   the leaf's test file for this, also when the file is outside the review's scope.
   Then read each error assertion of each leaf in scope, once per leaf file and not
   only where a hit row points. An assertion that matches only a word all the
   leaf's errors share (`match="tenant"`) cannot tell one error path from another, so
   a removed check or a changed message survives.
   When the tool run did not execute for a leaf, the receipt says so on its own line:
   `R7 Q7: mutation run did not execute — <leaf>`. A hand check does not replace the tool: when the
   language has a mutation tool and it did not run, the line and the
   `mutation-not-run` ledger row are written, also after a hand check. Only a language
   with no mutation tool takes the hand check alone, with no such line.
   On a whole-repository review this question is not judged: a mutation run or a
   hand check over every leaf does not fit a hunter's budget. The receipt reads
   `R7 Q7: <hits> hit(s) → per-leaf, not judged`, R7's tally takes the partial form,
   and the `not reached:` line names the three leaf directories with the most hits,
   each as the review that judges it: `R7 Q7: /{{.CmdPrefix}}-review <dir>`. On a
   scoped review the question is judged in full.
   Violation: any surviving mutant on a leaf module that is not recorded as
   equivalent — a missing parametrize row, an assertion on part of the message, or
   dead logic; name the mutant (`mutmut
   show <id>`) and the row that would kill it.
