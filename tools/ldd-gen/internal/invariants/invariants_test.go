package invariants_test

import (
	"strings"
	"testing"
	"testing/fstest"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/weka/linter-driven-development/tools/ldd-gen/internal/invariants"
)

const source = `invariants:
  - id: I4
    name: handle once
    sentence: An error is handled once.
    question: Is an error both logged and passed on?
    detect:
      default: judgment
      golangci-lint: "Detect-script: ldd-lint error-text"
    detection: for each catch, find the owner.
    violation: an error logged and returned.
    enforced_by:
      golangci-lint: [nilerr]
      ruff: [TRY400, B904]
      review: [the owner of each failure]
  - id: I5
    name: never by text
    sentence: Errors are inspected by kind, never by text.
    question: Is an error inspected by its text?
    detect:
      default: judgment
    detection: search for a test on an error's message.
    violation: any branch on an error's text.
    enforced_by:
      ruff: [B904]
      review: [each branch on an error]
`

func mustParse(t *testing.T) invariants.Set {
	t.Helper()
	set, err := invariants.Parse([]byte(source))
	require.NoError(t, err)
	return set
}

func TestLoad_ReadsTheFileUnderCore(t *testing.T) {
	set, err := invariants.Load(fstest.MapFS{invariants.File: {Data: []byte(source)}})
	require.NoError(t, err)
	assert.Len(t, set, 2)
}

func TestLoad_ACoreWithoutTheFileHasNoInvariants(t *testing.T) {
	set, err := invariants.Load(fstest.MapFS{})
	require.NoError(t, err)
	assert.Empty(t, set)
}

func TestParse_RefusesABrokenSource(t *testing.T) {
	cases := map[string]struct {
		edit func(string) string
		want string
	}{
		"malformed id": {func(s string) string { return strings.Replace(s, "id: I4", "id: X4", 1) }, `id "X4"`},
		"repeated id":  {func(s string) string { return strings.Replace(s, "id: I5", "id: I4", 1) }, "listed twice"},
		"missing field": {func(s string) string {
			return strings.Replace(s, "question: Is an error inspected by its text?", "question: \"\"", 1)
		}, "I5 has no question"},
		"no default": {func(s string) string {
			return strings.Replace(s, "      default: judgment\n      golangci-lint", "      golangci-lint", 1)
		}, "no default detect line"},
		"no review": {func(s string) string { return strings.Replace(s, "      review: [each branch on an error]\n", "", 1) }, "names no review check"},
		"unknown field": {func(s string) string {
			return strings.Replace(s, "name: never by text", "name: never by text\n    owner: x", 1)
		}, "owner"},
		"no invariant":    {func(string) string { return "invariants: []\n" }, "lists no invariant"},
		"not yaml at all": {func(string) string { return "invariants: [" }, "invariants:"},
	}
	for name, tc := range cases {
		t.Run(name, func(t *testing.T) {
			_, err := invariants.Parse([]byte(tc.edit(source)))
			require.Error(t, err)
			assert.Contains(t, err.Error(), tc.want)
		})
	}
}

func TestRules_ListsALintersRulesOnceInFileOrder(t *testing.T) {
	set := mustParse(t)
	assert.Equal(t, []string{"TRY400", "B904"}, set.Rules("ruff"))
	assert.Empty(t, set.Rules("eslint"))
	assert.Equal(t, []string{"golangci-lint", "ruff"}, set.Linters())
}

func TestTable_NamesOnlyTheBindingsLinter(t *testing.T) {
	table, err := mustParse(t).Table("golangci-lint")
	require.NoError(t, err)
	assert.Equal(t, "| # | Invariant | Enforced by |\n|---|---|---|\n"+
		"| I4 | An error is handled once. | `nilerr`; review: the owner of each failure |\n"+
		"| I5 | Errors are inspected by kind, never by text. | review: each branch on an error |", table)
}

func TestTable_WithoutALinterLabelsEveryLinter(t *testing.T) {
	table, err := mustParse(t).Table("")
	require.NoError(t, err)
	assert.Contains(t, table, "| golangci-lint `nilerr`; ruff `TRY400`, `B904`; review: the owner of each failure |")
}

func TestQuestions_UseTheLintersDetectLineElseTheDefault(t *testing.T) {
	set := mustParse(t)
	goQs, err := set.Questions("golangci-lint")
	require.NoError(t, err)
	assert.True(t, strings.HasPrefix(goQs, "1. **Is an error both logged and passed on?** (I4)\n   Detect-script: ldd-lint error-text\n   Detection: for each catch, find the owner.\n   Violation: an error logged and returned."), goQs)
	pyQs, err := set.Questions("ruff")
	require.NoError(t, err)
	assert.Contains(t, pyQs, "(I4)\n   Detect: judgment\n")
	assert.Contains(t, pyQs, "\n\n2. **Is an error inspected by its text?** (I5)\n")
}

func TestQuestions_WrapsALongParagraphUnderItsItem(t *testing.T) {
	long := strings.Replace(source, "detection: for each catch, find the owner.", "detection: "+strings.Repeat("word ", 40), 1)
	set, err := invariants.Parse([]byte(long))
	require.NoError(t, err)
	qs, err := set.Questions("")
	require.NoError(t, err)
	for line := range strings.SplitSeq(qs, "\n") {
		assert.LessOrEqual(t, len(line), 86, line)
	}
}

func TestLabel_NamesEveryInvariantARuleEnforces(t *testing.T) {
	set := mustParse(t)
	label, err := set.Label("B904")
	require.NoError(t, err)
	assert.Equal(t, "I4 (handle once), I5 (never by text)", label)
	_, err = set.Label("errorlint")
	require.ErrorContains(t, err, `no invariant that "errorlint" enforces`)
}

func TestFunctionsNeedASource(t *testing.T) {
	var empty invariants.Set
	_, err := empty.Table("ruff")
	require.Error(t, err)
	_, err = empty.Questions("ruff")
	require.Error(t, err)
}
