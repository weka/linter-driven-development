package gen_test

import (
	"bytes"
	"fmt"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/weka/linter-driven-development/tools/ldd-gen/internal/gen"
)

// routingRepo is miniRepo with a recommended ruff config and the routing
// texts the check reads: one table from the binding, the R10 page and a
// house-rule aside from the core defaults.
func routingRepo(t *testing.T, lintRouting string) string {
	t.Helper()
	root := miniRepo(t)
	write(t, root, "lang/p/profile.yaml", profileYAML+lintRouting)
	write(t, root, "core/setup/ruff.toml", "[lint]\nextend-select = [\n  \"C901\",  # R3\n]\n")
	write(t, root, "core/includes/agents/lint-fixer/routing-table.md", "| failure family | rules/R3-storifying.md |\n")
	write(t, root, "lang/p/skills/refactoring/routing-table.md",
		"| `C901` | `../../rules/R3-storifying.md` |\n| `ARG`, `SIM` | Mechanical — fix directly |\n")
	write(t, root, "core/includes/rules/R10/linter-neighbors.md", "Swallowed exceptions (`S110`) stay with the linter.\n")
	write(t, root, "core/includes/handbook/H2/spelling.md", "Chain with `from err` (`B904`).\n")
	return root
}

func TestCheck_LintRouting(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name        string
		lintRouting string
		want        int
		report      []string
	}{
		{name: "no lint_routing block: nothing checked", lintRouting: "", want: 0},
		{
			name:        "rules the config leaves off",
			lintRouting: "lint_routing:\n  config: setup/ruff.toml\n  linter: ruff\n",
			want:        2,
			report: []string{
				"p: 2 linter rule(s) relied on but not enabled by setup/ruff.toml",
				"handbook/H2/spelling.md:1: `B904` is relied on here",
				"rules/R10/linter-neighbors.md:1: `S110` is relied on here",
			},
		},
		{
			name:        "every rule listed as an exception",
			lintRouting: "lint_routing:\n  config: setup/ruff.toml\n  linter: ruff\n  default_set: [S110]\n  left_to_repository: [B904]\n",
			want:        0,
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			root := routingRepo(t, tc.lintRouting)
			repo, err := gen.Open(root)
			require.NoError(t, err)
			require.NoError(t, repo.Generate("p"))
			var out bytes.Buffer
			n, err := repo.Check(&out)
			require.NoError(t, err)
			assert.Equal(t, tc.want, n, out.String())
			for _, line := range tc.report {
				assert.Contains(t, out.String(), line)
			}
		})
	}
}

func TestCheck_LintRoutingConfigMustBeRendered(t *testing.T) {
	t.Parallel()
	root := routingRepo(t, "lint_routing:\n  config: setup/golangci.yaml\n  linter: golangci-lint\n")
	repo, err := gen.Open(root)
	require.NoError(t, err)
	require.NoError(t, repo.Generate("p"))
	_, err = repo.Check(&bytes.Buffer{})
	require.ErrorContains(t, err, `lint_routing.config "setup/golangci.yaml" is not a file of the rendering`)
}

const invariantsYAML = `invariants:
  - id: I4
    name: handle once
    sentence: An error is handled once.
    question: Is an error both logged and passed on?
    detect:
      default: judgment
    detection: find the owner.
    violation: logged and returned.
    enforced_by:
      ruff: [%s]
      review: [the owner]
`

func TestCheck_InvariantRulesMustBeEnabled(t *testing.T) {
	t.Parallel()
	lr := "lint_routing:\n  config: setup/ruff.toml\n  linter: ruff\n  default_set: [S110, B904]\n"
	cases := []struct {
		name, rules, report string
		want                int
	}{
		{name: "an enabled rule passes", rules: "C901", want: 0},
		{name: "a rule the config leaves off fails", rules: "TRY400", want: 1,
			report: "invariants.yaml:1: `TRY400` is relied on here"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			root := routingRepo(t, lr)
			write(t, root, "core/invariants.yaml", fmt.Sprintf(invariantsYAML, tc.rules))
			repo, err := gen.Open(root)
			require.NoError(t, err)
			require.NoError(t, repo.Generate("p"))
			var out bytes.Buffer
			n, err := repo.Check(&out)
			require.NoError(t, err)
			assert.Equal(t, tc.want, n, out.String())
			assert.Contains(t, out.String(), tc.report)
		})
	}
}

func TestCheck_InvariantRuleOfTheWrongShapeIsAnError(t *testing.T) {
	t.Parallel()
	root := routingRepo(t, "lint_routing:\n  config: setup/ruff.toml\n  linter: ruff\n  default_set: [S110, B904]\n")
	write(t, root, "core/invariants.yaml", fmt.Sprintf(invariantsYAML, "not a rule"))
	repo, err := gen.Open(root)
	require.NoError(t, err)
	require.NoError(t, repo.Generate("p"))
	_, err = repo.Check(&bytes.Buffer{})
	require.ErrorContains(t, err, `"not a rule" is not a ruff rule name`)
}
