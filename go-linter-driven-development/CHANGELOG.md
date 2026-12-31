# Changelog

All notable changes to the `go-linter-driven-development` plugin are documented here.
Format based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Changed

- **R4 is Code Placement.** Code must fit the name of each container around it: the
  function, the type, the file and the package. The new question 7 finds code of another
  subject, for example the length limit of a ticket in a build file. The fix moves the
  code to the owner of the subject, renames the container or splits it.
- **The design plan and the refactoring name the file.** Each placement line gives the
  target file and its subject. A refactoring checks the file name before it writes an
  extraction.
- **A long file gets no new code.** The design measures each file that the plan adds code
  to. A file over the length limit gets a split plan: its name becomes a package, and
  each group of its code becomes a file. The new code goes to the file of its group.
  R5 question 6 reports a diff that adds code to such a file.
- **The setup recommends a growth check for long files.** `check-file-growth.sh` fails when
  a file over the length limit gets longer than on the base branch. The setup copies it into
  the project, with a task and a CI step. A linter that reports new issues only misses this
  growth.
- **The setup reports `return nil, nil` and incomplete tables.** The recommended config
  enables `nilnil`, which reports a function that returns no value and no error. The setup
  proposes the map check of `exhaustive`, with the name that the project's version accepts.
- **R11 asks who owns the answer.** A variant holds only the answers that change with
  it. The new question 6 finds an answer that another module owns, for example a ticket
  queue on a build error. The fix moves it to one table in the module that owns it. A
  dispatch fix never adds such a member to a variant.
- **R2 finds one absent result with two meanings.** A function builds a value from its
  argument. One caller skips the absent result, and another caller reports an error for
  it. Question 5 reports it, and the fix is a predicate and a constructor that fails.

### Fixed

- **The review names the source files that it skips.** The scope script prints the path
  and the reason of the first 20 files, and `skipped.txt` in the bundle names them all.
  The report gives the count.

## [2.20.0] - 2026-12-29

### Added

- **The ship summary has a `Documentation:` line.** The line names the doc files that
  changed. When no doc file changed, or the documentation step did not run, the line
  gives the reason. Quickfix has no documentation step, so its summary has no such line.

## [2.19.2] - 2026-12-25

### Fixed

- **A review never runs the mutation tool.** R7 question 7 now starts with the hand
  check for a review: compare the boundaries in the code with the rows in the test
  table. The agent runs the tool only when it writes or fixes code.

## [2.19.1] - 2026-12-24

### Fixed

- **R7 leaves production code alone when a mutant is equivalent.** Some mutants give the
  same result as the original for every input, so no test can kill them. The agent notes
  such a mutant beside the tests, with the reason. It deletes code only when no result
  changes without that code.

## [2.19.0] - 2026-12-24

### Changed

- **The review of a slice stops after two INCREMENTAL rounds.** After the full review,
  the workflow and quickfix review the fixes two times at most. After the second round
  the agent fixes only the bugs that the round reports. Each other finding that remains
  is a ledger row that ends in `(open: round limit)`.
- **A request for a refactor always gets the review.** "Make X readable" or "remove the
  global" starts the full workflow, also when the refactoring skill gets the request
  first. The refactoring skill runs alone only when you name it, and its report then
  says that no review ran. The review runs for each slice that changed code, and the
  ship summary has a line for it. Only you, or the prompt that starts the run, can skip it.
- **The workflow has a test schedule.** One table says which tests run at each point. The
  agent does not repeat a run when no file changed after the last green run.
- **The agent checks the evidence of each review finding before it acts.** A finding that
  the code does not show is a `Disproved:` line in the ship summary. An objection that
  cites no evidence does not stop the work.

## [2.18.0] - 2026-12-18

### Added

- **An I2 rule per file for vertical slices.** In a vertical slice, a feature package
  holds its domain files beside its store and handler files. `ldd-lint.sh boundaries`
  prints one row per file. The layer map in `.ldd-lint.yaml` takes adapter and edge
  globs, and the doctor leaves those files out of the core. The boundaries reference
  shows the per-file form of the rule:
  depguard `files` with `!` globs, and a forbidigo path exclusion.
  An `infrastructure` item that ends in `$` names that module only.
- **A boundary-mapper agent.** Step 3b of lint-setup spawns one read-only agent. It
  maps the layers, finds the infrastructure modules and the I2 leads, and writes the
  full I2 and I1 rows of the agreement table. Each row holds its paths, the files it
  leaves out and its `file:line` examples.
- **lint-setup maps the error boundaries (step 3b).** Before the counts, the setup
  maps the layers from the code, records the house convention for errors (the error
  library, the wrapper, the logger and the failure policy, fail by default) and scans
  three leaks: an error's text sent to a client (R13 I1), an infrastructure error
  inspected above an adapter (I2) and an error inspected by its text (I5). Each leak
  class becomes a row of the setup table: the rule that catches it, filled with the
  repository's own paths, with examples and a count. Today's leaks are listed once,
  ranked, as work to track. A repository with no layers and no client skips the step.
  A headless run prints the map and the table, and edits nothing.
- **`ldd-lint.sh boundaries` and `ldd-lint.sh error-exposure`.** `boundaries` prints
  the import map (per package or module, each import and its origin) that the setup
  classifies. `error-exposure` is a tripwire for an error's default text written into
  a response, a status or a view; a log line never counts, and R13's review question
  judges the rest.
- **The layer map in `.ldd-lint.yaml`.** New keys `error_convention`, `layers`,
  `infrastructure` and `boundary_debt`, each line printed by `agree --record`. The
  doctor and the status line report an infrastructure import in a core package that
  the map was agreed without. R13 makes a second error style in new code a must
  finding where the record names the convention.
- **Template rules in the recommended golangci-lint config.** A commented `depguard`
  rule (R13 I2) that the setup scopes to the core packages, and a `wrapcheck`
  `extra-ignore-sigs` example for the house wrapper. The new
  `skills/lint-setup/boundaries.md` lists Go's infrastructure packages, error
  libraries (`cockroachdb/errors`, `pkg/errors`, `samber/oops`), loggers, edges and
  leak patterns.
- **R13, error invariants.** A new design rule holds six invariants: a bug crashes
  and is not returned as an error; only an explicit public message crosses a trust
  boundary; foreign errors stop at the adapter; secrets redact themselves; an error
  is handled and logged once; errors are inspected by kind, never by text. The
  mechanism (error type, wrapping style, logger) stays the repository's choice. The
  rule has seven Fix patterns, from Parallel Change to Log at the Owner, and seven
  falsifying questions. The tests-and-dependencies hunter reviews it.
- **One source for the invariants.** `core/invariants.yaml` holds each invariant's
  sentence, review question and enforcing linter rules. The generator renders the
  rule's table and questions and the comments of the setup configs from it, and
  `task check` fails when a listed rule is off in its config.
- **`ldd-lint.sh error-text`.** The gap linter reports a branch on an error's
  message text in Go and Python files. R13's question on error text runs it.
  When a language in scope has no pattern, it exits 2, so the review judges that
  question and does not take it as clean.
- **R7 tests error paths.** Each adapter translation and each row of the edge's
  error mapping gets its own test case.
- **The recommended golangci-lint config enables `errorlint`, `nilerr`,
  `rowserrcheck` and `sqlclosecheck`.** Each comment names the invariant or the
  cleanup the linter checks. The `wrapcheck` comment tells where the house wrapper
  goes (`extra-ignore-sigs`).
- **The setup command checks the mutation testing tool.** `/go-ldd-setup` finds the
  mutation testing tool (gremlins), its task and its config. When one of them is
  missing, the table shows a row that recommends a `mutate` task, and the edit plan
  holds the install. After the edits, the setup runs the task over one pure leaf.
  The row gets no record line.
- **I/O types get 100% coverage.** R7 and the testing skill require 100% coverage on
  a type that reads or writes a database, a file or a server. Each error path that
  the type handles gets a case, and the real fake makes the fault. A branch that no
  real fake can reach stays uncovered, with a comment that says why. I/O types get no
  mutation run: each mutant reruns a slow suite, and most of their mutants sit on
  error branches.
- **A missing mutation tool is not proposed at check time.** When the tool is not
  installed, R7 does the hand check and writes a `mutation-not-run` ledger row that
  names the setup command. The setup command is the one place that recommends the
  install.

### Fixed

- **Step 3b keeps a clean core unit in the layer map.** The units that import
  infrastructure only narrow the scan. A row cites up to three examples. Setup never
  proposes `off`, or a later pass, because the repository is large.
- **Stale plugin text.** The plugin descriptions name 13 rule files, not 12. The
  `comment-critic` description names the refactoring skill as a caller.
- **The testing skill says not to install a missing mutation tool.** R7 already
  said it, but the testing skill, which the agent follows while it writes tests,
  named only the bar ("no untriaged survivor when the mutation tool runs"). In an
  eval where the tool was missing, the agent installed it with `@latest` to reach
  that bar. The skill now says: never install it, do R7's hand check, and write the
  `mutation-not-run` row with the cause `not installed; run` the setup command.
- **The review names every file it skips.** A file with no extension (a Makefile, a
  script with a shebang) was dropped from the review with no word on stderr, and a
  dot in a directory name was read as the file's extension. The scope script now
  counts every file that is not source and names it by the extension of its base
  name, or as `no extension`.
- **The mutation tool's install is pinned.** The `mutate` task that the setup
  command recommends installed `gremlins@latest`, against R7's own rule that the
  task installs a pinned version. It now installs `gremlins@v0.6.0`, the version
  measured in the mutation tooling notes.
- **The recommended golangci-lint config enables `bodyclose`.** R10 leaves unclosed
  response bodies to the linter, but `setup/golangci.yaml` did not enable
  `bodyclose`, so nothing reported them.
- **gremlins runs with `--timeout-coefficient 50`.** gremlins gives each mutant a
  timeout of three times the duration of the coverage run. On a fast host a mutant's
  compile takes longer, so mutants timed out at random. R7 now runs gremlins with the
  flag, or proposes the `unleash.timeout-coefficient` key in `.gremlins.yaml`, nested
  on two lines. A `Timed out:` count above 0 makes the run inconclusive: R7 runs the
  leaf once more with `--timeout-coefficient 100`. A mutant that times out in both
  runs in the condition or the post statement of a `for` header makes the loop run
  with no end, and R7 counts it as killed. Anywhere else the mutant is unresolved and
  gets a `mutation-not-run` ledger row. `LIVED` and `NOT COVERED` lines are findings
  in every run.
- **The ruff config this plugin also carries** names `B904`, `BLE001`, `E722`, `S110`,
  `SIM115` and `PGH003`, the rules the Python plugin's R10 and house rules rely on.

### Added

