package routing

import (
	"fmt"
	"sort"
	"strings"
	"unicode"
)

// The ESLint reader tokenizes a flat config (eslint.config.*) without running
// it: strings in any quote style with their escapes, comments of both kinds,
// punctuation and bare words. It then reads the default-exported array: each
// config object's files globs and the first value of each rules entry. A
// value it does not need is skipped by balanced brackets, so a brace inside a
// string or a nested option object cannot shift the structure.

type tokenKind int

const (
	tokPunct tokenKind = iota // one of { } [ ] ( ) , :
	tokString
	tokWord // an identifier, keyword or number
)

type token struct {
	kind tokenKind
	text string // the punctuation, the unquoted string, or the word
}

func (t token) is(punct string) bool { return t.kind == tokPunct && t.text == punct }

// tokenize splits JavaScript source into tokens, dropping comments and
// whitespace. A template literal is read as one string, its ${} parts and
// all, which is enough to skip it.
func tokenize(src string) []token {
	var toks []token
	for i := 0; i < len(src); {
		t, ok, next := scanToken(src, i)
		if ok {
			toks = append(toks, t)
		}
		i = next
	}
	return toks
}

// scanToken reads what starts at i: a token, or whitespace or a comment
// (ok false). It returns the offset after it.
func scanToken(src string, i int) (token, bool, int) {
	c := src[i]
	switch {
	case unicode.IsSpace(rune(c)):
		return token{}, false, i + 1
	case strings.HasPrefix(src[i:], "//"):
		return token{}, false, skipPast(src, i, "\n")
	case strings.HasPrefix(src[i:], "/*"):
		return token{}, false, skipPast(src, i+2, "*/")
	case c == '\'' || c == '"' || c == '`':
		text, next := readString(src, i)
		return token{kind: tokString, text: text}, true, next
	case strings.IndexByte(punctuation, c) >= 0:
		return token{kind: tokPunct, text: string(c)}, true, i + 1
	}
	j := wordEnd(src, i+1)
	return token{kind: tokWord, text: src[i:j]}, true, j
}

// wordEnd returns the offset where a bare word that runs through i ends.
func wordEnd(src string, i int) int {
	for i < len(src) && !unicode.IsSpace(rune(src[i])) && strings.IndexByte(punctuation+"'\"`/", src[i]) < 0 {
		i++
	}
	return i
}

// punctuation is every character that is a token by itself.
const punctuation = "{}[](),:"

// skipPast returns the offset just after the next end at or after i, or the
// end of src.
func skipPast(src string, i int, end string) int {
	if k := strings.Index(src[i:], end); k >= 0 {
		return i + k + len(end)
	}
	return len(src)
}

// readString reads the quoted string starting at i and returns its text
// without quotes and the offset after the closing quote. A backslash escapes
// the next character.
func readString(src string, i int) (string, int) {
	quote := src[i]
	var b strings.Builder
	for j := i + 1; j < len(src); j++ {
		switch src[j] {
		case '\\':
			if j+1 < len(src) {
				j++
				b.WriteByte(src[j])
			}
		case quote:
			return b.String(), j + 1
		default:
			b.WriteByte(src[j])
		}
	}
	return b.String(), len(src)
}

// eslintSetting is one rule entry in config order: the files scope of its
// config object ("" for every file) and whether its severity is off.
type eslintSetting struct {
	rule, scope string
	off         bool
	// severity is the value's severity token when it is not one ESLint
	// spells as a literal (off, warn, error, 0, 1, 2), such as a constant.
	unread string
}

// parseESLint reads the settings and decides each rule: it is on when some
// entry turns it on and no later entry of that scope, or of every file, turns
// it off. A test-only override therefore does not switch it off for the
// production files another entry enables it for.
func parseESLint(config []byte) (Enabled, error) {
	settings := eslintSettings(tokenize(string(config)))
	for _, s := range settings {
		if s.unread != "" {
			return Enabled{}, fmt.Errorf("routing: ESLint config: rule %q has severity %s, which is not a literal; write 'off', 'warn' or 'error' (or 0, 1, 2) so the check can read it", s.rule, s.unread)
		}
	}
	e := Enabled{on: map[string]bool{}}
	for i, s := range settings {
		if !s.off && strings.ContainsAny(s.rule, "-/") && !offLater(settings[i+1:], s) {
			e.on[s.rule] = true
		}
	}
	return e, nil
}

func offLater(later []eslintSetting, s eslintSetting) bool {
	for _, l := range later {
		if l.rule == s.rule && l.off && (l.scope == s.scope || l.scope == "") {
			return true
		}
	}
	return false
}

