package routing_test

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/weka/linter-driven-development/tools/ldd-gen/internal/routing"
)

const golangciConfig = `version: "2"
linters:
  default: standard
  enable:
    - gocyclo   # R3
    - wrapcheck # mechanical
  settings:
    govet:
      enable:
        - copylocks
    revive:
      rules:
        - name: file-length-limit
          arguments: [{max: 450}]
`

const ruffConfig = `[lint]
extend-select = [
  "C901",     # R3 storifying
  "B",        # the whole bugbear family
  # "S110",   # commented out: not enabled
]
select = ["PLR0913"]
`

const eslintConfig = `export default [
  {
    rules: {
      // R3
      'sonarjs/cognitive-complexity': ['error', 15],
      'max-params': ['error', 4],
      '@typescript-eslint/no-unsafe-call': 'error',
      'react/no-multi-comp': 'off',
    },
  },
  {
    rules: {
      'max-params': 'off',
    },
  },
]
`

func TestShape(t *testing.T) {
	t.Parallel()
	cases := []struct {
		linter routing.Linter
		span   string
		want   bool
	}{
		{routing.GolangciLint, "bodyclose", true},
		{routing.GolangciLint, "file-length-limit", true},
		{routing.GolangciLint, "go test -race", false},
		{routing.GolangciLint, "fmt.Errorf(\"x: %w\", err)", false},
		{routing.GolangciLint, ".golangci.yaml", false},
		{routing.Ruff, "B904", true},
		{routing.Ruff, "SIM", true},
		{routing.Ruff, "None", false},
		{routing.Ruff, "raise X from err", false},
		{routing.ESLint, "max-params", true},
		{routing.ESLint, "@typescript-eslint/no-unsafe-*", true},
		{routing.ESLint, "react-hooks/exhaustive-deps", true},
		{routing.ESLint, "switch", false},
		{routing.ESLint, "readonly", false},
		{routing.ESLint, "import.meta.env", false},
	}
	for _, tc := range cases {
		t.Run(string(tc.linter)+" "+tc.span, func(t *testing.T) {
			t.Parallel()
			assert.Equal(t, tc.want, tc.linter.Shape(tc.span))
		})
	}
}

func TestNames_TableReadsOnlyRowsThatRouteToARule(t *testing.T) {
	t.Parallel()
	table := "| Linter failure | Route |\n" +
		"|---|---|\n" +
		"| `gocyclo` | rules/R3-storifying.md |\n" +
		"| `misspell`, `varnamelen` | Mechanical — fix directly |\n" +
		"| `go test -race`; `govet` `copylocks` | `../../rules/R10-concurrency-safety.md` |\n" +
		"Prose under the table names `bodyclose` but is not a row.\n"
	names := routing.Names(routing.GolangciLint, routing.Source{Name: "t.md", Kind: routing.Table, Text: table})
	var rules []string
	for _, n := range names {
		rules = append(rules, n.Rule)
	}
	assert.Equal(t, []string{"gocyclo", "govet", "copylocks"}, rules)
	assert.Equal(t, 3, names[0].Line)
}

func TestNames_ProseReadsEveryLine(t *testing.T) {
	t.Parallel()
	prose := "- Ignored errors (`errcheck`),\n  unclosed bodies (`bodyclose`) — enforce these in `.golangci.yaml`."
	names := routing.Names(routing.GolangciLint, routing.Source{Name: "p.md", Kind: routing.Prose, Text: prose})
	require.Len(t, names, 2)
	assert.Equal(t, routing.Name{Rule: "bodyclose", Source: "p.md", Line: 2}, names[1])
}

func TestParse_Enabled(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name   string
		linter routing.Linter
		config string
		on     []string
		off    []string
	}{
		{
			name: "golangci-lint", linter: routing.GolangciLint, config: golangciConfig,
			on:  []string{"gocyclo", "wrapcheck", "copylocks", "file-length-limit"},
			off: []string{"bodyclose", "errcheck", "standard"},
		},
		{
			name: "ruff", linter: routing.Ruff, config: ruffConfig,
			on:  []string{"C901", "B904", "B006", "PLR0913"},
			off: []string{"S110", "SIM", "SIM115", "C90"},
		},
		{
			name: "eslint", linter: routing.ESLint, config: eslintConfig,
			on:  []string{"sonarjs/cognitive-complexity", "max-params", "@typescript-eslint/no-unsafe-*", "@typescript-eslint/no-unsafe-call"},
			off: []string{"react/no-multi-comp", "no-unsafe-*", "@typescript-eslint/no-explicit-any"},
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			enabled, err := routing.Parse(tc.linter, []byte(tc.config))
			require.NoError(t, err)
			for _, r := range tc.on {
				assert.True(t, enabled.Has(r), r)
			}
			for _, r := range tc.off {
				assert.False(t, enabled.Has(r), r)
			}
		})
	}
}