- **The gap linter's findings are detection rows.** R5 Q6 (file length) and Q7
  (package size) carry `Detect-script: ldd-lint …` lines, a fifth detect kind: the
  detection pass runs the gap linter over the scope and writes its findings as
  `script` rows of `hits.tsv` and `counts.tsv`, with a receipt per question. Its
  threshold lines print under the `R9 gate:` line. A linter that fails makes its
  rows `inconclusive`, never clean. The god-file lead leaves R5 Q2, which keeps
  horizontal scatter, and `ldd-lint.sh package-size` takes `--over-limit`.
  Where the repository's linter holds the file-length rule, `ldd-lint.sh
  file-length --measure-held` measures the files against the limit that the
  linter's config sets and names the rule, because the review runs no linter. A
  limit the script cannot read from the config is measured at the plugin's default,
  and the threshold line says so. Without the flag, the script still measures none
  there. R5 Q6 no longer tells the hunter to list the longest files with `wc -l`.
- **A juicy private helper type gets its own package.** The R4 placement ladder has three
  rungs. A helper with an R1 score of 0–3 stays private in its package. A helper type
  with a score of 4 or more moves to a package nested under the feature, with
  exported names and direct tests. It moves to a top-level shared package only when a
  second package imports it. The new fix pattern "Split the pure leaf out of an I/O
  package" moves a pure helper type out of code that does I/O.
  A type of the feature's public API stays in the feature package at any score.
  A function that builds and returns an API type is its constructor: it stays
  beside the type and is public, with direct tests.
  Quickfix runs no documentation phase. It runs the mutation tool only over a
  pure logic leaf, never over code that does I/O.
- **Vertical slices are a proposal in a layered repository.** The user decides the
  shape of new code, and the decision goes to the repository's architecture doc. A
  decision recorded there holds. A rung-3 package goes where the repository keeps
  its shared code, never a role-named folder, and the plan proposes the rung-3 path.
- **The design plan scores every planned helper type.** Each type with logic gets a
  placement line with an R1 score, private helper types included. A private function
  is fine where it is, juicy or not, and is tested through the parent's public API.
- **A deferral ledger.** `scripts/ldd-ledger.sh` records the review findings that the
  user defers, the deferred preparation moves, and the mutation runs that did not
  execute. It keeps one file for each branch in the common git directory, so a row
  stays after a worktree is removed. Two writes at the same moment take turns.
  The ship summary, the final message and `/go-ldd-status` print it. `clear` runs only when
  the user asks. The script needs git 2.31 or later.
- **Only the user defers a review finding.** When no user can answer, the agent fixes
  every finding and writes no finding row.

### Changed

- **H2 is the summary of R13.** The Go aside keeps `%w` wrapping in the style the
  package already uses and matches only domain errors above an adapter.
- **The refactoring report ends the turn only when it runs alone.** When the
  workflow or quickfix invokes @refactoring, its report is not the end of the turn:
  the INCREMENTAL review and the ship step follow, and the ship summary ends the turn.
- **The workflow reads the deferral ledger one time.** The orchestrator calls
  `ldd-ledger.sh add` only when it defers an item, and `ldd-ledger.sh show` one time,
  just before the ship commit. The ship summary of the workflow and of quickfix
  prints the ledger output before the `Stop check` block. The block is the last part
  of the summary.
- **The split out of an I/O package moves only the juicy type.** "Split the pure leaf
  out of an I/O package" moves the juicy type and the code that it calls. A private
  function that only the I/O code calls stays private in the parent. R7's mutation
  text says the same. R7 Q3, Q4 and Q7 say that a private function
  stays in its module, and that a finding names the juicy type alone.

- **R7 Q4 judges private leaves.** A private function or type with an R1 score of 4
  or more and no direct test is a finding, whatever code reaches it. R7 Q7 sends a
  pure leaf inside an I/O package to Q4 and does not skip it.
- **No test-only door to a private name.** The over-abstraction skeptic never offers
  a test-only export of a private name as the cheaper alternative. It offers a test
  through the parent's public entry for a score of 0–3, and its own package for a
  score of 4 or more.
- **The design placement block gives a score and a rung for each type.**
- **`/go-ldd-quickfix` runs the mutation tool** (gremlins) on a leaf that the fix
  changes. When the tool cannot run, it writes a ledger row.

## [2.17.0] - 2026-10-29

### Added

- **A recommended linter setup.** `setup/golangci.yaml`, `setup/ruff.toml` and
  `setup/eslint.config.ldd.mjs` enable every linter rule the routing table routes to
  a design rule, at the limits the rules name, with a way to adopt each on an
  existing codebase: golangci-lint's merge-base ratchet, ESLint's bulk
  suppressions, and ruff on changed files. `/go-ldd-setup` proposes them,
  and writes them only after the user agrees. The gap linter's threshold line names
  the file and rule that would hold a file-length limit; for Python, where ruff has
  no file-length rule, it says that the gap linter holds it.

- **`/go-ldd-setup` and the `lint-setup` skill agree a linter setup per rule.** The
  command loads the skill. The skill compares the linter setup of each project with
  the recommended setup. It finds the lint task, the CI steps and the hooks by the
  commands they run, and counts the findings at the recommended values and at the
  project's own values. It shows one table per project: for each rule that needs a
  decision, the project's value, the recommended value and the finding count at
  each. You decide per rule: `recommended`, `keep`, another value, `off` or `org`
  (the organization owns the value). The skill proposes a step for the old
  findings: tighten the config, tighten it and check new issues only, or a strict
  file that only the plugin uses. It shows the whole edit plan as one diff per file,
  and the hooks that change for each teammate's commit. It edits only after you
  agree to the plan. No step before it changes a file. You agree once, to the whole
  plan: after that yes, the skill applies every edit in one pass with no further
  prompt, writes the agreement into `.ldd-lint.yaml` from the lines that `agree`
  prints, and runs the doctor again. When `agree` fails, it stops and writes no
  record. A headless run prints the tables and the plan and stops.

- **`ldd-lint.sh doctor` compares the repository's linter with the recommended
  setup.** For each language of the repository, it lists each rule of the
  recommended config with a state: runs, missing, limit looser or limit stricter
  (the repository's setting lets more code pass, or less), options differ (the
  settings differ in a way that is not one limit), named (found by
  name in the config; the linter was not asked) or cannot verify, with the reason.
  Each row shows the recommended setting and the repository's own. The doctor asks
  the installed linter: ruff and the project's own ESLint (`eslint --print-config`,
  shared configs included) report every rule and limit, golangci-lint reports
  which linters run. The doctor runs ruff from PATH only: when ruff is not on
  PATH, the row says to put the project's ruff on PATH (for example, to
  activate the project's virtual environment). Its note names the
  golangci-lint binary on PATH and its version, so a reader can compare it with
  the version that the project pins. Where the linter cannot report a setting, the row names the
  file and key to read. An ESLint that is not installed in the project, or that
  cannot load its config, is "cannot verify": install the packages, then run the
  doctor again. `--tsv` writes the rows as seven fields; the last says whether the
  linter or a search by name gave the state. A linter output the doctor cannot
  read is "cannot verify". A golangci-lint config that fails the linter's own
  `config verify` is "cannot verify", with the linter's message. When
  `config verify` cannot run (for example, with no network for its schema), a note
  says that golangci-lint did not check the config, and why. A rule whose setting
  the installed linter does not report is "cannot verify" for that rule only: the
  other rules of that linter keep their rows. The doctor resolves the ruff
  settings for a source file with no ruff config nearer than the project root (a
  `pyproject.toml` counts only with a `[tool.ruff` section); when each file has
  one, a note names it. When the linter reads a config outside the
  git work tree (for example, in the home directory), a note names that file.
  `--root <dir>`
  points the doctor at one project of a monorepo, such as a front end with its own
  ESLint config. golangci-lint's cyclop counts as gocyclo. The doctor never edits
  a file. The doctor also reads the agreement record in `.ldd-lint.yaml`: a row
  whose rule the team agreed to keep gets the state agreed, and a row whose value
  differs from the agreed one shows the agreed value beside its own. A missing
  rule is agreed only when the team agreed it off, or the organization owns it. The
  record reads items in double quotes, in single quotes and plain, skips blank
  lines and comment lines in a list, and warns once about each other line under a
  key. The doctor
  names an agreed rule that has no row in a warning on stderr. `ldd-lint.sh agree`
  prints the record lines for `.ldd-lint.yaml`, escaped and ready to copy: a rule
  with the doctor's current value, `off` or `org`; a fingerprint of each
  golangci-lint config file the doctor compared (`--fingerprint`); the line that
  names a config file (`--lint-config`); and one line for each linter the run
  checked (`--linters`). `agree` refuses a rule whose row cannot verify, with the
  advice to upgrade the linter, and refuses a rule line of a linter that reads a
  config outside the repository; `--linters` and `--fingerprint` leave that linter
  out with a note. `--lint-config` takes only a linter of the plugin
  and a file inside the repository. The record key `linters` holds those lines, so the status
  line counts the rows of a setup that took every recommended value.
  golangci-lint reports no setting, so its drift shows through the fingerprint;
  ruff and ESLint get no fingerprint, because their rows show a changed value.
  A path in a record line is relative to the project root, also for a config above
  it (`../`). A `lint_config` item of the record, or `--config <file>`, makes the
  doctor compare another config file for one linter, and the linter's own config
  check reads that file too. In a run with two or more linters, `--linter <name>`
  names the linter of `--config`.
  `agree --fingerprint` then prints a line for that file and one for the
  repository's own config. A golangci-lint `lint_fingerprint` item whose file
  changed, or is gone, makes the doctor print
  `doctor: <path> changed since the setup was agreed` on stderr.
  `ldd-lint.sh doctor --brief` finds the projects with a record (the root and each
  directory with a tracked `.ldd-lint.yaml`) and prints one line for each project
  whose agreed setup differs from what the linter does, or whose linter cannot
  check it for a cause that is the same in every clone (the linter rejects the
  config, or the agreed config is gone). A linter that is not installed on this
  machine gives no line. It counts only the linters that the record names, so a
  plugin whose setup did not run gives no line. It prints nothing for a project
  with no `agreed` key. For each project, it lists the files of each language with
  a recommended config by extension, without a language lookup per file.
  The generic plugin's doctor skips a language when the plugin written for it is
  installed. It prints `doctor: <language> — <plugin> is installed and checks this
  language; run /<prefix>-setup`, gives that language no row, and exits 3 when
  every language in scope is skipped this way. Exit 2 stays for a run that has a
  language with no recommended config.

- **`/go-ldd-status` shows the lint setup line, and the lint-fixer runs the agreed
  lint task.** The status command runs `ldd-lint.sh doctor --brief`. It shows a
  "Lint setup" part only when a project with an agreed setup needs attention. The
  lint-fixer reads the project's task file, finds the lint-fix task by the command it
  runs, and uses the task that runs the `lint_config` file when the record names one
  for the linter it runs. The record is the `.ldd-lint.yaml` nearest to the scope,
  up to the repository root. It passes a package scope to the task only when the
  task accepts one. Else, with no `lint_config` item, it runs the plugin's default
  command for a package scope. With a `lint_config` item, it never runs the part of
  the default command that runs that linter: when no task runs
  that file, it stops and names `/go-ldd-setup`.

- **A gap linter for the design triggers no linter holds.** `scripts/ldd-lint.sh`
  measures lines per source file (`file-length`) and source files per directory
  (`package-size`). Where the repository's linter config names a file-length rule,
  the linter holds file length and the script measures none. Otherwise a
  `.ldd-lint.yaml` at the repository root sets the limits, and otherwise the
  plugin's defaults apply: 450 code lines per file, a warning at 8 source files per
  directory and the limit at 13. The first line of the output names the source of
  the limit; with the defaults it also prints a linter setting to propose to the
  repository's owners. `--tsv` writes findings as rows. The script never edits a
  file.

### Changed

- **The repository is `weka/linter-driven-development`, and the marketplace is `weka-ldd`.**
  Install with `/plugin marketplace add weka/linter-driven-development`, then
  `/plugin install go-linter-driven-development@weka-ldd`. To get updates,
  remove the `ai-coding-rules` marketplace, then add the new one.

- **A failed documentation gate no longer stops the review.** When
  `check-repo-brain.sh` fails — an exit other than 0 or 1, or an exit 1 with no
  violation summary — the detection pass marks the gate's questions
  `inconclusive`, prints the gate's own error line on its `R9 gate:` line, and
  runs the rest of the pass. The documentation hunter then answers those
  questions from R9's prose, and the report names the failed gate. A gate stopped
  by a signal or by an unbound variable is also a failure; before, such a run
  read as clean. Run alone, the gate still exits 2 on an internal failure.
  `CHECK_REPO_BRAIN_FAULT=<reason>` makes the gate fail on purpose, for tests
  and evals of this fallback.
- **Gate verdicts are evidence to check.** Before the documentation hunter
  reports a "does not resolve" line as a finding, it searches the whole
  repository for the symbol. A verdict the search disproves becomes a
  `gate disproved:` line in the report, not a finding. The documentation skill
  checks the gate's lines the same way, and when the gate fails during its
  self-check, it does the R9 checks by reading and says so in its report.
- **One set of thresholds.** The skills and routing tables name the same limits the
  gap linter applies: the repository linter's rule where it has one, else 450
  code lines per file and 8 and 13 files per directory. The package-size
  procedure runs the gap linter in place of a hand-written `find` command.
- **A scoped review runs the documentation gate on its scope only.** The gate
  checks the docs the diff touches in full. In a doc that names a scope file or
  cites a symbol the diff removes, it reports only those links and symbols. A
  code-only diff that no doc cites skips the doc checks. On a 6-file diff in a
  large monorepo, the detection pass took 46 seconds, down from about 90 minutes.
- **Doc symbols resolve in one pass over the repository.** In a git work tree the
  gate reads the tracked files, submodule files and untracked files that git does
  not ignore. Outside git it skips `bazel-*`, `node_modules` and other build
  output directories.
- **`ldd-detect.sh --gate-budget <seconds>`** stops a gate that runs too long and
  counts its questions `inconclusive`, never 0.
- **The two review scripts cannot disagree.** `ldd-detect.sh` reads the
  `--test-re` that `ldd-scope.sh` used. A `--glob` or `--test-re` that differs
  from the bundle is a usage error. A scope whose files are not source files of
  its language is an error, not a table of zeros.
- **`comments.txt` skips string literals.** A `#` or `//` inside a string literal
  is not a comment line.

- **The Go declaration scan takes no name from inside a value in a grouped
  declaration.** In a `type (`, `var (` or `const (` group, the scan counts the
  brackets that are not in a string, a rune or a comment. It takes names only
  from a line that starts at bracket depth 0 and not in a raw string or a block
  comment. A group such as `var ()` closes on its own line. A doc that cites one
  of these names as `<package>.<name>` now fails with "does not resolve":
  - the first field of a struct in a `type (` group, such as `retry.FieldFirst`
  - the first name of a line in an interface in a `type (` group
  - the first word of a line in a func literal, a composite literal, a call or a
    multi-line raw string in a group
  - the first word of a struct field or of a func body after an empty group

  To fix such a doc, cite the name that the code declares, or remove the
  backticks.

### Removed

- **`hooks/check-package-sizes.sh`.** The hook was never registered, so it never
  ran. The gap linter's `package-size` measures the same zones for every source
  directory.

### Fixed

- **The Go declaration scan finds more declarations.** The repo-brain gate no
  longer reports these correct citations as "does not resolve":
  - every name of a list on a declaration line, such as
    `var ErrFirst, ErrSecond = …`
  - every name of a list on a line of a grouped declaration, such as
    `ErrFirst, ErrSecond = …` or `SizeKB, SizeMB int64 = 1, 2`
  - a method on a type with two or more type parameters, such as `Cache.Lookup`
    for `func (c *Cache[K, V]) Lookup`
  - a declaration after an empty group such as `var ()`

- **A question tag inside a path is not a detection hit.** The detection pass
  split the repo-brain gate's output by a `[Qn]` tag anywhere in the line. A file
  named `docs/[Q2]notes.md` therefore added a false Q2 row to `hits.tsv` and
  `counts.tsv`. The detection pass now reads only a tag that opens the line, with
  or without the `advisory:` prefix. The gate's advisory line for a skipped path
  starts with `skip:`, so a path that starts with a tag does not open the line.

- **A path that holds a newline does not stop the repo-brain gate.** The gate
  reads its file lists one path per line. A doc named `docs/release` + newline +
  `notes.md` split into two paths: the doc scan failed with "internal scanner
  error", the gate exited 2, and Q1 reported two false orphans. The gate now
  skips each doc, code file and project marker whose path holds a newline, and
  prints one advisory line for each, with the newline shown as `\n`. No markdown
  link can reach such a doc, so the gate cannot check it. Such a doc also does
  not wire a sub-project root for Q3, and a file whose path holds a newline gives
  no words to the Q2 whole-word fallback. The Q3 scan of the repo-root doc root reads
  only its `.md` files: grep read the `--include` option after `--` as a file name.

- **The repo-brain gate does not read installed dependencies.** The symbol
  fallback looked for a backticked token in every untracked file that git does not
  ignore. A token found only in a local `node_modules/` passed on a developer's
  machine and failed in CI. The gate now skips untracked files under the
  language's dependency and build-output directories. Each language adapter names
  them in `LANG_PRUNE_DIRS`. Tracked files still count, because every checkout
  has them.

- **A docs path inside a URL in code is not a code edge.** A comment such as
  `// https://github.com/x/y/blob/main/docs/guide.md` made the repo-brain gate
  report a missing local `docs/guide.md`. The gate now removes URL spans from the
  cited line before it reports a code edge, as the doc scan does. A line that
  cites the same missing path two times gives one report.

- **A quoted `description` matches its index line.** The repo-brain gate compared
  the raw text after `description:`, so `description: "how to …"` never matched
  the unquoted index line, and `--fix` copied the quotes into the index. The gate
  now decodes single-quoted and double-quoted values before the drift check and
  before `--fix` writes. A block scalar (`|` or `>`) or an escape other than `\"`
  and `\\` is a Q7 violation that says so. The gate reports `description: ""` as
  empty.

- **The gap linter runs under bash 3.2.** macOS's `/bin/bash` stopped
  `ldd-lint.sh` with a syntax error: bash 3.2 misreads a `case` pattern inside a
  process substitution. The script now runs under bash 3.2 and bash 5.

- **A value-taking option given last no longer hangs the review scripts.** When
  `ldd-detect.sh` or `ldd-scope.sh` got an option such as `--root` or `--base` as
  its last argument, the script looped forever. It now stops with "<option> needs
  a value" and exit 2, the documented usage error.

## [2.16.0] - 2026-10-18

### Changed

- **A whole-repository review leaves the mutant question to scoped reviews.** On
  `--all`, the hunter does not judge the question "does a mutant survive a leaf's
  tests?". Its receipt reads `per-leaf, not judged`, and its `not reached:` line names
  the three leaf directories with the most hits, each as the scoped review that
  judges it (`/go-ldd-review <dir>`). A scoped review judges the question in full. The lead for
  the mutant question also skips `cmd/`, `main.go` and `handlers/`.
- **The god file has a mechanical lead.** The question "is one feature's code spread
  across layer directories?" lists the longest files in scope with `wc -l` and checks
  each against revive's `file-length-limit` (450 lines). A file over the limit, or with
  a `//nolint` that silences the limit, is a violation when it stands in for the
  whole slice.
- **The review command says how to cover a large repository.** On a repository
  larger than a few dozen source files, `--all` reports `PARTIAL coverage`. The
  command names the form that covers everything: one review per directory
  (`/go-ldd-review <dir>`).

### Fixed

- **A claim that something is missing needs a listing.** A rule hunter that reports
  a missing test file, doc, case or cleanup now carries the `ls`, `find` or `grep`
  command that looked for it, run over the repository and not only the review's
  bundle, and that command's output. Without the listing there is no finding. A
  hunter once reported a test file as missing when it existed outside the scope.
  When the hunter's budget leaves no call for the listing, the claim appears in the
  hunter's `not reached:` line as `unverified`; the report never drops it.
- **A cluster title carries its rule ids.** The review reference shows every cluster
  title as `🔗 CLUSTER: <anchor> — <rules>`, the same form as the skill. Agents
  followed the reference, so the rule ids were on the lines below the title, and the
  report graders missed correct clusters.

## [2.15.1] - 2026-10-15

### Added

- **The review routes files of another language to the plugin installed for it.**
  The scope script tells each file's language by its extension and writes one bundle
  per language group: Go is reviewed here; Python goes to
  `python-linter-driven-development` when installed, TypeScript to `ts-react-linter-driven-development`; any other
  language goes to `linter-driven-development` when installed; a group no installed plugin reviews is
  named file by file with the reason, never dropped. The detection pass runs once per
  group with the reviewing plugin's rules, and the report is one report with a
  section per language. A Go-only diff writes the same flat bundle as before.
  `--lang` reviews one group only, the flag a plugin passes when it routes a group
  here. `scripts/ldd-scope_test.sh` is the scope script's own fixture matrix.

### Changed

- **`/go-ldd-autopilot` takes the request as its argument.**
  `/go-ldd-autopilot fix the retry bug in the API client` hands the words after the
  command to the workflow as the change to deliver. Without an argument the command
  uses the request already in the conversation, and asks what to build when there
  is none; it never starts the workflow over an empty request.

## [2.15.0] - 2026-10-06

### Added

- **R1 catches containers of primitives.** A built-in container whose parameters
  are primitives is a shape, not a concept. R1's design guidance now has three
  tiers: a flat container inside one function under a telling name is fine; a flat
  container that crosses a function boundary is judged by what its receivers do with
  it (a lookup, a membership test, a loop that filters and extracts — each one a
  method of a type that does not exist yet); a nested container is always a finding.
  Two falsifying questions detect them (Q7 nested, Q8 flat across a boundary), the
  scorecard pays +3 for a nested container and +2 for a flat one that crosses, and
  the move is **Name the Container**. R3 names the filtering loop and the inline
  expression in a `return` as methods and locals without names; R4's feature-envy
  question counts index, lookup and loop accesses on a container parameter; R2 says
  a vocabulary type that names a container carries no checks; the skeptic ships a
  telling variable name as the cheaper alternative for tier one; the design skill,
  the refactoring noun check and the lint-fixer's routing table carry the move.

### Changed

- **The Go mutation mechanics name what gremlins cannot mutate.** An equality
  operator and a literal constant are never mutated, so the tool cannot ask for the
  row where an element sorts below the needle or the row on the far side of a limit;
  Q7's hand check, a row at each boundary and one past it, is now stated to cover
  those two on purpose. gremlins stays the Go binding's tool; the comparison with
  mewt that confirmed it is recorded in the repository's docs.

## [2.14.0] - 2026-10-03

### Added

- **The review's detection pass and scope bundle are scripts.** Every falsifying
  question in `rules/R1` to `R12` now carries a detect line beside its prose — a
  `grep` pattern over the scope's source files, a `path` pattern over their paths, a
  reference to one of the R9 gate's questions, or the word `judgment` for a question
  the hunter can only read. `scripts/ldd-detect.sh` runs every detect line over a
  scope bundle and writes `hits.tsv` and `counts.tsv`, with the suppression scan as a
  row; two runs over one tree write identical counts. `scripts/ldd-scope.sh` writes
  the bundle from the review's scope rung — a file list, the working tree, the branch
  against its base, or the whole repository — with the added comment lines the
  critic judges in `comments.txt`, and prints one summary line. Both scripts have
  their own fixture matrix, `scripts/ldd-detect_test.sh`. What each question asks is
  unchanged.

- **Two leads the baseline showed missing.** The R3 flag-loop lead matches the tuple
  form (`primaryFound, secondaryFound := false, false`), and R7's mutation question
  carries a lead instead of `judgment`: a boundary comparison in production code — a
  `<=`, `>=` or length check against a literal or a length — the hand check's own
  starting point, so the tests hunter is spawned and reads the leaf's table wherever
  such a comparison is in scope.

- **The review runs on the scripts.** The pre-commit review's first step is one Bash
  call that runs `ldd-scope.sh` for the caller's scope rung and `ldd-detect.sh` over
  the bundle it wrote, and reads the counts table it prints — about 300 tokens in
  place of the Falsifying-questions sections of all twelve rules and the greps the
  parent composed from them. The suppression check is the table's `SUPPRESS` row.
  A family with a hit gets one hunter carrying every rule file of the family, its
  family's rows of the hits table and its rules' rows of the counts table beside the
  bundle: it runs no pattern of its own, judges every hit the table counted against
  its question's prose, runs the `judgment` questions by reading as before, and its
  receipts carry the table's numbers, so the report header's reconciliation is
  mechanical — a receipt below the table's count, or a question without one, renders
  `PARTIAL coverage`. The detection script also writes the hits uncapped as
  `hits-all.tsv`, where a capped question's remaining hits and every suppression
  directive are read. The scope script expands a directory argument to the source
  files under it, and a committed file named on a clean tree contributes every
  comment line to `comments.txt`, so a file review on a clean tree still reaches
  the critic; the review command hands the current-PR rung as `--base
  <merge-base>`. The Go R9 rule's WHAT-comment lead also matches methods, and the Go
  R8 rule's test-mutates-a-global lead matches any assignment to a package's
  exported name in a test. On a scoped review the R9 gate's rows are limited to the
  scope's own files: an orphan doc or an unwired root is a whole-repository finding,
  not the diff's. The comment critic reads the
  bundle's `comments.txt` as its inventory — each line carrying the code line below
  the comment, the declaration it documents — and opens a scope file only for a
  comment that line does not settle; nothing sweeps the scope for comments. The
  report's first line is `📊 CODE REVIEW REPORT`, and a finding the skeptic refuted
  keeps its own line beside its cheaper alternative. The report contract is
  unchanged.

- **Mutation testing on leaf types.** R7 now says what 100% coverage on a leaf type
  proves and what it does not: coverage is the floor, the mutation score the claim.
  A new Design-guidance bullet scopes the run to leaf packages only — never
  orchestrators, the top rung or `./...` — and triages every survivor as a missing
  table row, dead logic or a recorded equivalent mutant; a new Fix-pattern move, Kill
  the surviving mutant, and a seventh falsifying question give the hunter and the
  reviewer the same test. The Go mechanics name `gremlins unleash` over the leaf
  package and its `LIVED` lines; the testing skill's coverage targets, the review
  skill's hunt-focus row, the refactoring routing table, the code-designing test-plan
  row, the testing reference and the handbook aside carry the same rule. When
  `gremlins` is not on `PATH`, the plugin proposes a `mutate` target in the
  repository's Taskfile or Makefile that installs and runs it, or the `go install`
  line where there is no task runner, and asks before installing; a run whose mutants
  all timed out is a broken run, never a pass. The workflow's pre-flight discovers a
  mutation target beside the test and lint commands.

### Changed

- **The critic reads the scope in chunks and reports what changes.** On a
  whole-repository sweep the comment critic reads the numbered scope files that carry
  comments several per call, in the bundle's directory order, each call sized to come
  back whole — never one dump of the scope, which the harness spills to a file that
  the critic then re-reads page by page, the same source billed twice — and takes its
  inventory from the bundle's file list, never from a recount of the scope. Its budget
  counts every tool call — the first turn, then at most four calls on a scoped diff,
  six on a sweep, then the verdicts — and the spawn prompts of the review skill's
  step 3b and the documentation skill's critique step state how many files carry
  comments and the budget in one line. Its report is one block per TRIM, REWRITE,
  DELETE or R3 route and the tally; a KEEP is counted in the tally and never written
  as a block, where a sweep had written a hundred of them for the caller to drop.
  (Token budget stage S9.)
- **The skeptic gets extractions only.** The review skill's step 3 now says inline
  what goes to the overabstraction skeptic — a finding whose fix is a new type or
  package: R1's domain type, parameter object and named enum, R4's promotion to a
  package, R10's Extract Synchronized Owner when it names the owner, R11's dispatch
  moves — and what never does: R2's construction mechanics, an R10 fix that is a lock
  taken or a write moved under one, a rename, a deletion or a test. The exclusion
  lived only in the reference, and the whole-repository proof of S7 saw the parent
  send six such findings in one run. The skeptic's verdict schema gains
  `N/A (no extraction)` beside `N/A (R2 mechanism)` for what still arrives: one line,
  never scored, the fix shipped as the hunter wrote it.
- **The skeptic's budget holds.** The overabstraction skeptic counts every tool call
  against its budget — the first turn reads its doctrine in one command, then one
  inspection call per finding, a grep with context that prints the usage count and
  the call sites together, findings sharing a file sharing a call, then the
  verdicts — and a whole-file Read is never the way to a call site. The review skill's
  spawn prompt numbers the findings, file-mates adjacent, and states the count and
  the budget in one line. The skeptic's report is verdict lines only, evidence in the
  parentheses, a cheaper alternative on one more line, about 2k tokens for a dozen
  findings; the caller carries the verdicts verbatim and keeps nothing else. A turn ceiling in the agent's definition backstops the budget; a
  report it cuts before the verdicts ships every finding as proposed under
  `PARTIAL coverage`. (Token budget stage S7.)
- **Four rule-family hunters.** The pre-commit-review skill spawns one rule-hunter per
  rule family with pre-filter hits — types (R1, R2, R11, R12), structure (R3, R4, R5),
  tests and dependencies (R6, R7, R8, R10), documentation (R9, beside the comment
  critic) — four at most, where it spawned one per rule, up to twelve. A hunter gets
  the absolute paths of its family's rule files that had hits, reads them all in its
  first turn (ceiling about 30k tokens, from 20k), runs every rule's detection commands
  in one labelled call, and returns one receipt per falsifying question per rule and
  one tally per rule, so the report reconciles per rule as before. Its report is
  capped: finding blocks, receipts, tallies and the `not reached:` line, about 3k
  tokens, nothing else. `/go-ldd-review` no longer runs the tests or the linter: a
  review-only command reads code, it does not verify it; `/go-ldd-analyze` still runs
  all three gates. (Token budget stage S5.)
- **Two report promises are back inline.** The S1–S4 proof run rendered no cluster
  entry on Case A twice and wrote the skeptic's alternative where the Fix-pattern move
  name belongs on Case B twice; both rules had shrunk to one line in the review
  skill's step 4 when their long form moved to `reference.md`. The step now carries the
  cluster-pass example and the fix-cell rule (move name first, verdict after, the
  alternative never in its place) itself, plus two rules the graders showed were
  load-bearing: a cluster's title line carries the ids of the rules that converged on
  it, and a finding line is never wrapped for width. The same run showed the
  pre-filter, now reading only each rule's falsifying questions, skips R2 on a
  "defensive re-check" that the baseline's parent found by reading the whole rule;
  R2's question 4 now names `defensive` and `re-check` in its detection.
- **The Agent tool has one use in the workflow.** The linter-driven-development
  skill, the quickfix command and the refactoring skill state that refactoring runs in
  the main thread and is never delegated to a general-purpose or any other subagent,
  however many escalations there are. The lint-fixer has a budget of six lint runs and
  forty edits per spawn, twelve turns; what it did not reach returns as `ESCALATED: …
  → mechanical, budget spent` lines, and the caller spawns a fresh lint-fixer over those
  packages, at most three times and never after one reports nothing fixed; a `no
  progress` leftover is never respawned. (Token budget stage S3.)
- **Two skills on a diet.** The pre-commit-review and refactoring skills keep their
  protocols and contracts and move the long form — hunt-focus table, agent output shapes,
  verdict rules, cluster pass and report example; pattern index, file and package
  routing, preparatory mode, stopping criteria in full,
  multi-rule procedures — into their `reference.md`, each step naming the `sed` range
  it reads when it needs it. `<file_and_package_routing>` and `<package_decomposition>`
  now live in the refactoring skill's `reference.md`; the skills that cite them say so. A range is printed inside a Bash call the step already makes, never as a call
  of its own; the bundle recipe and the suppression scan stay inline.
  (Token budget stage S4.)
- **Hunters read the scope once.** The pre-commit-review skill writes a scope
  bundle before spawning — the file list, the diff on a scoped review, and one
  numbered file per source file, with deleted, binary, generated and very long files
  listed but not bundled — and each rule-hunter and the comment critic read their
  rule and the bundled files their leads name in their first turn, in one command,
  under a stated ceiling. On `--all` each hunter gets its own reading order over the
  directories, its rule's pre-filter hits first. The hunter and the critic have a
  budget of the first turn plus four calls, six on a whole-repository review, the
  skeptic one call per finding, and each states what it returns when the budget is
  spent: receipts for the detection commands, which ran over the whole scope in one
  call, and a `not reached:` line for what was not read to judge, which the report
  header renders beside the tally with a `PARTIAL coverage` marker. The skeptic gets
  no bundle. (Token budget stage S1.)
- **Rules by reference.** The spawn prompt carries the rule file's absolute path
  and the pre-filter leads, not the rule's text; the hunter reads its rule in its
  first turn. The skeptic and the critic get their doctrine the same way, as paths
  with the `sed` range of the section to read, from every skill that spawns them; the
  parent never reads a rule or case file to build a spawn prompt, lists the resolved
  paths before spawning, and an agent whose rule or doctrine does not read returns
  that instead of hunting from memory. (Token budget stage S2.)
- **Two sentences name visibility without Go's word.** The comment critic's
  verdict and the code-comments checklist opened with "Unexported symbols", a
  literal the visibility scalar could not reach; both now say "symbols outside the
  public surface", so the Python and generic renderings stop borrowing the Go term.
- **The move "Replace Sentinel with comma-ok" is "Replace Sentinel with Declared
  Absence".** Move names are catalogue names shared by every language rendering,
  and comma-ok is a Go spelling; the Python handbook placed it beside the aside
  that forbids that very shape. The move's body is unchanged.
- **Two more Go spellings leave the shared text.** R11's map dispatch no longer
  reads "comma-ok on lookup" or shows a Go map literal, and R5's first falsifying
  question asks about a package *or module* named after a layer or role.
- **Three Principle sentences read the same standing alone.** R1 names raw
  strings, numbers, booleans and lists instead of Go's type spellings; R8 names
  the composition root instead of `main`; R9's Open Knowledge Format sentence
  moves from the Principle to the top of Design guidance, where the bundle policy
  it points at lives; R12 says collections instead of slices and maps, and the
  "Parse, don't validate" maxim describes a parse function instead of quoting a
  Go signature. The coding-rules handbook renders each rule's Principle without
  the language example beside it, which is where the Go spellings showed.

## [2.13.0] - 2026-09-17

### Changed

- **Rules and skills state each idea in language-neutral words.** A Go spelling of
  a universal idea — `pkg_test` for "imported as a consumer would",
  `context.Background()` for "a library that manufactures its own root cancellation",
  `(X, error)` for "the value or an error", `wantErr` for a success-or-error flag —
  is now written as the idea; the Go mechanics live in each rule's canonical example
  and in short "mechanics in Go" blocks under R2, R7 and R10.
- **Refactoring moves carry catalogue names.** "Split `wantErr` tables" is
  "Split Success and Error Tables"; "Thread `ctx`" is "Pass Cancellation Down";
  "Replace `init()` with a constructor" is "Replace Import-Time Initialization with a
  Constructor"; "Make the Goroutine Joinable" is "Make Concurrent Work Joinable"; "Replace Sleep with
  Timer Select" is "Replace Sleep with Cancellable Wait"; "Replace nil returns" is
  "Separate Failure from Absence"; "Inline the interface" is "Delete the Test Seam".
  The refactoring pattern index and every review table cite the new names.
- **R6 opens with the smell, not the mechanism.** A seam that exists only so a test
  can substitute a double — an interface with one production implementer, a patched
  attribute, an injection parameter no production caller varies — is deleted.
- **Agents are spawned by their plugin-qualified name**
  (`go-linter-driven-development:rule-hunter`, `:lint-fixer`, `:comment-critic`,
  `:overabstraction-skeptic`), so two plugins built from the same core can be
  installed side by side without the model guessing which agent to run.

## [2.12.0] - 2026-09-17

### Changed

- **A duplicated two-way decision that picks a value is R1's enum, not R11's
  dispatch.** R1's Name enum strings now owns a string *assigned* from a fixed set of
  literals — `scheme := "http"; if tls { scheme = "https" }` in two functions is a
  two-value enum with no name, fixed by `type Scheme`, its constants and one
  constructor from the flag, never a private helper returning the bare string. R11's
  design guidance draws the same boundary from its side and routes the case to R1, and
  R1's Go detection for Q3 greps for a literal assigned to a variable beside the
  enum-comparison grep. Motivated by the go-2.11.0-c78b55f baseline: both case B
  reviews found the byte-identical scheme block in `Get` and `healthURL`, routed it to
  R11 as a duplicated switch and proposed a private `scheme()` helper; the
  `fix-name-enum` grader has missed in every run.
- **Clusters group by anchor, not by line, and a hunter accounts for every question.**
  The pre-commit review's cluster pass names an anchor as the thing a finding is about —
  a type with its fields and methods, a function, a discriminator, or a package (two
  packages named together are one anchor) — and an anchor converges when findings from
  different rules land on it, or findings answering different falsifying questions of
  one rule: three R2 questions answered on one type are one missing constructor, R4 and
  R5 on `internal/common` and `internal/utils` are one cluster titled with both
  packages. Each rule hunter now ends with one receipt line per falsifying question
  (`Q<n>: <hits> hit(s) → <findings> finding(s)`) over the full scope, so a
  whole-repository hunt that stopped at its leads is visible, and a hit folded into
  another finding's evidence keeps its `file:line` (a test that mutates a global is
  named beside the global). R1's Go detection for Q1
  reads the whole `if` line (the check often sits after `err != nil ||`) and for Q4
  includes `return nil` and survives a trailing comment. Motivated by the
  go-2.11.0-c78b55f whole-repository review: four cluster graders failed in every run —
  `Reporter` (three R2 findings rendered as singletons), the role-named packages (R4 on
  each package, no package anchor), `Catalog.Find` and retention (the R1 hunter received
  no lead for `internal/snapshot`, whose `days <= 0 || days > 365` sits after
  `err != nil ||` and whose `return 0 // sentinel` carries a comment, and never ran the
  commands itself there) — while the same plants cluster in every scoped review.
