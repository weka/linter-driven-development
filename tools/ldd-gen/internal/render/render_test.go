package render_test

import (
	"maps"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"testing"
	"testing/fstest"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/weka/linter-driven-development/tools/ldd-gen/internal/binding"
	"github.com/weka/linter-driven-development/tools/ldd-gen/internal/render"
)

const profileYAML = `plugin: p-plugin
lang: Lang
cmd_prefix: p-ldd
src_glob: "*.p"
test_glob: "_test.p"
project_marker: p.mod
nolint: "#nolint"
comment_prefix: "#"
default_test: ptest
default_lint: plint
default_lint_fix: plint --fix
nil: none
task: fiber
doc_form: docstring
doc_comment: doc comment
src_ext: .p
unexported: hidden
file_max_lines: "450"
package_warn_files: "8"
package_max_files: "13"
ignore: [".DS_Store", "__pycache__"]
`

func lang(t *testing.T, extra fstest.MapFS) binding.Binding {
	t.Helper()
	fsys := fstest.MapFS{
		"profile.yaml":        {Data: []byte(profileYAML)},
		"rules/R1/example.md": {Data: []byte("example body\n")},
	}
	maps.Copy(fsys, extra)
	b, err := binding.Load(fsys)
	require.NoError(t, err)
	return b
}

func TestRender_Substitutions(t *testing.T) {
	t.Parallel()
	core := fstest.MapFS{
		"README.md":                          {Data: []byte("core docs, never rendered\n")},
		"rules/R1.md":                        {Data: []byte("# R1\n\n## Example\n\n{{include \"rules/R1/example.md\"}}\n\nUse {{.SrcGlob}}.\n")},
		"commands/{{.CmdPrefix}}-analyze.md": {Data: []byte("Skill({{.Plugin}}:x)\n")},
		"scripts/gate.sh":                    {Data: []byte("#!/bin/sh\n"), Mode: 0o755},
	}
	tree, err := render.Render(core, lang(t, nil))
	require.NoError(t, err)

	assert.NotContains(t, tree, "README.md")
	assert.Equal(t, "# R1\n\n## Example\n\nexample body\n\nUse *.p.\n", string(tree["rules/R1.md"].Data))
	assert.Equal(t, "Skill(p-plugin:x)\n", string(tree["commands/p-ldd-analyze.md"].Data))
	assert.True(t, tree["scripts/gate.sh"].Exec)
	assert.False(t, tree["rules/R1.md"].Exec)
}

func TestRender_Override(t *testing.T) {
	t.Parallel()
	core := fstest.MapFS{
		"rules/R6.md":     {Data: []byte("core text\n")},
		"scripts/gate.sh": {Data: []byte("#!/bin/sh\n"), Mode: 0o755},
	}
	b := lang(t, fstest.MapFS{
		"overrides/rules/R6.md":     {Data: []byte("{{.Lang}} text\n")},
		"overrides/scripts/gate.sh": {Data: []byte("#!/bin/sh\necho override\n")},
	})
	tree, err := render.Render(core, b)
	require.NoError(t, err)
	assert.Equal(t, "Lang text\n", string(tree["rules/R6.md"].Data))
	assert.Equal(t, "#!/bin/sh\necho override\n", string(tree["scripts/gate.sh"].Data))
	assert.False(t, tree["scripts/gate.sh"].Exec, "the override's own mode wins, not the core file's")
}

func TestRender_Passthrough(t *testing.T) {
	t.Parallel()
	core := fstest.MapFS{}
	b := lang(t, fstest.MapFS{
		"passthrough/CHANGELOG.md":  {Data: []byte("{{ not a template }}\n")},
		"passthrough/hooks/hook.sh": {Data: []byte("#!/bin/sh\n"), Mode: 0o755},
	})
	tree, err := render.Render(core, b)
	require.NoError(t, err)
	assert.Equal(t, "{{ not a template }}\n", string(tree["CHANGELOG.md"].Data))
	assert.True(t, tree["hooks/hook.sh"].Exec)
}