func TestParse_Errors(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name   string
		linter routing.Linter
		config string
		want   string
	}{
		{name: "unknown linter", linter: "pylint", config: "x", want: "unknown linter"},
		{name: "golangci not yaml", linter: routing.GolangciLint, config: "linters: [", want: "golangci-lint config"},
		{name: "golangci enables nothing", linter: routing.GolangciLint, config: "version: \"2\"\n", want: "enables no rule"},
		{name: "ruff unclosed array", linter: routing.Ruff, config: "extend-select = [\n  \"C901\",\n", want: "unclosed"},
		{name: "eslint wrong file", linter: routing.ESLint, config: "# a ruff file\n", want: "enables no rule"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			_, err := routing.Parse(tc.linter, []byte(tc.config))
			require.ErrorContains(t, err, tc.want)
		})
	}
}

func TestCheck(t *testing.T) {
	t.Parallel()
	table := routing.Source{Name: "agents/lint-fixer/routing-table.md", Kind: routing.Table, Text: "| `gocyclo` / `cyclop` | rules/R3-storifying.md |\n" +
		"| `scripts/ldd-lint.sh file-length` and `package-size` findings | rules/R5-vertical-slice.md |"}
	neighbors := routing.Source{Name: "rules/R10/linter-neighbors.md", Kind: routing.Prose, Text: "Ignored errors (`errcheck`), unclosed bodies (`bodyclose`)."}
	sources := []routing.Source{table, neighbors}
	full := routing.Policy{
		Linter:           routing.GolangciLint,
		DefaultSet:       []string{"errcheck", "govet"},
		LeftToRepository: []string{"cyclop"},
		NotRules:         []string{"package-size"},
	}
	cases := []struct {
		name string
		pol  routing.Policy
		want []string
	}{
		{name: "every exception listed", pol: full, want: []string{
			"rules/R10/linter-neighbors.md:1: `bodyclose` is relied on here but setup/golangci.yaml does not enable it",
		}},
		{name: "no exceptions", pol: routing.Policy{Linter: routing.GolangciLint}, want: []string{
			"agents/lint-fixer/routing-table.md:1: `cyclop` is relied on here",
			"agents/lint-fixer/routing-table.md:2: `package-size` is relied on here",
			"rules/R10/linter-neighbors.md:1: `errcheck` is relied on here",
			"rules/R10/linter-neighbors.md:1: `bodyclose` is relied on here",
		}},
		{name: "stale exceptions", pol: routing.Policy{
			Linter:           routing.GolangciLint,
			DefaultSet:       []string{"errcheck", "staticcheck"},
			LeftToRepository: []string{"cyclop", "gocyclo", "nlreturn"},
			NotRules:         []string{"package-size", "exclusions"},
		}, want: []string{
			"profile.yaml lint_routing: left_to_repository lists `gocyclo`, which setup/golangci.yaml enables",
			"profile.yaml lint_routing: left_to_repository lists `nlreturn`, which no routing table",
			"profile.yaml lint_routing: not_rules lists `exclusions`, which no routing table",
			"rules/R10/linter-neighbors.md:1: `bodyclose` is relied on here",
		}},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			problems, err := routing.Check(tc.pol, "setup/golangci.yaml", []byte(golangciConfig), sources)
			require.NoError(t, err)
			require.Len(t, problems, len(tc.want))
			for i, p := range problems {
				assert.Contains(t, p.String(), tc.want[i])
			}
		})
	}
}

func TestCheck_ConfigErrorNamesTheFile(t *testing.T) {
	t.Parallel()
	_, err := routing.Check(routing.Policy{Linter: routing.Ruff}, "setup/ruff.toml", []byte("# empty\n"), nil)
	require.ErrorContains(t, err, "setup/ruff.toml")
}
