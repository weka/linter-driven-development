# LINT_STRIP_AWK walks each line one character at a time. A quote opens a
# string that a comment marker cannot end; single and double quotes close at
# the end of the line, a backtick string (c and d) and a triple-quoted string
# (hash) run on. A block comment may open after code and run on. In the styles c
# and d, a slash where a value starts opens a regular expression literal of
# JavaScript when a closing slash is on the same line: a comment marker or a
# quote inside it opens nothing. A slash after an operand is a division.
LINT_STRIP_AWK='
function starts_value(before) {
  sub(/[ \t]+$/, "", before)
  return before == "" || before ~ /[(,=:[!&|?{;~^%]$/ || before ~ /=>$/ ||
    before ~ /(^|[^A-Za-z0-9_$.])(return|typeof|case|in|of|do|else|void|delete|throw|yield|await)$/
}
function regex_end(line, i, n,    j, c, in_class) {
  for (j = i + 1; j <= n; j++) {
    c = substr(line, j, 1)
    if (c == "\\") j++
    else if (c == "[") in_class = 1
    else if (c == "]") in_class = 0
    else if (c == "/" && !in_class) return j
  }
  return 0
}
BEGIN { bq = sprintf("%c", 96); sq = sprintf("%c", 39); dq = "\"" }
{
  line = $0; out = ""; n = length(line); i = 1
  if (q == dq || q == sq) q = ""
  while (i <= n) {
    if (inblock) {
      if (substr(line, i, length(closer)) == closer) { inblock = 0; i += length(closer); out = out " "; continue }
      i++; continue
    }
    ch = substr(line, i, 1)
    if (q != "") {
      if (ch == "\\" && (q == dq || q == sq)) { out = out substr(line, i, 2); i += 2; continue }
      if (substr(line, i, length(q)) == q) { out = out q; i += length(q); q = ""; continue }
      if (!(blank && (q == bq || length(q) == 3))) out = out ch
      i++; continue
    }
    if (style == "hash" || style == "ini") {
      if (ch == "#") break
      if (style == "ini" && ch == ";" && out ~ /^[ \t]*$/) break
      three = substr(line, i, 3)
      if (style == "hash" && (three == dq dq dq || three == sq sq sq)) { q = three; out = out three; i += 3; continue }
    } else {
      two = substr(line, i, 2)
      if (two == "//") break
      if (two == "/*" || (style == "d" && two == "/+")) { inblock = 1; closer = (two == "/+") ? "+/" : "*/"; out = out " "; i += 2; continue }
      if (ch == "/" && starts_value(out) && (end = regex_end(line, i, n))) { out = out substr(line, i, end - i + 1); i = end + 1; continue }
      if (ch == bq) { q = bq; out = out ch; i++; continue }
    }
    if (ch == dq || ch == sq) { q = ch; out = out ch; i++; continue }
    out = out ch; i++
  }
  print out
}
'

lint_strip_comments() { # <style> <file> [blank]
  awk -v style="$1" -v blank="${3:-0}" "$LINT_STRIP_AWK" "$2"
}
