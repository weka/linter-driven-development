# ==================== linter table ====================
# What the gap linter needs to know per language id: how a comment is written,
# which source files a directory count leaves out, and whether the
# repository's own linter holds the file-length limit. The same table is
# rendered into every plugin, so two plugins measure one file the same way.
# residue-exempt: the table names every language's linter and config file on
# purpose, the same in every rendering.
#
#   lint_comment_style <id>         c (// and /* */), d (also /+ +/) or hash (#)
#   lint_strip_comments <style> <file> [blank]  the file with every comment
#                                   removed and string literals kept, one output
#                                   line per input line: a comment-only line
#                                   prints empty. With blank 1, the text inside a
#                                   string that can span lines (a backtick
#                                   string, a triple-quoted string) is dropped.
#                                   Styles: c, d, hash (# and triple-quoted
#                                   strings), ini (# and a leading ;)
#   lint_package_skip_re <id>       ERE over a relative path: source files a
#                                   directory count leaves out (an index module,
#                                   a package marker, generated stubs); "" for none
#   lint_error_text_re <id>         ERE over a code line with comments removed:
#                                   a branch on an error's message text (R13);
#                                   "" for a language whose linter config holds
#                                   it, or that has no pattern
#   lint_error_exposure_mode <id>   how error-exposure reads the language: re
#                                   (lint_error_exposure_re over each code
#                                   line), ast (lint_error_exposure_ast, which
#                                   needs python3), or "" for no check
#   lint_error_exposure_re <id>     ERE over a code line with comments removed:
#                                   an error's default text written into a
#                                   response, a status or a rendered view (R13
#                                   I1); lint_error_exposure_skip_re <id> the
#                                   lines that are log calls, never a finding
#   lint_error_exposure_ast         reads "path" lines on stdin and prints
#                                   "path TAB line TAB excerpt" for each error
#                                   text that flows into a response, an HTTP
#                                   exception or a template (Python, by AST)
#   lint_imports <id> <file>        the import specifiers of a source file, one
#                                   per line, in file order: a Go import path,
#                                   a Python module ("." first when relative;
#                                   "+a.b" for a name b of "from a import b",
#                                   which may be a submodule),
#                                   a JavaScript or TypeScript module specifier;
#                                   nothing for a language with no reader
#   lint_import_origin <id> <spec>  local, std, third-party or unknown: where an
#                                   import comes from, as boundaries reports it;
#                                   reads LINT_LOCAL_NAMES, the local module
#                                   roots lint_local_names <id> lists, and for
#                                   Python LINT_PY_STD, which
#                                   lint_py_std_load fills once
#   lint_py_submodule <spec> <origin>  exit 0 when a "+a.b" line of
#                                   lint_imports can name a module
#   lint_file_length_rule <id>      "<rule> in <config file>" when a linter config
#                                   at the repository root names a file-length
#                                   rule outside a comment, else
#                                   nothing. A named rule belongs to the linter:
#                                   its limit, its counting and whether it is on
#                                   are the repository's decision.
#   lint_file_length_setting <id> <rule>  the limit and the counting of the rule
#                                   that lint_file_length_rule named, read from
#                                   its config file as text: "<max> <skip
#                                   comments> <skip blanks>", each skip 1 or 0;
#                                   max is "-" when the config sets no whole
#                                   number above 0 that the reader finds
#   lint_setup_files                one line per recommended config under the
#                                   plugin's setup/: file TAB the tool that checks it
#   lint_setup_check <file> <setup dir> <work dir>  run that tool's own check of
#                                   the file; exit 0 when the tool accepts it
#   lint_file_length_proposal <id>  what would hold the limit in the
#                                   repository's linter: the rule, named after
#                                   the plugin's recommended config under setup/
#                                   that sets it, or the .ldd-lint.yaml entry when
#                                   the language's linter has no such rule
#   lint_doctor_linter <id>         the linter the doctor compares for the
#                                   language; "" when the plugin recommends none
#   lint_doctor_extensions <id>     the file extensions of a language with a
#                                   linter, without the dot, space-separated:
#                                   the ones lang_of_path gives that id
#   lint_config_names <linter>      the names of the config files that give
#                                   the linter its settings for the files of
#                                   their directory and below, space-separated;
#                                   "" when the linter reads one config for the
#                                   whole project (ESLint 9 resolves one config
#                                   from the working directory)
#   lint_config_file <linter> <path>  exit 0 when the file, of one of those
#                                   names, is a config of the linter: a
#                                   pyproject.toml only with a [tool.ruff section
#   lint_reports_settings <linter>  exit 0 when the linter reports the setting
#                                   of each rule, so the doctor compares values;
#                                   exit 1 when it reports only which rules run
#   lint_doctor <id> <setup dir> <file>  compare the repository's linter with
#                                   the plugin's recommended config for the
#                                   language. <file> is a source file of the
#                                   language, for a linter that resolves its
#                                   settings per file. Prints tab-separated
#                                   records, never an empty field:
#                                     note TAB <text>
#                                     config TAB <linter> TAB <path>
#                                     row TAB <linter> TAB <rule> TAB <state> TAB <recommended> TAB <current> TAB <source>
#                                   A config record names the repository's own
#                                   config file the linter read; there is none
#                                   when the linter read no file. The caller
#                                   writes its path relative to the working
#                                   directory (root_relative of ldd-lint.sh).
#                                   The rules: the ones the recommended config
#                                   enables, as the linter resolves it, beyond
#                                   the linter's default set, and the default
#                                   rules it names that the repository does not
#                                   run. state: runs · missing · limit looser
#                                   or limit stricter (the repository's setting
#                                   lets more code pass, or less, than the
#                                   recommended one) · options differ (the two
#                                   settings differ in a way that is not one
#                                   limit) · named (the rule is
#                                   named outside comments in the repository's
#                                   config; the linter was not asked) · cannot
#                                   verify: <why>. recommended and current: the
#                                   setting as the linter reports it, or "see
#                                   <file>: <key>" when the linter cannot report
#                                   it and a reader must look there, or "-".
#                                   source: linter (the linter said whether the
#                                   rule runs) or presence check (the rule was
#                                   found by name). An output the doctor cannot
#                                   read is "cannot verify", never an empty list.
#                                   A "cannot verify" row of rule "-" says that
#                                   the doctor cannot check the linter at all;
#                                   a row of a named rule says that it cannot
#                                   check that rule only
#   lint_cannot_local <state>       exit 0 when a "cannot verify" state names a
#                                   cause on this machine only: the linter is
#                                   not installed, or not on PATH

lint_comment_style() {
  case "$1" in
    python|ruby|shell) printf 'hash' ;;
    d)                 printf 'd' ;;
    *)                 printf 'c' ;;
  esac
}

lint_package_skip_re() {
  case "$1" in
    go)                    printf '%s' '(_gen|\.pb)\.go$' ;;
    python)                printf '%s' '(^|/)(__init__|conftest)\.py$|_pb2(_grpc)?\.py$' ;;
    typescript|javascript) printf '%s' '(^|/)index\.[cm]?[jt]sx?$|\.stories\.[cm]?[jt]sx?$' ;;
  esac
  return 0
}

# Go: a substring, prefix or equality test on err.Error(). Python: a test on
# str(e), repr(e) or e.args[0] of a name that holds an exception. A call's
# arguments may hold calls one level deep; the error text must be an argument
# of that call, not of a call after it. TypeScript leaves it to the
# no-restricted-syntax selectors of the recommended config.
lint_error_text_re() {
  local exc='(e|err|exc|error|ex|exception)'
  case "$1" in
    go)
      printf '%s' 'strings\.(Contains|HasPrefix|HasSuffix|EqualFold|Index)[A-Za-z]*\(([^()]|\([^()]*\))*\.Error\(\)|\.Error\(\)[[:space:]]*[!=]=|[!=]=[[:space:]]*[A-Za-z_][A-Za-z0-9_.]*\.Error\(\)' ;;
    python)
      printf '%s' "in[[:space:]]+(str|repr)\\($exc\\)|(str|repr)\\($exc\\)\\.(startswith|endswith|find|index|count)\\(|(str|repr)\\($exc\\)[[:space:]]*[!=]=|[!=]=[[:space:]]*(str|repr)\\($exc\\)|(^|[^A-Za-z0-9_])$exc\\.args\\[0\\][[:space:]]*[!=]=|[!=]=[[:space:]]*$exc\\.args\\[0\\]|re\\.(search|match|fullmatch)\\(([^()]|\\([^()]*\\))*(str|repr)\\($exc\\)" ;;
  esac
  return 0
}

