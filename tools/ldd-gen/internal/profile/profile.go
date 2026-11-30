// Package profile reads a language binding's profile.yaml: the scalar values
// that core templates substitute, and the output paths the generator leaves
// alone because something else owns them at run time.
package profile

import (
	"bytes"
	"errors"
	"fmt"
	"path"
	"reflect"
	"regexp"
	"strconv"
	"strings"

	"gopkg.in/yaml.v3"

	"github.com/weka/linter-driven-development/tools/ldd-gen/internal/routing"
)

// Vars holds every scalar a core template may reference as {{.Name}}. Each
// field is required; an empty one means the binding forgot to say how the
// language spells that concept, so parsing fails instead of rendering blanks.
// The last six are single words core prose uses as common nouns — the
// missing value, a unit of concurrent work, the documentation comment form,
// the source-file suffix and the visibility of a non-public symbol — so a sentence like "no {{.Nil}}-checks" reads in
// every language; a Go idiom that needs more than a word is an include instead.
type Vars struct {
	Plugin         string `yaml:"plugin"`
	Lang           string `yaml:"lang"`
	CmdPrefix      string `yaml:"cmd_prefix"`
	SrcGlob        string `yaml:"src_glob"`
	TestGlob       string `yaml:"test_glob"`
	ProjectMarker  string `yaml:"project_marker"`
	Nolint         string `yaml:"nolint"`
	CommentPrefix  string `yaml:"comment_prefix"`
	DefaultTest    string `yaml:"default_test"`
	DefaultLint    string `yaml:"default_lint"`
	DefaultLintFix string `yaml:"default_lint_fix"`
	Nil            string `yaml:"nil"`
	Task           string `yaml:"task"`
	DocForm        string `yaml:"doc_form"`
	DocComment     string `yaml:"doc_comment"`
	SrcExt         string `yaml:"src_ext"`
	Unexported     string `yaml:"unexported"`
	// The thresholds the gap linter applies where the repository's linter
	// holds none: code lines per source file, and source files per directory
	// that start the warning zone and the limit. Each is a positive integer,
	// and the warning starts below the limit.
	FileMaxLines     string `yaml:"file_max_lines"`
	PackageWarnFiles string `yaml:"package_warn_files"`
	PackageMaxFiles  string `yaml:"package_max_files"`
}

// Profile is a parsed profile.yaml. Plugin doubles as the output directory
// name, so one binding always renders into exactly one plugin directory.
// IncludeFallback, when set, names another binding directory under lang/
// whose include files stand in for this binding's own — before the core
// defaults are tried — for include names under one path prefix; the generic
// binding reads the Go case studies under examples/ this way. Only includes
// fall back, never overrides or passthrough files.
type Profile struct {
	Vars            `yaml:",inline"`
	Ignore          []string        `yaml:"ignore"`
	IncludeFallback IncludeFallback `yaml:"include_fallback"`
	// Handbook is the repository-relative path of the standalone coding-rules
	// document rendered from core/handbook/ for this binding, outside the
	// plugin directory. Empty means the binding ships no handbook.
	Handbook string `yaml:"handbook"`
	// Digest is the repository-relative path of the implementer's digest of
	// that handbook, rendered from the same rules without the examples. Empty
	// means no digest; a digest needs a handbook to point at.
	Digest string `yaml:"digest"`
	// LintRouting names the recommended setup config the binding's routing
	// tables rely on; the check fails on a rule they name that it leaves off.
	// Empty means the binding names no linter rule (the generic binding
	// routes by finding family).
	LintRouting LintRouting `yaml:"lint_routing"`
}

// LintRouting is the profile's lint_routing block. Config is the path of the
// recommended config inside the rendered plugin, Linter the tool it is for
// (golangci-lint, ruff or eslint). DefaultSet lists the rules that linter runs
// without a line in the config; LeftToRepository the rules the docs name that
// the config leaves off on purpose; NotRules the code spans that have the
// shape of a rule name but name something else (a config key, a suppression
// directive, a script's subcommand); Wildcards the members each wildcard rule
// name in the docs stands for. The profile's comments give the reason for each
// entry.
type LintRouting struct {
	Config           string   `yaml:"config"`
	Linter           string   `yaml:"linter"`
	DefaultSet       []string `yaml:"default_set"`
	LeftToRepository []string `yaml:"left_to_repository"`
	NotRules         []string `yaml:"not_rules"`
	// Wildcards maps each wildcard rule name the docs use to the members the
	// config must enable.
	Wildcards map[string][]string `yaml:"wildcards"`
	// PreviewRules lists the ruff codes the docs name that run only in
	// preview mode.
	PreviewRules []string `yaml:"preview_rules"`
}

