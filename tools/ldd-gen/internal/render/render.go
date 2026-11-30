// Package render compiles core templates plus one language binding into the
// plugin tree: every output path with its bytes and executable bit. The tree
// is produced in memory so the same rendering can be written to disk or
// compared against the plugin directory.
package render

import (
	"bytes"
	"errors"
	"fmt"
	"io/fs"
	"path"
	"strings"
	"text/template"

	"github.com/weka/linter-driven-development/tools/ldd-gen/internal/binding"
	"github.com/weka/linter-driven-development/tools/ldd-gen/internal/invariants"
)

// README.md documents core/ itself; every other core file is a template,
// except the files under includes/, which are the language-neutral defaults
// an {{include}} falls back to when the binding has no file of that name, and
// the handbook template under handbook/, which Handbook renders to a
// path outside the plugin.
const (
	coreReadme  = "README.md"
	includesDir = "includes"
	includeFunc = "include" // the template function every core file may call
)

// droppings are names editors and operating systems leave next to sources.
// They are never templates or passthrough files, whatever a profile says.
func droppings() []string {
	return []string{".DS_Store", "._*", "*.swp", "*~", ".#*", "Thumbs.db", "desktop.ini"}
}

// isDropping reports whether a file or directory name is an editor or OS
// dropping, or a name the profile ignores.
func isDropping(name string, profileIgnores func(string) bool) bool {
	for _, pattern := range droppings() {
		if ok, _ := path.Match(pattern, name); ok {
			return true
		}
	}
	return profileIgnores(name)
}

// File is one rendered plugin file. Exec mirrors the source file's executable
// bit so hooks and gate scripts stay runnable after generation.
type File struct {
	Data []byte
	Exec bool
}

// Tree maps plugin-relative output paths to their rendered files.
type Tree map[string]File

// Render templates every core file through the binding, then adds the
// binding's passthrough files. Two mistakes are errors rather than silent
// wins: an output path claimed twice (a passthrough copy shadowing a
// template) and an override with no core file to replace.
func Render(core fs.FS, b binding.Binding) (Tree, error) {
	overrides, err := b.Overrides()
	if err != nil {
		return nil, err
	}
	inv, err := invariants.Load(core)
	if err != nil {
		return nil, err
	}
	r := renderer{core: core, binding: b, overrides: overrides, invariants: inv, tree: Tree{}, seen: map[string]bool{}}
	skip := func(name string) bool { return isDropping(name, b.Profile().IgnoredName) }
	if err := walkFiles(core, skip, r.renderCore); err != nil {
		return nil, err
	}
	if err := walkFiles(overrides, skip, r.checkOverrideHasCoreFile); err != nil {
		return nil, err
	}
	pt, err := b.Passthrough()
	if err != nil {
		return nil, err
	}
	if err := walkFiles(pt, skip, r.copyPassthrough); err != nil {
		return nil, err
	}
	return r.tree, nil
}

type renderer struct {
	core       fs.FS
	binding    binding.Binding
	overrides  fs.FS
	invariants invariants.Set
	tree       Tree
	seen       map[string]bool // core paths visited, to detect orphan overrides
}

func (r *renderer) renderCore(core fs.FS, path string) error {
	if path == coreReadme || path == invariants.File || strings.HasPrefix(path, includesDir+"/") || strings.HasPrefix(path, handbookDir+"/") {
		return nil
	}
	r.seen[path] = true
	src, exec, err := r.source(core, path)
	if err != nil {
		return err
	}
	out, err := r.execute(path, string(src))
	if err != nil {
		return err
	}
	outPath, err := r.execute(path+" (name)", path)
	if err != nil {
		return err
	}
	return r.add(string(outPath), File{Data: out, Exec: exec})
}

// source picks the override when the binding has one, else the core file,
// and reports the executable bit of whichever file it read.
func (r *renderer) source(core fs.FS, path string) ([]byte, bool, error) {
	fsys := core
	_, err := fs.Stat(r.overrides, path)
	switch {
	case err == nil:
		fsys = r.overrides
	case !errors.Is(err, fs.ErrNotExist):
		return nil, false, fmt.Errorf("override %s: %w", path, err)
	}
	data, err := fs.ReadFile(fsys, path)
	if err != nil {
		return nil, false, fmt.Errorf("core: %w", err)
	}
	exec, err := isExecutable(fsys, path)
	return data, exec, err
}

func (r *renderer) checkOverrideHasCoreFile(_ fs.FS, path string) error {
	if !r.seen[path] {
		return fmt.Errorf("override %q has no core file to replace", path)
	}
	return nil
}

