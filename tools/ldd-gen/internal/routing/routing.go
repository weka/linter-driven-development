// Package routing checks that every linter rule the plugin tells its agents to
// rely on is switched on by the binding's recommended setup config. A routing
// table row that sends a rule's findings to a design rule, a rule page that
// says "the linter owns these, do not re-hunt them", and a handbook aside that
// names a rule all promise the agent that the linter reports it; a rule the
// recommended config leaves off breaks that promise silently, because a
// finding the linter never reports is a finding nobody makes.
//
// The check reads three kinds of source text, after the binding has resolved
// them (its own include file, else the core default):
//
//   - a routing table: only rows whose route names a design rule
//     ("rules/R…") are read. Mechanical rows ("fix directly") and escalation
//     rows list rules a repository may run, not rules the plugin relies on;
//     the setup configs leave style, naming and formatting to the repository.
//   - a rule page or handbook aside: every line is read.
//
// In either, a rule name is an inline code span that has the shape of the
// linter's rule names (Linter.Shape). A span of another shape, such as a code
// fragment or a command, is ignored.
package routing

import (
	"errors"
	"fmt"
	"path"
	"regexp"
	"sort"
	"strings"

	"gopkg.in/yaml.v3"
)

// Linter names the tool a recommended config is written for; it decides both
// the shape of a rule name and how the config is read.
type Linter string

// The linters a setup config can be written for.
const (
	GolangciLint Linter = "golangci-lint"
	Ruff         Linter = "ruff"
	ESLint       Linter = "eslint"
)

// Linters lists every linter the check can read a config for.
func Linters() []Linter { return []Linter{GolangciLint, Ruff, ESLint} }

var (
	// golangci-lint: a linter name, a revive rule or a govet analyzer.
	golangciShape = regexp.MustCompile(`^[a-z][a-z0-9]*(-[a-z0-9]+)*$`)
	// ruff: a rule code or a code prefix (C901, PLR0913, B, SIM).
	ruffShape = regexp.MustCompile(`^[A-Z]{1,4}[0-9]{0,4}$`)
	// ESLint: a rule id, optionally plugin-scoped, optionally ending in a
	// wildcard (@typescript-eslint/no-unsafe-*). A core rule id without a dash
	// is not told apart from an ordinary word, so it is not checked.
	eslintShape = regexp.MustCompile(`^(@?[a-z0-9-]+/)?[a-z][a-z0-9-]*\*?$`)
)

// Shape reports whether a code span has the shape of one of this linter's
// rule names.
func (l Linter) Shape(span string) bool {
	switch l {
	case GolangciLint:
		return golangciShape.MatchString(span)
	case Ruff:
		return ruffShape.MatchString(span)
	case ESLint:
		return eslintShape.MatchString(span) && strings.ContainsAny(span, "-/")
	}
	return false
}

// Valid reports whether the check knows this linter.
func (l Linter) Valid() bool {
	for _, known := range Linters() {
		if l == known {
			return true
		}
	}
	return false
}

// Kind says how a source text is read.
type Kind int

const (
	// Table is a routing table: only rows that route to a design rule count.
	Table Kind = iota
	// Prose is a rule page or handbook aside: every line counts.
	Prose
)

// Source is one resolved text the check reads.
type Source struct {
	Name string // the include name, for messages
	Kind Kind
	Text string
}

// Name is one rule name found in a source, with where it was found.
type Name struct {
	Rule   string
	Source string
	Line   int
}

var codeSpan = regexp.MustCompile("`([^`\n]+)`")

// Names returns the rule names of the linter's shape that the source relies
// on, in order of appearance.
func Names(l Linter, src Source) []Name {
	var names []Name
	for i, line := range strings.Split(src.Text, "\n") {
		if src.Kind == Table && !routesToRule(line) {
			continue
		}
		for _, m := range codeSpan.FindAllStringSubmatch(line, -1) {
			if l.Shape(m[1]) {
				names = append(names, Name{Rule: m[1], Source: src.Name, Line: i + 1})
			}
		}
	}
	return names
}

