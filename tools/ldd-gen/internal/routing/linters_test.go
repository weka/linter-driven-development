package routing

// Differential tests: the routing check reads golangci-lint, ruff and ESLint
// configs without running the linters, so each reader is compared here with
// the linter's own answer on the recommended setup configs and on edge-case
// variants. A test skips when its tool is not on PATH, unless
// LDD_REQUIRE_LINTERS is set (CI sets it), when a missing tool fails.

import (
	"encoding/json"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

// setupDir is the recommended configs as the Go plugin renders them; every
// plugin carries the same three files.
const setupDir = "../../../../go-linter-driven-development/setup"

func requireTool(t *testing.T, tool string) {
	t.Helper()
	if _, err := exec.LookPath(tool); err == nil {
		return
	}
	if os.Getenv("LDD_REQUIRE_LINTERS") != "" {
		t.Fatalf("%s is not on PATH, and LDD_REQUIRE_LINTERS is set", tool)
	}
	t.Skipf("%s is not on PATH", tool)
}

func run(t *testing.T, dir, name string, args ...string) []byte {
	t.Helper()
	cmd := exec.Command(name, args...)
	cmd.Dir = dir
	cmd.Env = append(os.Environ(), "NO_COLOR=1")
	out, err := cmd.Output()
	var stderr string
	if ee, ok := err.(*exec.ExitError); ok {
		stderr = string(ee.Stderr)
	}
	require.NoError(t, err, "%s %s: %s", name, strings.Join(args, " "), stderr)
	return out
}

func readSetup(t *testing.T, name string) string {
	t.Helper()
	data, err := os.ReadFile(filepath.Join(setupDir, name))
	require.NoError(t, err)
	return string(data)
}

// --- golangci-lint ---

type golangciLinters struct {
	Enabled, Disabled []struct {
		Name   string   `json:"name"`
		Groups []string `json:"groups"`
	}
}

func golangciAnswer(t *testing.T, config string) golangciLinters {
	t.Helper()
	dir := t.TempDir()
	require.NoError(t, os.WriteFile(filepath.Join(dir, "cfg.yaml"), []byte(config), 0o644))
	var l golangciLinters
	require.NoError(t, json.Unmarshal(run(t, dir, "golangci-lint", "linters", "-c", "cfg.yaml", "--json"), &l))
	return l
}

func TestDiff_Golangci(t *testing.T) {
	t.Parallel()
	requireTool(t, "golangci-lint")
	all := golangciAnswer(t, "version: \"2\"\n")
	var standard, names []string
	for _, l := range append(all.Enabled, all.Disabled...) {
		names = append(names, l.Name)
		for _, g := range l.Groups {
			if g == "standard" {
				standard = append(standard, l.Name)
			}
		}
	}
	require.NotEmpty(t, standard)
	configs := map[string]string{
		"setup/golangci.yaml": readSetup(t, "golangci.yaml"),
		"default unset":       "version: \"2\"\nlinters:\n  enable: [gocyclo]\n",
		"default none":        "version: \"2\"\nlinters:\n  default: none\n  enable: [gocyclo, errcheck]\n",
		"standard minus two":  "version: \"2\"\nlinters:\n  default: standard\n  enable: [revive, bodyclose]\n  disable: [errcheck, govet]\n",
	}
	for name, config := range configs {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			ours, err := Parse(GolangciLint, []byte(config), Options{DefaultSet: standard})
			require.NoError(t, err)
			on := map[string]bool{}
			for _, l := range golangciAnswer(t, config).Enabled {
				on[l.Name] = true
			}
			for _, n := range names {
				assert.Equal(t, on[n], ours.Has(n), "linter %s", n)
			}
		})
	}
}

// --- ruff ---

type ruffRule struct {
	Code    string `json:"code"`
	Preview bool   `json:"preview"`
	Status  any    `json:"status"`
}

var ruffEnabledCode = regexp.MustCompile(`^\s+\S+ \(([A-Z]+[0-9]+)\),$`)

// ruffAnswer runs ruff with the config written to file (ruff.toml or
// pyproject.toml) and returns the codes of linter.rules.enabled.
func ruffAnswer(t *testing.T, file, config string) map[string]bool {
	t.Helper()
	dir := t.TempDir()
	require.NoError(t, os.WriteFile(filepath.Join(dir, file), []byte(config), 0o644))
	require.NoError(t, os.WriteFile(filepath.Join(dir, "probe.py"), []byte("x = 1\n"), 0o644))
	out := run(t, dir, "ruff", "check", "--no-cache", "--config", file, "--show-settings", "probe.py")
	on := map[string]bool{}
	in := false
	for _, line := range strings.Split(string(out), "\n") {
		switch {
		case strings.HasPrefix(line, "linter.rules.enabled = ["):
			in = true
		case in && strings.HasPrefix(line, "]"):
			return on
		case in:
			if m := ruffEnabledCode.FindStringSubmatch(line); m != nil {
				on[m[1]] = true
			}
		}
	}
	require.Fail(t, "no linter.rules.enabled in ruff --show-settings")
	return nil
}

