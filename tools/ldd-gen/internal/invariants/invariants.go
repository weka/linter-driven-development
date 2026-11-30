// Package invariants reads core/invariants.yaml, the one source of the error
// invariants: each invariant's sentence, review question, detect line and
// the linter rules that enforce it. The renderer turns it into the rule's
// invariant table and falsifying questions and into config comments; the
// routing check holds every listed linter rule to the linter's setup config.
package invariants

import (
	"bytes"
	"errors"
	"fmt"
	"io/fs"
	"regexp"
	"slices"
	"sort"
	"strings"

	"gopkg.in/yaml.v3"
)

// File is the path of the source under core/. It is data, never a template.
const File = "invariants.yaml"

// reviewKey names the readers' checks in enforced_by; every other key is a linter.
const reviewKey = "review"

// defaultDetect is the detect key used when a linter has no entry of its own.
const defaultDetect = "default"

// Invariant is one record of the source.
type Invariant struct {
	ID         string              `yaml:"id"`
	Name       string              `yaml:"name"`
	Sentence   string              `yaml:"sentence"`
	Question   string              `yaml:"question"`
	Detect     map[string]string   `yaml:"detect"`
	Detection  string              `yaml:"detection"`
	Violation  string              `yaml:"violation"`
	EnforcedBy map[string][]string `yaml:"enforced_by"`
}

// Set is the parsed source, in file order.
type Set []Invariant

var idShape = regexp.MustCompile(`^I[0-9]+$`)

// Load reads the source from core. A core without the file has no invariants:
// the result is an empty Set, and every function that needs one fails.
func Load(core fs.FS) (Set, error) {
	data, err := fs.ReadFile(core, File)
	if errors.Is(err, fs.ErrNotExist) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("invariants: %w", err)
	}
	return Parse(data)
}

// Parse decodes the source and refuses a record with a missing field, a
// malformed or repeated id, or no detect line for the default.
func Parse(data []byte) (Set, error) {
	var doc struct {
		Invariants Set `yaml:"invariants"`
	}
	dec := yaml.NewDecoder(bytes.NewReader(data))
	dec.KnownFields(true)
	if err := dec.Decode(&doc); err != nil {
		return nil, fmt.Errorf("invariants: %w", err)
	}
	if len(doc.Invariants) == 0 {
		return nil, errors.New("invariants: the source lists no invariant")
	}
	seen := map[string]bool{}
	for _, inv := range doc.Invariants {
		if err := inv.validate(); err != nil {
			return nil, err
		}
		if seen[inv.ID] {
			return nil, fmt.Errorf("invariants: %s is listed twice", inv.ID)
		}
		seen[inv.ID] = true
	}
	return doc.Invariants, nil
}

func (inv Invariant) validate() error {
	if !idShape.MatchString(inv.ID) {
		return fmt.Errorf("invariants: id %q is not I followed by a number", inv.ID)
	}
	for field, value := range map[string]string{
		"name": inv.Name, "sentence": inv.Sentence, "question": inv.Question,
		"detection": inv.Detection, "violation": inv.Violation,
	} {
		if strings.TrimSpace(value) == "" {
			return fmt.Errorf("invariants: %s has no %s", inv.ID, field)
		}
	}
	if strings.TrimSpace(inv.Detect[defaultDetect]) == "" {
		return fmt.Errorf("invariants: %s has no default detect line", inv.ID)
	}
	if len(inv.EnforcedBy[reviewKey]) == 0 {
		return fmt.Errorf("invariants: %s names no review check under enforced_by", inv.ID)
	}
	return nil
}

// Linters returns every linter that some invariant names under enforced_by
// or detect, sorted.
func (s Set) Linters() []string {
	seen := map[string]bool{}
	for _, inv := range s {
		for key := range inv.EnforcedBy {
			seen[key] = true
		}
		for key := range inv.Detect {
			seen[key] = true
		}
	}
	delete(seen, reviewKey)
	delete(seen, defaultDetect)
	out := make([]string, 0, len(seen))
	for l := range seen {
		out = append(out, l)
	}
	sort.Strings(out)
	return out
}