// include resolves an {{include}}: the binding's file when it has one, else
// the language-neutral default under core/includes/. A binding therefore adds
// a file only where its language truly differs from the shared text. The body
// is itself a template, so an include may name scalars; it may not include
// further files.
func (r *renderer) include(name string) (string, error) {
	body, err := r.includeSource(name)
	if err != nil {
		return "", err
	}
	funcs := r.invariantFuncs()
	funcs[includeFunc] = noNestedInclude
	out, err := r.executeWith(name, body, funcs)
	if err != nil {
		return "", err
	}
	return string(out), nil
}

func noNestedInclude(name string) (string, error) {
	return "", fmt.Errorf("include %q: an include cannot include another file", name)
}

func (r *renderer) includeSource(name string) (string, error) {
	body, err := r.binding.Include(name)
	if err == nil {
		return body, nil
	}
	if !errors.Is(err, fs.ErrNotExist) {
		return "", err
	}
	data, err := fs.ReadFile(r.core, path.Join(includesDir, name))
	if errors.Is(err, fs.ErrNotExist) {
		return "", fmt.Errorf("include %q: not in the binding or under core/includes", name)
	}
	if err != nil {
		return "", fmt.Errorf("include %q: %w", name, err)
	}
	return strings.TrimSuffix(string(data), "\n"), nil
}

func (r *renderer) execute(name, text string) ([]byte, error) {
	funcs := r.invariantFuncs()
	funcs[includeFunc] = r.include
	return r.executeWith(name, text, funcs)
}

// invariantFuncs are the template functions every core file and include may
// call to render core/invariants.yaml: the rule's invariant table and
// falsifying questions for the binding's linter, and the label a config
// comment gives a linter rule.
func (r *renderer) invariantFuncs() template.FuncMap {
	linter := r.binding.Profile().LintRouting.Linter
	return template.FuncMap{
		"invariantTable":     func() (string, error) { return r.invariants.Table(linter) },
		"invariantQuestions": func() (string, error) { return r.invariants.Questions(linter) },
		"invariantLabel":     r.invariants.Label,
	}
}

func (r *renderer) executeWith(name, text string, funcs template.FuncMap) ([]byte, error) {
	tmpl, err := template.New(name).Funcs(funcs).Parse(text)
	if err != nil {
		return nil, fmt.Errorf("template %s: %w", name, err)
	}
	var buf bytes.Buffer
	if err := tmpl.Execute(&buf, r.binding.Profile().Vars); err != nil {
		return nil, fmt.Errorf("template %s: %w", name, err)
	}
	return buf.Bytes(), nil
}

func (r *renderer) copyPassthrough(fsys fs.FS, path string) error {
	data, err := fs.ReadFile(fsys, path)
	if err != nil {
		return fmt.Errorf("passthrough: %w", err)
	}
	exec, err := isExecutable(fsys, path)
	if err != nil {
		return err
	}
	return r.add(path, File{Data: data, Exec: exec})
}

// add records one output. A path that is not already clean and relative
// (a templated file name could smuggle in ".." or a leading slash) is refused,
// so nothing can ever be written outside the plugin directory.
func (r *renderer) add(outPath string, f File) error {
	if outPath != path.Clean(outPath) || path.IsAbs(outPath) || outPath == "." || strings.HasPrefix(outPath, "../") {
		return fmt.Errorf("output %q is not a clean path inside the plugin", outPath)
	}
	if _, dup := r.tree[outPath]; dup {
		return fmt.Errorf("output %q is produced by two sources", outPath)
	}
	r.tree[outPath] = f
	return nil
}

func isExecutable(fsys fs.FS, path string) (bool, error) {
	info, err := fs.Stat(fsys, path)
	if err != nil {
		return false, fmt.Errorf("stat %s: %w", path, err)
	}
	return info.Mode()&0o111 != 0, nil
}

// walkFiles calls visit for every regular file, skipping files and whole
// directories whose name skip accepts. A root that does not exist is an
// error: rendering nothing from a missing core/ would delete the plugin.
func walkFiles(fsys fs.FS, skip func(name string) bool, visit func(fs.FS, string) error) error {
	err := fs.WalkDir(fsys, ".", func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if path != "." && skip(d.Name()) {
			if d.IsDir() {
				return fs.SkipDir
			}
			return nil
		}
		if d.IsDir() {
			return nil
		}
		return visit(fsys, path)
	})
	if err != nil {
		return fmt.Errorf("walk: %w", err)
	}
	return nil
}