func TestDiff_Ruff(t *testing.T) {
	t.Parallel()
	requireTool(t, "ruff")
	var rules []ruffRule
	require.NoError(t, json.Unmarshal(run(t, t.TempDir(), "ruff", "rule", "--all", "--output-format", "json"), &rules))
	var codes, preview []string
	for _, r := range rules {
		status, _ := json.Marshal(r.Status)
		if !strings.Contains(string(status), "Stable") && !strings.Contains(string(status), "Preview") {
			continue // deprecated and removed rules follow selection rules of their own
		}
		codes = append(codes, r.Code)
		if r.Preview {
			preview = append(preview, r.Code)
		}
	}
	// ruff's default set depends on the version and on preview mode, so it is
	// read from ruff for each preview setting a case uses.
	defaults := func(e Enabled) []string {
		cfg := "[lint]\n"
		if e.preview {
			cfg += "preview = true\n"
		}
		if e.explicitPreview {
			cfg += "explicit-preview-rules = true\n"
		}
		return keys(ruffAnswer(t, "ruff.toml", cfg))
	}
	cases := []struct{ name, file, config string }{
		{"setup/ruff.toml", "ruff.toml", readSetup(t, "ruff.toml")},
		{"family selected, one code ignored", "ruff.toml", "[lint]\nextend-select = [\"B\", \"PLR\"]\nextend-ignore = [\"PLR2004\", \"B9\"]\nignore = [\"B904\"]\n"},
		{"single-quoted ignore", "ruff.toml", "[lint]\nextend-select = [\"B904\", \"C901\"]\nignore = ['B904']\n"},
		{"a tie goes to the ignore", "ruff.toml", "[lint]\nextend-select = [\"B9\", \"B904\"]\nignore = [\"B9\"]\n"},
		{"select replaces the defaults", "ruff.toml", "[lint]\nselect = [\"C901\", \"B\"]\n"},
		// D (pydocstyle) is left out: selecting all of it makes ruff drop
		// D203 and D213, which conflict with D211 and D212, a rule the check
		// does not model and no routed rule needs.
		{"a selector matches by linter, not by prefix", "ruff.toml", "[lint]\nselect = [\"B\", \"S\", \"F\", \"PT\", \"C\", \"E\"]\n"},
		{"the pylint linter and its categories", "ruff.toml", "[lint]\nselect = [\"PL\"]\nignore = [\"PLR\", \"PLW0603\"]\n"},
		{"lint select overrides the top level", "ruff.toml", "select = [\"B904\"]\n[lint]\nselect = [\"C901\"]\n"},
		{"lint preview off overrides the top level", "ruff.toml", "preview = true\n[lint]\npreview = false\nselect = [\"PLR\"]\n"},
		{"explicit preview needs the exact code", "ruff.toml", "[lint]\npreview = true\nexplicit-preview-rules = true\nselect = [\"PLR\", \"PLR1702\"]\n"},
		{"preview by family", "ruff.toml", "[lint]\npreview = true\nselect = [\"PLR\"]\n"},
		{"pyproject reads only tool.ruff", "pyproject.toml", "[project]\nname = \"x\"\n[tool.ruff.lint]\nselect = [\"B904\"]\n"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			bare, err := Parse(Ruff, []byte(tc.config), Options{})
			require.NoError(t, err)
			ours, err := Parse(Ruff, []byte(tc.config), Options{DefaultSet: defaults(bare), PreviewRules: preview})
			require.NoError(t, err)
			on := ruffAnswer(t, tc.file, tc.config)
			for _, c := range codes {
				assert.Equal(t, on[c], ours.Has(c), "rule %s", c)
			}
		})
	}
}

func keys(m map[string]bool) []string {
	out := make([]string, 0, len(m))
	for k := range m {
		out = append(out, k)
	}
	sort.Strings(out)
	return out
}

// --- ESLint ---

