---
name: lint-setup
description: |
  Compares the linter setup and the mutation testing tool of this repository with the LDD recommended setup, and agrees a tighter setup with the user before any edit. Applies to the languages that no installed language-specific linter-driven-development plugin covers.
  WHEN: the user asks to compare, align or set up the linter config or the mutation testing tool with the LDD recommended setup, or runs /ldd-setup.
  Shows, per rule, the recommended value, the project's value and the finding count at each; the user decides per rule; files change only after the user agrees to the edit plan. Not for fixing lint findings.
allowed-tools:
  # residue-exempt: the check commands of the linters that the plugins ship recommended configs for.
  - Read
  - Grep
  - Glob
  - Edit
  - Write
  - WebSearch
  - WebFetch
  - Bash(bash *ldd-lint.sh *)
  - Bash(git *)
  - Bash(golangci-lint run *)
  - Bash(golangci-lint linters *)
  - Bash(golangci-lint config *)
  - Bash(ruff check *)
  - Bash(npx --no-install eslint *)
  - Bash(lint-imports --no-cache *)
---

<objective>
Compare the linter setup of each project with the recommended setup of this plugin.
Check also that the mutation testing tool of R7 is installed and has a task. Agree a
tighter setup with the user. Then make only the agreed edits. This skill is a
conversation with the user, not a report. The user may not know linter internals:
say each finding in plain words.

The thirteen rules do not change. A value the user relaxes changes the linter only;
the review keeps the limits of the rules.
</objective>

<promise>
**Follow these steps in this order, and edit nothing before step 6.**

- An edit is any change to a file in the repository: a linter config, a task file, a
  CI workflow, a hook config, a suppressions file, `.ldd-lint.yaml`. A temporary file
  outside the repository is not an edit.
- `allowed-tools` lets you read, search, edit, write, run the doctor, run `git` and
  run the check commands of the linters with no prompt. Installs and all other Bash
  calls ask the user first. Thus only this text guards the edits: the user's yes to
  the full plan in step 6 is the one approval of every edit.
- Before step 6, do not run a linter with a fix flag. A fix setting in a config (for
  example `fix = true` or `issues.fix: true`) counts as a fix flag: turn it off on the
  command line, as the linter reference shows. Do not run a command that writes
  a suppressions file or a baseline file into the repository. Do not run `git add`,
  `git commit`, `git checkout`, `git stash`, `git reset` or `git clean`. Do not
  install a package.
- Put every temporary file outside the repository, in every step: a temporary config,
  and the output of the doctor, of the script and of a linter run. Never redirect the
  output of a command into a file in the repository.
- **Headless:** when no user turn can come after step 5 (a headless run, or a run as
  a subagent), print the layer map of step 3b, the table of step 5 and the plan
  of step 6, and stop. Edit nothing.
</promise>

<paths>
- The script: `<this skill dir>/../../scripts/ldd-lint.sh`. Call it as one direct
  command, with the path not in quotes, for example
  `bash <this skill dir>/../../scripts/ldd-lint.sh doctor --root <dir> --tsv`.
  The allowed pattern is `bash *ldd-lint.sh *`. Do not put quotes around the path, and
  do not put a variable, a `cd` or a pipe around the command: the pattern then does
  not match, and each call asks the user.
- The recommended configs: `<this skill dir>/../../setup/`.
- The linter reference: `<this skill dir>/<linter>.md`, where `<linter>` is column 2
  of the doctor's rows. It holds the recipes per linter: the counts, the "new issues
  only" setup, the strict file, the superset check, the CI callers and the hooks.
  Read it when a step names it.
- The growth reference: `<this skill dir>/file-growth.md`. It holds the check that stops
  a long file from growing. Read it in step 3.
- The research reference: `<this skill dir>/research.md`. Read it only when a step
  below sends you there.
</paths>

## 1. Find the projects

1. Arguments name the projects: one directory each. With no argument, use one project
   per linter config root. In a monorepo, pick the projects from context: the
   directories that hold a linter config and source files, the request of the user,
   and the files the user works on.
2. Tell the user the projects you picked, and why.
3. Read the record of each project first: `.ldd-lint.yaml` in the project root, if it
   exists. A rule in its `agreed:` list is a decision the team made. Do not ask about
   it again, unless step 2 shows drift for it.