// Set reports whether the profile declares a lint_routing block.
func (l LintRouting) Set() bool { return l.Config != "" || l.Linter != "" }

func (l LintRouting) listsRules() bool {
	return len(l.DefaultSet)+len(l.LeftToRepository)+len(l.NotRules)+len(l.Wildcards)+len(l.PreviewRules) > 0
}

func (l LintRouting) validate() error {
	if !l.Set() {
		if l.listsRules() {
			return errors.New("profile: lint_routing lists rules but names no config and linter")
		}
		return nil
	}
	clean := path.Clean(l.Config)
	if l.Config == "" || clean != l.Config || path.IsAbs(l.Config) || strings.HasPrefix(l.Config, ".") {
		return fmt.Errorf("profile: lint_routing.config %q must be a clean relative path inside the plugin", l.Config)
	}
	if !routing.Linter(l.Linter).Valid() {
		return fmt.Errorf("profile: lint_routing.linter %q must be golangci-lint, ruff or eslint", l.Linter)
	}
	return l.validateLists()
}

func (l LintRouting) validateLists() error {
	for w, members := range l.Wildcards {
		if len(members) == 0 {
			return fmt.Errorf("profile: lint_routing.wildcards %q lists no members", w)
		}
	}
	if len(l.PreviewRules) > 0 && l.Linter != string(routing.Ruff) {
		return errors.New("profile: lint_routing.preview_rules is for ruff only")
	}
	return nil
}

// HasHandbook reports whether the binding renders a coding-rules handbook.
func (p Profile) HasHandbook() bool { return p.Handbook != "" }

// HasDigest reports whether the binding renders a digest of its handbook.
func (p Profile) HasDigest() bool { return p.Digest != "" }

// validateDocuments checks the handbook and digest paths: each is a clean
// relative markdown path, and a digest sits beside a handbook it is not.
func validateDocuments(p Profile) error {
	if err := validateDocumentPath("handbook", p.Handbook); err != nil {
		return err
	}
	if err := validateDocumentPath("digest", p.Digest); err != nil {
		return err
	}
	switch {
	case p.HasDigest() && !p.HasHandbook():
		return fmt.Errorf("profile: digest %q needs a handbook to point at", p.Digest)
	case p.HasDigest() && p.Digest == p.Handbook:
		return fmt.Errorf("profile: digest and handbook name the same file %q", p.Digest)
	}
	return nil
}

// validateDocumentPath accepts a clean relative markdown path under the
// repository root: no leading slash, no "..", not hidden, not the root itself.
// The generator overwrites this file, so a value that could reach outside the
// checkout must not load.
func validateDocumentPath(key, rel string) error {
	if rel == "" {
		return nil
	}
	clean := path.Clean(rel)
	switch {
	case clean != rel, path.IsAbs(rel), clean == ".", strings.HasPrefix(rel, "../"), strings.HasPrefix(rel, "."),
		strings.ContainsAny(rel, `\:`): // a backslash or a volume is a separator on Windows that path.Clean cannot see
		return fmt.Errorf("profile: %s %q must be a clean relative path inside the repository", key, rel)
	case !strings.HasSuffix(rel, ".md"):
		return fmt.Errorf("profile: %s %q must be a markdown file", key, rel)
	}
	return nil
}

// IncludeFallback is the profile's include_fallback block: From is the
// binding directory to read from, Under the include-name prefix (a directory
// with its trailing slash) the fallback is limited to.
type IncludeFallback struct {
	From  string `yaml:"from"`
	Under string `yaml:"under"`
}

// Set reports whether the profile declares a fallback at all.
func (f IncludeFallback) Set() bool { return f.From != "" || f.Under != "" }

func (f IncludeFallback) validate() error {
	if !f.Set() {
		return nil
	}
	if !isPlainName(f.From) {
		return fmt.Errorf("profile: include_fallback.from %q must be a plain directory name under lang/", f.From)
	}
	if f.Under == "" || !strings.HasSuffix(f.Under, "/") || path.Clean(f.Under) != strings.TrimSuffix(f.Under, "/") || strings.HasPrefix(f.Under, "/") || strings.HasPrefix(f.Under, ".") {
		return fmt.Errorf("profile: include_fallback.under %q must be a clean relative directory prefix ending in /", f.Under)
	}
	return nil
}

// Parse decodes profile.yaml strictly: unknown keys, empty scalars, a plugin
// name that is not a plain directory name, and malformed ignore patterns are
// errors. The generator deletes files under the plugin directory that it
// does not own, so a profile that could point it at the wrong place, or
// switch its ignore list off, must not load.
func Parse(data []byte) (Profile, error) {
	var p Profile
	dec := yaml.NewDecoder(bytes.NewReader(data))
	dec.KnownFields(true)
	if err := dec.Decode(&p); err != nil {
		return Profile{}, fmt.Errorf("profile: %w", err)
	}
	if err := p.validate(); err != nil {
		return Profile{}, err
	}
	return p, nil
}