# ---------- error exposure (R13 I1) ----------
# A tripwire: an error's default text written where a client reads it. A log
# line is not a trust boundary, so a line that is a log call never fires. The
# review's question on I1 judges what a pattern cannot see.
lint_error_exposure_mode() {
  case "$1" in
    go|typescript|javascript) printf 're' ;;
    python)                   printf 'ast' ;;
  esac
  return 0
}

# Go: http.Error, a gRPC status, a JSON or text body of gin, echo or fiber, a
# map or struct field named for an error, and a raw write to the response
# writer, each built from err.Error() (or, for a format call, from an err
# argument). TypeScript and JavaScript: an error's message or stack in a JSX
# expression, in res.send/json/end/write (Express, Fastify's reply), in
# Response.json or new Response, or in a Koa body; and an error's message as
# the value of a conditional or a fallback (err instanceof Error ? err.message
# : '...'), which a view keeps in state and then shows.
lint_error_exposure_re() {
  local ev='(e|err|error|ex|exc|exception|reason)'
  case "$1" in
    go)
      printf '%s' 'http\.Error\([^,]+,[^;]*\.Error\(\)|status\.(Error|New)\(codes\.[A-Za-z]+,[^;]*\.Error\(\)|status\.(Errorf|Newf)\(codes\.[A-Za-z]+,[^;]*,[[:space:]]*(err|e)[),]|\.(JSON|IndentedJSON|PureJSON|String|XML|AbortWithStatusJSON|AbortWithError|SendString)\([^;]*\.Error\(\)|"(error|err|message|msg|detail|details|reason)"[[:space:]]*:[[:space:]]*[A-Za-z_][A-Za-z0-9_.]*\.Error\(\)|(Error|Err|Message|Msg|Detail|Details|Reason)[[:space:]]*:[[:space:]]*[A-Za-z_][A-Za-z0-9_.]*\.Error\(\)|\.Write\(\[\]byte\([^;]*\.Error\(\)|(io\.WriteString|fmt\.Fprint[a-z]*)\((w|rw|resp|writer|c\.Writer|c\.Response\(\))[,)][^;]*(\.Error\(\)|,[[:space:]]*(err|e)[),])' ;;
    typescript|javascript)
      printf '%s' "(^|[^\$])\\{[[:space:]]*$ev\\??\\.(message|stack)[[:space:]]*\\}|(res|reply|response)\\.(status\\([^)]*\\)\\.|code\\([^)]*\\)\\.)?(send|json|end|write)\\((.*[^A-Za-z0-9_\$])?$ev\\??\\.(message|stack)([^A-Za-z0-9_\$]|\$)|(Response|NextResponse)\\.json\\((.*[^A-Za-z0-9_\$])?$ev\\??\\.(message|stack)([^A-Za-z0-9_\$]|\$)|new[[:space:]]+Response\\((.*[^A-Za-z0-9_\$])?$ev\\??\\.(message|stack)([^A-Za-z0-9_\$]|\$)|ctx\\.body[[:space:]]*=(.*[^A-Za-z0-9_\$])?$ev\\??\\.(message|stack)([^A-Za-z0-9_\$]|\$)|(\\?\\??|\\|\\|)[[:space:]]*$ev\\??\\.message([^A-Za-z0-9_\$]|\$)" ;;
  esac
  return 0
}

lint_error_exposure_skip_re() {
  case "$1" in
    # a logger receiver: a logger package or variable, or a field named for
    # one (s.logger.Error, h.log.Info); never a method name alone, which
    # would also match fmt.Errorf("...") wrapping an error into a response
    go)                    printf '%s' '(^|[^A-Za-z0-9_.])(log|slog|logger|logrus|zap|zerolog|klog|glog|l|lg|sugar)\.[A-Za-z]+\(|\.(log|logger|Log|Logger|lg|sugar)(\(\))?\.[A-Za-z]+\(|Fields\{' ;;
    # a logger call, or a throw, which wraps the text into a new error
    typescript|javascript) printf '%s' '(^|[^A-Za-z0-9_$])(console|logger|log|pino|winston)\.[A-Za-z]+\(|(^|[^A-Za-z0-9_$])throw[[:space:]]' ;;
  esac
  return 0
}

# LINT_EXPOSURE_PY: names bound by "except ... as <name>" in a function are
# its caught errors. A caught error's text is str() or repr() of it, an
# f-string or a format that holds it, its args or message, and anywhere the
# text of traceback.format_exc() or format_exception(). A finding is such
# text inside a sink: an HTTP exception or response (FastAPI, Starlette,
# Flask, Django, aiohttp), a template render, abort(), any call that takes a
# status, status_code or http_status keyword or a named status as an argument
# (HTTPStatus.NOT_FOUND, status.HTTP_404_NOT_FOUND: a house response helper or
# exception; a call to a log method such as error or info is not one, so a
# structured log line with a status field never fires), or a dict returned by a
# route handler (a function under a decorator named for an HTTP method or a
# route). A logging call is never a sink.
LINT_EXPOSURE_PY='
import ast, sys
SINKS = {"HTTPException", "JSONResponse", "PlainTextResponse", "HTMLResponse", "Response",
         "ORJSONResponse", "UJSONResponse", "abort", "jsonify", "make_response",
         "render_template", "render_template_string", "TemplateResponse", "render",
         "HttpResponse", "JsonResponse", "HttpResponseBadRequest", "HttpResponseServerError",
         "HttpResponseNotFound", "HttpResponseForbidden", "json_response",
         "HTTPBadRequest", "HTTPInternalServerError", "HTTPNotFound", "HTTPConflict",
         "WebSocketException", "HTTPError"}
ROUTE = {"get", "post", "put", "patch", "delete", "head", "options", "route", "api_route", "websocket"}
STATUS = {"status", "status_code", "http_status"}
LOG = {"debug", "info", "warning", "warn", "error", "exception", "critical", "fatal", "log", "msg"}
TB = {"format_exc", "format_exception", "format_exception_only", "format_tb"}
def name_of(f):
    if isinstance(f, ast.Name): return f.id
    if isinstance(f, ast.Attribute): return f.attr
    return ""
def tainted(node, caught):
    for n in ast.walk(node):
        if isinstance(n, ast.Call):
            fn = name_of(n.func)
            if fn in ("str", "repr", "format") and any(isinstance(a, ast.Name) and a.id in caught for a in n.args):
                return True
            if fn in TB: return True
        if isinstance(n, ast.FormattedValue) and isinstance(n.value, ast.Name) and n.value.id in caught:
            return True
        if isinstance(n, ast.BinOp) and isinstance(n.op, ast.Mod) and isinstance(n.left, ast.Constant) \
           and isinstance(n.left.value, str) and any(isinstance(x, ast.Name) and x.id in caught for x in ast.walk(n.right)):
            return True
        if isinstance(n, ast.Attribute) and n.attr in ("args", "message", "msg", "detail") \
           and isinstance(n.value, ast.Name) and n.value.id in caught:
            return True
    return False
def named_status(a):
    if not isinstance(a, ast.Attribute): return False
    base = name_of(a.value)
    return base == "HTTPStatus" or (base == "status" and a.attr.startswith("HTTP_"))
def route(fn):
    for d in fn.decorator_list:
        f = d.func if isinstance(d, ast.Call) else d
        if isinstance(f, ast.Attribute) and f.attr in ROUTE: return True
    return False
def scan(path, out):
    try:
        src = open(path, encoding="utf-8", errors="replace").read()
        tree = ast.parse(src, path)
    except (SyntaxError, ValueError, OSError):
        return
    lines = src.splitlines()
    seen = set()
    def hit(node):
        ln = node.lineno
        if ln in seen: return
        seen.add(ln)
        text = lines[ln - 1].strip()[:120] if ln <= len(lines) else ""
        out.append((path, ln, text))
    for fn in ast.walk(tree):
        if not isinstance(fn, (ast.FunctionDef, ast.AsyncFunctionDef)): continue
        caught = {h.name for h in ast.walk(fn) if isinstance(h, ast.ExceptHandler) and h.name}
        is_route = route(fn)
        for n in ast.walk(fn):
            if isinstance(n, ast.Call) and (name_of(n.func) in SINKS or (name_of(n.func) not in LOG and (any(k.arg in STATUS for k in n.keywords) or any(named_status(a) for a in n.args)))):
                if any(tainted(a, caught) for a in list(n.args) + [k.value for k in n.keywords]):
                    hit(n)
            elif is_route and isinstance(n, ast.Return) and isinstance(n.value, ast.Dict):
                if any(v is not None and tainted(v, caught) for v in n.value.values):
                    hit(n)