- **The detection re-run is bounded by what the session touched, and R8 reads the
  package.** The refactoring skill's stopping-criteria step 2 now sends each remaining
  hit one of two ways, inside the outer bound of the rules routed this session: fixed
  when it sits in a function or type this session changed, or is a package-level
  variable, `init()` or singleton in a package this session touched (R8's re-run unit
  is the touched package, because a global has no function to sit in); reported when
  it sits anywhere else in a touched file, or is a hit of a rule this session never
  routed, as one `BROADER CONTEXT` line under the `Stop check` block — `file:line`,
  rule and question, what stands — and not fixed in that session. The nolint
  prohibition says the same of a `//nolint` that was already in a touched file: a
  directive naming a linter of an unrouted rule is reported, even on a touched
  function. Motivated by the first stop-check
  measurement (#40): one globals run changed a single line of a brownfield file for a
  constructor parameter, took on that file's eight-linter suppression under "a
  suppression in a touched file is a hit", storified it inside the globals request and
  died at the turn cap seven green commits in; the other run reported `R8: 0 hits` over
  the touched files while the sibling file of the one it edited kept two package-level
  variables and an `init()`.
- **The `Stop check` block is the refactoring's exit, and it is in the message that
  ends the turn.** The refactoring skill's iteration loop no longer ends at a green
  linter: green is the exit condition, and the exit is the six stopping-criteria
  actions run in order, each writing its line of the `Stop check` block as it finishes
  (`1 gates`, `2 re-run`, `3 nouns`, `4 critic`, `5 STOP`, `6 commit`, the keyword
  opening each line). The line is the receipt of the step; a step with no line has not
  run, and the noun line says `none scored ≥2` rather than staying blank. The block goes
  where the user reads, whichever path invoked the skill: the workflow's Phase 5 ship
  summary and quickfix's ship summary carry it verbatim above their own summary, and a
  summary without the six lines is not final — the workflow runs the stopping criteria
  and renders the block before presenting. The skill's description also names the
  request that removes a `//nolint` directive or a package-level global as its own, so
  "make the linter pass without suppressions" reaches the stopping criteria instead of
  being edited by hand. Motivated by the go-2.11.0-c78b55f baseline: against identical
  text the picker refactor scored 8/8 in one run and 5/8 in the next, the centerpiece
  9/11 then 5/11, and the block that would have shown which steps were skipped rendered
  in one refactor run of seven; the globals case never invoked a plugin skill at all.
- **The review report is the message.** The pre-commit review's report is emitted as
  the text of the message that ends the review — never written to a file, never replaced
  by a summary that points at one — and `/go-ldd-review` says the same of its `--all`
  form; writing the report to disk is now a listed constraint violation. Motivated by
  the baseline's third whole-repository run, which did the full review and then wrote
  its 36 KB report to a scratchpad file with the Write tool and sent a two-kilobyte
  summary ending "it's in the report I just sent you".

## [2.11.0] - 2026-09-15

### Changed

- **Quickfix fixes what is in scope, and the lint-fixer's report is a contract.**
  `/go-ldd-quickfix` resolves its scope by the same ladder as review and analyze — an
  argument (a file pattern, or `--all` as the only way to the whole repository), else
  the working tree's changes, else the branch against its base, else "nothing in scope
  to fix" with the `--all` form named — and runs Phases 3, 4 and 5 over that scope:
  the lint-fixer lints the scope's packages and nothing wider, every escalation in scope
  is fixed by invoking the refactoring skill with its route (never by hand from the
  command), the review runs over the scope's diff, and SHIP commits the green tree. The
  lint-fixer takes the scope as an input and reports in literal lines the caller and the
  evals parse — `SCOPE:`, `FIXED:` with every linter whose issues are gone, one
  `ESCALATED:` line per failure with its `file:line` and rule route, `LINT STATUS:`. The
  workflow's Phase 3 names the scope in the agent's spawn prompt. Motivated by the
  go-2.10.0-5828c34 baseline, where the bare command on a clean tree linted the whole
  brownfield fixture, executed 26 escalations itself and ran to the turn cap ($15 one
  pass, $27 and a dissolved package with its tests the next): quickfix is for the PR you
  are working on, not the first run of the plugin on a repository.
- **A refactoring stops after its last pass, not at the first green linter, and the
  green tree is committed.** The refactoring skill's stopping criteria are six ordered
  steps over the touched files: the gates (linter, tests, size and nesting); a re-run of
  every routed rule's detection commands, where a remaining hit means not done; the
  noun check, where each concept the code handles gets a named box scored with R1's
  scorecard (a slice walked with flags is a collection type over that slice, an
  optional collaborator a Null Object default, a value parsed twice one constructor);
  the comment critic over the touched files with its verdicts applied; STOP, with the
  over-engineering signs as a check on the noun step rather than a reason to skip it;
  and the commit — tests and lint green and the tree dirty → committed before the
  report, the workflow's Phase 5 committing the slice it ships and a standalone
  invocation committing here, never "let me know if you'd like me to commit". The
  report carries a `Stop check` block with one line per step; a step with no line did
  not run. Measured bound: the harness itself commits only when the user asks, and
  four centerpiece runs ended with the green tree uncommitted citing that policy, so a
  request that does not imply a commit may still end uncommitted — ask for the commit
  in the request, as the eval prompts now do. Extract Function prefers the function that already exists and has a test
  over a sibling written beside it, and a behavioral difference between the two is a
  bug or a parameter of the one function, never a second parser. The workflow routes
  a request that delivers no new behavior ("fix the design of", "remove the global")
  to the refactoring skill as Phase 1.5 in its own right instead of reshaping code by
  hand, so the stopping criteria are reached at all. The ship summary carries the
  commit hash; the user decides only about deferred advisory findings. Motivated by the
  go-2.10.0-5828c34 baseline's medium tier, where every refactor stopped at "linter
  green, tests green": no collection type in the picker, a nil-able field and a
  restating comment left in the reporter, a second global left in the config package,
  a heartbeat parser re-implemented beside the tested one, and only the case whose
  prompt demanded commits committed anything.
- **R2: an option handed nil records the error; the constructor joins them.** An
  option keeps the `Option` signature — no error return — so `WithSink(nil)` compiles;
  it must not become a value that works. The option validates its argument and
  appends the failure to the value under construction, and the constructor returns
  `errors.Join` of what the options recorded after applying them, so construction
  fails with a message naming the option and the field never holds nil. R2's Null
  Object example shows the shape; the refactoring skill's Null Object paragraph and
  noun check point at it. Motivated by the refactor-group measurement, where the
  reporter kept nil representable through `WithSink(nil)`.
- **The skeptic never scores R2's construction mechanics, and the refactoring
  critic sweeps every comment in the touched files.** A validating constructor,
  unexported fields, an `Option` type with its `With*` functions and a named Null
  Object default are not extractions: they close the holes of a type that already
  exists, so the review's skeptic pass and PREPARE's SKEPTICIZED gate skip them and
  the skeptic answers `N/A (R2 mechanism)` when handed one — caller count is no
  argument against them, and a nil-guard R2 deletes is not a regression. R2 adds that
  promoting an optional collaborator to a required positional parameter with a
  "pass `DiscardSink()`" comment leaves nil representable. The refactoring skill's
  critic step states its scope as every comment in each touched file, not the
  changed lines. Motivated by a refactor-group run where the skeptic refuted R2's own
  canonical options example as "unearned ceremony for one caller", the model fell
  back to nil-able positional arguments, and `// Sink is where events are written.`
  survived two critic passes because neither had it in scope.
- **"Pre-existing" is not a verdict.** The refactoring skill's detection re-run treats
  a routed rule's hit in a touched file as this session's, and a `//nolint` already in
  a touched file as a hit of the rule it suppresses, to be routed and deleted with the
  fix; a request to make the linter pass without suppressions is met when the touched
  packages carry none. For R8 a deployable step is one island and its caller per
  commit, never every caller threaded at once. The workflow's ship summary carries
  @refactoring's `Stop check` block verbatim. Motivated by a refactor-group run that
  removed the named global, left `var region` and `init()` beside it with their
  `// TODO` suppressions "as scoped", and threaded three packages in one commit.
- **The review report renders every finding and every cluster; a count is never a
  finding.** Each surviving finding, each cheaper alternative the skeptic shipped and
  each non-KEEP critic verdict renders in the hunter's shape — the `file:line`
  anchor first, then the rule and the falsifying question it answers by number and in
  the question's own words (`R1 Q5: host, port and tls travel together across three
  signatures`), then the move named exactly as the rule's Fix pattern section spells
  it, then effort (S for a critic line) — on its own line, or on one shared-shape
  line that lists every anchor when many findings share one shape. Roll-ups such as
  `R9 (46 findings)` or `R1 (8 findings): highlights …` are forbidden whatever the
  scope: a finding without its anchor is a claim, a whole-repository review with a
  hundred and thirty findings renders a hundred and thirty anchors, and the header
  reconciles each hunter's tally with the anchors rendered under it (`R7 7/7`) before
  the report is emitted, so a rule dropped in the merge is visible. The cluster pass runs over every
  hunter finding, kept or refuted, and renders one `🔗 CLUSTER` entry per anchor that
  two or more rules converged on — titled by the anchor itself, never by a
  description, with the skeptic's verdict when it reviewed an extraction there, and
  never only the largest. Motivated by the go-2.10.0-5828c34 baseline and
  the review-full runs after it: one whole-repository report rolled its findings up by
  rule and lost twelve recall graders, six converged clusters (retention, Catalog.Find,
  Job.Kind, ProcessHeartbeat, Reporter, the role-named packages) were found by the
  hunters and never rendered, and the single-file reviews of cases B, C and E named
  the file without the question id and described the move instead of naming it.

## [2.10.2] - 2026-09-14

### Changed

- **The skeptic scores what a type owns for the compiler and the reader, and the
  score is the verdict.** R1's juiciness scorecard gains a fourth block: making an
  invalid state unrepresentable (a value that exists is valid for its whole lifetime,
  so a sentinel, a defensive re-check or a second validating copy downstream is
  deleted — earned only when the whole lifetime holds: the R2 construction path, a
  validating constructor over unexported fields with the zero value valid or never
  escaping and no in-package literal around it, and R12's paths after construction,
  no unchecked setter and no internal slice or map escaping by reference; never by a
  bare alias that still admits every literal) and giving the story a noun it needs (a
  call-site loop, flag pair or repeated predicate that becomes a named method) score
  +2 each, and both score 0 for a wrapper whose every literal is as valid as any other.
  The skeptic earns those points by evidence like the others (the `file:line` of the
  check the type deletes plus the constructor that guards construction, the call site
  that becomes its method) and no longer leans REFUTED on a marginal
  score: 0–1 is refuted, 4 and above confirmed, and a 2–3 survives as a
  `CONFIRMED (score N, judgment call)` with the cheaper alternative beside the type
  for the user to choose. Motivated by the go-2.10.0-5828c34 eval baseline, where the
  skeptic scored the retention, endpoint and node-collection types of cases A, B and C
  at 0–3 and refuted each, while the refactor path extracted exactly those types and
  passed the art judges; the case D ceremony wrappers (`ReplicaCount`, `Name`) still
  score 0 on every block.
- **The review's waiting rules name the real mechanism.** Hunters are spawned together
  as foreground `Agent` calls and their results return in the same message; the skeptic
  and the critic share one hunter-free message; the review never polls
  (`ReadNotifications`, `ListAgents`, `Monitor`, scheduled wake-ups). Earlier drafts of
  this entry blamed an omitted `run_in_background` flag, then a foreground quota, and
  capped hunters at six per message; all three were wrong about the cause. A Claude Code
  cloud session exports `CLAUDE_AUTO_BACKGROUND_TASKS`, under which the harness turns any
  foreground call still running after 120 seconds into a background task answered "Async
  agent launched" — every such conversion in the eval traces sits at exactly 120.0 s,
  whatever the batch size — and the eval runner passed that flag through to the agent
  under test. On a developer's shell the flag is unset and a foreground call blocks until
  the hunter returns; with the flag stripped, three whole-repository reviews ran in one
  segment each with no polling (98, 98 and 86 of 111 recall graders, against 94–95
  before). The skill now says what a cloud session does and that an auto-backgrounded
  hunter's result arrives by itself, never polled for and never re-spawned; the
  six-per-message cap is gone.
- **Review and analyze resolve their scope by one ladder, and never widen it.** An
  explicit argument names the scope (`--all` for the whole repository — the only way to
  get a whole-repository audit); otherwise the working tree's changes against `HEAD`;
  otherwise, with a clean tree, the current branch against its base (the merge-base with
  `origin/main`, `main` or `master`), which is the ceiling; otherwise "nothing to review",
  named as such, with no hunters and no verdict over an empty scope. Before, `/go-ldd-review`
  inherited the review skill's "staged changes by default" and `/go-ldd-analyze` fell back
  to every `.go` file when nothing had changed, so a clean tree produced either an empty
  certified review or an unrequested whole-repository audit depending on the run. The
  `pre-commit-review` skill states the same contract for its diff-scope input.
- **R2: the Null Object is named and no argument is nil.** The 2.10.1 example
  defaulted a nil `sink` inside the constructor, which keeps `NewReporter(nil)`
  legal and only relocates the nil-check; the first re-run of the nil-handling
  refactor on 2.10.1 reproduced exactly that shape. The example now supplies
  `DiscardSink()` through an option and the fix move says the default is named and
  passed, never inferred from nil. The refactoring skill's move table carries the
  same line, because the second re-run reached the option shape and then introduced
  a one-implementation `Sink` interface for the no-op: the agent applying the move
  reads the skill, not only the rule.

## [2.10.1] - 2026-09-11

### Changed

- **R2 and R11: absence is a value.** R2 gains the design point and the fix move
  the review was missing: an *optional* collaborator (logger, sink, clock, metrics)
  is never a nil-able field with a guard in every method — the constructor
  substitutes a do-nothing value (Introduce Null Object, R11), and only a
  *required* collaborator is rejected in the constructor. R2's falsifying questions
  Q2 and Q6 name that fork so a hunter routes each finding to the right move. R11's
  Null Object entry now states the Go shape: a no-op implementation only when an
  interface already exists, otherwise a value of the concrete type composing
  `io.Discard` (the standard library's own Null Object), and never a new interface
  for the sake of the no-op (R6). Motivated by the go-2.10.0-5828c34 eval baseline,
  where both nil-handling reviews proposed "reject nil in the constructor" for an
  optional sink and the refactor introduced a one-implementation interface.

### Internal

- **Generated plugin directory**: the plugin's source now lives in the
  repository's `core/` (language-neutral text) and `lang/go/` (the Go binding:
  profile scalars, include snippets and files copied through), and
  `tools/ldd-gen` renders them into this directory. The rendered files are
  byte-identical to the hand-written ones they replace; nothing an installed
  plugin sees changes.

### Added

- **Behavioral evals**: the plugin's skills, agents and workflow are measured by
  eval cases in the `claude plugin eval` format that run the plugin against a
  deliberately bad Go service planting every R1–R12 falsifying question at least
  once, with a control per rule. The cases, fixture, runner and baselines live in
  the separate [weka/ldd-evals](https://github.com/weka/ldd-evals)
  repository so an installed plugin carries none of them. This repository keeps
  `evals/README.md` as a pointer, `scripts/evals.sh` to clone and run a tier
  against the current checkout, and `docs/` describing the mechanism. Two
  baselines on plugin 2.10.0 are recorded there: `baselines/go-2.10.0-681fdb0/`
  on the hand-written plugin and `baselines/go-2.10.0-5828c34/` on the generated
  one, the current reference, which the R2/R11 change above answers.

## [2.10.0] - 2026-08-20

The repo brain had one audience: a session with this plugin installed. In a
monorepo most contributors — and their agents — don't have it, so the network's
rules lived nowhere they could find and nothing enforced them. This release
makes the doc root a standard, self-describing artifact: an Open Knowledge
Format (OKF v0.2) bundle any tool can consume, with its own maintenance manual
inside and a CI gate outside.

### Added

- **OKF v0.2 bundle conformance (R9)**: content docs carry YAML frontmatter —
  required `type` (the spec's one required key) and `description`; optional
  `title`/`generated` (OKF's provenance key)/`tags` and lifecycle
  `status`/`stale_after`, the frontmatter-native form of the ⚠️ stale flag.
  Indexes stay bare, as the spec reserves them; the root index carries only
  `okf_version`. R9 is a stricter profile of the spec built from spec-valid
  keys, so the bundle stays consumable by any OKF tool. New falsifying
  question **Q7** checks the bundle contract mechanically.
- **Drift-check rule (R9)**: a doc's index line IS its `description`, copied
  verbatim — the description is the single source, and the conformance gate
  fails when the copy drifts; `check-repo-brain.sh --fix` rewrites drifted
  lines from the descriptions (the one mechanical repair the gate performs).
  The map of maps is directory-shaped (per-topic subdirectories with their
  own bare index.md), and the split lands in the same commit as the
  `See docs/...` path rewrite.
- **One-way link policy (R9)**: write an edge only when no structure implies
  it — no child→parent backlinks, no `related:` frontmatter key, no `## Related`
  section; lateral links go inline with the reason in the sentence. `log.md` is
  never emitted.
- **Self-hosting conventions doc**: BOOTSTRAP creates `<docroot>/conventions.md`
  (template in reference.md) — the network's maintenance rules written for
  contributors without this plugin, listed first in the index.
- **AGENTS.md routing block**: upgraded from "fallback when CLAUDE.md is
  absent" to first-class multi-tool coverage — root and nested per sub-project
  (closest file wins), pointing every AGENTS.md-reading agent at the index and
  conventions.md. Authored once: CLAUDE.md embeds it via `@AGENTS.md` (plus the
  `@<docroot>/index.md` map import) instead of duplicating the routing prose.
- **New `scripts/check-repo-brain.sh`**: dependency-free conformance gate
  running Q1–Q3 and Q7 over every doc root (repo root plus each go.mod
  sub-project): transitive reachability from the root index, both edge
  directions, the file:line ban (URL spans, fenced code blocks, and glob
  patterns exempt), exact-path root wiring (missing AGENTS.md routing is an
  advisory, matched as a fixed string so dotted doc roots never ride a
  look-alike path), the full frontmatter contract (termination; `type` valued
  feature/architecture/guide; a non-empty `description`; bare indexes;
  root-only `okf_version`, exactly one, valued `"0.2"`), every index line
  checked against its target's `description`, and the lifecycle advisory (a
  target stale by `status: deprecated` or a past `stale_after` whose index
  line lacks ⚠️). A link into a missing directory is a broken link, never a
  skip. Docs→code resolution is set-based and Go-shaped: one pass builds the
  repo's declaration set — single-line and grouped `type (`/`var (`/`const (`
  declarations, functions, methods, plus `pkg.Ident`/`Type.Method` ownership
  pairs, so a qualified token resolves only against its actual owner; a
  token missing there still resolves as a whole word in any non-markdown repo
  file (config keys, alert names); external `pkg.Sym` (stdlib, dependencies)
  is exempt. Dogfooded on a 1,271-file production repo: ~55 s per run, zero
  false-positive classes left. BOOTSTRAP installs it into
  target repos and suggests the
  one-line CI wiring. Exit 0 clean/not-adopted, 1 violations, 2 usage error or
  internal scanner failure (a failed scan is inconclusive, never silently
  clean); every failure message points at conventions.md. Everything
  language-specific in the gate sits in one delimited adapter block behind a
  small `LANG_*` / `lang_*` contract; the driver around it (Q1, Q3, Q7, doc
  links, `--fix`) is language-agnostic. Portable across awks (gawk, mawk, BSD
  awk).