// eslintEvaluator runs a flat config in node with every import stubbed, so
// no plugin needs installing, and prints each config object's files and
// rules as JSON.
const eslintEvaluator = `
import { readFileSync, writeFileSync } from 'node:fs'
const src = readFileSync(process.argv[2], 'utf8')
  .replace(/^import\s+(\w+)\s+from\s+['"][^'"]+['"]\s*;?$/gm,
    'const $1 = new Proxy({}, { get: () => ({}) })')
  .replace(/^export\s+default\s+/m, 'export const config = ')
writeFileSync(process.argv[3], src)
const { config } = await import(process.argv[3])
console.log(JSON.stringify(config.map(o => ({ files: o.files ?? null, rules: o.rules ?? {} }))))
`

type evaluatedObject struct {
	Files []string                   `json:"files"`
	Rules map[string]json.RawMessage `json:"rules"`
}

// nodeSettings is what node says the config holds, as the settings the
// tokenizer is meant to read: one per rule entry, in object order.
func nodeSettings(t *testing.T, config string) []eslintSetting {
	t.Helper()
	dir := t.TempDir()
	for name, body := range map[string]string{"eval.mjs": eslintEvaluator, "cfg.mjs": config} {
		require.NoError(t, os.WriteFile(filepath.Join(dir, name), []byte(body), 0o644))
	}
	out := run(t, dir, "node", "eval.mjs", filepath.Join(dir, "cfg.mjs"), filepath.Join(dir, "stubbed.mjs"))
	var objects []evaluatedObject
	require.NoError(t, json.Unmarshal(out, &objects))
	var settings []eslintSetting
	for _, o := range objects {
		scope := nodeScope(o.Files)
		for _, rule := range objectKeysInOrder(t, out, o) {
			settings = append(settings, eslintSetting{rule: rule, scope: scope, off: nodeOff(t, o.Rules[rule])})
		}
	}
	return settings
}

func nodeScope(files []string) string {
	globs := append([]string{}, files...)
	for _, g := range globs {
		if isUniversalGlob(g) {
			return ""
		}
	}
	sort.Strings(globs)
	return strings.Join(globs, "\x00")
}

func nodeOff(t *testing.T, raw json.RawMessage) bool {
	t.Helper()
	var v any
	require.NoError(t, json.Unmarshal(raw, &v))
	if arr, ok := v.([]any); ok && len(arr) > 0 {
		v = arr[0]
	}
	return v == "off" || v == float64(0)
}

// objectKeysInOrder recovers the rule order of one object, which a Go map
// loses: JSON keeps it, so the keys are read back with a decoder.
func objectKeysInOrder(t *testing.T, out []byte, o evaluatedObject) []string {
	t.Helper()
	var raw []struct {
		Rules json.RawMessage `json:"rules"`
	}
	require.NoError(t, json.Unmarshal(out, &raw))
	for _, r := range raw {
		order := orderedKeys(t, r.Rules)
		if len(order) == len(o.Rules) && sameKeys(order, o.Rules) {
			return order
		}
	}
	require.Fail(t, "rules object not found")
	return nil
}

func orderedKeys(t *testing.T, obj json.RawMessage) []string {
	t.Helper()
	dec := json.NewDecoder(strings.NewReader(string(obj)))
	_, err := dec.Token() // {
	require.NoError(t, err)
	var keys []string
	for dec.More() {
		k, err := dec.Token()
		require.NoError(t, err)
		keys = append(keys, k.(string))
		var skip json.RawMessage
		require.NoError(t, dec.Decode(&skip))
	}
	return keys
}

func sameKeys(order []string, m map[string]json.RawMessage) bool {
	for _, k := range order {
		if _, ok := m[k]; !ok {
			return false
		}
	}
	return true
}

func TestDiff_ESLint(t *testing.T) {
	t.Parallel()
	requireTool(t, "node")
	cases := map[string]string{
		"setup/eslint.config.ldd.mjs": readSetup(t, "eslint.config.ldd.mjs"),
		"edge cases": `// header: export default [...ldd, ...yourConfig] is only a comment
export default [
  {
    name: 'ldd } override ]', // a bracket inside a string
    files: [
      "src/**/*.tsx",
      'src/**/*.ts',
    ],
    rules: {
      "max-params": ["error", { max: 4 }],
      'sonarjs/no-small-switch': 1,
      /* 'no-console': 'error', */
      'no-magic-numbers': [0, { ignore: [-1, 0, 1] }],
      'react/no-multi-comp': ` + "`" + `error` + "`" + `,
    },
  },
  {
    rules: { 'sonarjs/no-small-switch': 'off' },
    files: ['**/*.test.ts'],
  },
  { files: ['**/*'], rules: { 'max-params': 'off' } },
]
`,
	}
	for name, config := range cases {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			assert.Equal(t, nodeSettings(t, config), eslintSettings(tokenize(config)))
		})
	}
}