out = []
for p in sys.stdin.read().splitlines():
    if p: scan(p, out)
for path, ln, text in sorted(out):
    print(path + "\t" + str(ln) + "\t" + text)
'

lint_error_exposure_ast() {
  python3 -I -c "$LINT_EXPOSURE_PY"
}

# ---------- boundaries ----------
# lint_imports reads the file with comments removed, so an import named in a
# comment is not an import. Go reads only up to the first declaration, where
# its imports end. Python and TypeScript drop the text of long strings
# (triple-quoted, backtick), so an import named in a docstring is not one; a
# TypeScript static import must start its statement, so "import ... from"
# inside a quoted string is not one either, and a require() or import() call
# may put its module on the next line. Go: the path of each import line or import block
# item. Python: the module of "import a.b" (each name of a list) and of
# "from a.b import c"; a relative module keeps its dots. JavaScript and
# TypeScript: the specifier of import ... from, a bare import, export ...
# from, require() and import().
lint_imports() { # <id> <file>
  case "$1" in
    go)
      # Go puts every import before the first declaration, so the reader
      # stops there: a raw string below it that holds an import line is never
      # read. A path may be quoted with double quotes or backticks.
      lint_strip_comments c "$2" | awk -v bq='`' '
        !block && /^(func|var|const|type)([[:space:](]|$)/ { exit }
        /^[[:space:]]*import[[:space:]]*\(/ { block = 1; next }
        block && /^[[:space:]]*\)/ { block = 0; next }
        block || /^[[:space:]]*import[[:space:]]/ {
          if (match($0, /"[^"]+"/)) print substr($0, RSTART + 1, RLENGTH - 2)
          else if (match($0, bq "[^" bq "]+" bq)) print substr($0, RSTART + 1, RLENGTH - 2)
        }' ;;
    python)
      # "from a import b" may import the submodule a.b: each name b of an
      # absolute module also gives the line "+a.b", which boundaries keeps
      # only when a.b can be a module. A parenthesised list may span lines.
      lint_strip_comments hash "$2" 1 | awk '
        function names(m, r,   n, i, p, parts) {
          sub(/\).*$/, "", r); sub(/;.*$/, "", r)
          n = split(r, parts, ",")
          for (i = 1; i <= n; i++) {
            p = parts[i]; sub(/^[[:space:]]+/, "", p); sub(/[[:space:]].*$/, "", p)
            if (p ~ /^[A-Za-z_][A-Za-z0-9_]*$/) print "+" m "." p
          }
        }
        inlist { names(mod, $0); if ($0 ~ /\)/) inlist = 0; next }
        /^[[:space:]]*from[[:space:]]+[.A-Za-z_]/ {
          s = $0; sub(/^[[:space:]]*from[[:space:]]+/, "", s); m = s; sub(/[[:space:]].*$/, "", m); print m
          if (m ~ /^\./ || !sub(/^[^[:space:]]+[[:space:]]+import[[:space:]]*/, "", s)) next
          if (s ~ /^\(/) { sub(/^\(/, "", s); if (s !~ /\)/) { mod = m; inlist = 1 } }
          names(m, s); next
        }
        /^[[:space:]]*import[[:space:]]+[A-Za-z_]/ {
          s = $0; sub(/^[[:space:]]*import[[:space:]]+/, "", s); sub(/[;(].*$/, "", s)
          n = split(s, parts, ",")
          for (i = 1; i <= n; i++) { p = parts[i]; sub(/^[[:space:]]+/, "", p); sub(/[[:space:]].*$/, "", p); if (p != "") print p }
        }' ;;
    typescript|javascript)
      # a static import starts its statement (import ... from, a bare import,
      # export ... from, or the "} from" line of a multi-line import); a
      # require() or import() call may sit anywhere in an expression
      lint_strip_comments c "$2" 1 | awk -v q="'" '
        function spec(s) { sub("^[^\"" q "]*[\"" q "]", "", s); sub("[\"" q "].*$", "", s); return s }
        /^[[:space:]]*(import|export)[[:space:]]/ || /^[[:space:]]*}[[:space:]]*from[[:space:]]*["\047]/ {
          s = $0
          if (match(s, /(^|[^A-Za-z0-9_$.])from[[:space:]]*["\047][^"\047]+["\047]/)) { print spec(substr(s, RSTART, RLENGTH)); s = substr(s, RSTART + RLENGTH) }
          else if (match(s, /^[[:space:]]*import[[:space:]]*["\047][^"\047]+["\047]/)) { print spec(substr(s, RSTART, RLENGTH)); s = substr(s, RSTART + RLENGTH) }
        }
        # a call whose module is on the next line: join the two lines
        carry != "" { $0 = carry " " $0; carry = "" }
        /(^|[^A-Za-z0-9_$.])(require|import)[[:space:]]*\([[:space:]]*$/ { carry = $0; next }
        { s = $0
          while (match(s, /(^|[^A-Za-z0-9_$.])(require|import)[[:space:]]*\([[:space:]]*["\047][^"\047]+["\047]/)) {
            print spec(substr(s, RSTART, RLENGTH)); s = substr(s, RSTART + RLENGTH)
          } }' ;;
  esac
  return 0
}

# lint_local_names <id> — the names that mark an import as local, one per
# line. Go: the module path of each go.mod of the repository. Python: each
# name directly under an import root (the repository root, src/, a directory
# with a pyproject.toml, setup.py or setup.cfg). JavaScript and TypeScript: the path aliases of a
# tsconfig or jsconfig at the root, exact or wildcard ("@/x", "~/x" and "#x"
# are always local).
lint_local_names() { # <id>
  case "$1" in
    go)
      list_repo | grep -E '(^|/)go\.mod$' | while IFS= read -r m; do
        awk '$1 == "module" { print $2; exit }' "./$m"
      done ;;
    python)
      awk -F'\t' '$1 == "python" { print $2 }' "$INVENTORY" "$SCOPE" | LC_ALL=C sort -u > "$LINT_TMP/py-files"
      # the import roots: the repository root, src/, and each directory that
      # holds a pyproject.toml, setup.py or setup.cfg; a name directly under a
      # root is local
      { printf '.\nsrc\n'
        list_repo | grep -E '(^|/)(pyproject\.toml|setup\.py|setup\.cfg)$' | while IFS= read -r m; do dir_of "$m"; done
      } | LC_ALL=C sort -u > "$LINT_TMP/py-roots"
      # a nested package's name is not a root name: shop/http/ must not make
      # "import http.client" local
      awk 'NR == FNR { root[$0] = 1; next }
        { n = split($0, c, "/"); d = "."
          for (i = 1; i <= n; i++) {
            name = c[i]; if (i == n) sub(/\.py$/, "", name)
            if (d in root) print name
            d = (d == ".") ? c[i] : d "/" c[i]
          } }' "$LINT_TMP/py-roots" "$LINT_TMP/py-files" ;;
    typescript|javascript)
      for f in tsconfig.json jsconfig.json tsconfig.base.json; do
        [[ -f "$f" ]] || continue
        # each key of "paths", exact ("@client") or wildcard ("@w/*", read as "@w")
        tr -d '\n' < "$f" | awk '{
          s = $0; p = index(s, "\"paths\""); if (!p) exit
          s = substr(s, p + 7); s = substr(s, index(s, "{") + 1); d = 1; out = ""
          for (i = 1; i <= length(s) && d > 0; i++) { c = substr(s, i, 1); if (c == "{") d++; if (c == "}") d--; if (d == 1) out = out c }
          while (match(out, /"[^"]+"[[:space:]]*:/)) {
            k = substr(out, RSTART + 1, RLENGTH - 1); sub(/"[[:space:]]*:$/, "", k); sub(/\/?\*$/, "", k)
            if (k != "") print k
            out = substr(out, RSTART + RLENGTH)
          } }'
      done ;;
  esac | awk 'NF && !seen[$0]++'
}

# The modules of the Python standard library, from the python3 on PATH; the
# list stays empty without one, and every non-local module is then unknown.
LINT_PY_STD=""
LINT_PY_STD_SUB=""
LINT_PY_STD_READ=0
LINT_NODE_STD=" assert async_hooks buffer child_process cluster console constants crypto dgram diagnostics_channel dns domain events fs http http2 https inspector module net os path perf_hooks process punycode querystring readline repl stream string_decoder sys timers tls trace_events tty url util v8 vm wasi worker_threads zlib "

# lint_py_std_load — fill LINT_PY_STD once. Call it directly, never in a
# command substitution: a subshell would drop the list, and each import would
# start python3 again.
lint_py_std_load() {
  (( LINT_PY_STD_READ )) && return 0
  LINT_PY_STD_READ=1
  local out
  # line 1: the top-level modules; line 2: the submodules of each standard
  # package, found on disk with no import
  out=$(python3 -I -c '
import sys, os, pkgutil, importlib.util, sysconfig
# Python 3.9 and older have no stdlib_module_names: list the stdlib directory
# and lib-dynload, which holds the native modules (_ssl, _sqlite3)
lib = sysconfig.get_paths()["stdlib"]
top = sorted(getattr(sys, "stdlib_module_names", None) or (
    set(sys.builtin_module_names)
    | {m.name for m in pkgutil.iter_modules([lib, os.path.join(lib, "lib-dynload")])}))
sub = []
# walk(paths, prefix) — every module below a package, nested ones included,
# read from its directories with no import
def walk(paths, prefix):
    for m in pkgutil.iter_modules(paths):
        sub.append(prefix + m.name)
        if m.ispkg and hasattr(m.module_finder, "path"):
            walk([os.path.join(m.module_finder.path, m.name)], prefix + m.name + ".")
for n in top:
    try:
        spec = importlib.util.find_spec(n)
    except Exception:
        continue
    if spec and spec.submodule_search_locations:
        walk(spec.submodule_search_locations, n + ".")
print(" ".join(top))
print(" ".join(sub))' 2>/dev/null || true)
  LINT_PY_STD=$(sed -n 1p <<< "$out"); LINT_PY_STD_SUB=$(sed -n 2p <<< "$out")
  [[ -n "$LINT_PY_STD" ]] && LINT_PY_STD=" $LINT_PY_STD "
  [[ -n "$LINT_PY_STD_SUB" ]] && LINT_PY_STD_SUB=" $LINT_PY_STD_SUB "
  return 0
}

# lint_py_submodule <spec> <origin> — exit 0 when the "+a.b" line of
# lint_imports names a standard submodule that exists. A third-party or local
# name is not kept: without the package on disk the reader cannot tell a
# submodule from a function, and the module of the line already names it.
lint_py_submodule() {
  [[ "$2" == std && "$LINT_PY_STD_SUB" == *" $1 "* ]]
}

lint_import_origin() { # <id> <spec>
  local id="$1" s="$2" top l
  case "$id" in
    go)
      while IFS= read -r l; do
        [[ -n "$l" ]] || continue
        [[ "$s" == "$l" || "$s" == "$l/"* ]] && { printf 'local'; return 0; }
      done <<< "$LINT_LOCAL_NAMES"
      top=${s%%/*}
      if [[ "$top" == *.* ]]; then printf 'third-party'; else printf 'std'; fi ;;
    python)
      [[ "$s" == .* ]] && { printf 'local'; return 0; }
      top=${s%%.*}
      printf '%s\n' "$LINT_LOCAL_NAMES" | grep -qxF -- "$top" && { printf 'local'; return 0; }
      if [[ -z "$LINT_PY_STD" ]]; then printf 'unknown'
      elif [[ "$LINT_PY_STD" == *" $top "* ]]; then printf 'std'
      else printf 'third-party'; fi ;;
    typescript|javascript)
      case "$s" in
        .*|/*|@/*|~/*|\#*) printf 'local'; return 0 ;;
        node:*) printf 'std'; return 0 ;;
      esac
      while IFS= read -r l; do
        [[ -n "$l" ]] || continue
        [[ "$s" == "$l" || "$s" == "$l/"* ]] && { printf 'local'; return 0; }
      done <<< "$LINT_LOCAL_NAMES"
      top=${s%%/*}
      if [[ "$LINT_NODE_STD" == *" $top "* ]]; then printf 'std'; else printf 'third-party'; fi ;;
    *) printf 'unknown' ;;
  esac
}

# LINT_STRIP_AWK walks each line one character at a time. A quote opens a
# string that a comment marker cannot end; single and double quotes close at
# the end of the line, a backtick string (c and d) and a triple-quoted string
# (hash) run on. A block comment may open after code and run on. The awk uses
# substr and string compares only, so mawk, gawk and BSD awk read it alike.
LINT_STRIP_AWK='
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

# _lint_config_style <config file> — how that config format writes a comment
_lint_config_style() {
  case "$1" in
    *.yaml|*.yml|*.toml) printf 'hash' ;;
    *.cfg|*.ini|.pylintrc|pylintrc) printf 'ini' ;;
    *) printf 'c' ;;
  esac
}

# _lint_names <ERE> <file>... — print the first file whose text outside its
# comments matches the pattern
_lint_names() {
  local re="$1" f p; shift
  for f in "$@"; do
    [[ -f "$f" ]] || continue
    p="./$f"; [[ "$f" == /* ]] && p="$f"
    lint_strip_comments "$(_lint_config_style "$f")" "$p" 2>/dev/null | grep -qE -- "$re" && { printf '%s' "$f"; return 0; }
  done
  return 1
}

# The ESLint configs a repository root may hold. eslint.config.ldd.mjs is the
# plugin's recommended fragment: a repository that adopts it keeps it beside
# eslint.config.js and imports it.
LINT_ESLINT_CONFIGS=(eslint.config.js eslint.config.mjs eslint.config.cjs eslint.config.ts eslint.config.mts eslint.config.cts
                     eslint.config.ldd.mjs .eslintrc .eslintrc.js .eslintrc.cjs .eslintrc.json .eslintrc.yml .eslintrc.yaml)

lint_file_length_rule() {
  local f
  case "$1" in
    go)
      f=$(_lint_names 'file-length-limit' .golangci.yaml .golangci.yml .golangci.toml .golangci.json) \
        && printf 'revive file-length-limit in %s' "$f" ;;
    typescript|javascript)
      if f=$(_lint_names 'sonarjs/max-lines([^-a-zA-Z]|$)' "${LINT_ESLINT_CONFIGS[@]}"); then
        printf 'sonarjs/max-lines in %s' "$f"
      elif f=$(_lint_names '(^|[^-/a-zA-Z])max-lines([^-a-zA-Z]|$)' "${LINT_ESLINT_CONFIGS[@]}"); then
        printf 'max-lines in %s' "$f"
      fi ;;
    python)
      f=$(_lint_names '^[[:space:]]*max-module-lines[[:space:]]*=' pyproject.toml .pylintrc pylintrc setup.cfg tox.ini) \
        && printf 'pylint max-module-lines in %s' "$f" ;;
  esac
  return 0
}

# _lint_entry_block <file> <anchor ERE> — the text of the config entry that
# the anchor names, comments removed, on one line: the rest of the anchor's
# line, then the lines under it, until a line that starts the next rule (a
# "name" key), a TOML table header, or a line indented less than the anchor's.
# Exit 1 when the config has no such entry.
_lint_entry_block() {
  local f="$1" p="./$1"; [[ "$f" == /* ]] && p="$f"
  lint_strip_comments "$(_lint_config_style "$f")" "$p" 2>/dev/null | awk -v anchor="$2" -v q="'" '
    function indent(s) { match(s, /^[ \t]*/); return RLENGTH }
    BEGIN { name = "name[\"" q "]?[ \t]*[:=]" }
    !found {
      if (match($0, anchor)) {
        found = 1; ind = indent($0); out = substr($0, RSTART + RLENGTH)
        if (match(out, name)) out = substr(out, 1, RSTART - 1)
      }
      next
    }
    /^[ \t]*$/ { next }
    indent($0) < ind { exit }
    $0 ~ ("^[ \t]*-?[ \t]*[\"" q "]?" name) { exit }
    /^[ \t]*\[\[?[A-Za-z]/ { exit }
    { out = out " , " $0 }
    END { if (!found) exit 1; print out }'
}

# _lint_entry_brackets <file> <anchor ERE> — the "[...]" that follows the
# first mention of the anchor in a config where a bracket follows (a rule
# written as ["error", {...}]), comments removed, on one line. Exit 1 when no
# mention is followed by a bracket: a rule set to a bare severity has no
# options to read.
_lint_entry_brackets() {
  local f="$1" p="./$1"; [[ "$f" == /* ]] && p="$f"
  lint_strip_comments "$(_lint_config_style "$f")" "$p" 2>/dev/null | awk -v anchor="$2" '
    { text = text $0 "\n" }
    END {
      while (match(text, anchor)) {
        text = substr(text, RSTART + RLENGTH)
        s = text; sub(/^[ \t\n]*[:,]?[ \t\n]*/, "", s)
        if (substr(s, 1, 1) != "[") continue
        depth = 0
        for (i = 1; i <= length(s); i++) {
          c = substr(s, i, 1)
          if (c == "[") depth++
          else if (c == "]" && --depth == 0) { out = substr(s, 1, i); gsub(/\n/, " ", out); print out; exit }
        }
      }
      exit 1
    }'
}

# _lint_opt_number <text> <key ERE> — the whole number after <key>: or <key>=;
# nothing when a value goes on past its digits (1_000, 400 + 200, 400.5)
_lint_opt_number() {
  local re="(^|[^a-z0-9_-])$2[\"']?[[:space:]]*[:=][[:space:]]*[\"']?([0-9]+)[\"']?[[:space:]]*([],}]|\$)"
  [[ "$1" =~ $re ]] && printf '%s' "${BASH_REMATCH[2]}"
  return 0
}

# _lint_opt_true <text> <key ERE> — exit 0 when <key> is set to true
_lint_opt_true() {
  local re="(^|[^a-z0-9_-])$2[\"']?[[:space:]]*[:=][[:space:]]*[\"']?true"
  [[ "$1" =~ $re ]]
}

# What each linter counts, as far as its config says:
#   revive file-length-limit  every line, unless skipComments or skipBlankLines
#                             is set (golangci-lint takes both in kebab case)
#   pylint max-module-lines   every line; it has no skip option
#   ESLint max-lines          every line, unless skipComments or skipBlankLines
#                             is set; a bare number is the limit
#   sonarjs/max-lines         the lines of code: a blank line and a line that
#                             holds only a comment are not counted (the S138
#                             helper of eslint-plugin-sonarjs 3.0.7 skips both,
#                             and the rule has no skip option)
lint_file_length_setting() { # <id> <"<rule> in <config file>">
  local id="$1" f="${2##* in }" name="${2% in *}" t="" max="" sc=0 sb=0 re
  case "$id" in
    go)
      t=$(_lint_entry_block "$f" 'file-length-limit' | tr 'A-Z' 'a-z')
      max=$(_lint_opt_number "$t" 'max')
      _lint_opt_true "$t" 'skip[-_]?comments' && sc=1
      _lint_opt_true "$t" 'skip[-_]?blank[-_]?lines' && sb=1 ;;
    typescript|javascript)
      case "$name" in
        sonarjs/max-lines)
          t=$(_lint_entry_brackets "$f" 'sonarjs/max-lines([^-a-zA-Z]|$)' | tr 'A-Z' 'a-z')
          max=$(_lint_opt_number "$t" 'maximum'); sc=1; sb=1 ;;
        *)
          t=$(_lint_entry_brackets "$f" '(^|[^-/a-zA-Z])max-lines([^-a-zA-Z]|$)' | tr 'A-Z' 'a-z')
          max=$(_lint_opt_number "$t" 'max')
          re='^\[[^,]*,[[:space:]]*([0-9]+)[[:space:]]*([],]|$)'
          [[ -n "$max" || ! "$t" =~ $re ]] || max="${BASH_REMATCH[1]}"
          _lint_opt_true "$t" 'skipcomments' && sc=1
          _lint_opt_true "$t" 'skipblanklines' && sb=1 ;;
      esac ;;
    python)
      max=$(lint_strip_comments "$(_lint_config_style "$f")" "./$f" 2>/dev/null \
        | sed -n 's/^[[:space:]]*max-module-lines[[:space:]]*=[[:space:]]*\([0-9][0-9]*\)[[:space:]]*$/\1/p' | head -1) ;;
  esac
  [[ "$max" =~ ^[0-9]+$ ]] && (( max > 0 )) || { max="-"; sc=0; sb=0; }
  printf '%s %s %s' "$max" "$sc" "$sb"
  return 0
}

lint_setup_files() {
  printf 'golangci.yaml\tgolangci-lint\n'
  printf 'ruff.toml\truff\n'
  printf 'eslint.config.ldd.mjs\tnode\n'
}

lint_setup_check() { # <file> <setup dir> <work dir>
  case "$1" in
    golangci.yaml)         golangci-lint config verify -c "$2/$1" ;;
    ruff.toml)             printf 'x = 1\n' > "$3/ldd_setup_check.py" && (cd "$3" && ruff check --no-cache --config "$2/$1" ldd_setup_check.py) ;;
    eslint.config.ldd.mjs) node --check "$2/$1" ;;
    *)                     return 2 ;;
  esac
}