## 2. Check the setup of each project

1. Run the doctor once per project:
   `bash <this skill dir>/../../scripts/ldd-lint.sh doctor --root <dir> --tsv`.
   Each row on stdout is: language, linter, rule, state, recommended, current,
   source. A `doctor:` line on stderr is a note.
2. Branch on the exit code:
   - **0:** the doctor checked the project. Continue.
   - **2:** read the stderr line.
     - `no language in scope has a recommended linter config`: read the research
       reference, and do the research for this project.
     - `no source file in scope`: tell the user. Stop for this project. No research.
     - `no recommended configs at <dir>`: the plugin install is broken. Quote the
       line, tell the user to reinstall the plugin, and stop.
     - Any other line is a wrong call of the script: an argument it does not take, or
       a path that does not exist. Correct the call once. When the same line comes
       back, quote it and stop for this project.
   - **3:** another installed plugin checks every language of this project. Show the
     doctor's line `doctor: <language> — <plugin> is installed and checks this
     language; run /<prefix>-setup`, and tell the user to run that command. Stop for
     this project. No research.
3. Show each `doctor: <language> — …` note to the user in plain words. Two notes
   change the next steps:
   - `<linter> did not check the config: <message>`: the linter's own check of the
     config did not run, for example because it cannot fetch its schema with no
     network. Before you show a table, tell the user that this check did not run,
     and why, from the message. A config that the check rejects can still give rows.
   - `the linter reads <path>, outside this repository`: the project has no config
     of its own for that linter, so each teammate's machine can give another one.
     Treat the project as a project with no repository config, and propose to add
     one in the plan. Until the project has its own config, `agree` refuses a rule
     line for that linter, and `agree --linters` and `agree --fingerprint` leave
     that linter out with a note.
4. **`cannot verify` of a linter stops that project only.** A row whose rule is `-`
   and whose state starts with `cannot verify:` means that the doctor cannot check
   that linter. Do not work around it. Stop for this project. Name the cause from the
   row and the fix, and continue with the other projects:
   - the linter is not installed: name the install command that the project uses (its
     lock file, its tool list or its README). Do not install it.
   - the linter is not on PATH: tell the user to put the project's linter on PATH,
     for example to activate the project's virtual environment, and to run the setup
     again.
   - the config does not load (the linter rejects the config, or cannot run with it):
     quote the message of the linter, and name the file and the key.
   - the config fails the linter's own check: quote the message, and name the key.
   - the agreed config does not exist: the `lint_config` item of the record names a
     file that is gone. The fix: restore the file, or remove that item and run the
     setup again.
   - the linter is installed in a project below, not here: this is not a broken
     setup. Run the doctor with `--root` on that project, and add it to the projects.

   A row of a named rule whose state starts with `cannot verify:` (for example
   `cannot verify: the linter reports no <key>`) stops that rule only. The installed
   linter cannot report that setting. In the table of step 5, show the rule as "the
   installed linter cannot report this setting; upgrade it", and go on with the other
   rules. `agree` refuses a record line for that rule.
5. Find the drift. An agreed rule shows drift when its `current` ends in
   `; agreed: <value>` (the setting changed), or when stderr says
   `doctor: <path> changed since the setup was agreed` for a config of its linter.
   When the linter reference has a drift step, do it now. Ask about these rules again
   in step 5.
6. A stderr line `doctor: .ldd-lint.yaml: no row for <linter> <rule>; the line is
   ignored` names a record line for a rule that the doctor does not check: a typo, or
   a rule that the recommended config does not have now. Show it, and ask in step 5
   whether to remove the line.

## 3. Find what the team already has

1. Read the task file of the project: a Taskfile, a Makefile, the `scripts` of
   `package.json`, a `justfile`, or the file that the project uses. Read the CI
   workflows and the hook config (for example lefthook, pre-commit, husky,
   lint-staged).
2. **Find each task by the command it runs, not by its name.** Find the lint task and
   the lint-fix task: a task that runs the linter with a fix flag is the lint-fix
   task, whatever its name. A task named `lint` can be the fix task.
3. Find a "new issues only" setup that the team already uses, and the base branch it
   uses. The linter reference names the forms. Tell the user "you already have this",
   and keep it.
4. Find the base branch: the branch the team merges into. Read it from the CI
   triggers, from an existing "new issues only" setting, or from
   `git symbolic-ref refs/remotes/origin/HEAD`. It is not always `main`.
5. Find each CI step and each hook that runs the linter. Compare it with the known
   callers in the linter reference. For a caller that is not in that list, read the
   research reference, and do the research for that caller.
6. **Find the mutation tool.** R7 runs a mutation tool over each pure leaf. The run
   proves that the leaf's tests fail when its logic changes. Read the "Mutation
   mechanics" bullet of `<this skill dir>/../../rules/R7-test-placement.md`: it names the tool,
   its task and its config for this language. Then find:
   - the tool: in the dev dependencies, the tool list or the lock file of the
     project, or on `PATH`;
   - the task that runs it: find it by the command, as in item 2;
   - its config, and whether the bullet proposes a change to it for this project.

   When the bullet names no tool, look for a mutation tool that the project already
   uses. If there is none, read the research reference, and find the maintained tool
   for the language. When the language has no maintained tool, tell the user that R7
   uses a check by hand, and add no row in step 5.
7. **Find the growth check.** A length limit alone does not stop an old long file from
   growing. Read the growth reference. It says what to look for, when to propose the
   check, and the edits.
8. **Find what the extra settings of the linter reference need.** The section "Settings
   outside the doctor" of the linter reference, when it has one, names each setting of
   another tool that holds one of the rules, and when to propose it.

## 3b. Map the error boundaries

R13 holds the error invariants. Three of them depend on where a codebase draws its
layers: **I1** (no error's default text crosses a trust boundary), **I2** (no code
above an adapter imports an infrastructure package to inspect its errors) and **I5**
(errors are inspected by identity, kind or behaviour, never by text). This step
derives the rules that hold them from the repository's own layers, so that step 4
counts them and step 5 asks about them. It edits nothing: like every step before 6,
it reads and runs the script. The per-language lists are in
`<this skill dir>/boundaries.md`: read it in this step.

1. **Map the layers.** Run
   `bash <this skill dir>/../../scripts/ldd-lint.sh boundaries --root <dir>`. Each
   row is: language, file, import, origin (`local`,
   `std`, `third-party` or `unknown`). Exit 2 after rows names a language it has no
   import reader for: map that language by reading its imports.
   - **Spawn the mapper.** Write the rows to a file. Write the output of
     `ldd-lint.sh error-exposure --root <dir> --tsv` to a second file. Spawn the agent
     `linter-driven-development:boundary-mapper` once, in the foreground, and wait for its answer.
     Give it five paths: the rows, the project's dependency manifest, `boundaries.md`,
     the project's linter config (or `none`) and the error-exposure file. Write its
     answer to a third file beside the rows. Its layer map, infrastructure modules,
     deny list and I2 findings are the map of this step and the I2 scan of item 4.
     Its rows for the agreement table are the I2 and I1 rows of item 5. The bullets
     below are the rules it applies: use them to check its answer, and change a
     line only when the code shows that it is wrong. Without the Agent tool, apply
     the bullets yourself.
   - **A large repository is no reason to skip this step.** Never propose `off` for
     a row of this step, or leave the map for later, because the repository is
     large. Work on the distinct imports, not on the rows: pipe the rows through
     `cut -f3,4 | sort | uniq -c` and classify each import once. A repository of
     2,000 files has a few hundred distinct imports. Give every
     unit a layer, also a unit that imports no infrastructure: a clean `domain/` is
     the core that the I2 rule protects, so it stays in the map. A directory with no
     row (it imports nothing) gets a layer from its name and its callers. Use the
     units that import infrastructure or a transport error type only to narrow the
     scan of item 4: only those units can hold an I2 violation. Name the core by its
     directories. Mark a layer you are not sure of as unconfirmed; do not drop the
     row.
   - Classify each `std`, `third-party` and `unknown` import: **infrastructure**
     (a database driver or ORM, an HTTP client or server, a cloud SDK, a broker or
     queue client, a cache client), or not. Use the list in `boundaries.md`; judge
     an import that the list does not name from its package's own description, and
     say in the table that you judged it.
   - **Vertical slices, before layers.** Before you give layers, look at the
     files of each package that imports infrastructure and has no adapter or edge
     name in its directory.
     When only some of its files import infrastructure, and the others hold domain
     types or business rules, the unit is a vertical slice. A slice is never an
     adapter or an edge as a whole, also when it is the only slice. The adapter and
     edge files of a slice are the files that talk to the dependency. Their base names
     are the name convention: the names that most slices share
     (`store*.<ext>`, `repository.<ext>`, `handler*.<ext>`), or the
     names of the one slice. The core is the slice packages, less the files with
     those names. A file that imports infrastructure to hold a business rule is an
     I2 lead for item 4, not a name of the convention: the user moves the import
     into the adapter file. A package whose
     name says the technology it talks to (`ordersql`, `paymentclient`, `store`,
     `httpclient`) stays an adapter by its directory. A name that says a business
     job (`billing`, `auth`, `checkout`) is not an adapter name.
   - Assign each unit a layer by its responsibility, not by its imports alone: its
     directory and package names (`domain`, `model`, `service`, `usecase`;
     `store`, `repository`, `client`, `adapter`; `handler`, `api`, `routes`,
     `views`), what its code does, and which units call it. A unit whose job is to
     talk to a dependency is an **adapter**, or an **edge** when it serves requests
     (step 3b.3); a slice of the bullet above keeps its per-file split. A unit that
     holds business rules and that adapters or edges call (`local` rows) is the
     **core**, also when it imports infrastructure: a domain
     package that imports a driver only to inspect its error stays core, and that
     import is an I2 violation (item 4), not a reason to call it an adapter. Name
     the core by its directories, not file by file.
   - **No layers and no client-facing edge:** a repository with no infrastructure
     import and no edge (a library, a command-line tool that prints to its own
     operator) skips the rest of this step. Say so in one line, with the reason, for
     example "No layers to map: no unit imports infrastructure, and nothing serves a
     client." The record gets no layer map.
2. **Record the house convention.** Read the error package or library, the wrapper,
   the logger and the failure policy that the code uses, from the imports and a
   sample of the adapters and edges (`boundaries.md` names the common ones):
   - `errors`: the error package or library, `wrap`: the wrapper (a library's wrap
     function, or the repository's own helper), `logger`: the logger;
   - `policy`: what an adapter does when a dependency fails: `fail`, `retry` or
     `degrade`. The default is `fail`, as R13 says; propose another value only where
     the code already retries or degrades on purpose.

   When the code uses two styles for one part in the same role (two error libraries,
   two loggers), show both with a count and up to two `file:line` examples each, and
   ask the user to pick one. Styles that `boundaries.md` names as one convention for
   two layers do not compete. After the setup, a second style in new code is a must finding of R13's
   review. Headless, propose the style with more uses and mark it as unconfirmed.
3. **Find the client-facing edges.** The units that serve a client: HTTP or RPC
   handlers, a public API client that answers a caller, a queue publisher, the views
   that render text for a user. `boundaries.md` says how to recognise them. A
   command-line tool that prints to its own operator, or a worker with no client, has
   no edge: propose no exposure rule for it.
4. **Scan the three high-risk leak classes.** Only these three; other classes only
   when the user asks:
   - **I1, error text across a trust boundary:**
     `bash <this skill dir>/../../scripts/ldd-lint.sh error-exposure --root <dir> --tsv`.
     A finding outside the edges of item 3 is a lead, not a finding: read it. A log
     line is not a trust boundary; the script never reports one. The script reads
     one line at a time, so a clean result is not proof: read the error handling of
     two or three edges before you report no I1 finding.
   - **I2, infrastructure errors inspected above an adapter:** the core and edge rows
     of item 1 whose import is infrastructure, or whose import holds a transport
     error type: a type that `boundaries.md` lists as one, or the error class of the
     repository's own API client when it carries the facts of the transport (a
     status, a response body, a driver code). A domain error that the adapter makes,
     with a kind of the code's own, is not a transport error type. Read each one: an import that is used
     to match an error (an identity test, a type test, a catch clause of its error
     type) is a violation; another use of the package is a layering finding for the
     review, not for this table.
   - **I5, errors inspected by text:**
     `bash <this skill dir>/../../scripts/ldd-lint.sh error-text --root <dir> --tsv`.
     Exit 2 names a language whose linter config holds the check, or that has no
     pattern: count the linter's rule for it in step 4.
5. **Propose, per leak class, one row for step 5's table.** Each row names the rule
   that catches the class, the paths the template is filled with, up to three
   `file:line` examples (none for a row with 0 findings), and the finding count. The templates are in the recommended
   configs, commented out, and `boundaries.md` shows each filled in:
   - I2: the boundary rules of the language, scoped to the core of item 1, with the
     infrastructure imports and the transport error types of item 4 as their deny
     list. Propose this row also when the code has no I2 violation: the rule stops
     new ones. In a vertical slice, scope the rule per file: the slice packages,
     less the adapter and edge files by the names of item 1 (`boundaries.md` shows
     the form). Write those name globs in the row, for example
     `features/*/store*.<ext>`: "the adapters" alone does not say which files
     the rule leaves out. When one file holds both business rules and adapter code, leave it
     out of the scope, and name it in the layer map;
   - I1: the exposure rule of the language, scoped to the edges of item 3, where the
     language's linter has one; else `ldd-lint.sh error-exposure` stays the check.
     I1 always gets its own row, also when its check is the script and the review:
     the user agrees how the edges keep error text out of a response;
   - I5: the rule that the recommended config already enables, or the
     `error-text` gap check.

   Get the finding count of each row from a run of its rule. Put the temporary
   config and the output of the run outside the repository, as step 4 says. When the linter rejects the rule, the row is not
   ready: correct the rule and run it again. Take the `file:line` examples from the
   same run, and write them in the row. A count above 0 without examples is not
   ready. A row with 0 findings says "0 findings".

   Two settings come from item 2, not from a leak: the house wrapper goes where the
   linter learns it (`boundaries.md` names the key per linter), and so does the
   detected logger. Each is one more row of step 5's table.
6. **Existing violations come back once.** List the must violations that the scan
   found, ranked by risk: I1 first, then I2, then I5. Show them once, in step 5,
   under the table, as tracked work: the plan in step 6 offers to write them where
   the team tracks work, and the record lists each I2 import in `boundary_debt`, so
   that the doctor does not report it again. They are not findings of every session:
   R13's review sees them only where a change edits that code.

The record of this step, written in step 6 with the other keys. Each item is a line
that `bash <this skill dir>/../../scripts/ldd-lint.sh agree --root <dir> --record <key> '<text>'`
prints; it checks the item (a role, a path that exists, a policy value) and runs no
linter:

- `error_convention`: one item per language and part,
  `"<language> <part> <value>"`, with the language id of the doctor's rows (`go`,
  `python`, `typescript`) and the part `errors`, `wrap`, `logger` or `policy`, for
  example `"python logger structlog"`. A project with two languages has a convention
  for each;
- `layers`: one item per path, `"<role> <path>"`, role `core`, `adapter` or `edge`.
  In a vertical slice, one `adapter` or `edge` item per file name of the convention,
  as a glob (`**/` any directories, `*` any text in one name), for example
  `"adapter features/**/store*.<ext>"`: the doctor then leaves those files out
  of the core;
- `infrastructure`: one item per infrastructure module that the core must not
  import, `"<module>"`. An item covers the modules below it; a trailing `$` names
  that module only, as the linter rule does;
- `boundary_debt`: one item per tracked I2 violation, `"<unit> <module>"`. In a
  vertical slice the unit is the file, not the package: a package item would also
  hide a new violation in another file of the package;
- `boundary_rules`: one item per step 3b row that the user declined,
  `"<rule> = <off|org> | <reason>"`, for example
  `"depguard core-no-infrastructure = off | the team bans imports in review"`.

The doctor reads these keys: an import of an `infrastructure` module in a `core`
path that no `boundary_debt` item names is drift (`doctor: <unit> imports <module>,
infrastructure, in the core (R13 I2); the layer map was agreed without it`), and so
is a `policy` other than `fail`, `retry` or `degrade`. The plan of step 6 also adds
one line to the repository's coding standards (its `CLAUDE.md`, `AGENTS.md` or
conventions doc, whichever it has) that points to these keys of `.ldd-lint.yaml` as
the house convention for errors.

## 4. Count the findings

1. **Say the time cost first.** Before the first run, tell the user how long one run
   takes on this project, and that the count needs two runs per linter. Use the
   duration of the lint job in CI when you can see it, else the number of source
   files (`git ls-files`).
2. **Do two runs per linter** with the recipe in the linter reference:
   - run A: every recommended value;
   - run B: the project's own config.

   Both runs check the whole project, with no "new issues only" filter.
3. **Put temporary configs and the output of each run outside the repository**, in
   a temporary directory. Never write a file into the repository to keep the
   output of a command. The paths and the exclusions in a temporary config must still resolve to the same
   files as in the original config.
4. Count the findings per rule in each run. When a run cannot count a rule (for
   example, a linter plugin is not installed), say "cannot count" and why.
5. A run for one more value happens only when the user asks for that value.

## 5. Agree, per project, in one table

1. **Show one table per project.** One row per rule that needs a decision:
   - a rule that is not agreed and is in the state `missing`, `limit looser`,
     `options differ` or `named`;
   - a rule that is not agreed and whose recommended value is `see <file>: <key>`,
     whatever its state. The doctor cannot compare these values. Read the value at
     both places: the linter reference says how. Leave the rule out only when the two
     values are equal, or when the project's value is stricter;
   - each agreed rule with drift (a drift row), whatever its state. A drift row also
     shows the value the team agreed and the value now;
   - a rule whose row cannot verify (step 2.4): it shows "the installed linter cannot
     report this setting; upgrade it", and it gets no choice;
   - the mutation tool (step 3.6), when the tool or its task is missing, or when the
     mechanics bullet proposes a config change for this project. For example:
     "Mutation testing — <tool>: not installed, no task; recommended: a `mutate` task
     that installs it and runs it over one leaf". Its choices
     are `recommended` and `off`, and the default is `recommended`. This row gets no
     record line, so the next setup asks again while the tool is missing.
   - the growth check for long files (step 3.7), when the growth reference proposes it.
     It gives the row, its choices and its default;
   - each setting of step 3.8 that the project can use and does not have. Its choices
     are `recommended` and `off`, the default is `recommended`, and it gets no record
     line.
   - each proposal row of step 3b: the rule, the paths it is filled with and the
     files it leaves out, up to three `file:line` examples and the finding count.
     The I2 and I1 rows are the blocks the mapper wrote. Copy each block word for
     word: never shorten it, and never move a part of it to other text. Add only its
     choices and its default. When the rule run of step 4 gives another count, or
     other places, replace only the count and the examples with those of step 4. Its choices are
     `recommended` (write the filled rule), `off` and `org`; the default is
     `recommended`. `off` and `org` get a `boundary_rules` record line, written with
     `agree --record`, never with `agree --rule`: these rules have no doctor row. A
     rule that a `boundary_rules` line names gets no row in a later setup, unless the
     layer map changed (a new core path or a new infrastructure module). A rule of a step 3b row that the repository's config already
     holds at the same paths needs no row. The existing violations of step 3b.6 go
     in one list under the table, ranked I1, I2, I5.

   Say each row in plain words: what the rule limits, the project's value, the
   recommended value, and the finding count at each. For example: "Function
   complexity — your limit: 10; recommended: 8; 214 functions fail at 8; 31 at 10."
   A row of step 3b also gives its examples. For example: "Database errors in the
   core — your config: no rule; recommended: ban the database driver in `billing/`,
   less `billing/store*.<ext>`; 2 findings: `billing/invoice.<ext>:42`,
   `billing/refund.<ext>:17`."
   Each row stands alone, because the user decides from the row only. Write its paths,
   the files it leaves out and its `file:line` examples in the row. Never point to
   other text, such as "as above" or "per the layer map".
   When a value is `see <file>: <key>`, read the value at that place. A key that is
   not there means the linter's default.
2. **Give a default choice per row.** The choices are:
   - `recommended`: take the recommended value;
   - `keep`: keep the project's value;
   - `<value>`: use another value;
   - `off`: leave the rule off;
   - `org`: the organization owns this value;
   - on a drift row only, `accept`: agree the value that the config holds now. `keep`
     on a drift row restores the agreed value in the config, and its record line
     stays.

   The default is `accept` for a drift row, and `recommended` for each other row. A
   rule that item 1 gives no row needs no decision: a rule in the state `runs` or
   `limit stricter` whose values you know, or a rule in the state `agreed` with no
   drift. List those rules in one line under the table.
3. The user answers the exceptions by rule in one reply, for example "all defaults;
   complexity keep; arguments org". Ask for a short reason for each `keep`,
   `<value>`, `off` and `org`: the record keeps it.
4. **Propose a ladder step from the counts:**
   1. Tighten the original config. One config for everybody. Propose it when the
      findings at the agreed values are few, or the team accepts a cleanup.
   2. Tighten the original config, and check new issues only. Still one config: the
      old findings stay until a change touches that code. Propose it when the
      findings are many. The linter reference gives the form, the base branch it
      needs and its cost.
   3. A strict file that only LDD uses: `<the linter's file>.strict.<ext>`. **Never
      recommend step 3 from the counts.** Ask whether the team accepts changes to the
      shared config, and offer step 3 only when it does not. **Step 3 is the strict
      file and a task that runs it, as one agreement.** Without the task, the
      lint-fixer does not find the file, so never offer the file alone.

   The per-rule choices apply in each step.