- **New `scripts/check-repo-brain_test.sh`**: the gate's fixture matrix as a
  committed test — 35 cases across Q1/Q2/Q3/Q7, `--fix` round-trips, usage
  errors, and the no-code scope, built from POSIX tools in a temp dir. Its
  differential mode (`GATE_REF=<other script>`) fails on any output, exit-code,
  or `--fix` difference between two versions of the gate — the contract a
  refactor, or another language's adapter, must meet.

### Changed

- **BOOTSTRAP is now a migration pass too**: frontmatter is verified-or-added
  on content docs (never duplicated) and stripped from indexes, so a network
  wired by an older plugin version converges to the current rules in one
  idempotent re-run; an un-inferable `type` goes to the advisory report, never
  guessed.
- **Feature Doc Template's `Related` section removed**: lateral doc links go
  inline, in the sentence that states the relationship — a relationship that
  cannot find a sentence in the body is not worth an edge.

## [2.9.1] - 2026-07-23

A real 143-line file surfaced the gap v2.9.0 left open: every one of its nine
unexported symbols carried a comment — one of them 22 prose lines — because the
tier budget caps a comment's size but nothing decided whether it should exist.

### Added

- **Visibility default (R9)**: unexported symbols get NO comment. The name is
  the documentation; a name that needs a comment wants a rename or an
  extraction (R3) first. The special case is ONE line carrying a very
  high-value toolbox item — an ordering constraint, an external library
  quirk, the WHY of a magic number, the package's one real policy. Anything
  more belongs to the exported caller, the package doc, or the feature doc.
  The tier table now explicitly prices exported API only.