func TestRender_EmptyCoreRendersOnlyPassthrough(t *testing.T) {
	t.Parallel()
	b := lang(t, fstest.MapFS{"passthrough/README.md": {Data: []byte("r\n")}})
	tree, err := render.Render(fstest.MapFS{}, b)
	require.NoError(t, err)
	assert.Len(t, tree, 1)
}

func TestRender_HiddenInputFilesAreSkipped(t *testing.T) {
	t.Parallel()
	core := fstest.MapFS{
		".DS_Store":       {Data: []byte("\x00\x00{{ binary junk")},
		"rules/.DS_Store": {Data: []byte("junk")},
		"rules/R1.md":     {Data: []byte("r1\n")},
	}
	b := lang(t, fstest.MapFS{
		"passthrough/.DS_Store":                  {Data: []byte("junk")},
		"passthrough/.claude-plugin/plugin.json": {Data: []byte("{}\n")},
		"overrides/.DS_Store":                    {Data: []byte("junk")},
	})
	tree, err := render.Render(core, b)
	require.NoError(t, err)
	assert.Equal(t, []string{".claude-plugin/plugin.json", "rules/R1.md"}, sortedKeys(tree))
}

func sortedKeys(tree render.Tree) []string {
	keys := make([]string, 0, len(tree))
	for k := range tree {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	return keys
}

func TestRender_DefaultIncludes(t *testing.T) {
	t.Parallel()
	core := fstest.MapFS{
		"rules/R1.md":                  {Data: []byte("{{include \"rules/R1/example.md\"}} {{include \"rules/R1/shared.md\"}}\n")},
		"includes/rules/R1/example.md": {Data: []byte("core example\n")},
		"includes/rules/R1/shared.md":  {Data: []byte("core shared\n")},
	}
	tree, err := render.Render(core, lang(t, nil))
	require.NoError(t, err)
	assert.Equal(t, "example body core shared\n", string(tree["rules/R1.md"].Data), "the binding's file wins; the core default fills the slot the binding leaves empty")
	_, rendered := tree["includes/rules/R1/shared.md"]
	assert.False(t, rendered, "core/includes/ holds defaults, never outputs")
}

func TestRender_IncludesAreTemplates(t *testing.T) {
	t.Parallel()
	core := fstest.MapFS{"rules/R1.md": {Data: []byte("{{include \"rules/R1/example.md\"}}\n")}}
	b := lang(t, fstest.MapFS{"rules/R1/example.md": {Data: []byte("files end in {{.SrcExt}}\n")}})
	tree, err := render.Render(core, b)
	require.NoError(t, err)
	assert.Equal(t, "files end in .p\n", string(tree["rules/R1.md"].Data))
}

func TestRender_LiteralBracesEscape(t *testing.T) {
	t.Parallel()
	core := fstest.MapFS{"skills/s/ref.md": {Data: []byte(
		"task lint -- {{\"{{\"}}.CLI_ARGS}}\nbase: ${{\"{{\"}} github.base_ref }}\nprefix {{.CmdPrefix}}\n")}}
	tree, err := render.Render(core, lang(t, nil))
	require.NoError(t, err)
	assert.Equal(t, "task lint -- {{.CLI_ARGS}}\nbase: ${{ github.base_ref }}\nprefix p-ldd\n",
		string(tree["skills/s/ref.md"].Data), "{{\"{{\"}} prints a literal {{ that the generator does not read as an action")
}

func TestRender_MissingCoreIsAnError(t *testing.T) {
	t.Parallel()
	missing := os.DirFS(filepath.Join(t.TempDir(), "nope"))
	_, err := render.Render(missing, lang(t, nil))
	require.Error(t, err)
}

func TestRender_Errors(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name string
		core fstest.MapFS
		lang fstest.MapFS
		want string
	}{
		{
			name: "unknown variable",
			core: fstest.MapFS{"a.md": {Data: []byte("{{.Nope}}\n")}},
			want: "template a.md",
		},
		{
			name: "nested include",
			core: fstest.MapFS{"a.md": {Data: []byte("{{include \"rules/R1/example.md\"}}\n")}},
			lang: fstest.MapFS{"rules/R1/example.md": {Data: []byte("{{include \"x.md\"}}\n")}},
			want: "cannot include another file",
		},
		{
			name: "missing include",
			core: fstest.MapFS{"a.md": {Data: []byte("{{include \"rules/R9/x.md\"}}\n")}},
			want: `include "rules/R9/x.md": not in the binding or under core/includes`,
		},
		{
			name: "passthrough shadows a template",
			core: fstest.MapFS{"a.md": {Data: []byte("x\n")}},
			lang: fstest.MapFS{"passthrough/a.md": {Data: []byte("y\n")}},
			want: "two sources",
		},
		{
			name: "bad template syntax",
			core: fstest.MapFS{"a.md": {Data: []byte("{{ include }\n")}},
			want: "template a.md",
		},
		{
			name: "override without a core file",
			core: fstest.MapFS{"a.md": {Data: []byte("x\n")}},
			lang: fstest.MapFS{"overrides/b.md": {Data: []byte("y\n")}},
			want: `override "b.md" has no core file`,
		},
		{
			name: "templated file name escaping the plugin",
			core: fstest.MapFS{"commands/{{.Lang}}/x.md": {Data: []byte("x\n")}},
			lang: fstest.MapFS{"profile.yaml": {Data: []byte(strings.Replace(profileYAML, "lang: Lang", "lang: ../../evil", 1))}},
			want: "not a clean path",
		},
		{
			name: "override of the core README is never used",
			core: fstest.MapFS{"README.md": {Data: []byte("x\n")}},
			lang: fstest.MapFS{"overrides/README.md": {Data: []byte("y\n")}},
			want: `override "README.md" has no core file`,
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			_, err := render.Render(tc.core, lang(t, tc.lang))
			require.Error(t, err)
			assert.Contains(t, err.Error(), tc.want)
		})
	}
}