5. Headless: print the layer map of step 3b, the tables and the plan of step 6 with
   the default choices, and stop.

## 6. Show the edit plan, then edit

1. **Show the full plan as one diff per file**: the linter configs, the tasks, the CI
   and hook edits, the installs, the mutation task and its config, the growth check, and the record.
   Change no file that is not in the plan.
2. Tasks: **never rename a task, and never change what an existing task does.** Add a
   task only where no task runs the linter in the agreed way. Give it a name that fits
   the names in the file. A task that you add accepts a scope: a Taskfile through
   `{{.CLI_ARGS}}` (`task <name> -- ./pkg/a ./pkg/b`), a Makefile through
   `ARGS`. With no scope, it checks all that the agreed mode allows.
3. CI: keep a native action; do not replace it with a task. Where a caller does not
   agree with the agreed setup, show the edit. The linter reference names the cases.
4. **Hooks: name each hook that runs a lint task, with what changes for each
   teammate's commit.** For example: "lefthook runs `task lint` on each commit; from
   now on, a commit fails on a new complexity finding in the files it changes."
5. An install (a linter, a linter plugin, a helper tool) is a line in the plan. Do the
   install only when the user agrees to that line.
6. The record: show the keys and one line per decision. The fingerprint lines and the
   linters lines come from the edited files, so the plan says "written after the
   edits" for them.
