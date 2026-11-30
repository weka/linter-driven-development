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
	"fmt"
	"path"
	"regexp"
	"sort"
	"strings"

	"github.com/BurntSushi/toml"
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

// Enabled is what a config switches on, read the way the linter reads it.
type Enabled struct {
	linter Linter
	// on holds the rules that are on: for golangci-lint the active linters
	// and the analyzers and revive rules of an active parent, for ESLint the
	// rule ids whose last severity in their scope is not off.
	on map[string]bool
	// off holds what the config switches off by name (golangci-lint's
	// linters.disable), which no default can turn back on.
	off map[string]bool
	// selects and ignores are ruff's selectors; specificity decides.
	selects, ignores []string
	// defaults reports whether the linter's default set runs under this
	// config: golangci-lint's linters.default is standard or all (or unset).
	defaults bool
	// preview holds ruff's preview-only codes; preview and explicitPreview
	// are the config's lint.preview and lint.explicit-preview-rules.
	previewRules             map[string]bool
	preview, explicitPreview bool
}

// Has reports whether a rule name the docs use is switched on. For ruff, the
// most specific selector that matches the code decides, and an ignore wins a
// tie with a select (B selects B904; ignore = ["B904"] switches it off again).
func (e Enabled) Has(rule string) bool {
	if e.linter == Ruff {
		return e.ruffHas(rule)
	}
	return e.on[rule]
}

// Defaults reports whether the linter's own default set runs under this
// config.
func (e Enabled) Defaults() bool { return e.defaults }

// Disabled reports whether the config switches a rule off by name.
func (e Enabled) Disabled(rule string) bool { return e.off[rule] }

// ruffHas applies ruff's selection: the most specific selector decides, a
// preview-only code needs preview mode, and under explicit-preview-rules a
// selector naming that exact code.
func (e Enabled) ruffHas(rule string) bool {
	sel := ruffSpecificity(rule, e.selects)
	if sel <= ruffSpecificity(rule, e.ignores) {
		return false
	}
	if !e.previewRules[rule] {
		return true
	}
	return e.preview && (!e.explicitPreview || sel == len(rule))
}

// ruffSpecificity is the length of the longest selector that matches the
// code, ALL counting as the least specific match; -1 when none matches.
func ruffSpecificity(code string, selectors []string) int {
	best := -1
	for _, s := range selectors {
		switch {
		case s == "ALL" && best < 0:
			best = 0
		case s != "ALL" && ruffSelects(s, code) && len(s) > best:
			best = len(s)
		}
	}
	return best
}

// ruffSelects reports whether a selector selects a code. ruff matches by
// linter, not by string prefix: B (flake8-bugbear) selects B904 but not
// BLE001 (flake8-blind-except), and S selects S110 but not SIM115. So the
// selector must be the whole code, end inside its digits, or be followed in
// the code by a digit; PL, the pylint linter, also selects its categories
// PLC, PLE, PLR and PLW.
func ruffSelects(selector, code string) bool {
	if !strings.HasPrefix(code, selector) {
		return false
	}
	rest := code[len(selector):]
	switch {
	case rest == "", isDigit(selector[len(selector)-1]), isDigit(rest[0]):
		return true
	case selector == "PL":
		return len(rest) > 1 && strings.ContainsRune("CERW", rune(rest[0])) && isDigit(rest[1])
	}
	return false
}

func isDigit(b byte) bool { return b >= '0' && b <= '9' }

// Options are the facts about the linter a binding's profile supplies.
type Options struct {
	// DefaultSet names the rules the linter runs without a line in the
	// config, so an analyzer of a default linter (govet's copylocks) counts
	// when that linter runs by default.
	DefaultSet []string
	// PreviewRules names ruff codes that run only in preview mode.
	PreviewRules []string
}

// Parse reads what a rendered config switches on.
func Parse(l Linter, config []byte, opt Options) (Enabled, error) {
	var (
		e   Enabled
		err error
	)
	switch l {
	case GolangciLint:
		e, err = parseGolangci(config, opt.DefaultSet)
	case Ruff:
		e, err = parseRuff(config)
		if e.defaults {
			e.selects = append(e.selects, opt.DefaultSet...)
		}
		e.previewRules = set(opt.PreviewRules)
	case ESLint:
		e, err = parseESLint(config)
	default:
		return Enabled{}, fmt.Errorf("routing: unknown linter %q", l)
	}
	if err != nil {
		return Enabled{}, err
	}
	e.linter = l
	if len(e.on) == 0 && len(e.selects) == 0 {
		return Enabled{}, fmt.Errorf("routing: the %s config enables no rule; is it the right file?", l)
	}
	return e, nil
}

