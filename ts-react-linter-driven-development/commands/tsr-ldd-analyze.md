---
name: tsr-ldd-analyze
description: Run quality analysis only - tests + plain lint + hunter/skeptic review, combined report, no auto-fix
argument-hint: "[file_pattern | --all]"
allowed-tools:
  - Read
  - Grep
  - Bash
  - Agent
  - Skill(ts-react-linter-driven-development:pre-commit-review)
---

Run comprehensive quality analysis: tests, a report-only linter pass, and the
hunter/skeptic design review — combined into one report, with NO changes to your code.

> **🔍 READ-ONLY COMMAND**
> This command performs analysis only and makes NO changes to your code.
> For auto-fix capability, use `/tsr-ldd-quickfix` instead.

Execute these steps:

## Step 1: Discover Project Commands

Search project documentation to find test and lint commands:

1. **Read project files** in order of preference:
   - `CLAUDE.md` (project-specific instructions)
   - `README.md` (project documentation)
   - `package.json` `scripts` (typecheck `typecheck`/`type-check`/`tsc`; lint
     `lintcheck`/`lint:check`/`lint`; format `formatcheck`/`format:check`; tests
     `test:run`/`test`/`vitest`/`jest`; combined `check`/`checkall`) and the lockfile for
     the package manager (`yarn.lock` → `yarn`, `pnpm-lock.yaml` → `pnpm`,
     `package-lock.json` → `npm`, `bun.lock` or the older `bun.lockb` → `bun`)
   - `Makefile` (look for `test:` and `lint:` targets)
   - `Taskfile.yaml` (look for `test:` and `lint:` tasks)
   - `eslint.config.*`/`.eslintrc*`, `tsconfig.json` (`references` → `tsc -b`, else
     `tsc --noEmit`), `vitest.config.*`/`jest.config.*`, `.stylelintrc*`,
     `.github/workflows/*` (which checkers CI runs)

2. **Extract commands**:
   - **Test command**: `<pm> run test:run`, `<pm> test`, `npx vitest run`, `make test`, `task test`
   - **Lint command (report-only)**: this command must NOT fix. Strip any `--fix`
     flag and run the checkers in report mode: `<pm> run lintcheck` where the script
     exists, else `npx tsc --noEmit && npx eslint . && npx prettier --check .`, plus
     `npx stylelint '**/*.scss'` where the repository configures it (or the project's
     lint command with `--fix` removed and `prettier --write` turned into `--check`).

3. **Fallback to defaults** if not found (the npm spelling; under another package
   manager replace `npx` with its executor — `yarn`, `pnpm exec`, `bunx` — because
   `npx` cannot resolve a Plug'n'Play repository's binaries):
   - Test: `npx vitest run`
   - Lint: `npx tsc --noEmit && npx eslint .` (no `--fix`); `npx prettier --check .` only when a
     Prettier config or dependency exists

## Step 2: Identify Files to Analyze

!`git status --porcelain`
!`git diff --stat HEAD`
!`git log --oneline "$(git merge-base HEAD origin/main 2>/dev/null || git merge-base HEAD main 2>/dev/null || git merge-base HEAD master 2>/dev/null || echo HEAD)"..HEAD`

**Resolve the scope** — the first rung that applies, and only that rung:

1. **An argument names it** (`$ARGUMENTS`). A file pattern (`./src/pages/Devices/*.tsx`,
   `./src/pages/Devices/`) analyzes those files — validate they exist with glob/ls. `--all`, or
   an explicit request to audit the whole repository, analyzes every `.ts` and `.tsx` file
   outside `node_modules/`, `dist/`, `build/`, `.next/`, `coverage/` and generated `*.d.ts`
   and `*.generated.ts` files. The whole repository is never analyzed without being asked.
2. **The working tree.** Files changed against `HEAD`, staged, unstaged and untracked:
   ```bash
   { git diff --name-only --diff-filter=ACMR HEAD; git ls-files --others --exclude-standard; } | grep -E '\.tsx?$' | sort -u
   ```
3. **The current PR.** With a clean tree, the files changed on this branch since its base
   (the merge-base shown in the preamble). This is the ceiling: never wider than the branch.
   ```bash
   git diff --name-only --diff-filter=ACMR "$(git merge-base HEAD origin/main 2>/dev/null || git merge-base HEAD main 2>/dev/null || git merge-base HEAD master)"..HEAD | grep -E '\.tsx?$'
   ```
4. **Nothing.** Say "nothing to analyze", name the `--all` form, and stop — no gates run
   over an empty scope, and the scope is never widened silently.

Name the rung in the report's scope line.

## Step 3: Run the Three Quality Gates (report-only)

1. **Tests**: `Bash([discovered test command])`
2. **Linter (report-only)**: `Bash([discovered lint command, no --fix])` — surfaces
   what needs refactoring without changing anything. (The `ts-react-linter-driven-development:lint-fixer` agent, which
   auto-fixes, is intentionally NOT used here — this command never edits.)
3. **Design review**: invoke `Skill(ts-react-linter-driven-development:pre-commit-review)`
   in FULL mode over the file scope. It runs the plugin's detection pass (`scripts/ldd-scope.sh`
   then `scripts/ldd-detect.sh`) over the diff against rules R1–R13 — a diff in several
   languages split by file, each group reviewed by the plugin installed for its language —
   spawns one parallel `ts-react-linter-driven-development:rule-hunter` per rule family with hits (at most four), runs the
   `ts-react-linter-driven-development:overabstraction-skeptic` over every type/package-extraction proposal, and returns
   evidence-backed findings. It reports — it never edits.