func (p Profile) validate() error {
	if err := p.Vars.validate(); err != nil {
		return err
	}
	if !isPlainName(p.Plugin) {
		return fmt.Errorf("profile: plugin %q must be a plain directory name", p.Plugin)
	}
	if !isSlug(p.CmdPrefix) {
		return fmt.Errorf("profile: cmd_prefix %q must be lower-case letters, digits and dashes", p.CmdPrefix)
	}
	if err := p.IncludeFallback.validate(); err != nil {
		return err
	}
	if err := validateDocuments(p); err != nil {
		return err
	}
	if err := p.LintRouting.validate(); err != nil {
		return err
	}
	for _, pattern := range p.Ignore {
		if _, err := path.Match(pattern, ""); err != nil {
			return fmt.Errorf("profile: ignore pattern %q: %w", pattern, err)
		}
	}
	return nil
}

// isPlainName accepts one directory name: no separators, not "." or "..",
// and not hidden. The generator deletes inside this directory, so a value
// like "/" or "../x" must never reach it.
func isPlainName(name string) bool {
	return name != "" && !strings.ContainsAny(name, `/\`) && name != "." && name != ".." && !strings.HasPrefix(name, ".")
}

// isSlug accepts the shape Claude Code expects in a slash-command name. The
// command prefix becomes part of output file names, so it must not carry
// path separators or anything a command loader would not match.
func isSlug(name string) bool {
	return slugPattern.MatchString(name)
}

var slugPattern = regexp.MustCompile(`^[a-z0-9][a-z0-9-]*$`)

func (v Vars) validate() error {
	rv := reflect.ValueOf(v)
	rt := rv.Type()
	var missing []string
	for i := range rt.NumField() {
		if rv.Field(i).String() == "" {
			missing = append(missing, rt.Field(i).Tag.Get("yaml"))
		}
	}
	if len(missing) > 0 {
		return errors.New("profile: missing " + strings.Join(missing, ", "))
	}
	return v.validateThresholds()
}

// validateThresholds accepts positive integers only, with the package
// warning below the package limit: the scripts compare them as numbers, and
// a warning zone that starts at or above the limit is empty.
func (v Vars) validateThresholds() error {
	values := map[string]string{
		"file_max_lines":     v.FileMaxLines,
		"package_warn_files": v.PackageWarnFiles,
		"package_max_files":  v.PackageMaxFiles,
	}
	numbers := make(map[string]int, len(values))
	for _, key := range []string{"file_max_lines", "package_warn_files", "package_max_files"} {
		n, err := strconv.Atoi(values[key])
		if err != nil || n <= 0 {
			return fmt.Errorf("profile: %s %q must be a positive integer", key, values[key])
		}
		numbers[key] = n
	}
	if numbers["package_warn_files"] >= numbers["package_max_files"] {
		return fmt.Errorf("profile: package_warn_files %d must be below package_max_files %d", numbers["package_warn_files"], numbers["package_max_files"])
	}
	return nil
}

// Ignored reports whether an output path that the generator did not produce
// is tolerated. A pattern with a slash matches the path itself or any of its
// parent directories, so "evals/*" covers everything below evals/cases/. A
// pattern without a slash matches a single name anywhere, so ".DS_Store"
// covers that file in every directory.
func (p Profile) Ignored(rel string) bool {
	for _, pattern := range p.Ignore {
		if matches(pattern, rel) {
			return true
		}
	}
	return false
}

// IgnoredName reports whether a bare file name matches one of the patterns
// without a slash. Those patterns name OS and editor droppings such as
// .DS_Store, so the generator skips them as sources too; path patterns like
// "evals/*" apply to the plugin directory only.
func (p Profile) IgnoredName(name string) bool {
	for _, pattern := range p.Ignore {
		if strings.Contains(pattern, "/") {
			continue
		}
		if ok, _ := path.Match(pattern, name); ok {
			return true
		}
	}
	return false
}

func matches(pattern, rel string) bool {
	byName := !strings.Contains(pattern, "/")
	for prefix := rel; prefix != "." && prefix != "/"; prefix = path.Dir(prefix) {
		candidate := prefix
		if byName {
			candidate = path.Base(prefix)
		}
		// Parse validated every pattern, so Match cannot fail here.
		if ok, _ := path.Match(pattern, candidate); ok {
			return true
		}
	}
	return false
}