type golangciConfig struct {
	Linters struct {
		Default  string   `yaml:"default"`
		Enable   []string `yaml:"enable"`
		Disable  []string `yaml:"disable"`
		Settings struct {
			Govet struct {
				Enable []string `yaml:"enable"`
			} `yaml:"govet"`
			Revive struct {
				Rules []struct {
					Name     string `yaml:"name"`
					Disabled bool   `yaml:"disabled"`
				} `yaml:"rules"`
			} `yaml:"revive"`
		} `yaml:"settings"`
	} `yaml:"linters"`
}

// parseGolangci returns the active linters (linters.enable, plus the default
// set when linters.default is standard or unset, minus linters.disable), the govet
// analyzers govet.enable names when govet is active, and the revive rules not
// marked disabled when revive is active.
func parseGolangci(config []byte, defaultSet []string) (Enabled, error) {
	var c golangciConfig
	if err := yaml.Unmarshal(config, &c); err != nil {
		return Enabled{}, fmt.Errorf("routing: golangci-lint config: %w", err)
	}
	l := c.Linters
	e := Enabled{on: map[string]bool{}, off: set(l.Disable)}
	switch l.Default {
	case "", "standard":
		e.defaults = true
	case "none":
	default:
		// all and fast turn on sets only the installed linter knows, so the
		// check cannot say which rules run.
		return Enabled{}, fmt.Errorf("routing: golangci-lint config: linters.default %q is not read by the check; use standard or none and enable the rest by name", l.Default)
	}
	active := l.Enable
	if e.defaults {
		active = append(append([]string{}, active...), defaultSet...)
	}
	e.turnOn(active, e.off)
	if e.on["govet"] {
		// An analyzer govet.enable names runs even when govet.disable names
		// it too. govet's own default analyzers run unnamed, but which they
		// are depends on the version, so the check credits only named ones.
		e.turnOn(l.Settings.Govet.Enable, nil)
	}
	if e.on["revive"] {
		e.turnOn(enabledReviveRules(c), nil)
	}
	return e, nil
}

// turnOn marks each name on unless off holds it.
func (e Enabled) turnOn(names []string, off map[string]bool) {
	for _, n := range names {
		if !off[n] {
			e.on[n] = true
		}
	}
}

func enabledReviveRules(c golangciConfig) []string {
	var names []string
	for _, r := range c.Linters.Settings.Revive.Rules {
		if !r.Disabled {
			names = append(names, r.Name)
		}
	}
	return names
}

func set(items []string) map[string]bool {
	m := make(map[string]bool, len(items))
	for _, i := range items {
		m[i] = true
	}
	return m
}

// ruffLint is the part of a ruff config that decides which rules run. Every
// field is a pointer, so an option the config leaves out is told apart from
// one it sets empty or false.
type ruffLint struct {
	Select          *[]string `toml:"select"`
	ExtendSelect    *[]string `toml:"extend-select"`
	Ignore          *[]string `toml:"ignore"`
	ExtendIgnore    *[]string `toml:"extend-ignore"`
	Preview         *bool     `toml:"preview"`
	ExplicitPreview *bool     `toml:"explicit-preview-rules"`
}

// ruffRoot is one place ruff reads its options from: the deprecated
// top-level keys and the [lint] table that overrides them.
type ruffRoot struct {
	ruffLint
	Lint ruffLint `toml:"lint"`
}

type ruffConfig struct {
	ruffRoot
	Tool struct {
		Ruff ruffRoot `toml:"ruff"`
	} `toml:"tool"`
}

// parseRuff reads the selectors and the preview switches from the root ruff
// reads: [tool.ruff] in a pyproject.toml, else the top level of a ruff.toml.
// Within that root an option set under [lint] overrides its deprecated
// top-level twin. Per-file ignores are left out: they do not switch a rule
// off.
func parseRuff(config []byte) (Enabled, error) {
	var c ruffConfig
	md, err := toml.Decode(string(config), &c)
	if err != nil {
		return Enabled{}, fmt.Errorf("routing: ruff config: %w", err)
	}
	root := c.ruffRoot
	if md.IsDefined("tool", "ruff") {
		root = c.Tool.Ruff
	}
	l := root.effective()
	if err := requireSelectors(l); err != nil {
		return Enabled{}, err
	}
	e := Enabled{defaults: l.Select == nil} // ruff's defaults run until a select replaces them
	e.selects = append(deref(l.Select), deref(l.ExtendSelect)...)
	e.ignores = append(deref(l.Ignore), deref(l.ExtendIgnore)...)
	e.preview = l.Preview != nil && *l.Preview
	e.explicitPreview = l.ExplicitPreview != nil && *l.ExplicitPreview
	return e, nil
}