## Step 4: Display Combined Report

Merge the three gates into one report:

- ✅/❌ **Tests**: pass/fail status with coverage
- ✅/❌ **Linter**: clean / error count (with file:line and the failing linter)
- ✅/⚠️ **Review**: clean / findings, categorized as the pre-commit-review report returns them:
  - 🐛 **Bugs** — fail at runtime regardless of rule (incl. R10 async task leaks and unguarded concurrent writes, and R13 error text that reaches a client, or a secret that reaches an error or a log)
  - 🔴 **Design Debt** — R1, R2, R4, R5, R6, R7, R8, R10's non-crash findings, R11, R12, R13's other findings (advisory)
  - 🟡 **Readability Debt** — R3, R9, unclear naming
  - 🟢 **Polish** — minor idiomatic improvements, the skeptic's cheaper alternatives
- 🎯 **Clustered issues**: where a linter failure and a review finding land at the same
  file:line, note the shared root cause and the single fix that resolves both.

Each finding carries evidence (`file:line` + the falsifying-question answer or command
output) and cites the owning rule's Fix pattern (`rules/R*.md`) for HOW to fix — this
command does not apply the fix.

## Example Usage

```bash
# Analyze the working tree's changes, or the current branch when the tree is clean (default)
/tsr-ldd-analyze

# Analyze specific package
/tsr-ldd-analyze ./pkg/parser/

# Analyze specific file
/tsr-ldd-analyze ./pkg/parser/parser.ts

# Audit the whole repository — only ever on request
/tsr-ldd-analyze --all
```

## Use Cases

- ✅ Quick quality check before committing
- ✅ Understand what issues exist without making changes
- ✅ Get a combined view of tests + linter + design review
- ✅ See where a linter failure and a design finding share one root cause
- ✅ Identify high-impact fixes (multiple issues at the same location)

## Comparison with Other Commands

| Command | Purpose | Auto-Fix | Spawns agents |
|---------|---------|----------|---------------|
| `/tsr-ldd-autopilot` | Complete workflow (Phases 1–5) | ✅ Yes | lint-fixer, rule-hunter, overabstraction-skeptic |
| `/tsr-ldd-quickfix` | Quality-gates loop until green | ✅ Yes | lint-fixer, rule-hunter, overabstraction-skeptic |
| `/tsr-ldd-review` | Commit-readiness check | ❌ No | rule-hunter, overabstraction-skeptic (report-only) |
| `/tsr-ldd-analyze` | Tests + lint + review, combined report | ❌ No | rule-hunter, overabstraction-skeptic (report-only) |
| `/tsr-ldd-status` | Show workflow status | N/A | none |

## Notes

- Read-only: no auto-fix, just analysis and reporting.
- For auto-fix capability, use `/tsr-ldd-quickfix` instead.
- For a leaner commit-readiness pass, use `/tsr-ldd-review` instead.
- For the complete workflow with design and implementation, use `/tsr-ldd-autopilot`.
