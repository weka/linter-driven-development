# ldd-pr-review

A composed review for a branch, a pull request, or pending changes. For a branch
or a pull request it runs in four fixed phases, with no loops:

```
Phase 1  REVIEW   one round, all reviewers in parallel, whole PR diff
Phase 2  FIX      fix the bugs, run the project gates
Phase 3  VERIFY   one reviewer over the fix diff only
Phase 4  PUSH     commit and push
```

Without an argument, the skill reviews your uncommitted changes and only reports.
It does not fix, commit or push them.

## Install

```
/plugin marketplace add weka/linter-driven-development
/plugin install pr-review-toolkit@claude-plugins-official
/plugin install ldd-pr-review@weka-ldd
```

Also install the weka-ldd language plugin for each language you review:
`go-linter-driven-development`, `python-linter-driven-development`,
`ts-react-linter-driven-development`, or `linter-driven-development` for other
languages. The skill uses the generic plugin when a language plugin is missing.

The skill also needs `git`, and `gh` to review a pull request by number. The
scope script needs `jq` to check the scope and the settings of an installed plugin.

## Use

```
/ldd-pr-review:ldd-pr-review               # uncommitted changes against HEAD: report only
/ldd-pr-review:ldd-pr-review main          # the branch against main
/ldd-pr-review:ldd-pr-review 123           # pull request 123
```

## What is inside

| Part | Name | What it reviews |
|---|---|---|
| Skill | `ldd-pr-review:ldd-pr-review` | Runs the four phases and merges the findings into one report |
| Agent | `ldd-pr-review:cold-adversary` | The bug nobody listed; it writes its own attack plan |
| Agent | `ldd-pr-review:consumer-reviewer` | Every reader of a field, column, or API property the diff adds or changes |
| Agent | `ldd-pr-review:invariant-reviewer` | Every path that can break a new meaning the diff gives a value |
| Agent | `ldd-pr-review:write-dataflow-reviewer` | The data that reaches each new or changed write, on every path |
| Agent | `ldd-pr-review:migration-reviewer` | The rows a data migration changes that its author did not intend |

All five agents are read-only. The skill spawns each agent only when its trigger
is in the diff; `cold-adversary` runs on every non-trivial PR.
