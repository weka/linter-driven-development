package gen

import (
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path"
	"path/filepath"
	"sort"
	"strings"

	"github.com/weka/linter-driven-development/tools/ldd-gen/internal/binding"
	"github.com/weka/linter-driven-development/tools/ldd-gen/internal/invariants"
	"github.com/weka/linter-driven-development/tools/ldd-gen/internal/render"
	"github.com/weka/linter-driven-development/tools/ldd-gen/internal/routing"
)

// The include names whose text promises the agent that the linter reports a
// rule: the two routing tables (rows that route to a design rule), the R10
// page that leaves the mechanical neighbors to the linter, and every shared
// house rule's language aside in the handbook.
const (
	lintFixerTable   = "agents/lint-fixer/routing-table.md"
	refactoringTable = "skills/refactoring/routing-table.md"
	linterNeighbors  = "rules/R10/linter-neighbors.md"
	houseRuleAside   = "handbook/H*/spelling.md"
)

// checkRouting fails a binding whose routing text names a linter rule that
// its recommended setup config does not enable. It returns the number of
// problems after writing each to w.
func (r Repo) checkRouting(w io.Writer, lang string, tree render.Tree) (int, error) {
	b, err := r.loadBinding(lang)
	if err != nil {
		return 0, err
	}
	lr := b.Profile().LintRouting
	if !lr.Set() {
		return 0, nil
	}
	config, ok := tree[lr.Config]
	if !ok {
		return 0, fmt.Errorf("%s: lint_routing.config %q is not a file of the rendering", filepath.Join(langDir, lang), lr.Config)
	}
	core := os.DirFS(filepath.Join(r.root, coreDir))
	sources, err := routingSources(core, b)
	if err != nil {
		return 0, fmt.Errorf("%s: %w", filepath.Join(langDir, lang), err)
	}
	invSource, err := invariantSource(core, routing.Linter(lr.Linter))
	if err != nil {
		return 0, err
	}
	sources = append(sources, invSource)
	pol := routing.Policy{
		Linter:           routing.Linter(lr.Linter),
		DefaultSet:       lr.DefaultSet,
		LeftToRepository: lr.LeftToRepository,
		NotRules:         lr.NotRules,
		Wildcards:        lr.Wildcards,
		PreviewRules:     lr.PreviewRules,
	}
	problems, err := routing.Check(pol, lr.Config, config.Data, sources)
	if err != nil {
		return 0, fmt.Errorf("%s: %w", filepath.Join(langDir, lang), err)
	}
	if len(problems) > 0 {
		fmt.Fprintf(w, "%s: %d linter rule(s) relied on but not enabled by %s\n", lang, len(problems), lr.Config)
		for _, p := range problems {
			fmt.Fprintf(w, "  %s\n", p)
		}
	}
	return len(problems), nil
}

// routingSources resolves each routing text through the binding, as the
// renderer would: the binding's own file, else the core default. A name in
// neither place is skipped, since no rendered file carries it.
func routingSources(core fs.FS, b binding.Binding) ([]routing.Source, error) {
	asides, err := fs.Glob(core, path.Join(includesDir, houseRuleAside))
	if err != nil {
		return nil, fmt.Errorf("routing: %w", err)
	}
	sort.Strings(asides)
	prose := []string{linterNeighbors}
	for _, a := range asides {
		prose = append(prose, strings.TrimPrefix(a, includesDir+"/"))
	}
	var sources []routing.Source
	for _, group := range []struct {
		names []string
		kind  routing.Kind
	}{{[]string{lintFixerTable, refactoringTable}, routing.Table}, {prose, routing.Prose}} {
		for _, name := range group.names {
			text, found, err := resolveInclude(core, b, name)
			if err != nil {
				return nil, err
			}
			if found {
				sources = append(sources, routing.Source{Name: name, Kind: group.kind, Text: text})
			}
		}
	}
	return sources, nil
}

// invariantSource lists, one code span per line, the rules core/invariants.yaml
// says the linter enforces, so the check holds them to the config like any
// routing text. A listed name that does not have the shape of the linter's
// rule names is an error: the check would skip it without a word.
func invariantSource(core fs.FS, l routing.Linter) (routing.Source, error) {
	set, err := invariants.Load(core)
	if err != nil {
		return routing.Source{}, err
	}
	var b strings.Builder
	for _, rule := range set.Rules(string(l)) {
		if !l.Shape(rule) {
			return routing.Source{}, fmt.Errorf("%s: %q is not a %s rule name", invariants.File, rule, l)
		}
		fmt.Fprintf(&b, "`%s`\n", rule)
	}
	return routing.Source{Name: invariants.File, Kind: routing.Prose, Text: b.String()}, nil
}

// includesDir is where core keeps the language-neutral include defaults.
const includesDir = "includes"

func resolveInclude(core fs.FS, b binding.Binding, name string) (string, bool, error) {
	text, err := b.Include(name)
	if err == nil {
		return text, true, nil
	}
	if !errors.Is(err, fs.ErrNotExist) {
		return "", false, err
	}
	data, err := fs.ReadFile(core, path.Join(includesDir, name))
	if errors.Is(err, fs.ErrNotExist) {
		return "", false, nil
	}
	if err != nil {
		return "", false, fmt.Errorf("routing: %w", err)
	}
	return string(data), true, nil
}