lint_file_length_proposal() {
  case "$1" in
    go)                    printf "a setting to propose, never to add on your own: revive file-length-limit, as the plugin's setup/golangci.yaml sets it" ;;
    typescript|javascript) printf "a setting to propose, never to add on your own: sonarjs/max-lines, as the plugin's setup/eslint.config.ldd.mjs sets it" ;;
    python)                printf "ruff has no file-length rule, so this script holds the limit; a .ldd-lint.yaml entry file_max_lines: <n> states another" ;;
    *)                     printf "no linter rule is known for %s; a .ldd-lint.yaml entry file_max_lines: <n> states another limit" "$1" ;;
  esac
}

# ---------- doctor ----------
lint_doctor_linter() {
  case "$1" in
    go)                    printf 'golangci-lint' ;;
    python)                printf 'ruff' ;;
    typescript|javascript) printf 'eslint' ;;
  esac
  return 0
}

lint_config_names() {
  case "$1" in
    ruff) printf '%s' 'ruff.toml .ruff.toml pyproject.toml' ;;
  esac
  return 0
}

lint_config_file() {
  case "$1:${2##*/}" in
    ruff:pyproject.toml) grep -q '^\[tool\.ruff' "./$2" 2>/dev/null ;;
    *)                   return 0 ;;
  esac
}