// Rules returns the linter rules the source lists for one linter, in file
// order, without repeats.
func (s Set) Rules(linter string) []string {
	var out []string
	seen := map[string]bool{}
	for _, inv := range s {
		for _, rule := range inv.EnforcedBy[linter] {
			if !seen[rule] {
				seen[rule] = true
				out = append(out, rule)
			}
		}
	}
	return out
}

// Table renders the invariant table for a binding's linter. With no linter
// (a binding that carries every config), the enforcing column names each
// linter's rules.
func (s Set) Table(linter string) (string, error) {
	if len(s) == 0 {
		return "", errors.New("invariantTable: core has no " + File)
	}
	var b strings.Builder
	b.WriteString("| # | Invariant | Enforced by |\n|---|---|---|\n")
	for _, inv := range s {
		fmt.Fprintf(&b, "| %s | %s | %s |\n", inv.ID, oneLine(inv.Sentence), s.enforcement(inv, linter))
	}
	return strings.TrimSuffix(b.String(), "\n"), nil
}

func (s Set) enforcement(inv Invariant, linter string) string {
	var parts []string
	linters := []string{linter}
	if linter == "" {
		linters = s.Linters()
	}
	for _, l := range linters {
		rules := inv.EnforcedBy[l]
		if len(rules) == 0 {
			continue
		}
		label := ""
		if linter == "" {
			label = l + " "
		}
		parts = append(parts, label+codeList(rules))
	}
	parts = append(parts, "review: "+strings.Join(inv.EnforcedBy[reviewKey], "; "))
	return strings.Join(parts, "; ")
}

// Questions renders one numbered falsifying question per invariant, with the
// detect line for the binding's linter (the default when it has none).
func (s Set) Questions(linter string) (string, error) {
	if len(s) == 0 {
		return "", errors.New("invariantQuestions: core has no " + File)
	}
	blocks := make([]string, 0, len(s))
	for i, inv := range s {
		detect := inv.Detect[linter]
		if detect == "" {
			detect = inv.Detect[defaultDetect]
		}
		if !strings.HasPrefix(detect, "Detect") {
			detect = "Detect: " + detect
		}
		blocks = append(blocks, fmt.Sprintf("%d. **%s** (%s)\n   %s\n%s\n%s",
			i+1, inv.Question, inv.ID, detect,
			wrap("Detection: "+oneLine(inv.Detection)),
			wrap("Violation: "+oneLine(inv.Violation))))
	}
	return strings.Join(blocks, "\n\n"), nil
}

// Label names the invariants a linter rule enforces, for a config comment:
// "I4 (handle once, log once)". A rule the source does not list is an error,
// so a comment cannot claim an invariant the source has dropped.
func (s Set) Label(rule string) (string, error) {
	var labels []string
	for _, inv := range s {
		for key, rules := range inv.EnforcedBy {
			if key != reviewKey && slices.Contains(rules, rule) {
				labels = append(labels, fmt.Sprintf("%s (%s)", inv.ID, inv.Name))
				break
			}
		}
	}
	if len(labels) == 0 {
		return "", fmt.Errorf("invariantLabel: %s lists no invariant that %q enforces", File, rule)
	}
	return strings.Join(labels, ", "), nil
}

func codeList(rules []string) string {
	quoted := make([]string, len(rules))
	for i, r := range rules {
		quoted[i] = "`" + r + "`"
	}
	return strings.Join(quoted, ", ")
}

func oneLine(s string) string { return strings.Join(strings.Fields(s), " ") }

// wrap indents a paragraph three spaces, the body of a numbered item, and
// breaks it before column 86 the way the hand-written questions are broken.
func wrap(text string) string {
	const width, indent = 86, "   "
	var lines []string
	line := indent
	for word := range strings.FieldsSeq(text) {
		if line != indent && len(line)+1+len(word) > width {
			lines = append(lines, line)
			line = indent
		}
		if line != indent {
			line += " "
		}
		line += word
	}
	return strings.Join(append(lines, line), "\n")
}