7. **Edit only after an explicit yes to this plan.** A question or a change request is
   not a yes: show the changed plan and ask again. Every change goes into the plan
   before the yes, so the user agrees once, to the whole plan.
8. After the yes, apply the whole plan in one pass: do items 1 to 7 below and step 7,
   and ask no new question. Stop only when a step fails (item 10). Edit in this order:
   1. The linter configs, the tasks, the CI and the hooks, and the agreed installs.
   2. **The config that `agree` compares.** When the plan changes the `lint_config` of
      a linter (a new strict file, a strict file with another name, or a return from
      ladder step 3 to the original config), the record still names the old file.
      Then add `--config <the config that the plan keeps>` to each `agree` call of
      items 3 to 5 for that linter, relative to the project root. The plan keeps the
      strict file, or the original config when it drops the strict file. When the
      doctor reports two or more linters for the project, `--config` needs
      `--linter <linter>`: the linter of that config. Without `--config`, `agree`
      compares the file of the old item: a file that the plan deletes stops `agree`,
      and a file that the plan keeps but does not use gives the wrong values.
   3. One record line per decision, from the script:
      `bash <this skill dir>/../../scripts/ldd-lint.sh agree --root <dir> --linter <linter> --rule <rule> --decision <d> --reason '<reason>'`.
      Put the reason in single quotes, and write each apostrophe in it as `'\''`, so
      that the shell does not change the text.
      Use `--decision current` for `keep`, for `accept` and for `<value>` (after the
      config holds that value), `off` for `off`, and `org` for `org`. A rule in the
      state `missing` has no setting: use `off`. A `recommended` choice needs no line;
      on a drift row, it removes the old line. `keep` on a drift row keeps the old
      line. Add `--config` (item 2) only to the lines of the linter of that config:
      the `--linter` of a rule line also names the linter of `--config`.
   4. The fingerprint lines, after the last config edit:
      `bash <this skill dir>/../../scripts/ldd-lint.sh agree --root <dir> --fingerprint`,
      with `--config` (item 2) when it applies. Add `--linter <linter>` only together
      with `--config`, in a run with two or more linters. `agree` prints a line only
      for a linter whose rows show `see <file>: <key>` in place of a value. The rows
      of each other linter show a changed value, so that linter needs no fingerprint.
      An empty output is not an error.
   5. The linters lines, for every project that gets a record, after the last config
      edit: `bash <this skill dir>/../../scripts/ldd-lint.sh agree --root <dir> --linters`,
      with `--config` (item 2) when it applies, so that the doctor judges that linter
      on the config that the plan keeps. Add `--linter <linter>` only together with
      `--config`, in a run with two or more linters. One such run prints the lines of
      all linters: copy each line once. `agree`
      prints one line for each linter that this plugin reports and checked. The
      status line counts the rows of these linters only. A setup that took every
      recommended value has no other item that names its linter. When `agree` prints
      a note on stderr for a linter, show the note. That linter has no line, so the
      status line stays silent for it until the user fixes its setup and you run
      `agree --linters` again. When `agree` prints no line, write no `linters:` key
      (write `agreed: []`), and say the same for the project.
   6. With a strict file, its line:
      `bash <this skill dir>/../../scripts/ldd-lint.sh agree --root <dir> --lint-config <linter> <strict file>`.
      With a layer map or a house convention from step 3b, one line per item:
      `bash <this skill dir>/../../scripts/ldd-lint.sh agree --root <dir> --record <key> '<text>'`.
   7. **Write the record last.** Copy each line that `agree` printed unchanged, under
      its key: `agreed:`, `lint_config:`, `lint_fingerprint:`, `linters:`,
      `error_convention:`, `layers:`, `infrastructure:`, `boundary_debt:` or
      `boundary_rules:`. With no
      `agreed` line, write `agreed: []`. Write only the key lines and the copied
      lines. Keep the other keys of the file (for example `file_max_lines`). Keep the
      `error_convention` items of each language that this run did not map: another
      plugin's setup wrote them. Keep the
      line of each agreed rule that this run did not ask about, and replace the line
      of each rule that the user decided again. Replace the fingerprint lines of the
      linters that this run checked. Replace the `linters:` items of the linters that
      `agree --linters` printed. Remove the `lint_config` item of a linter whose
      strict file the plan drops, and replace the item of a linter whose strict file
      the plan renames. Replace the items of a step 3b key that this run decided
      again. Keep every other item: another plugin owns the items of a
      linter that this plugin does not report.