lint_doctor_extensions() {
  case "$1" in
    go)         printf 'go' ;;
    python)     printf 'py' ;;
    typescript) printf 'ts tsx' ;;
    javascript) printf 'js jsx mjs cjs' ;;
  esac
  return 0
}

lint_reports_settings() {
  case "$1" in
    golangci-lint) return 1 ;;
  esac
  return 0
}

# lint_doctor <id> <setup dir> <file> [config] — the doctor's lines for the
# language's linter. A config is the file to compare in place of the
# repository's own: the linter reads it for the settings, for its own config
# check and for the rules that run, and the lines name it.
lint_doctor() {
  local cfg="${4:-}" t
  if [[ -n "$cfg" && ! -f "$cfg" ]]; then
    _lint_doctor_cannot "$(lint_doctor_linter "$1")" "the agreed config $cfg does not exist"
    return 0
  fi
  # Under the caller's LINT_TMP when it sets one, so its exit trap removes it
  t=$(mktemp -d "${LINT_TMP:-${TMPDIR:-/tmp}}/ldd-doctor.XXXXXX")
  case "$1" in
    go)                    _lint_doctor_golangci "$2/golangci.yaml" "$t" "$cfg" ;;
    python)                _lint_doctor_ruff "$2/ruff.toml" "$3" "$t" "$cfg" ;;
    typescript|javascript) _lint_doctor_eslint "$2/eslint.config.ldd.mjs" "$3" "$t" "$cfg" ;;
  esac
  rm -rf "$t"
}

_lint_doctor_cannot() { # <linter> <why>
  printf 'row\t%s\t-\tcannot verify: %s\t-\t-\tlinter\n' "$1" "$2"
}

# lint_cannot_local <state> — exit 0 when a "cannot verify" state names a cause
# on this machine only: the linter is not installed, or not on PATH. The other
# causes (the linter rejects a config, the agreed config is gone) are the same
# in every clone.
lint_cannot_local() {
  case "$1" in
    "cannot verify: golangci-lint is not installed"*) return 0 ;;
    "cannot verify: ruff is not on PATH"*)            return 0 ;;
    "cannot verify: eslint is not installed"*)        return 0 ;;
  esac
  return 1
}

# _lint_first_error <file> — the first line of a linter's stderr that names an
# error, else its first line, on one line
_lint_first_error() {
  { grep -m1 -iE 'error' "$1" || head -1 "$1"; } | tr '\t' ' '
}