const invariantsSource = `invariants:
  - id: I4
    name: handle once
    sentence: An error is handled once.
    question: Is an error both logged and passed on?
    detect:
      default: judgment
    detection: find the owner.
    violation: logged and returned.
    enforced_by:
      ruff: [TRY400]
      review: [the owner]
`

func TestRender_InvariantFunctions(t *testing.T) {
	t.Parallel()
	core := fstest.MapFS{
		"invariants.yaml":         {Data: []byte(invariantsSource)},
		"rules/R13.md":            {Data: []byte("{{invariantTable}}\n\n{{include \"rules/R13/q.md\"}}\n")},
		"includes/rules/R13/q.md": {Data: []byte("{{invariantQuestions}}")},
		"setup/ruff.toml":         {Data: []byte("# {{invariantLabel \"TRY400\"}}\n")},
	}
	tree, err := render.Render(core, lang(t, nil))
	require.NoError(t, err)
	assert.NotContains(t, tree, "invariants.yaml", "the source is data, never a plugin file")
	r13 := string(tree["rules/R13.md"].Data)
	assert.Contains(t, r13, "| I4 | An error is handled once. | ruff `TRY400`; review: the owner |")
	assert.Contains(t, r13, "1. **Is an error both logged and passed on?** (I4)\n   Detect: judgment\n")
	assert.Equal(t, "# I4 (handle once)\n", string(tree["setup/ruff.toml"].Data))
}

func TestRender_InvariantLabelOfAnUnlistedRuleFails(t *testing.T) {
	t.Parallel()
	core := fstest.MapFS{
		"invariants.yaml": {Data: []byte(invariantsSource)},
		"setup/ruff.toml": {Data: []byte("# {{invariantLabel \"E722\"}}\n")},
	}
	_, err := render.Render(core, lang(t, nil))
	require.ErrorContains(t, err, `no invariant that "E722" enforces`)
}