9. `agree` changes each ` | ` in a reason to ` / `. When a printed line is not the
   line in the plan, show the difference before you write the record.
10. **When an `agree` call exits 2 or is refused, stop, and write no record.** Never
    create or change `.ldd-lint.yaml` with a line that `agree` did not print: not
    with Write, not with Edit, not with a shell command. A line that you write
    yourself can differ by one character from what the doctor compares, and then the
    status line fires forever or stays silent forever. Show the command and the line
    that `agree` printed on stderr, or the refusal. For example, an edit can break a
    config, so that the linter cannot verify it: fix the edit with the user, or revert
    it with the user, and then run `agree` again.

The record, for example:

```yaml
lint_config:
  - "<linter> <strict file>"
lint_fingerprint:
  - "<linter> <config file> <hash>"
linters:
  - "<linter>"
agreed:
  - "<linter> <rule> = <value> | <reason>"
error_convention:
  - "<language> policy fail"
layers:
  - "core <path>"
infrastructure:
  - "<module>"
```

## 7. Verify

1. Run the doctor again on each project that you edited.
2. Each row of an agreed rule must show `runs` or `agreed`, and stderr must have no
   `changed since the setup was agreed` line. Else name the row that does not, and
   why.
3. When the plan adds or changes the mutation tool, its task or its config, run the
   task over one pure leaf of the project, and read the exit code. When the project has no pure leaf, run the
   version command of the tool. A run that did not execute is not a pass: name the
   cause.
4. When the plan adds the growth check, do the verify step of the growth reference.
5. With a strict file, do the superset check of the linter reference. Say that it
   checks the current tree only, and does not prove the superset for all code.
6. Tell the user what changed, file by file, and the findings that remain at the
   agreed values. To fix them, the user can run `/ldd-quickfix`.