# _lint_doctor_sets <recommended> <default> <repository> <recommended config>
# — "rule TAB runs" or "rule TAB missing" for every rule the recommended set
# enables beyond the linter's default set, and for every default rule the
# recommended config names outside comments that the repository does not run.
# Each of the first three files holds one rule per line, sorted with LC_ALL=C.
_lint_doctor_sets() {
  local r
  { LC_ALL=C comm -23 "$1" "$2"
    LC_ALL=C comm -12 "$1" "$2" | LC_ALL=C comm -23 - "$3" | while IFS= read -r r; do
      _lint_names "(^|[^A-Za-z0-9_-])$r([^A-Za-z0-9_-]|\$)" "$4" >/dev/null && printf '%s\n' "$r"
    done; } \
    | LC_ALL=C sort -u | while IFS= read -r r; do
      if grep -qxF -- "$r" "$3"; then printf '%s\truns\n' "$r"; else printf '%s\tmissing\n' "$r"; fi
    done
}

# golangci-lint reports which linters a config enables, never their settings.
# A setting of the recommended config is "see <file>: <key>" on both sides.

# _lint_golangci_names <file> — the linter names of a "linters --json"
# output's Enabled list, sorted
_lint_golangci_names() {
  tr -d '\n' < "$1" | sed 's/"Disabled":.*//' | grep -oE '"name":"[^"]+"' | sed 's/^"name":"//; s/"$//' | LC_ALL=C sort -u
}

# _lint_golangci_alternative <linter> — a linter the recommended config
# accepts in its place (its own comment says to enable one of the two)
_lint_golangci_alternative() {
  case "$1" in
    gocyclo) printf 'cyclop' ;;
  esac
  return 0
}

# _lint_golangci_tuned <config> <linter> — exit 0 when the config has a
# settings block for the linter
_lint_golangci_tuned() {
  lint_strip_comments hash "$1" | grep -qE -- "^[[:space:]]+$2:[[:space:]]*$"
}

# _lint_revive_rules <config> — "rule TAB 1" for a revive rule with
# arguments, "rule TAB 0" for one without, for every rule the config's revive
# block names
_lint_revive_rules() {
  lint_strip_comments hash "$1" | awk -v q="'" '
    function indent(s) { match(s, /^ */); return RLENGTH }
    /^[ \t]*$/ { next }
    inrev && indent($0) <= revind { inrev = 0; if (name != "") print name "\t0"; name = "" }
    /^[ \t]+revive:[ \t]*$/ { inrev = 1; revind = indent($0); next }
    !inrev { next }
    name != "" { print name "\t" ($0 ~ /^[ \t]+arguments:/ ? 1 : 0); name = "" }
    /^[ \t]*-[ \t]*name:[ \t]*/ { name = $0; sub(/^[ \t]*-[ \t]*name:[ \t]*/, "", name); gsub("[\"" q " \t]", "", name) }
    END { if (name != "") print name "\t0" }'
}

# _lint_golangci <chosen config> <arguments> — runs the linter, with -c <chosen
# config> when there is one
_lint_golangci() {
  local c="$1"; shift
  if [[ -n "$c" ]]; then golangci-lint "$@" -c "$c"; else golangci-lint "$@"; fi
}

# _lint_golangci_default — the config file the linter finds from this
# directory up, nothing when it finds none
_lint_golangci_default() {
  golangci-lint config path --json 2>/dev/null | sed -n 's/.*"path":"\([^"]*\)".*/\1/p'
}

# _lint_golangci_who — the binary on PATH and its version, as the doctor's
# note names them, so a reader can compare them with a version the project pins
_lint_golangci_who() {
  local v
  v=$(golangci-lint version --short 2>/dev/null | head -1)
  printf 'golangci-lint %s, version %s' "$(command -v golangci-lint)" "${v:-unknown}"
}

_lint_doctor_golangci() { # <recommended config> <work dir> [chosen config]
  local rec="$1" t="$2" chosen="${3:-}" out cfg dflt="" r re state tuned rv cv here alt held why who which="the repository config"
  command -v golangci-lint >/dev/null 2>&1 || { _lint_doctor_cannot golangci-lint "golangci-lint is not installed"; return 0; }
  who=$(_lint_golangci_who)
  golangci-lint linters --json -c "$rec" > "$t/rec.json" 2> "$t/err" \
    || { _lint_doctor_cannot golangci-lint "golangci-lint cannot run with the recommended config: $(_lint_first_error "$t/err")"; return 0; }
  golangci-lint linters --json --no-config > "$t/def.json" 2> "$t/err" \
    || { _lint_doctor_cannot golangci-lint "the linter fails with no config: $(_lint_first_error "$t/err")"; return 0; }
  if [[ -n "$chosen" ]]; then
    cfg="$chosen"; which="the chosen config"; dflt=$(_lint_golangci_default)
    [[ -z "$dflt" ]] || dflt=$(root_relative "$dflt")
  else
    # "path" is "" when the linter finds no config from this directory up
    out=$(golangci-lint config path --json 2>/dev/null) \
      || { _lint_doctor_cannot golangci-lint "the linter cannot say which config it reads"; return 0; }
    case "$out" in
      *'"path":'*) cfg=$(printf '%s' "$out" | sed -n 's/.*"path":"\([^"]*\)".*/\1/p')
                   [[ -z "$cfg" ]] || cfg=$(root_relative "$cfg") ;;
      *) _lint_doctor_cannot golangci-lint "cannot read the linter's answer to which config it reads"; return 0 ;;
    esac
  fi
  if [[ -n "$cfg" ]]; then
    # A schema failure is a rejection. Any other failure (no network for the
    # schema, for example) leaves the check unanswered: a note says so, with
    # the linter's message, and the doctor goes on.
    if ! _lint_golangci "$chosen" config verify > /dev/null 2> "$t/err"; then
      if grep -q '^jsonschema:' "$t/err"; then
        why=$(grep -m1 '^jsonschema:' "$t/err" | tr '\t' ' ')
        _lint_doctor_cannot golangci-lint "$which fails the linter's check: $why"
        return 0
      fi
      printf 'note\tgolangci-lint did not check the config: %s\n' "$(_lint_first_error "$t/err")"
    fi
    _lint_golangci "$chosen" linters --json > "$t/repo.json" 2> "$t/err" \
      || { _lint_doctor_cannot golangci-lint "the linter rejects $cfg: $(_lint_first_error "$t/err")"; return 0; }
    [[ -f "$cfg" ]] && printf 'config\tgolangci-lint\t%s\n' "$cfg"
    [[ -n "$dflt" && "$dflt" != "$cfg" && -f "$dflt" ]] && printf 'config\tgolangci-lint\t%s\n' "$dflt"
    printf 'note\t%s, %s %s; the linter reports which linters run, not their settings; revive rules are found by name, so enable-all-rules and a disabled rule are not seen\n' "$who" "$which" "$cfg"
    here="see $cfg"
  else
    cp "$t/def.json" "$t/repo.json"
    printf 'note\t%s, no repository config: the linter runs its default set\n' "$who"
    here="the linter's default"
  fi
  _lint_golangci_names "$t/rec.json" > "$t/rec"
  _lint_golangci_names "$t/def.json" > "$t/def"
  _lint_golangci_names "$t/repo.json" > "$t/repo"
  [[ -s "$t/rec" && -s "$t/def" ]] \
    || { _lint_doctor_cannot golangci-lint "cannot read the linter's list of the linters it runs"; return 0; }
  _lint_doctor_sets "$t/rec" "$t/def" "$t/repo" "$rec" | while IFS=$'\t' read -r r state; do
    rv=-; cv=-; alt=$(_lint_golangci_alternative "$r"); held="$r"
    if [[ "$state" == missing && -n "$alt" ]] && grep -qxF -- "$alt" "$t/repo"; then
      state=runs; held="$alt"
    fi
    if _lint_golangci_tuned "$rec" "$r"; then
      rv="see $rec: linters.settings.$r"
      [[ "$state" == runs && -n "$cfg" ]] && cv="see $cfg: linters.settings.$held, the linter's default when absent"
      [[ "$state" == runs && -z "$cfg" ]] && cv="the linter's default"
    fi
    [[ "$held" != "$r" ]] && cv="$held runs in its place; $cv"
    printf 'row\tgolangci-lint\t%s\t%s\t%s\t%s\tlinter\n' "$r" "$state" "$rv" "$cv"
  done
  grep -qxF revive "$t/rec" || return 0
  # The linter cannot say which revive rules run: a rule the repository's
  # config names outside comments is "named". The name field reads alike in
  # YAML (name: r), TOML (name = "r") and JSON ("name": "r").
  _lint_revive_rules "$rec" | while IFS=$'\t' read -r r tuned; do
    rv=-; cv=-; state=missing
    re="(^|[^A-Za-z0-9_-])[\"']?name[\"']?[[:space:]]*[:=][[:space:]]*[\"']?$r[\"']?([[:space:],}]|$)"
    grep -qxF revive "$t/repo" && [[ -n "$cfg" ]] && _lint_names "$re" "$cfg" >/dev/null && state=named
    if [[ "$tuned" == 1 ]]; then
      rv="see $rec: linters.settings.revive.rules, name $r"
      [[ "$state" == named ]] && cv="$here: linters.settings.revive.rules, name $r"
    fi
    printf 'row\tgolangci-lint\trevive %s\t%s\t%s\t%s\tpresence check\n' "$r" "$state" "$rv" "$cv"
  done
}