// routesToRule reports whether a line is a table row whose last cell names a
// design rule file.
func routesToRule(line string) bool {
	line = strings.TrimSpace(line)
	if !strings.HasPrefix(line, "|") {
		return false
	}
	cells := strings.Split(strings.Trim(line, "|"), "|")
	route := cells[len(cells)-1]
	return strings.Contains(route, "rules/R")
}

// Enabled is the set of rule selectors a config switches on.
type Enabled struct {
	linter    Linter
	selectors map[string]bool
}

// Has reports whether a rule name the docs use is switched on. For ruff, a
// selector enables every code it prefixes (B selects B904); a family the docs
// name (SIM) needs a selector for the whole family. For ESLint, a name ending
// in * counts when an enabled rule matches it.
func (e Enabled) Has(rule string) bool {
	if e.selectors[rule] {
		return true
	}
	for sel := range e.selectors {
		switch e.linter {
		case Ruff:
			if sel == "ALL" || strings.HasPrefix(rule, sel) {
				return true
			}
		case ESLint:
			if ok, _ := path.Match(rule, sel); ok && strings.HasSuffix(rule, "*") {
				return true
			}
		case GolangciLint:
		}
	}
	return false
}

// Parse reads the rules a rendered config switches on.
func Parse(l Linter, config []byte) (Enabled, error) {
	var (
		sel []string
		err error
	)
	switch l {
	case GolangciLint:
		sel, err = parseGolangci(config)
	case Ruff:
		sel, err = parseRuff(config)
	case ESLint:
		sel, err = parseESLint(config)
	default:
		return Enabled{}, fmt.Errorf("routing: unknown linter %q", l)
	}
	if err != nil {
		return Enabled{}, err
	}
	if len(sel) == 0 {
		return Enabled{}, fmt.Errorf("routing: the %s config enables no rule; is it the right file?", l)
	}
	set := make(map[string]bool, len(sel))
	for _, s := range sel {
		set[s] = true
	}
	return Enabled{linter: l, selectors: set}, nil
}

// parseGolangci returns linters.enable, the analyzers under
// linters.settings.govet.enable and the rule names under
// linters.settings.revive.rules. The standard set that linters.default turns
// on is not read: a binding lists it as its default set.
func parseGolangci(config []byte) ([]string, error) {
	var c struct {
		Linters struct {
			Enable   []string `yaml:"enable"`
			Settings struct {
				Govet struct {
					Enable []string `yaml:"enable"`
				} `yaml:"govet"`
				Revive struct {
					Rules []struct {
						Name string `yaml:"name"`
					} `yaml:"rules"`
				} `yaml:"revive"`
			} `yaml:"settings"`
		} `yaml:"linters"`
	}
	if err := yaml.Unmarshal(config, &c); err != nil {
		return nil, fmt.Errorf("routing: golangci-lint config: %w", err)
	}
	sel := append([]string{}, c.Linters.Enable...)
	sel = append(sel, c.Linters.Settings.Govet.Enable...)
	for _, r := range c.Linters.Settings.Revive.Rules {
		sel = append(sel, r.Name)
	}
	return sel, nil
}

var (
	ruffArrayStart = regexp.MustCompile(`^\s*(extend-)?select\s*=\s*\[`)
	ruffCode       = regexp.MustCompile(`"([A-Z]+[0-9]*)"`)
)

// parseRuff returns the codes of the select and extend-select arrays. It
// reads the arrays line by line, comments included, so a commented-out code
// does not count: only the text before a # is read.
func parseRuff(config []byte) ([]string, error) {
	var sel []string
	inArray := false
	for _, line := range strings.Split(string(config), "\n") {
		loc := ruffArrayStart.FindStringIndex(line)
		if !inArray && loc == nil {
			continue
		}
		if !inArray {
			inArray = true
			line = line[loc[1]:]
		}
		code, _, _ := strings.Cut(line, "#")
		for _, m := range ruffCode.FindAllStringSubmatch(code, -1) {
			sel = append(sel, m[1])
		}
		if strings.Contains(code, "]") {
			inArray = false
		}
	}
	if inArray {
		return nil, errors.New("routing: ruff config: an unclosed select array")
	}
	return sel, nil
}

// eslintRule is one entry of a rules object: 'id': value.
var eslintRule = regexp.MustCompile(`^\s*'([^']+)':\s*(.*)$`)