// requireSelectors rejects an empty selector, which ruff rejects too and
// which matches no code.
func requireSelectors(l ruffLint) error {
	for key, list := range map[string]*[]string{"select": l.Select, "extend-select": l.ExtendSelect, "ignore": l.Ignore, "extend-ignore": l.ExtendIgnore} {
		for _, sel := range deref(list) {
			if strings.TrimSpace(sel) == "" {
				return fmt.Errorf("routing: ruff config: %s holds an empty selector", key)
			}
		}
	}
	return nil
}

// effective takes each option from [lint] when the config sets it there, else
// from the top level.
func (r ruffRoot) effective() ruffLint {
	return ruffLint{
		Select:          firstSet(r.Lint.Select, r.Select),
		ExtendSelect:    firstSet(r.Lint.ExtendSelect, r.ExtendSelect),
		Ignore:          firstSet(r.Lint.Ignore, r.Ignore),
		ExtendIgnore:    firstSet(r.Lint.ExtendIgnore, r.ExtendIgnore),
		Preview:         firstSet(r.Lint.Preview, r.Preview),
		ExplicitPreview: firstSet(r.Lint.ExplicitPreview, r.ExplicitPreview),
	}
}

func firstSet[T any](values ...*T) *T {
	for _, v := range values {
		if v != nil {
			return v
		}
	}
	return nil
}

func deref(list *[]string) []string {
	if list == nil {
		return nil
	}
	return append([]string{}, *list...)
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
	// Wildcards lists, for each wildcard rule name the docs use
	// (@typescript-eslint/no-unsafe-*), the members the config must enable:
	// one enabled match is not enough, and the config cannot say which
	// members exist.
	Wildcards map[string][]string
	// PreviewRules are ruff codes that run only in preview mode.
	PreviewRules []string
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
// enable and the profile does not leave to the repository, sorted by source
// and line. The default set counts only when the config runs it and does not
// disable the rule by name; a wildcard counts only when every member the
// profile lists for it is enabled.
func Check(pol Policy, configPath string, config []byte, sources []Source) ([]Problem, error) {
	enabled, err := Parse(pol.Linter, config, Options{DefaultSet: pol.DefaultSet, PreviewRules: pol.PreviewRules})
	if err != nil {
		return nil, fmt.Errorf("%s: %w", configPath, err)
	}
	problems, named := unmet(pol, enabled, configPath, sources)
	if len(pol.DefaultSet) > 0 && !enabled.Defaults() {
		problems = append(problems, Problem{Name: Name{Source: profileSource}, Msg: fmt.Sprintf(
			"default_set is listed, but %s does not run the linter's default set; drop the list or restore the default", configPath)})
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

// unmet returns a problem for each rule name in the sources the config does
// not enable and the exceptions do not cover, and every name it read.
func unmet(pol Policy, enabled Enabled, configPath string, sources []Source) ([]Problem, map[string]bool) {
	allowed := set(append(append([]string{}, pol.LeftToRepository...), pol.NotRules...))
	var problems []Problem
	named := map[string]bool{}
	for _, src := range sources {
		for _, n := range Names(pol.Linter, src) {
			named[n.Rule] = true
			if allowed[n.Rule] {
				continue
			}
			if msg := missing(pol, enabled, n.Rule, configPath); msg != "" {
				problems = append(problems, Problem{Name: n, Msg: msg})
			}
		}
	}
	return problems, named
}

// missing says why a rule the docs rely on is not enabled, or returns "".
func missing(pol Policy, enabled Enabled, rule, configPath string) string {
	if !strings.HasSuffix(rule, "*") {
		if enabled.Has(rule) {
			return ""
		}
		return fmt.Sprintf("`%s` is relied on here but %s does not enable it; enable it there, or list it in the profile's lint_routing with the reason", rule, configPath)
	}
	members := pol.Wildcards[rule]
	if len(members) == 0 {
		return fmt.Sprintf("`%s` is a wildcard: list the members %s must enable under the profile's lint_routing.wildcards", rule, configPath)
	}
	var off []string
	for _, m := range members {
		if ok, _ := path.Match(rule, m); !ok || !enabled.Has(m) {
			off = append(off, m)
		}
	}
	if len(off) == 0 {
		return ""
	}
	return fmt.Sprintf("`%s` is relied on here but %s does not enable %s; enable them there, or fix lint_routing.wildcards (each member must match the wildcard)",
		rule, configPath, strings.Join(off, ", "))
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
	for list, rules := range map[string][]string{"not_rules": pol.NotRules, "preview_rules": pol.PreviewRules} {
		for _, r := range rules {
			if !named[r] {
				stale(list, r, "which no routing table, rule page or handbook aside names")
			}
		}
	}
	wildcards := make([]string, 0, len(pol.Wildcards))
	for w := range pol.Wildcards {
		wildcards = append(wildcards, w)
	}
	sort.Strings(wildcards)
	for _, w := range wildcards {
		if !named[w] {
			stale("wildcards", w, "which no routing table, rule page or handbook aside names")
		}
	}
	return problems
}