# ruff reports the rules it runs and every setting, resolved per file.

# _lint_ruff_rules <file> — the rule codes of a --show-settings output's
# linter.rules.enabled list, sorted
_lint_ruff_rules() {
  awk '/^linter\.rules\.enabled = \[\]/ { exit }
       /^linter\.rules\.enabled = \[/ { f = 1; next }
       f && /^\]/ { exit }
       f' "$1" | grep -oE '\([A-Z]+[0-9]+\)' | tr -d '()' | LC_ALL=C sort -u
}

# _lint_ruff_value <file> <key> — the value of linter.<key> in a
# --show-settings output
_lint_ruff_value() {
  awk -v k="linter.$2" '$1 == k && $2 == "=" { print $3; exit }' "$1"
}

# _lint_ruff_setting <code> — the setting that holds the rule's limit. Each is
# a maximum: a larger value lets more code pass.
_lint_ruff_setting() {
  case "$1" in
    C901)    printf 'mccabe.max_complexity' ;;
    PLR0911) printf 'pylint.max_returns' ;;
    PLR0912) printf 'pylint.max_branches' ;;
    PLR0913) printf 'pylint.max_args' ;;
    PLR0915) printf 'pylint.max_statements' ;;
    PLR1702) printf 'pylint.max_nested_blocks' ;;
  esac
  return 0
}

# _lint_limit_state <recommended> <current> — of a maximum: "runs" when the
# two are equal, "limit looser" when the current one is larger, "limit
# stricter" when it is smaller; "options differ" when one is not a whole number
_lint_limit_state() {
  if [[ "$1" == "$2" ]]; then printf 'runs'
  elif [[ ! "$1" =~ ^[0-9]+$ || ! "$2" =~ ^[0-9]+$ ]]; then printf 'options differ'
  elif (( $2 > $1 )); then printf 'limit looser'
  else printf 'limit stricter'; fi
}

# _lint_ruff_show <bin> <chosen config> <file> — the settings ruff resolves for
# the file, with --config <chosen config> when there is one
_lint_ruff_show() {
  if [[ -n "$2" ]]; then "$1" check --no-cache --color never --show-settings --config "$2" "$3"
  else "$1" check --no-cache --color never --show-settings "$3"; fi
}

# _lint_ruff_path <show-settings output> — its settings path, relative to the
# working directory (root_relative of ldd-lint.sh); nothing when ruff names none
_lint_ruff_path() {
  local p
  p=$(sed -n 's/^Settings path: "\(.*\)"$/\1/p' "$1")
  [[ -z "$p" ]] || root_relative "$p"
}

_lint_doctor_ruff() { # <recommended config> <file> <work dir> [chosen config]
  local rec="$1" f="./$2" t="$3" chosen="${4:-}" bin sp dflt="" from which="the repository's config" r state key rv cv a b
  bin=$(command -v ruff) || { _lint_doctor_cannot ruff "ruff is not on PATH; put the project's ruff on PATH (for example, activate the project's virtual environment) and run again"; return 0; }
  [[ -n "$2" ]] || { _lint_doctor_cannot ruff "no source file to resolve the settings for"; return 0; }
  "$bin" check --no-cache --color never --show-settings --config "$rec" "$f" > "$t/rec.txt" 2> "$t/err" \
    || { _lint_doctor_cannot ruff "ruff cannot run with the recommended config: $(_lint_first_error "$t/err")"; return 0; }
  "$bin" check --no-cache --color never --show-settings --isolated "$f" > "$t/def.txt" 2> "$t/err" \
    || { _lint_doctor_cannot ruff "the linter fails with no config: $(_lint_first_error "$t/err")"; return 0; }
  [[ -n "$chosen" ]] && which="the chosen config $chosen"
  _lint_ruff_show "$bin" "$chosen" "$f" > "$t/repo.txt" 2> "$t/err" \
    || { _lint_doctor_cannot ruff "the linter rejects $which: $(_lint_first_error "$t/err")"; return 0; }
  if [[ -n "$chosen" ]]; then
    sp="$chosen"; from="the chosen config $chosen"
    _lint_ruff_show "$bin" "" "$f" > "$t/dflt.txt" 2>/dev/null && dflt=$(_lint_ruff_path "$t/dflt.txt")
  else
    sp=$(_lint_ruff_path "$t/repo.txt")
    [[ -n "$sp" ]] || sp="no config file, the linter's defaults"
    from="$sp"
  fi
  [[ -f "$sp" ]] && printf 'config\truff\t%s\n' "$sp"
  [[ -n "$dflt" && "$dflt" != "$sp" && -f "$dflt" ]] && printf 'config\truff\t%s\n' "$dflt"
  printf 'note\truff %s, the settings resolved for %s from %s\n' "$bin" "$2" "$from"
  _lint_ruff_rules "$t/rec.txt" > "$t/rec"
  _lint_ruff_rules "$t/def.txt" > "$t/def"
  _lint_ruff_rules "$t/repo.txt" > "$t/repo"
  [[ -s "$t/rec" && -s "$t/def" ]] \
    || { _lint_doctor_cannot ruff "cannot read the linter's list of the rules it runs"; return 0; }
  _lint_doctor_sets "$t/rec" "$t/def" "$t/repo" "$rec" | while IFS=$'\t' read -r r state; do
    rv=-; cv=-
    key=$(_lint_ruff_setting "$r")
    if [[ -n "$key" ]]; then
      a=$(_lint_ruff_value "$t/rec.txt" "$key"); b=$(_lint_ruff_value "$t/repo.txt" "$key")
      rv="$key = $a"
      if [[ -z "$a" || ( "$state" == runs && -z "$b" ) ]]; then
        state="cannot verify: the linter reports no $key"; rv=-
      elif [[ "$state" == runs ]]; then
        cv="$key = $b"
        state=$(_lint_limit_state "$a" "$b")
      fi
    fi
    printf 'row\truff\t%s\t%s\t%s\t%s\tlinter\n' "$r" "$state" "$rv" "$cv"
  done
}

# ESLint: the doctor runs the project's own ESLint (node_modules/.bin/eslint)
# with --print-config on one source file: the config as ESLint resolves it,
# shared configs included.

# _lint_eslint_rules <config> — "rule TAB options" for every rule the
# recommended config sets, once per rule, in the order the config first sets
# it: options is the text after the severity when it fits on the rule's line,
# "..." when it runs on, "-" when there is none; a rule set to "off" (as for
# test files) is left out
_lint_eslint_rules() {
  lint_strip_comments c "$1" | awk -v q="'" '
    { line = $0; sub(/^[ \t]+/, "", line)
      if (substr(line, 1, 1) != q) next
      rest = substr(line, 2); i = index(rest, q); if (i == 0) next
      name = substr(rest, 1, i - 1); after = substr(rest, i + 1)
      if (substr(after, 1, 1) != ":") next
      sub(/^:[ \t]*/, "", after); c = substr(after, 1, 1)
      sev = after; sub(/^\[[ \t]*/, "", sev)
      if (substr(sev, 1, 5) == q "off" q || seen[name]++) next
      if (c == q) { print name "\t-"; next }
      if (c != "[") next
      opts = after; sub(/[ \t]*,?[ \t]*$/, "", opts)
      if (opts !~ /\]$/) { print name "\t..."; next }
      sub(/\]$/, "", opts); sub(/^\[[^,]*/, "", opts)
      if (opts == "") { print name "\t-"; next }
      sub(/^,[ \t]*/, "", opts); print name "\t" opts }'
}