// parseESLint returns the rule ids set to anything but off in the config's
// rules objects. An id that is on in one block and off in another (a test
// override) counts as enabled.
func parseESLint(config []byte) ([]string, error) {
	var sel []string
	for _, line := range strings.Split(string(config), "\n") {
		m := eslintRule.FindStringSubmatch(line)
		if m == nil || !strings.Contains(m[1], "-") && !strings.Contains(m[1], "/") {
			continue
		}
		if isOff(m[2]) {
			continue
		}
		sel = append(sel, m[1])
	}
	return sel, nil
}

func isOff(value string) bool {
	v := strings.TrimLeft(value, "[ ")
	return strings.HasPrefix(v, "'off'") || strings.HasPrefix(v, `"off"`) || strings.HasPrefix(v, "0")
}

// Policy is a binding's lint_routing block: which linter, which config, and
// the documented exceptions.
type Policy struct {
	Linter Linter
	// DefaultSet are the rules the linter runs with no line in the config.
	DefaultSet []string
	// LeftToRepository are rules the docs name that the config leaves off on
	// purpose (an alternative to an enabled rule, or a rule whose settings
	// only the repository knows).
	LeftToRepository []string
	// NotRules are code spans of a rule's shape that name something else: a
	// config key, a suppression directive, a script's subcommand.
	NotRules []string
}

// Problem is a rule the docs rely on that the config does not switch on, or
// a stale exception in the profile.
type Problem struct {
	Name
	Msg string
}

func (p Problem) String() string {
	if p.Line == 0 {
		return fmt.Sprintf("%s: %s", p.Source, p.Msg)
	}
	return fmt.Sprintf("%s:%d: %s", p.Source, p.Line, p.Msg)
}

// profileSource is where a stale exception is reported.
const profileSource = "profile.yaml lint_routing"

// Check returns every rule name in the sources that the config does not
// enable, the default set does not cover and the profile does not leave to
// the repository, sorted by source and line.
func Check(pol Policy, configPath string, config []byte, sources []Source) ([]Problem, error) {
	enabled, err := Parse(pol.Linter, config)
	if err != nil {
		return nil, fmt.Errorf("%s: %w", configPath, err)
	}
	allowed := map[string]bool{}
	for _, list := range [][]string{pol.DefaultSet, pol.LeftToRepository, pol.NotRules} {
		for _, r := range list {
			allowed[r] = true
		}
	}
	var problems []Problem
	named := map[string]bool{}
	for _, src := range sources {
		for _, n := range Names(pol.Linter, src) {
			named[n.Rule] = true
			if allowed[n.Rule] || enabled.Has(n.Rule) {
				continue
			}
			problems = append(problems, Problem{Name: n, Msg: fmt.Sprintf(
				"`%s` is relied on here but %s does not enable it; enable it there, or list it in the profile's lint_routing with the reason",
				n.Rule, configPath)})
		}
	}
	problems = append(problems, staleExceptions(pol, enabled, named, configPath)...)
	sort.SliceStable(problems, func(i, j int) bool {
		if problems[i].Source != problems[j].Source {
			return problems[i].Source < problems[j].Source
		}
		return problems[i].Line < problems[j].Line
	})
	return problems, nil
}

// staleExceptions keeps the two exception lists honest: an entry of
// left_to_repository the config now enables, or an entry of either list that
// no source names any more, is a problem. The default set is a fact about the
// linter and is not checked against the sources.
func staleExceptions(pol Policy, enabled Enabled, named map[string]bool, configPath string) []Problem {
	var problems []Problem
	stale := func(list, rule, why string) {
		problems = append(problems, Problem{Name: Name{Rule: rule, Source: profileSource}, Msg: fmt.Sprintf(
			"%s lists `%s`, %s; drop it from the list", list, rule, why)})
	}
	for _, r := range pol.LeftToRepository {
		switch {
		case enabled.Has(r):
			stale("left_to_repository", r, "which "+configPath+" enables")
		case !named[r]:
			stale("left_to_repository", r, "which no routing table, rule page or handbook aside names")
		}
	}
	for _, r := range pol.NotRules {
		if !named[r] {
			stale("not_rules", r, "which no routing table, rule page or handbook aside names")
		}
	}
	return problems
}
