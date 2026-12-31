# The growth check for long files — the lint-setup reference

<!-- residue-exempt: this reference names linters and their settings on purpose. -->

A length limit reports a file over the limit. It does not stop an old long file from
growing, in these cases:

- **golangci-lint with `issues.new-from-merge-base`:** `file-length-limit` reports the
  last line of the file. The setting keeps a finding only on a changed line, so code
  added in the middle of a long file gives no finding.
- **ESLint with `eslint-suppressions.json`:** the file holds one `max-lines` finding per
  long file. A longer file still has one finding, so it passes at any length.
- **ruff:** it has no file-length rule.

`scripts/check-file-growth.sh` closes this gap. It fails when a file over the limit is
longer than at the merge base with the base branch, and when a new file is over the
limit. It keeps no list of old lengths. It needs only bash, awk and git, so the project
keeps a copy, and CI runs it without the plugin.

## Find what is there (step 3)

Look for a task or a CI step that runs `check-file-growth.sh`, or another check that
compares the length of a file with an older length. When there is one, keep it, and
propose nothing.

## The row (step 5)

Propose the check when no such check is there, and one of these is true:

- the linter has no file-length rule;
- the user picks ladder step 2 or 3, or the project already checks new issues only.

With ladder step 1, a linter that holds the limit fails on each long file, so it needs
no growth check.

The count is the number of files over the limit now:
`bash <this skill dir>/../../scripts/ldd-lint.sh file-length --measure-held --root <dir> --tsv`.
The limit is the one that the user agreed for the file-length rule, else
`file_max_lines` in `.ldd-lint.yaml`, else {{.FileMaxLines}} code lines.

The row, in plain words: "Long files — 12 files are over 450 code lines, and no check
stops them from growing; recommended: a check that fails when one of them gets longer.
The 12 files can stay as they are." Its choices are `recommended` and `off`, and the
default is `recommended`. It gets no record line, so the next setup asks again while the
check is missing.

## The edits (step 6)

1. Copy `<this skill dir>/../../scripts/check-file-growth.sh` unchanged into the script
   directory of the project, for example `scripts/`.
2. Add a task. `<base>` is the ref of the branch that the team merges into, for example
   `origin/main`. `--skip` leaves out the test files and the vendored directories: use
   the names that the project uses. `<pathspecs>` is one quoted pathspec for each source
   extension that the project uses, for example `'*.go'`, or `'*.ts' '*.tsx' '*.js' '*.jsx'`.
   A file with an extension that is not in the list is not checked. In a Taskfile:

   ```yaml
     lint-file-growth:
       desc: Fail when a source file over {{.FileMaxLines}} code lines gets longer than on <base>
       cmds:
         - bash scripts/check-file-growth.sh <base> {{.FileMaxLines}} --skip '<test and vendored paths>' <pathspecs>
   ```

3. Add a CI step that runs the task, beside the step that runs the linter. The check
   needs the history of the base branch: the checkout step needs `fetch-depth: 0`.

## Verify (step 7)

Run the task and read its exit code. Exit 0 is a pass. Exit 1 lists the files that the
current branch made longer: show them. Exit 2 means that the check did not run: name
the cause that it prints.
