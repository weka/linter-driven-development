---
okf_version: "0.2"
---
# Repo Map

- [conventions.md](conventions.md) — how to maintain this doc root (read before editing docs)
- [quick-start.md](quick-start.md) — how to start working with a linter-driven-development plugin — from setting up the linter, with the error-boundary rules it derives from the repository's layers, and the one-line prompt that runs the whole workflow, through reviewing and fixing code you already wrote, to feeding it a plan, running it from a subagent, and sharing a repository between two language plugins
- [generator.md](generator.md) — how the plugin directories are generated from core/ and one binding under lang/, and the checks that keep them honest, including the one that every linter rule a routing table relies on is enabled in the binding's setup config, and the one source of the error invariants that R13 and the configs render from
- [language-residue.md](language-residue.md) — how Go idioms left in core prose are rendered per language binding — the five outcomes (rewrite, scalar, include, aside, override), the seam rules, the generic binding's instruction-with-examples shape, the Python binding's eight positions, the ts-react binding's nine, and the Claude Code names a second plugin must not collide on
- [error-boundaries.md](error-boundaries.md) — why the linter-driven-development plugins guard error boundaries, as an article — the mindset of R13, what the linter, the review and the setup each hold, before-and-after examples of the leaks the rules stop, what setup changes in a repository, and the limits
- [handbook.md](handbook.md) — the coding-rules handbook and its implementer digest — the standalone documents a team reads without the plugin, how they are generated from the same rules, what a binding writes for them, and how to consume and measure them
- [mutation-tooling.md](mutation-tooling.md) — why the Go binding's R7 runs gremlins and not mewt — the four requirements the rule puts on a mutation tool, both tools measured on the same leaf packages, the blind spots the hand check covers, the timeout coefficient a fast host needs, and the three changes in mewt that would reopen the decision

**Behavioral evals of the plugins**
- [eval-harness.md](eval-harness.md) — what the behavioral evals are and how a run flows from case to verdict; `ldd-eval`, tiers, results
- [eval-fixture.md](eval-fixture.md) — the go-mini, py-mini and ts-react-mini fixtures and their violations manifests: plants, controls, scaffolds, and the checks that keep them honest
- [eval-cases-and-graders.md](eval-cases-and-graders.md) — how to write an eval case: prompt frontmatter, case.yaml, the five grader types, the report contract graders lean on, postcheck scripts, art judges, calibration rules
- [eval-runner.md](eval-runner.md) — how `ldd-eval` runs, regrades and resumes cases headlessly, and what to delete when `claude plugin eval` opens
- [eval-baseline.md](eval-baseline.md) — how a baseline is recorded and compared: noise floor, regrade, the acceptance procedure for a plugin refactor, and the eval scope each kind of change needs
- [eval-return-experiments.md](eval-return-experiments.md) — is linter-driven development worth its tokens: the twelve experiments that would answer it, the three-layer scorecard every run is graded on, the ISO 25010 framing that survives scrutiny, and the order to run them in
- [eval-memory-layer.md](eval-memory-layer.md) — can a memory layer teach the plugin what a rule fix teaches it — the pre-registered Harbor experiment on go-mini, its four arms (all run live on one host), the cases, the pass criteria written before any run, how each outcome is read, and the results (the lesson as a file taught Case C, Harbor's recall passed it provisionally, and neither taught mutation-leaf-review; no harm) and the conclusions (here a pattern lesson travelled as a file and a change of method needed the rule fix, a working rule from one lesson of each kind; Harbor not adopted)
- [token-budget.md](token-budget.md) — the token budget — where a plugin session's tokens go, measured on the Go baseline, the staged design that cuts the spend without changing what the rules say, and the two gates (verdicts and spend) every stage must pass to prove it