- **New case file `examples/private-comment-noise.md`**: the nine-helper file
  with per-symbol verdicts (four one-liners survive, five comments deleted;
  ~68 comment lines become 4) and the full "after". Its path rides in the
  comment-critic's spawn payload from both @pre-commit-review and
  @documentation.
- **New anti-toolbox entry: review-defense narration** — the writer arguing
  with an imagined reviewer ("bounds-checked: it never indexes an empty
  slice", "deliberately narrow — not a generalized table"). The code shows
  its own safety; a design choice worth defending is defended in the feature
  doc.
- **Critic bias for unexported symbols**: the question is existence, not
  size — default verdict DELETE; TRIM down to the one high-value line only
  when it already exists in the comment; never propose growing a private
  comment.
- **@documentation writes accordingly**: FEATURE step 3 now writes godocs for
  exported symbols only by default.

## [2.9.0] - 2026-07-23

Lessons from a repo owner's hard review of a large generated PR: the reviewer
could merge the code but "could not reasonably ask another human to maintain
the result". Two themes: comments that need the code (or a decoder ring) to be
understood, and a feature PR that silently adopted new engineering practices.

### Added

- **Empathy test — the plain-English test grows teeth** (R9 test 3, renamed
  plain-English/empathy test). New persona anchor: write for a fresh graduate
  whose first language may not be English. New failure modes: unexplained
  acronyms and insider jargon ("DTO", "tristate") in comments AND in the symbol
  names they document; and **self-standing** — a comment must be understandable
  BEFORE reading the code ("if I need to read the code to understand the
  comment, the comment adds negative value"); forward references to other
  comments fail. The comment-critic now reads each comment before the
  surrounding code so the self-standing check is built into its protocol.
- **Decoder-ring references join the provenance anti-toolbox** (R9 floor +
  toolbox catalog + critic): plan/decision/test-plan IDs ("T-04-02", "D-07"),
  requirement tags ("REQ-SVC-01"), spec section refs ("spec §4") fail even
  when they resolve inside a repo doc — the fact goes in the comment as plain
  prose, the doc through one See-edge, the ID stays in the doc. Worked ❌/✅
  example (`userResponse`) added to the catalog.
- **Restated repo idiom is a floor failure mode** (R9 + catalog + critic): a
  comment justifying a convention the repo applies everywhere (pointer field =
  "omitted vs explicit zero") is noise even though it is technically a WHY —
  the convention lives once at rung 2. The critic greps the repo for the same
  pattern before crediting such a rationale.
- **See-edge placement rule** (R9): the `See docs/<feature>.md` line is free
  under the budget ONLY as its own trailing line; a doc reference braided into
  the summary sentence is clutter, not an edge.
- **When-in-Rome check** (@pre-commit-review step 1 + new 🟠 New Practice
  category + new maxim): anything the diff introduces that the host repo does
  not already use — test mechanisms (golden files), dependencies, tools, config
  conventions, repo-level file edits bundled into a feature diff — is flagged
  as an adoption decision that belongs to the repo owner; the fix is a
  discussion or a separate PR, never silent inclusion. Detection is
  comparative: grep the repo outside the diff for prior use.
- **Two new maxims**: "Empathy is a core engineering value" (borrowed from a
  reviewer's coding standards) under Clarity and knowledge; "When in Rome,
  code as the Romans do" under Process and economics.
- **Name-jargon note in the critic**: renames are not the critic's to order,
  but when the empathy test fails because the jargon lives in the symbol name
  itself ("DTO"), the verdict block carries a rename recommendation for the
  caller to route. (Added after a live run where the critic rewrote a comment
  but left the jargon name unremarked.)

## [2.8.0] - 2026-07-20

### Added

- **Comment Value Toolbox + comment-critic — comments now have an adversarial
  reviewer.** Reviewers reported ldd-written comments as noise: restated code,
  filled templates, no context. Root cause was architectural: @pre-commit-review
  runs in Phase 4, @documentation writes godocs in Phase 5 — comments were never
  adversarially reviewed, only self-checked by their writer.
  - **The Comment Value Toolbox**: a named, growable catalog of the ways a comment
    delivers value — WHY-not-WHAT, wider context, use cases/flows, boundary
    contract, guarantees, network edge. Normative kinds list in R9's comment
    policy; the catalog with worked examples lives in @documentation's
    reference.md and is designed to grow.
  - **Three-test standard** (normative in R9): toolbox-value (floor: a prose line
    delivering no toolbox value is cut; ceiling: the comment must carry the
    highest-value items for its symbol's tier — short-but-dodging fails too),
    tier budget (from v2.7.0), and plain English (everyday words, short
    sentences — not all readers are native speakers; applies to godocs AND
    feature docs). The floor names **provenance** a failure mode — PR numbers,
    review items, "the previous behavior" narration — under the 5-year reader
    lens: readers care how the product behaves now, not which review round
    produced it; history is rewritten as present-tense rationale, and
    incident/ticket refs survive only as rationale. Falsifying questions
    unchanged.
  - **New `comment-critic` agent**: read-only, single obsession — comment value.
    Judges every comment in the diff (godoc, in-body, test) against the three
    tests; verdicts KEEP / TRIM / REWRITE / DELETE with evidence; every rewrite
    names the toolbox item it delivers. In-body block-narration comments route to
    R3 (extraction candidates). Adversarial default: uncertain → fails.
  - **@documentation closes the timing gap**: write-time three-test gate in
    step 3, then a critique loop — spawn the critic on the full diff, auto-apply
    every non-KEEP verdict, re-critique once to confirm; report carries the delta
    (N deleted · M trimmed · K rewritten). Philosophy gains "plain words over
    clever words".
  - **@pre-commit-review** spawns the critic on the standalone/PR path whenever
    the diff contains comments; verdicts land as 🟡 Readability Debt, advisory.

### Changed

- **`Task` → `Agent` tool rename** across all skill and command frontmatter and
  prose: Claude Code renamed the subagent-spawning tool in v2.1.63; `Task` still
  works as a backward-compat alias, but the plugin now uses the canonical name.

## [2.7.0] - 2026-07-20

### Changed

- **Tiered godoc budget — R9's comment policy now has hard numbers.** Generated
  godoc comments were verbose enough to slow human review; "menus, not forms" was
  guidance without a bound. R9's rung-1 comment policy is now a **1–5 prose-line
  budget scaled by the symbol's role**: helpers 0–1 line, contract types (parsing
  constructors, self-validating types) 2–3, crossroads (entry points, orchestrators,
  feature front doors) up to 5. Blank `//` lines, the `See docs/<feature>.md` edge,
  and short inline examples (2–4 lines) are free; overflow moves to the feature
  doc — the placement rule made operational at write time. Two bounded escape
  hatches: a package that genuinely earns more moves its godoc to a dedicated
  `doc.go` (~20–30 lines), and a crossroads that deserves richer inline godoc gets
  an optional **expand recommendation** in @documentation's FEATURE report instead
  of extra lines — a human decides. Guidance-only: falsifying questions, hunters,
  and the skeptic are unchanged.
  - `@documentation` FEATURE step 3 applies the budget; its report format gains an
    optional `Expand recommendations` section.
  - reference.md godoc menus annotated with tier budgets; new `doc.go` hatch note,
    checklist budget items, and an over-budget → trimmed-to-tier worked example.
  - Root `coding_rules.md` Comments section aligned with the budget.

## [2.6.0] - 2026-07-10

### Added

- **Finding clusters — design-first routing for related review findings.** Hunters
  are single-obsession and blind to each other, so when findings from ≥2 different
  rules converge on one anchor (the same type, field/discriminator, or function),
  that independent convergence is evidence of a missing domain concept — a
  juiciness scorecard that filled itself in. Fixing such findings member-by-member
  produces partial patches that undo each other (R1 names an enum that R11's move
  then replaces; R2 places validation that R11's move relocates).
  - `@pre-commit-review` step 4 gains a **cluster pass**: convergent findings are
    reported as first-class 🔗 CLUSTER entries with a root-cause hypothesis and a
    design-first routing note; members stay in their categories, tagged. Clustering
    is reporting — the skill still never edits.
  - The orchestrator's Phase 4 gains **cluster routing**: clusters go to
    `@code-designing` in a new **cluster-scoped mode** (skips the architecture scan
    and user-OK gate — acceptance was inherited when the findings were accepted;
    designs only the one concept the cluster names), then `@refactoring` implements
    the mini plan; member findings resolve as consequences of one design.
    Singletons route directly to `@refactoring`, unchanged.
  - `/go-ldd-quickfix` Phase 4 follows the same routing.

## [2.5.0] - 2026-07-10

### Added

- **`maxims.md` — the uncompiled layer above the rules.** Rules are compiled
  judgment (detection command + violation criterion + fix pattern); maxims are the
  named questions that *generate* such rules in situations no rule anticipated:
  "Tell, don't ask", the Law of Demeter, "Make illegal states unrepresentable",
  "Parse, don't validate", "Duplication is far cheaper than the wrong abstraction",
  "YAGNI", "Three strikes", "A little copying is better than a little dependency",
  "The bigger the interface, the weaker the abstraction", "Make the zero value
  useful" (held in explicit tension with R2), "Make the change easy…", "If a test
  is hard to write, the design is wrong", "If it hurts, do it more often",
  "Premature optimization…", "Clear is better than clever", "Once and only once",
  "Depend in the direction of stability". Each entry: the quote, attribution, the
  question it makes you ask, and the rules that compile it (or *uncompiled* status).
- **The contract: maxims propose, evidence disposes.** Maxims are wired into the
  three judgment points and banned from the evidence path:
  - @code-designing gains `<maxim_interrogation>` — the plan is questioned with the
    maxims before types are committed (design has no diff to grep; questions are
    the only tool there)
  - @refactoring's escalation now frames *why code resists* in maxim vocabulary
  - the `overabstraction-skeptic` cites Metz/Pike/YAGNI by name in verdicts — a
    named principle is an argument, "feels unnecessary" is not
  - the `rule-hunter` evidence protocol explicitly forbids maxim-justified findings
- **Graduation path**: a maxim that keeps generating findings no rule can express
  gets compiled into an R-file — R11 and R4's feature-envy question are graduates
  of exactly this path.
- **The Message Chains ↔ Middle Man pair** (Fowler's opposing smells), compiled to
  its post-Tell-Don't-Ask residue as two R4 fix-pattern bullets: a chain is a
  placement signal (move the behavior; only boundary egress keeps the chain, inside
  the adapter), and a pure-forward method is R1's ceremony verdict applied per
  method (delete forwards that own no rule; domain-type embedding manufactures the
  smell in one line). No R13 — after the behavior moves, nothing detectable
  remains, so the pair is guidance, not a rule.
- **House maxim: "Every indirection must earn its keep"** — the generalized
  juiciness test, named as the plugin's own synthesis: one principle at six
  granularities (type/interface/method/dispatch/guard/copy), enforcement agent the
  `overabstraction-skeptic`; each rule's inverse trap is its retrospective form.

## [2.4.0] - 2026-07-10

### Added

- **Phase 1.5 PREPARE — autonomous preparatory refactoring** (Fowler: "make the
  change easy, then make the easy change"). After the user approves the design plan,
  the orchestrator surveys the plan's touch points with the existing rule detection
  greps and reshapes what the change is about to hit — before the first RED, in its
  own commit(s). Decisions are made by four mechanical gates, never by stopping to
  ask: **MULTIPLY** (only violations the plan would multiply qualify), **SAFE**
  (characterization tests first on uncovered paths), **BOUNDED** (S/M efforts
  proceed, L defers to the Phase 4 report), **SKEPTICIZED** (any extraction is
  judged by the over-abstraction skeptic, scored against the plan in hand).
  Autopilot never pauses; the PREPARATION LOG is a record, not a question.
- **RED-friction escape hatch** (Phase 2): a RED test that resists — fixture
  surgery, global mutation, driving layers to reach a seam — is a prep signal the
  survey missed; suspend the cycle, run the same gates, land the prep commit,
  re-enter RED.
- **`@refactoring` `<preparatory_mode>`**: same routing table and moves, different
  trigger (the plan, not the linter — targets are usually lint-green) and different
  stopping criterion: not "linter green" but "the feature now lands add-only";
  full suite green after every move; prep commits segregated from feature commits.
- **`/go-ldd-prepare <change> [files]`** — standalone entry: describe the impending
  change, get the survey + gates + reshaping without the full five-phase workflow.

## [2.3.0] - 2026-07-10

The Fowler wave — adopting the *Refactoring* (2nd ed.) ideas the rule set didn't
already embody. (Much of the catalog was already here under other names: Extract
Function → R3, Replace Primitive with Object → R1, Repeated Switches → R11,
Speculative Generality → the over-abstraction skeptic, the Two Hats → the
RED→GREEN→REFACTOR loop.)

### Added

- **`rules/R12-mutation-discipline.md`** — Fowler's Mutable Data smell family with
  Go aliasing teeth: a validated value changes state only through methods that own
  its invariants. In Go, `return g.perms` returns a mutable alias into the
  "validated" state — R2's validate-once guarantee is void the moment an internal
  slice escapes. R12 owns:
  - Copy on the Way In — constructors clone slice/map arguments (or build fresh)
  - Copy on the Way Out / Encapsulate Collection — queries return clones or `iter.Seq` iterators, never internal references
  - Separate Query from Modifier — split hybrids; pure naming cases stay with R3's Honest Rename
  - Remove Setting Method — no unvalidated mutation paths around a validating constructor (construction itself stays R2's)
  - Split Variable — one assignment per meaning
  - the inverse trap: ceremony copies of data that never escapes, mirroring R1's over-abstraction symmetry
- **Split Phase move in R3** (Fowler's opening example): a function interleaving
  parsing with computation splits into phase 1 producing an intermediate domain
  structure and phase 2 consuming it — distinct from Extract Function because it
  introduces a data structure *between* the steps; collapses into R2's `ParseX`
  when phase 1 validates.
- **Data Clumps question in R1** (Introduce Parameter Object / Preserve Whole
  Object): the same parameter group in ≥2 signatures is a type asking to exist —
  the scorecard already rewarded grouping; now a falsifying question hunts it.
- **Feature Envy in R4** (Move Function): a new fix pattern (Move Method to the
  Envied Type) and falsifying question — a function reading a foreign type's data
  more than its own moves onto that type, then re-places via the ladder.
- Wiring: pre-commit-review hunts R12 (🔴 Design Debt), code-designing dispatches
  R12 at design time (closed mutation surface in the checklist), refactoring's
  pattern index owns the five R12 moves. R12 has no owning linter (like R9) — no
  routing-table row.



## [2.2.0] - 2026-07-10

### Added

- **`rules/R11-conditional-dispatch.md`** — the Anti-IF rule, adapting the Anti-IF
  movement's core insight (Cirillo, 2007) to the rules-as-data architecture: a
  conditional that asks what a value *is* may exist once; the second copy of a
  kind/type discriminator is a missing polymorphic type. R11 owns:
  - Replace Duplicated Switch with Interface Dispatch — variants become leaf types, the decision moves to a `ParseX` boundary constructor (R2's behavioral twin: *decide* once at the edge)
  - Replace If-Chain with Strategy Map — single-behavior variance dispatches through a map, comma-ok at the boundary only
  - Introduce Null Object and Split Flag Argument
  - the sanctioned form: Keep the Single Exhaustive Switch — one site over a closed enum stays, named per R1 and proven complete by the `exhaustive` linter
  - the inverse trap: dispatch abstractions that delete no duplication are ceremony — one switching site with trivial variance keeps its switch (mirroring R1's over-abstraction symmetry and R6's earned-interface test)
- **`examples/anti-if-dispatch.md`** — case law: a three-site channel switch (already
  drifted) collapsed to interface dispatch, the strategy-map variant, and the worked
  rejection where the skeptic kills the extraction and the switch goes exhaustive
  instead. Pasted to the skeptic alongside R11 dispatch proposals.
- **`examples/switch-to-polymorphism.md`** — second R11 case file (real production
  code), the type-switch sibling of anti-if-dispatch: an already-polymorphic value
  un-dispatched by a field-unpacking type switch becomes a fill-style interface
  method. Covers the tempting wrong fix (extract-per-case as ceiling, not cure),
  fill-don't-construct ownership, the earned + sealed interface (R6), and the
  dependency-direction rejection — orthogonal to the juiciness rejection — where
  the consumer owns the wire format and the switch legitimately stays as pure
  dispatch.
- Wiring: pre-commit-review hunts R11 (🔴 Design Debt), its dispatch proposals face
  the over-abstraction skeptic with the new case file as payload, code-designing
  dispatches R11 at design time (one dispatch owner per variant family in the
  checklist), refactoring + lint-fixer route `exhaustive` failures and
  discriminator-shaped `dupl` hits to it.

## [2.1.0] - 2026-07-07

### Added

- **`rules/R10-concurrency-safety.md`** — restores the concurrency coverage that v2.0.0 dropped when the generalist reviewer was retired (v1's "Design Bugs" checklist §8 and anti-patterns §9 had no rule home). R10 owns what static analysis cannot prove:
  - every goroutine has an owner (stop + wait) and a provable exit path
  - shared mutable state is guarded where it lives (mutex next to the data, or confined/handed off)
  - no `time.Sleep` on cancellable production paths — timer `select` with `ctx.Done()`
  - the inverse trap: guards and goroutines that are ceremony (single-goroutine mutexes) get deleted, mirroring R1's over-abstraction symmetry
- Wiring: pre-commit-review hunts R10 (leaks/races categorized as 🐛 Bugs; sleeps/ownership/mutex-placement as 🔴 Design Debt), its "Extract Synchronized Owner" proposals face the over-abstraction skeptic, code-designing dispatches R10 at design time, refactoring + lint-fixer route `go test -race` failures and `govet copylocks` to it.

### Explicitly out of R10's scope

Mechanical error-handling checks (ignored errors, unclosed response bodies, copied locks) stay with the linter — `errcheck`, `bodyclose`, `govet` — per the "linter says WHAT" division. Judgment-level silent-failure review (fallback legitimacy, error-message quality) is served by external review tooling, not duplicated as a rule.

## [2.0.0] - 2026-07-07

The **rules-as-data** release. The unit of knowledge is now the rule, not the phase: each design principle lives exactly once in `rules/`, and every skill, agent, and command is a thin view or worker over those rules.

### Breaking

- **Removed the `quality-analyzer` and `go-code-reviewer` agents.** Anything that invoked them directly ("use the quality-analyzer agent", custom commands, references in your CLAUDE.md) will fail with "unknown agent".
  **Migration:** `/go-ldd-analyze` replaces quality-analyzer's combined tests+lint+review report; `@pre-commit-review` replaces go-code-reviewer with the hunter/skeptic review.

### Added

- **`rules/` — R1–R9, the single source of truth.** Each rule file states its Principle, Why, a canonical before/after, Design guidance (forward), a Fix pattern (backward), and Falsifying questions with grep-able detection commands:
  R1 primitive obsession · R2 self-validating types · R3 storifying · R4 helper placement · R5 vertical slice · R6 test-only interfaces · R7 test placement · R8 no globals · R9 repo-brain (documentation network).
- **`examples/` — case law.** Deep worked studies cited by the rules: `storify-leaf-type`, `overabstraction-cidr`, `dependency-rejection`.
- **New agents** (spawned programmatically, payload-fed, isolated contexts):
  - `rule-hunter` — single-obsession reviewer; gets ONE rule file pasted in full, hunts only that rule across the diff, returns evidence-backed findings.
  - `overabstraction-skeptic` — devil's advocate that tries to kill every "extract a type/package" proposal using R1's juiciness scorecard; refuted proposals ship a cheaper alternative instead.
  - `lint-fixer` — runs the full-repo lint-fix loop in an isolated context (token noise stays out of your conversation); fixes mechanical issues, escalates design failures with a rule route.
- **`/wire-repo-brain [path]` command** — bootstrap the R9 documentation network on an existing repo in one pass: code→docs edges, `index.md`, CLAUDE.md wiring.
- **Composition-ladder testing model** in `@testing`: test each behavior at the lowest rung that contains it; rung-tagged reusable patterns in the testing reference.

### Changed

- **Review is now hunter/skeptic and advisory.** `@pre-commit-review` grep-prefilters the diff per rule, spawns one parallel `rule-hunter` per rule with hits, then the skeptic pass; the merged report categorizes findings (🐛 Bugs / 🔴 Design Debt / 🟡 Readability / 🟢 Polish) and **never blocks a commit**. Expect more parallel subagent activity during review than v1's single reviewer.
- **The orchestrator runs a per-behavior RED→GREEN→REFACTOR loop** (Phase 2) with package-scoped lint each cycle, instead of phase-batched implementation. Full-repo lint runs once, in Phase 3, via `lint-fixer`.
- **Skills were thinned to directional views** (~100–150 lines) that sequence and route into the rules — `@code-designing` is the forward view (design before code exists), `@refactoring` the backward view (linter failure → owning rule's Fix pattern). Duplicated reference content was deleted; skill names are unchanged.
- **`@documentation` is now the R9 repo-brain author** with FEATURE mode (Phase 5, document behavior after a change) and BOOTSTRAP mode (wire a repo's documentation network).
- Commands (`/go-ldd-analyze`, `/go-ldd-autopilot`, `/go-ldd-quickfix`, `/go-ldd-review`, `/go-ldd-status`) updated to the new phase model; names and file-targeting behavior unchanged.

### Unchanged — no action required on upgrade

- Plugin name, all six skill names, all five pre-existing slash commands, auto-detection triggers, and the zero-configuration promise (test/lint commands discovered from Makefile/Taskfile/README).
- The opt-in package-size hook.

## [1.0.0] - 2025-10-28

Initial release as a Claude Code plugin: five-phase linter-driven workflow (design, TDD, lint, review, document) with skills, the `quality-analyzer`/`go-code-reviewer` agents, `/go-ldd-*` commands, and the package-size hook.

Notable unversioned improvements between 1.0.0 and 2.0.0: auto-pilot mode and review agent commands, evidence-based review with test-only interface detection, self-validation ownership rule, improved lint-failure flow, and making the package-size hook opt-in.

[2.6.0]: https://github.com/weka/linter-driven-development/releases/tag/go-ldd-v2.6.0
[2.5.0]: https://github.com/weka/linter-driven-development/releases/tag/go-ldd-v2.5.0
[2.4.0]: https://github.com/weka/linter-driven-development/releases/tag/go-ldd-v2.4.0
[2.3.0]: https://github.com/weka/linter-driven-development/releases/tag/go-ldd-v2.3.0
[2.2.0]: https://github.com/weka/linter-driven-development/releases/tag/go-ldd-v2.2.0
[2.1.0]: https://github.com/weka/linter-driven-development/releases/tag/go-ldd-v2.1.0
[2.0.0]: https://github.com/weka/linter-driven-development/releases/tag/go-ldd-v2.0.0
[1.0.0]: https://github.com/weka/linter-driven-development/commit/746ae7d