// eslintSettings reads the array after `export default` (or, failing that,
// the first array) and returns the rule entries of its config objects.
func eslintSettings(toks []token) []eslintSetting {
	start := exportedArray(toks)
	if start < 0 {
		return nil
	}
	var out []eslintSetting
	for i := start + 1; i < len(toks) && bracketDelta(toks[i]) >= 0; i = nextElement(toks, i) {
		if toks[i].is("{") {
			out = append(out, configObject(toks, i)...)
		}
	}
	return out
}

// nextElement returns the index of the element after the one at i: past its
// value and the comma that ends it. It always moves forward, so a stray
// closing bracket in a malformed config ends the list instead of looping.
func nextElement(toks []token, i int) int {
	end := skipValue(toks, i)
	if end < len(toks) && toks[end].is(",") {
		return end + 1
	}
	if end == i {
		return len(toks) // a closing bracket where a value should be: stop
	}
	return end
}

func exportedArray(toks []token) int {
	for i := 0; i+2 < len(toks); i++ {
		if toks[i].text == "export" && toks[i+1].text == "default" && toks[i+2].is("[") {
			return i + 2
		}
	}
	for i, t := range toks {
		if t.is("[") {
			return i
		}
	}
	return -1
}

// configObject reads one config object starting at its {: its files globs,
// wherever in the object they sit, and its rules entries.
func configObject(toks []token, open int) []eslintSetting {
	var (
		scope   string
		entries []eslintSetting
	)
	forEachProperty(toks, open, func(key string, value int) {
		switch key {
		case "files":
			scope = filesScope(toks, value)
		case "rules":
			if value < len(toks) && toks[value].is("{") {
				forEachProperty(toks, value, func(rule string, v int) {
					off, unread := severity(toks, v)
					entries = append(entries, eslintSetting{rule: rule, off: off, unread: unread})
				})
			}
		}
	})
	for i := range entries {
		entries[i].scope = scope
	}
	return entries
}

// forEachProperty calls visit with each key of the object opening at open and
// the index of its value's first token. A spread or a computed key is
// skipped.
func forEachProperty(toks []token, open int, visit func(key string, value int)) {
	for i := open + 1; i < len(toks) && bracketDelta(toks[i]) >= 0; i = nextElement(toks, i) {
		if i+2 < len(toks) && toks[i+1].is(":") && toks[i].kind != tokPunct {
			visit(toks[i].text, i+2)
			i += 2
		}
	}
}

// skipValue returns the index of the , or closing bracket that ends the value
// starting at i, skipping nested brackets.
func skipValue(toks []token, i int) int {
	depth := 0
	for ; i < len(toks); i++ {
		d := bracketDelta(toks[i])
		if depth == 0 && (d < 0 || toks[i].is(",")) {
			return i
		}
		depth += d
	}
	return i
}

// bracketDelta is +1 for an opening bracket, -1 for a closing one, else 0.
func bracketDelta(t token) int {
	if t.kind != tokPunct {
		return 0
	}
	switch t.text {
	case "{", "[", "(":
		return 1
	case "}", "]", ")":
		return -1
	}
	return 0
}

// filesScope normalizes a files value: its string globs, sorted and joined,
// so the quote style and the line breaks do not matter. A list holding a glob
// that matches every file is the every-file scope "". A value that is not an
// array literal is kept as its first token's text.
func filesScope(toks []token, value int) string {
	if value >= len(toks) {
		return ""
	}
	if !toks[value].is("[") {
		return toks[value].text
	}
	var globs []string
	for i := value + 1; i < len(toks) && !toks[i].is("]"); i++ {
		if toks[i].kind != tokString {
			continue
		}
		if isUniversalGlob(toks[i].text) {
			return ""
		}
		globs = append(globs, toks[i].text)
	}
	sort.Strings(globs)
	return strings.Join(globs, "\x00")
}

// isUniversalGlob reports whether a files glob matches every file.
func isUniversalGlob(glob string) bool { return glob == "**" || glob == "**/*" }

// literalSeverity reports whether a token is a severity ESLint spells as a
// literal, a string or a number, and whether that severity is off. A bare
// word such as a constant is not one: the check does not run the config.
func literalSeverity(t token) (off, ok bool) {
	switch {
	case t.kind == tokString && (t.text == "warn" || t.text == "error"),
		t.kind == tokWord && (t.text == "1" || t.text == "2"):
		return false, true
	case t.kind == tokString && t.text == "off", t.kind == tokWord && t.text == "0":
		return true, true
	}
	return false, false
}

// severity reads a rule value's severity: the value itself, or the first
// element of an array. It returns whether the rule is off, and the token's
// text when it is not a literal severity.
func severity(toks []token, value int) (bool, string) {
	if value >= len(toks) {
		return false, ""
	}
	sev := toks[value]
	if sev.is("[") && value+1 < len(toks) {
		sev = toks[value+1]
	}
	off, ok := literalSeverity(sev)
	if !ok {
		return false, sev.text
	}
	return off, ""
}