# _lint_eslint_resolved <file> — "rule TAB severity TAB options" for every rule
# of an "eslint --print-config" output (JSON, two spaces per level); options
# is the rest of the rule's array on one line, "-" when there is none. A first
# line "#rules" says the output has a rules object, which may be empty
_lint_eslint_resolved() {
  awk '
    function flush() {
      if (key == "") return
      sub(/,$/, "", val); sub(/^\[/, "", val); sub(/\]$/, "", val)
      sev = val; sub(/,.*$/, "", sev); gsub(/"/, "", sev)
      opts = "-"; if (index(val, ",") > 0) opts = substr(val, index(val, ",") + 1)
      print key "\t" sev "\t" opts; key = ""
    }
    /^  "rules": [{][}]/ { print "#rules"; exit }
    /^  "rules": [{]/ { print "#rules"; r = 1; next }
    !r { next }
    /^  [}]/ { flush(); exit }
    /^    "/ { flush(); key = $0; sub(/^    "/, "", key); sub(/".*$/, "", key)
               val = $0; sub(/^    "[^"]*":[ ]*/, "", val); next }
    { v = $0; sub(/^ +/, "", v); val = val v }
    END { flush() }' "$1"
}

# _lint_eslint_error <file> — the line of ESLint's stderr that says what went
# wrong, past its "Oops!" banner and version line
_lint_eslint_error() {
  grep -vE '^(Oops!|ESLint: [0-9]|[[:space:]]*$)' "$1" > "$1.lines"
  { grep -m1 -i 'error' "$1.lines" || head -1 "$1.lines"; } | tr '\t' ' '
}

# _lint_eslint_compare <recommended options> <current options> — the state of
# a rule that runs: runs when the options agree, or when either side sets
# none; limit looser or limit stricter when the recommended options are one
# limit (a number, or one key with a number) and the current one holds that
# limit at another value; options differ otherwise. Each limit is a maximum.
_lint_eslint_compare() {
  local rn cn re_num='^[0-9]+$' re_key='^[{]([A-Za-z]+):([0-9]+)[}]$' k n m
  case "$1" in -|...) printf 'runs'; return 0 ;; esac
  [[ "$2" == - ]] && { printf 'runs'; return 0; }
  rn=$(printf '%s' "$1" | tr -d "\"' \t"); cn=$(printf '%s' "$2" | tr -d "\"' \t")
  [[ "$rn" == "$cn" ]] && { printf 'runs'; return 0; }
  if [[ "$rn" =~ $re_num ]]; then
    if [[ "$cn" =~ $re_num ]]; then _lint_limit_state "$rn" "$cn"; else printf 'options differ'; fi
    return 0
  fi
  if [[ "$rn" =~ $re_key ]]; then
    k="${BASH_REMATCH[1]}"; n="${BASH_REMATCH[2]}"
    m=$(printf '%s\n' "$cn" | sed -n "s/.*[{,]$k:\([0-9][0-9]*\)[,}].*/\1/p")
    if [[ -n "$m" && "$m" != "$n" ]]; then _lint_limit_state "$n" "$m"; return 0; fi
  fi
  printf 'options differ'
}

# _lint_eslint_bin — the project's ESLint: node_modules/.bin/eslint in this
# directory, or in a directory above it up to the top of the git work tree,
# where a workspace keeps its hoisted packages
_lint_eslint_bin() {
  local d top
  d=$(pwd -P); top=$(git rev-parse --show-toplevel 2>/dev/null) || top="$d"
  top=$(cd "$top" && pwd -P)
  while :; do
    [[ -x "$d/node_modules/.bin/eslint" ]] && { printf '%s' "$d/node_modules/.bin/eslint"; return 0; }
    [[ "$d" == "$top" || "$d" == / ]] && return 1
    d=$(dirname "$d")
  done
}

# _lint_eslint_pnp — exit 0 when a Yarn Plug'n'Play install serves this
# directory: then no node_modules/.bin holds ESLint
_lint_eslint_pnp() {
  local d top
  d=$(pwd -P); top=$(git rev-parse --show-toplevel 2>/dev/null) || top="$d"
  top=$(cd "$top" && pwd -P)
  while :; do
    [[ -f "$d/.pnp.cjs" ]] && return 0
    [[ "$d" == "$top" || "$d" == / ]] && return 1
    d=$(dirname "$d")
  done
}

# _lint_eslint_config_file — the repository's own ESLint config in the working
# directory: a flat config, else a legacy .eslintrc file, else package.json
# when it has an eslintConfig key; exit 1 when there is none
_lint_eslint_config_file() {
  local f
  for f in "${LINT_ESLINT_CONFIGS[@]}"; do
    [[ "$f" == eslint.config.ldd.mjs ]] && continue
    [[ -f "$f" ]] && { printf '%s' "$f"; return 0; }
  done
  [[ -f package.json ]] && grep -q '"eslintConfig"[[:space:]]*:' package.json && { printf 'package.json'; return 0; }
  return 1
}

# _lint_eslint_print <bin> <chosen config> <file> — the config ESLint resolves
# for the file, with -c <chosen config> when there is one
_lint_eslint_print() {
  if [[ -n "$2" ]]; then "$1" -c "$2" --print-config "$3"; else "$1" --print-config "$3"; fi
}

_lint_doctor_eslint() { # <recommended config> <file> <work dir> [chosen config]
  local rec="$1" t="$3" chosen="${4:-}" bin r ro sev opts state rv cv a b cfg dflt which="the repository's config"
  if ! bin=$(_lint_eslint_bin); then
    if _lint_eslint_pnp; then
      _lint_doctor_cannot eslint "eslint is not installed in node_modules: the project uses Yarn Plug'n'Play"
    else
      local sub
      sub=$(find . -maxdepth 4 -path '*/node_modules/.bin/eslint' -not -path '*/node_modules/*/node_modules/*' 2>/dev/null \
            | sed 's|^\./||; s|/node_modules/\.bin/eslint$||' | LC_ALL=C sort | head -3 | tr '\n' ' ')
      if [[ -n "$sub" ]]; then
        _lint_doctor_cannot eslint "eslint is not installed here, but in a project below: ${sub% }; run the doctor with --root on that project"
      else
        _lint_doctor_cannot eslint "eslint is not installed in this project (no node_modules/.bin/eslint): install its packages"
      fi
    fi
    return 0
  fi
  _lint_eslint_rules "$rec" > "$t/rec"
  [[ -s "$t/rec" ]] || { _lint_doctor_cannot eslint "cannot read the rules of the recommended config $rec"; return 0; }
  [[ -n "$2" ]] || { _lint_doctor_cannot eslint "no source file to resolve the config for"; return 0; }
  [[ -n "$chosen" ]] && which="the chosen config $chosen"
  _lint_eslint_print "$bin" "$chosen" "./$2" > "$t/repo.json" 2> "$t/err" \
    || { _lint_doctor_cannot eslint "the linter rejects $which: $(_lint_eslint_error "$t/err")"; return 0; }
  if [[ "$(tr -d '[:space:]' < "$t/repo.json")" == undefined ]]; then
    _lint_doctor_cannot eslint "ESLint ignores $2; run the doctor with --root on a directory whose files ESLint checks"
    return 0
  fi
  _lint_eslint_resolved "$t/repo.json" > "$t/resolved"
  grep -qx '#rules' "$t/resolved" || { _lint_doctor_cannot eslint "cannot read the linter's resolved config for $2"; return 0; }
  if [[ -n "$chosen" ]]; then
    printf 'config\teslint\t%s\n' "$chosen"
    dflt=$(_lint_eslint_config_file) && [[ "$dflt" != "$chosen" ]] && printf 'config\teslint\t%s\n' "$dflt"
    printf 'note\tESLint %s, the config resolved for %s from the chosen config %s\n' "$bin" "$2" "$chosen"
  else
    cfg=$(_lint_eslint_config_file) && printf 'config\teslint\t%s\n' "$cfg"
    printf 'note\tESLint %s, the config resolved for %s\n' "$bin" "$2"
  fi
  while IFS=$'\t' read -r r ro; do
    rv=-; cv=-; state=missing
    case "$ro" in
      -)    ;;
      ...)  rv="see $rec: rules['$r']" ;;
      *)    rv="$ro" ;;
    esac
    IFS=$'\t' read -r sev opts < <(awk -F'\t' -v r="$r" '$1 == r { print $2 "\t" $3; exit }' "$t/resolved")
    case "${sev:-0}" in
      0|off) ;;
      *)
        state=runs; cv="$opts"
        [[ "$sev" == 1 || "$sev" == warn ]] && cv="warn; $opts"
        state=$(_lint_eslint_compare "$ro" "$opts") ;;
    esac
    sev=""; opts=""
    printf 'row\teslint\t%s\t%s\t%s\t%s\tlinter\n' "$r" "$state" "$rv" "$cv"
  done < "$t/rec"
}
# ================== end linter table ==================