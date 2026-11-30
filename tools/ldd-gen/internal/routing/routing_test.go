package routing_test

import (
	"strings"
	"testing"
	"time"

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
    - revive
  settings:
    govet:
      enable:
        - copylocks
    revive:
      rules:
        - name: file-length-limit
          arguments: [{max: 450}]
        - name: early-return
          disabled: true
`

const ruffConfig = `[lint]
extend-select = [
  "C901",     # R3 storifying
  "B",        # the whole bugbear family
  # "S110",   # commented out: not enabled
  "PLR",
]
extend-ignore = ["PLR2004", "B9"]
ignore = [
  "B904",     # selected through "B", then switched off: a routed code ignored
]
[lint.per-file-ignores]
"**/test_*.py" = ["C901"]
`

const ruffReselect = `[lint]
extend-select = ["B9", "B904"]
ignore = ['B9']
`

const ruffPreview = `[lint]
preview = true
explicit-preview-rules = true
extend-select = ["PLR1702", "PLR"]
`

const eslintConfig = `export default [
  {
    files: ['**/*.{ts,tsx}'],
    rules: {
      // R3: 'no-console': 'error' in a comment is not read
      'sonarjs/cognitive-complexity': ['error', 15],
      'max-params': ['error', 4],
      'no-magic-numbers': ['error', {
        ignore: [-1, 0, 1, 2],
      }],
      'no-param-reassign': [
        'off',
        { props: true },
      ],
      '@typescript-eslint/no-unsafe-call': 'error',
      '@typescript-eslint/no-unsafe-return': 'error',
      'react/no-multi-comp': 'off',
      'sonarjs/max-lines': ['error', { maximum: 450 }],
      "react-hooks/exhaustive-deps": "error",
      'sonarjs/no-identical-functions': 'error',
      /* commented out, across lines:
      '@typescript-eslint/no-explicit-any': 'error',
      */
      'sonarjs/no-small-switch': 'error', /* a trailing comment */
    },
  },
  {
    // Tests only: does not switch the rules off for other files.
    files: ['**/*.test.{ts,tsx}'],
    rules: {
      'max-params': 'off',
    },
  },
  {
    // Every file: switches the rule off after all.
    rules: {
      'sonarjs/max-lines': 'off',
      "react-hooks/exhaustive-deps": "off",
    },
  },
  {
    rules: {
      'sonarjs/no-identical-functions': 'off',
    },
    // files after rules still scopes the object
    files: ['**/*.spec.ts'],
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
			on:  []string{"gocyclo", "wrapcheck", "revive", "copylocks", "file-length-limit", "errcheck", "govet"},
			off: []string{"bodyclose", "standard", "early-return"},
		},
		{
			name: "golangci-lint without revive and govet", linter: routing.GolangciLint,
			config: strings.Replace(strings.Replace(golangciConfig, "    - revive\n", "", 1), "  default: standard\n", "  default: none\n", 1),
			on:     []string{"gocyclo"},
			off:    []string{"file-length-limit", "copylocks", "errcheck", "govet"},
		},
		{
			name: "golangci-lint disables a default", linter: routing.GolangciLint,
			config: strings.Replace(golangciConfig, "  enable:\n", "  disable: [govet, errcheck]\n  enable:\n", 1),
			on:     []string{"gocyclo"},
			off:    []string{"errcheck", "govet", "copylocks"},
		},
		{
			name: "ruff", linter: routing.Ruff, config: ruffConfig,
			on:  []string{"C901", "B006", "PLR0913", "E722"},
			off: []string{"B904", "S110", "SIM", "SIM115", "C90", "PLR2004", "B905"},
		},
		{
			name: "ruff: a select replaces the default set", linter: routing.Ruff, config: "[lint]\nselect = [\"C901\"]\n",
			on:  []string{"C901"},
			off: []string{"E722"},
		},
		{
			name: "ruff: a tie goes to ignore", linter: routing.Ruff, config: ruffReselect,
			on:  []string{"B904"},
			off: []string{"B905"},
		},
		{
			name: "ruff: a selector matches by linter, not by string prefix", linter: routing.Ruff,
			config: "[lint]\nselect = [\"B\", \"S\", \"F\", \"PL\"]\n",
			on:     []string{"B904", "S110", "F401", "PLR0913", "PLW0603"},
			off:    []string{"BLE001", "SIM115", "FBT001", "PGH003"},
		},
		{
			name: "ruff: a single-quoted ignore", linter: routing.Ruff, config: "[lint]\nextend-select = [\"B904\", \"C901\"]\nignore = ['B904']\n",
			on:  []string{"C901"},
			off: []string{"B904"},
		},
		{
			name: "ruff: a preview rule needs preview", linter: routing.Ruff, config: strings.Replace(ruffPreview, "preview = true\n", "", 1),
			on:  []string{"PLR0913"},
			off: []string{"PLR1702"},
		},
		{
			name: "ruff: preview with the code named", linter: routing.Ruff, config: ruffPreview,
			on: []string{"PLR1702", "PLR0913"},
		},
		{
			name: "ruff: explicit preview needs the exact code", linter: routing.Ruff, config: strings.Replace(ruffPreview, `"PLR1702", `, "", 1),
			on:  []string{"PLR0913"},
			off: []string{"PLR1702"},
		},
		{
			name: "ruff: a pyproject reads only tool.ruff", linter: routing.Ruff,
			config: "extend-select = [\"C901\"]\n[tool.ruff.lint]\nextend-select = [\"B904\"]\n",
			on:     []string{"B904"},
			off:    []string{"C901"},
		},
		{
			name: "ruff: a ruff.toml reads the top level", linter: routing.Ruff,
			config: "extend-select = [\"C901\"]\n",
			on:     []string{"C901"},
		},
		{
			name: "ruff: [lint] select overrides the top-level select", linter: routing.Ruff,
			config: "select = [\"B904\"]\n[lint]\nselect = [\"C901\"]\n",
			on:     []string{"C901"},
			off:    []string{"B904"},
		},
		{
			name: "ruff: [lint] preview = false overrides a top-level preview", linter: routing.Ruff,
			config: "preview = true\n[lint]\npreview = false\nextend-select = [\"PLR1702\"]\n",
			off:    []string{"PLR1702"},
		},
		{
			name: "ruff: an empty [lint] select still replaces the defaults", linter: routing.Ruff,
			config: "[lint]\nselect = []\nextend-select = [\"C901\"]\n",
			on:     []string{"C901"},
			off:    []string{"E722"},
		},
		{
			name: "ruff: no select keeps the default set", linter: routing.Ruff, config: "[lint]\nextend-select = [\"C901\"]\n",
			on: []string{"C901", "E722"},
		},
		{
			name: "eslint", linter: routing.ESLint, config: eslintConfig,
			on: []string{"sonarjs/cognitive-complexity", "max-params", "no-magic-numbers", "@typescript-eslint/no-unsafe-call",
				"sonarjs/no-identical-functions", "sonarjs/no-small-switch"},
			off: []string{"react/no-multi-comp", "no-param-reassign", "sonarjs/max-lines", "no-console", "@typescript-eslint/no-unsafe-*",
				"@typescript-eslint/no-explicit-any", "react-hooks/exhaustive-deps"},
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			enabled, err := routing.Parse(tc.linter, []byte(tc.config), routing.Options{DefaultSet: defaults(tc.linter), PreviewRules: []string{"PLR1702"}})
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

// defaults returns the default set a binding's profile would list.
func defaults(l routing.Linter) []string {
	switch l {
	case routing.GolangciLint:
		return []string{"errcheck", "govet", "ineffassign", "staticcheck", "unused"}
	case routing.Ruff:
		return []string{"E722"}
	case routing.ESLint:
	}
	return nil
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
		{name: "golangci default all", linter: routing.GolangciLint, config: "version: \"2\"\nlinters:\n  default: all\n", want: `linters.default "all" is not read by the check`},
		{name: "golangci default fast", linter: routing.GolangciLint, config: "version: \"2\"\nlinters:\n  default: fast\n", want: `linters.default "fast"`},
		{name: "ruff empty select", linter: routing.Ruff, config: "[lint]\nselect = [\"\"]\n", want: "select holds an empty selector"},
		{name: "ruff empty ignore", linter: routing.Ruff, config: "[lint]\nextend-select = [\"B904\"]\nignore = [\" \"]\n", want: "ignore holds an empty selector"},
		{name: "ruff unclosed array", linter: routing.Ruff, config: "extend-select = [\n  \"C901\",\n", want: "ruff config"},
		{name: "ruff unclosed ignore", linter: routing.Ruff, config: "select = [\"C901\"]\nignore = [\n", want: "ruff config"},
		{name: "eslint wrong file", linter: routing.ESLint, config: "# a ruff file\n", want: "enables no rule"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			_, err := routing.Parse(tc.linter, []byte(tc.config), routing.Options{})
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

func TestCheck_DefaultSetNeedsTheDefault(t *testing.T) {
	t.Parallel()
	src := routing.Source{Name: "rules/R10/linter-neighbors.md", Kind: routing.Prose, Text: "Ignored errors (`errcheck`)."}
	pol := routing.Policy{Linter: routing.GolangciLint, DefaultSet: defaults(routing.GolangciLint)}
	none := strings.Replace(golangciConfig, "default: standard", "default: none", 1)
	problems, err := routing.Check(pol, "setup/golangci.yaml", []byte(none), []routing.Source{src})
	require.NoError(t, err)
	require.Len(t, problems, 2)
	assert.Contains(t, problems[0].String(), "default_set is listed, but setup/golangci.yaml does not run the linter's default set")
	assert.Contains(t, problems[1].String(), "`errcheck` is relied on here")
}

func TestCheck_Wildcards(t *testing.T) {
	t.Parallel()
	src := routing.Source{Name: "skills/refactoring/routing-table.md", Kind: routing.Table,
		Text: "| `@typescript-eslint/no-unsafe-*` | `../../rules/R2-self-validating-types.md` |"}
	cases := []struct {
		name      string
		wildcards map[string][]string
		want      string
	}{
		{name: "every member on", wildcards: map[string][]string{
			"@typescript-eslint/no-unsafe-*": {"@typescript-eslint/no-unsafe-call", "@typescript-eslint/no-unsafe-return"},
		}},
		{name: "no members listed", want: "is a wildcard: list the members"},
		{name: "an empty member list", wildcards: map[string][]string{"@typescript-eslint/no-unsafe-*": {}}, want: "is a wildcard: list the members"},
		{name: "a member off", wildcards: map[string][]string{
			"@typescript-eslint/no-unsafe-*": {"@typescript-eslint/no-unsafe-call", "@typescript-eslint/no-unsafe-argument"},
		}, want: "does not enable @typescript-eslint/no-unsafe-argument"},
		{name: "a member outside the wildcard", wildcards: map[string][]string{
			"@typescript-eslint/no-unsafe-*": {"sonarjs/cognitive-complexity"},
		}, want: "does not enable sonarjs/cognitive-complexity"},
		{name: "a stale wildcard", wildcards: map[string][]string{
			"@typescript-eslint/no-unsafe-*": {"@typescript-eslint/no-unsafe-call"},
			"react/*":                        {"react/no-multi-comp"},
		}, want: "wildcards lists `react/*`"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			pol := routing.Policy{Linter: routing.ESLint, Wildcards: tc.wildcards}
			problems, err := routing.Check(pol, "setup/eslint.config.ldd.mjs", []byte(eslintConfig), []routing.Source{src})
			require.NoError(t, err)
			if tc.want == "" {
				assert.Empty(t, problems)
				return
			}
			require.Len(t, problems, 1)
			assert.Contains(t, problems[0].String(), tc.want)
		})
	}
}

func TestParse_ESLintStructure(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name   string
		config string
		on     []string
		off    []string
	}{
		{
			name: "a rule on in production survives a test scope that turns it on then off",
			config: `export default [
  { files: ['src/**/*.ts'], rules: { 'max-params': ['error', 4] } },
  { files: ['**/*.test.ts'], rules: { 'max-params': 'error' } },
  { files: ['**/*.test.ts'], rules: { 'max-params': 'off' } },
]`,
			on: []string{"max-params"},
		},
		{
			name: "a brace or bracket inside a string is not structure",
			config: `export default [
  { name: 'ldd } override ]', files: ["src/**/*.ts"], rules: { 'max-params': 'error', 'sonarjs/no-small-switch': 'error' } },
  { name: "it's {", rules: { 'max-params': 'off' } },
]`,
			on:  []string{"sonarjs/no-small-switch"},
			off: []string{"max-params"},
		},
		{
			name: "files compare as glob lists, whatever the quotes and line breaks",
			config: `export default [
  {
    files: [
      'src/**/*.ts',
      'src/**/*.tsx',
    ],
    rules: { 'max-params': 'error', 'sonarjs/no-small-switch': 'error' },
  },
  {
    files: [
      '**/*.test.ts',
    ],
    rules: { 'sonarjs/no-small-switch': 'off' },
  },
  { files: ["src/**/*.tsx", "src/**/*.ts"], rules: { "max-params": "off" } },
]`,
			on:  []string{"sonarjs/no-small-switch"},
			off: []string{"max-params"},
		},
		{
			name:   "an escaped quote and a template literal do not end early",
			config: "export default [\n  { name: 'a \\' }', note: `x ${'}'}`, rules: { 'max-params': 'error' } },\n]",
			on:     []string{"max-params"},
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			enabled, err := routing.Parse(routing.ESLint, []byte(tc.config), routing.Options{})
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

// A malformed config must end the parse, never loop or panic: task check
// would hang or crash instead of failing.
func TestParse_ESLintMalformedEnds(t *testing.T) {
	t.Parallel()
	configs := []string{
		"export default [ { rules: { 'a-b': ] } } ]",
		"export default [ ) ]",
		"export default [ { ) } ]",
		"export default [ { rules: ) } ]",
		"export default [ { rules: { 'a-b': 'error' } }, ] ) ]",
		"export default [ { files: ",
		"export default [ { files: [ 'a'",
		"export default [ { rules: { 'a-b': ",
		"export default [ { rules: { 'a-b': [",
		"export default [",
		"export default",
		"",
	}
	for _, c := range configs {
		t.Run(c, func(t *testing.T) {
			t.Parallel()
			done := make(chan struct{})
			go func() {
				defer close(done)
				_, _ = routing.Parse(routing.ESLint, []byte(c), routing.Options{})
			}()
			select {
			case <-done:
			case <-time.After(5 * time.Second):
				t.Fatalf("Parse did not return on %q", c)
			}
		})
	}
}

func TestParse_ESLintSeverityMustBeALiteral(t *testing.T) {
	t.Parallel()
	for _, c := range []string{
		"const OFF = 0\nexport default [ { rules: { 'max-params': OFF } } ]",
		"export default [ { rules: { 'max-params': [level, 4] } } ]",
		"export default [ { rules: { 'max-params': 'Off' } } ]",
	} {
		_, err := routing.Parse(routing.ESLint, []byte(c), routing.Options{})
		require.ErrorContains(t, err, `rule "max-params" has severity`, c)
	}
}
