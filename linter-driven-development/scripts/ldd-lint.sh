#!/usr/bin/env bash
# Gap linter of the linter-driven-development plugin.
#
# Measures the design triggers no linter holds, or that the repository's linter
# does not hold yet: lines per source file, source files per directory, and
# branches on an error's message text. It
# never edits a file. Where the repository's linter has a file-length rule, the
# linter owns file length and this script leaves it alone, unless --measure-held
# asks it to measure for a review that runs no linter. Its doctor compares
# the repository's linter with the plugin's recommended config.
#
# Usage:  bash scripts/ldd-lint.sh <subcommand> [options]
#   file-length            source files over the file-length limit
#   --measure-held         file-length: when the repository's linter holds the
#                          limit, measure against the limit that linter's
#                          config sets and name its rule, in place of leaving
#                          the measuring to the linter (below)
#   package-size           directories at or over the warning size or the limit
#   error-text             lines that branch on an error's message text, where
#                          no linter rule of the language catches it (R13);
#                          test files are left out. Exits 2 after its findings
#                          when a language in scope has no pattern: that
#                          language was not measured, so no finding is not clean
#   error-exposure         lines that write an error's default text where a
#                          client reads it: a response, an HTTP or RPC status,
#                          a rendered view (R13 I1); a log line never counts,
#                          and test files are left out. A tripwire: the
#                          review's question on I1 judges the rest. Python
#                          needs python3 (it reads the syntax tree). Exits 2
#                          after its findings when a language in scope has no
#                          check, or python3 is missing
#   boundaries             the import map: one row per source file and module
#                          it imports, also in a Go package, so the rows show
#                          which files of a package import the driver; always as tab-separated rows on stdout:
#                          language TAB file TAB import TAB origin, where
#                          origin is local, std, third-party or unknown (a
#                          Python module with no python3 to tell the standard
#                          library). A Python "from a import b" also gives
#                          the row a.b when a.b is a standard submodule
#                          (from urllib import error gives urllib.error).
#                          Test files are left out. Sorted, so two
#                          runs over one tree print the same rows. Exits 2
#                          after its rows when a language in scope has no
#                          import reader
#   --by-file              boundaries: no effect; boundaries always prints
#                          one row per file
#   --over-limit           package-size: leave out the warning zone; list only
#                          the directories at or over the limit
#   doctor                 per language of the repository, each rule of the
#                          plugin's recommended config under setup/: whether
#                          the repository's linter runs it, and the setting on
#                          both sides (below)
#   agree                  prints agreement-record lines for .ldd-lint.yaml,
#                          ready to copy unchanged (below)
#   --brief                doctor: the status nudge, one line per project, or
#                          nothing (below)
#   --root <dir>           the repository, or one project in it, such as a
#                          front end with its own linter config: every
#                          lookup starts there (default: cwd)
#   --files <list>         measure the source files this list names, one
#                          relative path per line (a scope bundle's files.txt
#                          works: a "(not bundled: …)" suffix is ignored); a
#                          relative list path is read from the caller's directory;
#                          default: every source file of the repository
#   --tsv                  findings as rows: path TAB line TAB message, line 0;
#                          the threshold lines then go to stderr. doctor rows:
#                          language TAB linter TAB rule TAB state TAB
#                          recommended TAB current TAB source
#   --linter <name>        agree: the linter of the rule. With --config (doctor
#                          and agree): the linter that file is for, needed when
#                          the run reports two or more linters
#   --rule <name>          agree: the rule, as the doctor names it
#   --decision <d>         agree: current (keep the repository's setting), off
#                          or org (the organization owns the value)
#   --reason <text>        agree: why the team agreed
#   --fingerprint          agree: one line per config file the doctor compared,
#                          for each linter that reports no setting
#   --linters              agree: one line per linter this run reports and
#                          checked
#   --config <file>        doctor and agree: compare this config file in place of
#                          the repository's own, for one linter: the one that
#                          --linter names, else the one linter of the run (the
#                          path is relative to --root); it overrides the
#                          lint_config item of that linter
#   --lint-config <linter> <path>  agree: the line that names a config file
#                          for that linter
#   --record <key> <text>  agree: one item of a key of the layer map and the
#                          house convention (error_convention, layers,
#                          infrastructure, boundary_debt, boundary_rules),
#                          checked (below)
#   --glob <pattern>       source-file glob, for a language the table does not
#                          know (any-language block below)
#   --test-re <ERE>        test-file pattern over relative paths
#
# Thresholds, per language — the "threshold:" line says which one a run used:
#   file-length: when a linter config at the repository root names a
#      file-length rule, the linter holds it: the line names the rule and the
#      script measures nothing more. With --measure-held the script measures
#      the files against that rule's limit, read from the config as text, and
#      counts as that linter counts as far as the config says (a line is every
#      line, unless the config skips comments or blank lines); a finding reads
#      "<n> lines (limit <max>, <rule> in <config file>)", and "code lines"
#      only when the count skips comments and blank lines. A limit that the
#      script cannot read from the config is measured at the plugin's default,
#      and the line says so. The linter stays the enforcer: this is for a
#      review that runs no linter. Else the limit is file_max_lines in
#      .ldd-lint.yaml, else the plugin's default, 450 code lines (blank and
#      comment-only lines are not counted); with the default, the line also
#      prints the linter setting that would hold the limit, as a proposal for
#      the repository's owners: a run of this script never edits a config
#   package-size: no linter counts files per directory. package_warn_files and
#      package_max_files in .ldd-lint.yaml, else the plugin's defaults: a
#      warning at 8 source files per directory and the limit at 13
#
# What is measured: the language's source files, minus test files, generated
# files and the directories the language block excludes. A directory count
# also leaves out the files the linter table names (an index module, a package
# marker, generated stubs, stories). Code lines are the lines that keep code
# once comments are removed; a comment marker inside a string literal is code.
# In a git repository an ignored file is never measured or counted, and a
# --files run counts each directory it names in full. A file is over the limit
# when its count is above it; a directory is in the warning zone at the
# warning size and over the limit at the limit.
#
# doctor: the rules are the ones the recommended config enables, as the
# installed linter resolves it, beyond the linter's default set, and the
# default rules the config names that the repository does not run. Each row
# has a state: agreed, runs, missing, limit looser or limit stricter (the
# repository's setting lets more code pass, or less, than the recommended
# one), options differ (the two settings differ in a way that is not one
# limit), named (the rule is named outside comments in the repository's
# config; the linter was not asked), or cannot verify, with the reason (the
# linter is not installed, or rejects a config). A row of rule "-" that cannot
# verify is about the whole linter: the doctor cannot check it. A row of a named
# rule that cannot verify is about that rule only: the installed linter does not
# report its setting, and the other rows of the linter stay. recommended and current are
# the setting as the linter reports it; where the linter cannot report it, they
# are "see <file>: <key>", the place a reader looks the value up; "-" is no
# setting. source is "linter" when the linter said whether the rule runs, and
# "presence check" when the rule was found by name. A linter output the doctor
# cannot read is "cannot verify", never an empty list. A "doctor:" line per
# language says which config was compared, and which linter binary ran. When
# the linter's own config check cannot run (for example, with no network for
# its schema), a "doctor:" line says that the linter did not check the config,
# with the linter's message, and the rows follow. The
# doctor runs a linter from PATH only, except a linter that a project installs
# in its node_modules: that check runs the project's own copy, which loads the
# project's config file. A linter that reads its config per directory gets one
# source file to resolve its settings for: a file with no config of the
# linter in a directory between the file and the project root (a shared file,
# such as a package manifest, counts only with the linter's section). When
# each file has such a nearer config, a "doctor:" line names the one of the
# file the doctor took. When a config the doctor compares is outside the git
# work tree of the project (in the home directory, for example), a "doctor:"
# line names it: "the linter reads <path>, outside this repository". Outside a
# git work tree, the doctor does not check this.
#
# The agreement record is the file .ldd-lint.yaml, which the lint-setup skill
# writes. Its key "agreed" lists one item per rule the team agreed to keep. An
# item is one double-quoted YAML scalar: "<linter> <rule> = <value> | <reason>".
# A backslash and a quote in it are escaped. The value is the setting as the
# doctor shows it in current, or "off", or "org" (the organization owns it).
# The script also reads an item in single quotes ('' is a quote) or a plain
# item. A list skips blank lines and comment lines, and ends at the next key.
# Each other line under a key gives one warning on stderr, with the file and
# the line number, and is ignored; doctor --brief prints no warning. The
# keys "lint_config" and "lint_fingerprint" hold the config files the agreement
# was made against, and the key "linters" names the linters the setup covers:
#   lint_config       "<linter> <path>": the doctor compares that file for that
#                     linter, in place of the repository's own config, and the
#                     linter's own config check reads it too. --config overrides
#                     it. The doctor ignores an item of a linter the run does not
#                     report. An item whose path is not a file gives that linter
#                     one row, "cannot verify: the agreed config <path> does not
#                     exist".
#   lint_fingerprint  "<linter> <path> <hash>", for a linter that reports no
#                     setting: when the hash of the file is not the one in the
#                     item, or the file is gone, the doctor prints
#                     "doctor: <path> changed since the setup was agreed" on
#                     stderr, once per file. It ignores an item of a linter the
#                     run does not report, and an item of a linter that reports
#                     its settings: the rows of that linter show a changed value.
#   error_convention  "<language> <part> <value>", the house convention of R13
#                     that the setup recorded, per language (two languages can
#                     share one record): errors (the error package or library),
#                     wrap (the wrapper), logger, and policy (fail, retry or
#                     degrade). The doctor warns about a policy item with
#                     another value.
#   layers            "<role> <path>", role core, adapter or edge: the layer
#                     map of R13. A path is a directory or a file; a unit is in
#                     it when the unit is the path or lies below it.
#   infrastructure    "<module>", a module the setup classified as
#                     infrastructure; an import is that module or below it
#                     ("/" or "." after the name), whatever its origin: a
#                     repository-owned SDK can be infrastructure too
#   boundary_debt     "<unit> <module>", an import of infrastructure in the
#                     core that the team tracks as work. When the record has a
#                     core path and an infrastructure item, the doctor prints
#                     "doctor: <unit> imports <module>, infrastructure, in the
#                     core (R13 I2); the layer map was agreed without it" on
#                     stderr, once per unit and module, for each import that
#                     no boundary_debt item names.
#   boundary_rules    "<rule> = <off|org> | <reason>", a rule that the setup
#                     derived from the layer map and the team declined; the
#                     doctor does not read it.
#   linters           "<linter>", one item per linter the setup covers, also a
#                     linter with no item in another key (a setup that took every
#                     recommended value has none). doctor --brief counts the rows
#                     of these linters, and of the linters that an item of the
#                     other keys names.
# A path in a record line is relative to the project root, also for a file
# above it ("../"), so the line reads the same in every clone.
#
# The doctor gives a row the state agreed when its rule is agreed and the
# agreed value is org, or:
#   a linter that reports settings: the rule runs and current equals the
#     agreed value, or the rule is missing and agreed off
#   a linter that reports no setting (it says only which rules run): the rule
#     runs and is agreed at any value but off, or it is missing and agreed off
# A row with another value keeps its state, and its current gains
# "; agreed: <value>". A row that cannot verify is never agreed.
#
# The doctor warns on stderr about an item of "agreed" whose linter the run
# reports with rows and whose rule has no row; it ignores that item. It does not
# warn about an item of a linter the run does not report, or of a linter that
# cannot verify. The warning does not change the exit code.
#
# agree prints, on stdout, one record line for the skill to copy into
# .ldd-lint.yaml unchanged. Each line is one escaped item:
#   agree --linter <l> --rule <r> --decision <d> --reason <text>
#       "<l> <r> = <value> | <reason>", where the value is the doctor's current
#       setting of that rule (current), off or org; every " | " in the reason
#       becomes " / ". It reads the doctor's rows, so the rule must have one.
#       A rule in the state missing has no setting: only off is accepted.
#   agree --fingerprint
#       "<linter> <path> <hash>" for each config file the doctor compared, of
#       each linter that reports no setting; a linter that reports its settings
#       gets no line. The hash is git hash-object of the file, else the first
#       field of cksum. When another file was chosen (--config or lint_config),
#       the repository's own config of that linter gets a line too, after the
#       chosen file's. A linter that reports no setting and has no config file
#       compared gets a note on stderr and no line
#   agree --lint-config <linter> <path>
#       "<linter> <path>"; the linter must be one that this plugin checks, and
#       the path a file inside the git work tree of the project
#   agree --record <key> <text>
#       "<text>", one item of that key, checked first: error_convention takes
#       "<language> <part> <value>" with part errors, wrap, logger or policy, and a policy
#       of fail, retry or degrade; layers takes "<role> <path>" with role core,
#       adapter or edge and a path that exists under the root, written as the
#       import map writes it (no "./", no trailing "/"), or, for adapter and
#       edge, a glob that matches a file ("**/" any directories, "*" any text in
#       one name), such as features/**/store*.<ext>; infrastructure
#       takes one module name, which also covers the modules below it (a
#       trailing "$" names that module only, such as database/sql$);
#       boundary_debt takes "<unit> <module>" with a unit
#       that exists; boundary_rules takes "<rule> = <off|org> | <reason>", a
#       derived rule the team declined. It runs no linter, and it cannot combine with the other
#       agree options
#   agree --linters
#       "<linter>" for each linter this run reports and checked, one line each.
#       A linter whose row of rule "-" is cannot verify gets no line. When no linter
#       gets a line, a note on stderr says why, and the exit is 0. Each linter
#       left out gets a note on stderr. A language
#       left to another installed plugin gives no line. It takes no value, and
#       it cannot combine with the rule options, --fingerprint or --lint-config
# A linter that cannot verify gives no row and no config: agree with the rule
# options exits 2 when that linter cannot verify, and agree --fingerprint exits 2
# when any linter in scope cannot verify. Each names the cause. agree --linters
# leaves that linter out and exits 0. A named rule whose own row cannot verify
# blocks only that rule: agree with the rule options exits 2 for it, names the
# setting and says to upgrade the linter. The other forms of agree go on. A
# linter that reads a config outside the git work tree gets no line: agree with
# the rule options of that linter exits 2 and says to add a repository config
# first; agree --fingerprint and agree --linters leave that linter out, with a
# note on stderr, and go on for the other linters.
#
# doctor --brief prints the status nudge. It finds the projects itself: the
# root and each directory with a tracked .ldd-lint.yaml (a find outside git).
# A project gets no line and no linter run when its .ldd-lint.yaml has no
# "agreed" key, or when the record names no linter. For the other projects, it
# runs "doctor --tsv" there (with LDD_LINT_BRIEF_SCOPE=1 in its environment:
# that run lists the files of each language with a recommended config by
# extension, and finds no language of the other files, so the cost of a large
# repository stays small; its rows are the rows of a full run), and counts
# the rows of each linter that the record names: an item of linters, agreed,
# lint_fingerprint or lint_config. The other
# linters belong to a plugin whose setup did not run. It prints one line per
# project when the doctor finds a difference:
#   ⚙️ Lint setup (<dir>): 1 rule differs from what the team agreed — run /ldd-setup
#   ⚙️ Lint setup (<dir>): <n> rules differ from what the team agreed — run /ldd-setup
#   ⚙️ Lint setup (<dir>): the linter cannot check this project — run /ldd-setup
# <dir> is "." for the root and "<path>/" for a project below it. Each of these
# is one difference:
#   a row in the state missing or limit looser that is not agreed
#   a row of any state whose agreed value changed: its current ends in
#     "; agreed: <value>"
#   a config file that changed since the setup was agreed
#   an import of infrastructure in the core that the layer map was agreed
#     without
# A row of rule "-" that cannot verify, for a cause that is the same in every
# clone (the linter rejects the config, the agreed config is gone), gives the
# last line in place of a count. A linter that is not installed on this machine,
# or not on PATH, gives no line: the line is about the team's setup, not one
# machine. The states runs, agreed, limit stricter, options differ and named,
# and a named rule that cannot verify, are no difference. A
# project whose doctor exits 2 or 3, or fails, gets no line. Only the lines
# print. --brief takes no --config and no --files, and always exits 0.
#
# The generic plugin's doctor leaves a language to the plugin written for it
# when that plugin is installed: it prints
#   doctor: <language> — <plugin> is installed and checks this language; run /<prefix>-setup
# and gives that language no row, no config and no agree line. The other plugins
# check their own language and never skip one this way.
#
# Exit codes:
#   0  measured, with or without findings; doctor --brief always
#   2  a usage error; a --files list that does not exist; a --config that is
#      not a file, or that meets a run with two or more linters and no
#      --linter; a --linter that names no linter of the run; a .ldd-lint.yaml
#      value that is not a positive integer; a doctor run with no language the
#      plugin recommends a config for (inconclusive, never silently clean); an
#      agree line the script cannot write: no doctor row for the rule, a
#      linter or a rule that cannot verify, a config outside the git work
#      tree, a --lint-config linter that this plugin does not check, a path
#      that is not a file
#   3  a doctor run where the generic plugin left every language in scope to an
#      installed plugin written for it (nothing to research)
#
# Uses only POSIX-portable tools plus git when the root is a repository:
# grep, sed, awk, sort, find, head.

set -u

SCRIPT_NAME="ldd-lint"
PLUGIN_NAME="linter-driven-development"
DEFAULT_FILE_MAX_LINES=450
DEFAULT_PACKAGE_WARN_FILES=8
DEFAULT_PACKAGE_MAX_FILES=13
OVERRIDE_FILE=".ldd-lint.yaml"
ROOT="$(pwd)"
FILES_LIST=""
TSV=0
OVER_LIMIT=0
BY_FILE=0
MEASURE_HELD=0
OPT_GLOB=""
OPT_TEST_RE=""
SUBCOMMAND=""
AGREE_LINTER=""
AGREE_RULE=""
AGREE_DECISION=""
AGREE_REASON=""
AGREE_FINGERPRINT=0
AGREE_LINTERS=0
AGREE_CONFIG_LINTER=""
AGREE_CONFIG_PATH=""
AGREE_RECORD_KEY=""
AGREE_RECORD_TEXT=""
AGREE_SET=""
LINTER_SET=0
OPT_CONFIG=""
CONFIG_LINTER=""
BRIEF=0

usage() { sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
die() { echo "$SCRIPT_NAME: $*" >&2; exit 2; }

# value <option> <remaining argument count> — a value-taking option needs one
value() { (( $2 >= 2 )) || die "$1 needs a value"; }

while (( $# > 0 )); do
  case "$1" in
    file-length|package-size|error-text|error-exposure|boundaries|doctor|agree) [[ -n "$SUBCOMMAND" ]] && die "one subcommand, got also: $1"; SUBCOMMAND="$1"; shift ;;
    --root)    value "$1" $#; ROOT="$2"; shift 2 ;;
    --files)   value "$1" $#; FILES_LIST="$2"; shift 2 ;;
    --tsv)     TSV=1; shift ;;
    --over-limit) OVER_LIMIT=1; shift ;;
    --by-file) BY_FILE=1; shift ;;
    --measure-held) MEASURE_HELD=1; shift ;;
    --linter)   value "$1" $#; AGREE_LINTER="$2"; LINTER_SET=1; shift 2 ;;
    --rule)     value "$1" $#; AGREE_RULE="$2"; AGREE_SET="$AGREE_SET $1"; shift 2 ;;
    --decision) value "$1" $#; AGREE_DECISION="$2"; AGREE_SET="$AGREE_SET $1"; shift 2 ;;
    --reason)   value "$1" $#; AGREE_REASON="$2"; AGREE_SET="$AGREE_SET $1"; shift 2 ;;
    --fingerprint) AGREE_FINGERPRINT=1; AGREE_SET="$AGREE_SET $1"; shift ;;
    --linters)     AGREE_LINTERS=1; AGREE_SET="$AGREE_SET $1"; shift ;;
    --lint-config) (( $# >= 3 )) || die "$1 needs a linter and a path"
                   AGREE_CONFIG_LINTER="$2"; AGREE_CONFIG_PATH="$3"; AGREE_SET="$AGREE_SET $1"; shift 3 ;;
    --record)  (( $# >= 3 )) || die "$1 needs a key and a text"
               AGREE_RECORD_KEY="$2"; AGREE_RECORD_TEXT="$3"; AGREE_SET="$AGREE_SET $1"; shift 3 ;;
    --config)  value "$1" $#; OPT_CONFIG="$2"; shift 2 ;;
    --brief)   BRIEF=1; shift ;;
    --glob)    value "$1" $#; OPT_GLOB="$2"; shift 2 ;;
    --test-re) value "$1" $#; OPT_TEST_RE="$2"; shift 2 ;;
    -h|--help) usage ;;
    *)         die "unknown argument: $1 (see --help)" ;;
  esac
done
[[ -n "$SUBCOMMAND" ]] || die "name a subcommand: file-length, package-size, error-text, error-exposure, boundaries, doctor or agree (see --help)"
[[ -z "$AGREE_SET" || "$SUBCOMMAND" == agree ]] || die "only agree takes:$AGREE_SET"
[[ -z "$OPT_CONFIG" || "$SUBCOMMAND" == doctor || "$SUBCOMMAND" == agree ]] || die "only doctor and agree take --config"
(( ! LINTER_SET )) || [[ "$SUBCOMMAND" == agree || ( "$SUBCOMMAND" == doctor && -n "$OPT_CONFIG" ) ]] \
  || die "only agree, and doctor with --config, take --linter"
(( ! BRIEF )) || [[ "$SUBCOMMAND" == doctor ]] || die "only doctor takes --brief"
(( ! OVER_LIMIT )) || [[ "$SUBCOMMAND" == package-size ]] || die "only package-size takes --over-limit"
(( ! BY_FILE )) || [[ "$SUBCOMMAND" == boundaries ]] || die "only boundaries takes --by-file"
(( ! MEASURE_HELD )) || [[ "$SUBCOMMAND" == file-length ]] || die "only file-length takes --measure-held"
(( ! BRIEF )) || [[ -z "$OPT_CONFIG$FILES_LIST" ]] || die "--brief takes no --config or --files"
[[ -d "$ROOT" ]] || die "not a directory: $ROOT"
if [[ -n "$FILES_LIST" ]]; then
  [[ -f "$FILES_LIST" ]] || die "no such file list: $FILES_LIST"
  [[ "$FILES_LIST" == /* ]] || FILES_LIST="$(pwd)/$FILES_LIST"
fi
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
SETUP_DIR="$(cd "$(dirname "$0")/.." && pwd)/setup"
cd "$ROOT" || exit 2
ROOT=$(pwd)
[[ -z "$OPT_CONFIG" || -f "$OPT_CONFIG" ]] || die "--config: not a file: $OPT_CONFIG"

# ==================== language table ====================
# How a file's language is told, and which plugin owns a language. The same
# table is rendered into every plugin, so two plugins that split one scope
# agree on every file. The language block below says which of these ids this
# plugin reviews itself; the rest are routed to the plugin that owns them.
# residue-exempt: the table names every language's extension and plugin on
# purpose, the same in every rendering.
#
#   lang_of_path <path>       the language id of a source file, by extension:
#                             "custom" for a file matching --glob (then nothing
#                             else is a source file), "other" for a code file
#                             of a language with no row of its own (the
#                             generic plugin reviews it), "" for a file that is
#                             not source (a manifest, a doc, a build file, data)
#   dedicated_plugin_for <id> the plugin written for that language, or ""
#   GENERIC_PLUGIN            the plugin that reviews any language
#   plugin_cmd_prefix <name>  the prefix of that plugin's commands, as in
#                             /<prefix>-setup
#   installed_plugin_dir <n>  the folder of plugin <n> that this session can
#                             use, or "" when there is none
#   plugin_absence_reason <n> why installed_plugin_dir found no folder
GENERIC_PLUGIN='linter-driven-development'

# A .h header is C++ when the repository has C++ sources, C otherwise.
HEADER_LANG=""
header_lang() {
  [[ -n "$HEADER_LANG" ]] && { printf '%s' "$HEADER_LANG"; return; }
  if { git ls-files -- '*.cpp' '*.cc' '*.cxx' '*.hpp' 2>/dev/null || find . -type f \( -name '*.cpp' -o -name '*.cc' -o -name '*.cxx' -o -name '*.hpp' \) -not -path './.git/*' 2>/dev/null; } | head -1 | grep -q .; then
    HEADER_LANG=cpp
  else
    HEADER_LANG=c
  fi
  printf '%s' "$HEADER_LANG"
}

lang_of_path() {
  local b="${1##*/}"
  if [[ -n "${OPT_GLOB:-}" ]]; then
    case "$b" in $OPT_GLOB) printf 'custom' ;; esac
    return 0
  fi
  case "$b" in
    *.go)                                   printf 'go' ;;
    *.py)                                   printf 'python' ;;
    *.d|*.di)                               printf 'd' ;;
    *.rs)                                   printf 'rust' ;;
    *.c)                                    printf 'c' ;;
    *.h)                                    header_lang ;;
    *.cpp|*.cc|*.cxx|*.hpp|*.hh|*.hxx)      printf 'cpp' ;;
    *.java)                                 printf 'java' ;;
    *.kt|*.kts)                             printf 'kotlin' ;;
    *.rb)                                   printf 'ruby' ;;
    *.sh|*.bash)                            printf 'shell' ;;
    *.ts|*.tsx)                             printf 'typescript' ;;
    *.js|*.jsx|*.mjs|*.cjs)                 printf 'javascript' ;;
    *.cs)                                   printf 'csharp' ;;
    # Code of a language with no row above. The list is explicit: an
    # extension on no list is not source, so data and docs stay out.
    *.php|*.swift|*.scala|*.sc|*.lua|*.sql|*.pl|*.pm|*.r|*.R|*.ex|*.exs|\
    *.erl|*.hrl|*.hs|*.ml|*.mli|*.clj|*.cljs|*.dart|*.groovy|*.gradle|\
    *.vb|*.fs|*.fsx|*.zig|*.nim|*.jl|*.ps1|*.psm1|*.m|*.mm|*.vue|*.svelte|\
    *.tf|*.proto|*.zsh|*.fish)              printf 'other' ;;
  esac
  return 0
}

dedicated_plugin_for() {
  case "$1" in
    go|python)              printf '%s-linter-driven-development' "$1" ;;
    typescript|javascript)  printf 'ts-react-linter-driven-development' ;;
  esac
  return 0
}

plugin_cmd_prefix() {
  case "$1" in
    go-linter-driven-development)        printf 'go-ldd' ;;
    python-linter-driven-development)    printf 'py-ldd' ;;
    ts-react-linter-driven-development)  printf 'tsr-ldd' ;;
    *)                                   printf 'ldd' ;;
  esac
  return 0
}

# _json_top_name <file>: the top-level "name" string of a JSON object, for a
# run without jq. It reads the file in any layout, and skips a "name" inside a
# nested object.
_json_top_name() {
  awk 'BEGIN { RS = "\001" } {
    n = length($0); depth = 0; key = ""; want = 0; i = 1
    while (i <= n) {
      c = substr($0, i, 1)
      if (c == "\"") {
        str = ""; j = i + 1
        while (j <= n) {
          d = substr($0, j, 1)
          if (d == "\\") { str = str substr($0, j, 2); j += 2; continue }
          if (d == "\"") break
          str = str d; j++
        }
        if (want) { print str; exit }
        key = (depth == 1) ? str : ""; i = j + 1; continue
      }
      if (c == ":") want = (depth == 1 && key == "name")
      else if (c == "{" || c == "[") { depth++; want = 0 }
      else if (c == "}" || c == "]") { depth--; want = 0 }
      else if (c == ",") { key = ""; want = 0 }
      i++
    }
  }' "$1"
}
# How a plugin is found, in this order:
#   1. LDD_PLUGIN_DIRS, a ":"-separated list of absolute plugin folders (the
#      folders a session loads with "claude --plugin-dir"): the first folder
#      whose .claude-plugin/plugin.json has the name <n>. A relative folder
#      does not count: the scripts run from --root, not from the caller's
#      folder.
#   2. The installed-plugins file (LDD_INSTALLED_PLUGINS names another file):
#      the first entry for <n> that has an installPath, has the scope "user"
#      or the scope "project" or "local" with a projectPath that holds $ROOT,
#      and that the settings do not disable. The settings are the user file
#      (LDD_USER_SETTINGS names another one; none when LDD_INSTALLED_PLUGINS
#      is set and LDD_USER_SETTINGS is not), then $ROOT/.claude/settings.json,
#      then $ROOT/.claude/settings.local.json; the last one that names the
#      entry decides.
# Step 2 needs jq (LDD_JQ names another binary). Without jq, the first entry
# of the file counts, with no scope or settings check, and the file must have
# one key per line, as Claude Code writes it.
_plugin_lookup() {
  local name="$1" root="${ROOT:-$(pwd)}" jq="${LDD_JQ:-jq}" d n
  command -v "$jq" >/dev/null 2>&1 || jq=""
  while IFS= read -r d; do
    [[ "$d" == /* && -f "$d/.claude-plugin/plugin.json" ]] || continue
    if [[ -n "$jq" ]]; then n=$("$jq" -r '.name // ""' "$d/.claude-plugin/plugin.json" 2>/dev/null)
    else n=$(_json_top_name "$d/.claude-plugin/plugin.json"); fi
    if [[ "$n" == "$name" ]]; then printf 'dir\t%s\n' "$(cd "$d" && pwd)"; return 0; fi
  done < <(printf '%s\n' "${LDD_PLUGIN_DIRS:-}" | tr ':' '\n')
  local f="${LDD_INSTALLED_PLUGINS:-$HOME/.claude/plugins/installed_plugins.json}"
  [[ -f "$f" ]] || { printf 'why\t%s\n' "$name is not installed (no $f)"; return 0; }
  if [[ -z "$jq" ]]; then
    d=$(awk -v key="\"$name@" '
      index($0, key) { if (/"installPath"/) exit; found = 1; next }
      found && /"[^"]*@[^"]*"[[:space:]]*:/ { exit }
      found && /"installPath"/ { sub(/^[^:]*:[ \t]*"/, ""); sub(/".*$/, ""); print; done = 1; exit }
      END { if (found && !done) print "-" }
    ' "$f")
    if [[ "$d" == "-" ]]; then printf 'why\t%s\n' "$name is listed with no installPath in $f"
    elif [[ -n "$d" ]]; then printf 'dir\t%s\n' "$d"
    elif grep -q "\"$name@" "$f"; then printf 'why\t%s\n' "$name is in $f, but without jq the file must have one key per line"
    else printf 'why\t%s\n' "$name is not listed in $f"; fi
    return 0
  fi
  local hits key path settings s v why=""
  # One line per entry: "dir TAB key TAB path" for an entry of this session,
  # else one "why" line.
  if ! hits=$("$jq" -r --arg n "$name@" --arg root "$root" '
    [(.plugins // {}) | to_entries[] | select(.key | startswith($n)) | .key as $k | .value[] | . + {key: $k}] as $all
    | [$all[] | select(.installPath != null and (.scope == "user"
          or ((.scope == "project" or .scope == "local") and .projectPath != null
              and (.projectPath as $pp | $root == $pp or ($root | startswith($pp + "/"))))))] as $here
    | if ($here | length) > 0 then $here[] | "dir\t\(.key)\t\(.installPath)"
      elif ($all | length) > 0 then "why\t" + ([
          ([$all[] | select(.installPath == null)] | select(length > 0) | "listed with no installPath"),
          ([$all[] | select(.installPath != null and (.scope == "project" or .scope == "local") and .projectPath != null) | .projectPath]
            | select(length > 0) | "listed only for another project (\(join(", ")))"),
          ([$all[] | select(.installPath != null and (.scope == "project" or .scope == "local") and .projectPath == null)]
            | select(length > 0) | "listed for a project with no projectPath"),
          ([$all[] | select(.installPath != null and .scope != "user" and .scope != "project" and .scope != "local") | .scope // "none"]
            | unique | select(length > 0) | "listed with an unknown scope (\(join(", ")))")
        ] | join("; "))
      else "why\tnot listed" end' "$f" 2>&1); then
    printf 'why\t%s\n' "$name: jq cannot read $f: ${hits##*$'\n'}"; return 0
  fi
  case "$hits" in
    "") printf 'why\t%s\n' "$name: $f is empty"; return 0 ;;
    why*) printf 'why\t%s %s in %s\n' "$name is" "${hits#why	}" "$f"; return 0 ;;
  esac
  if [[ -n "${LDD_USER_SETTINGS+x}" ]]; then settings="$LDD_USER_SETTINGS"
  elif [[ -n "${LDD_INSTALLED_PLUGINS:-}" ]]; then settings=""
  else settings="$HOME/.claude/settings.json"; fi
  while IFS=$'\t' read -r _ key path; do
    v="" d=""
    for s in "$settings" "$root/.claude/settings.json" "$root/.claude/settings.local.json"; do
      [[ -n "$s" && -f "$s" ]] || continue
      n=$("$jq" -r --arg k "$key" '.enabledPlugins[$k] | if . == null then "" else tostring end' "$s" 2>/dev/null) || continue
      [[ -n "$n" ]] && { v="$n"; d="$s"; }
    done
    if [[ "$v" != "false" ]]; then printf 'dir\t%s\n' "$path"; return 0; fi
    why="${why:-$name is disabled in $d}"
  done <<< "$hits"
  printf 'why\t%s\n' "$why"
}
installed_plugin_dir() { _plugin_lookup "$1" | awk -F'\t' '$1 == "dir" { print $2 }'; }
plugin_absence_reason() { _plugin_lookup "$1" | awk -F'\t' '$1 == "why" { print $2 }'; }
# ================== end language table ==================

# ==================== language block: any language ====================
# Everything language-specific the review scripts need. The driver calls only
# the LANG_* variables and lang_* functions defined here. This is the generic
# plugin's block: one row per language the language table above names, so a
# group of any of them is reviewed here when no plugin written for that
# language is installed. Which file is which language is the table, shared by
# every plugin; this block only says how each language writes a comment, a
# suppression directive and a test file.
#
# Contract:
#   LANG_NATIVE         the language ids this plugin reviews itself; a group of
#                       any other id is routed to the plugin that owns it
#   lang_configure <id> sets the variables below for that id; "custom" is the
#                       --glob override: a language the table does not know,
#                       reviewed with the broad row at the end; "other" is a
#                       code file the table lists with no row of its own,
#                       reviewed with the same broad row;
#                       exit 2 for an id this block has no row for
#   LANG_EXCLUDE_RE     ERE over a relative path: never reviewed
#   LANG_OUTPUT_RE      ERE over a relative path: build output unless git keeps the
#                       file; empty when the language has no such folder
#   LANG_SUPPRESS_RE    ERE: a lint-suppression directive on a source line
#   LANG_COMMENT_RE     ERE: a source line that carries a comment (bracket
#                       expressions, no backslashes: the driver hands it to
#                       awk -v, which eats `\*` under gawk)
#   LANG_DIRECTIVE_RE   ERE: a comment line that is a directive, not prose
#   LANG_GENERATED_RE   ERE: a marker in a file's head that says it is generated
#   lang_is_test <path> exit 0 iff the path is a test file (--test-re overrides)
LANG_NATIVE="go python d rust c cpp java kotlin ruby shell typescript javascript csharp other custom"
LANG_ID=""

lang_configure() {
  LANG_ID="$1"
  LANG_OUTPUT_RE=''
  LANG_GENERATED_RE='Code generated .* DO NOT EDIT|DO NOT EDIT|@generated|automatically generated|Generated by'
  case "$1" in
    go)
      LANG_EXCLUDE_RE='(^|/)(vendor|\.git|testdata)/'
      LANG_SUPPRESS_RE='//nolint'
      LANG_COMMENT_RE='//'
      LANG_DIRECTIVE_RE='//(go:|nolint| Output:|line |export |extern )'
      ;;
    python)
      LANG_EXCLUDE_RE='(^|/)(\.venv|venv|\.git|node_modules|__pycache__|\.tox)/'
      LANG_OUTPUT_RE='(^|/)(build|dist)/'
      LANG_SUPPRESS_RE='#\s*(noqa|pylint:\s*disable|type:\s*ignore|ty:\s*ignore)'
      LANG_COMMENT_RE='(#|""")'
      LANG_DIRECTIVE_RE='#\s*(noqa|type:|ty:|pragma|fmt:|pylint:|ruff:|isort:|!)|>>>'
      ;;
    d)
      # D comments: // line, /* block */ and /+ nested +/. D-Scanner's
      # suppression is a comment: // @suppress(dscanner.<check>). A file's
      # inline `unittest` blocks test the production code beside them and keep
      # the file a production file; a test file is one under a test directory
      # or named *_test.d.
      LANG_EXCLUDE_RE='(^|/)(\.git|\.dub|vendor)/'
      LANG_SUPPRESS_RE='@suppress\('
      LANG_COMMENT_RE='(//|/[*]|/[+])'
      LANG_DIRECTIVE_RE='@suppress\(|dfmt (on|off)|#!'
      ;;
    rust)
      LANG_EXCLUDE_RE='(^|/)(\.git|target|vendor)/'
      LANG_SUPPRESS_RE='#!?\[allow\('
      LANG_COMMENT_RE='(//|/[*])'
      LANG_DIRECTIVE_RE='rustfmt::skip|clippy::'
      ;;
    c|cpp)
      LANG_EXCLUDE_RE='(^|/)(\.git|third_party|vendor)/'
      LANG_SUPPRESS_RE='NOLINT|cppcheck-suppress|#pragma (warning\s*\(\s*disable|GCC diagnostic ignored|clang diagnostic ignored)'
      LANG_COMMENT_RE='(//|/[*])'
      LANG_DIRECTIVE_RE='NOLINT|cppcheck-suppress|clang-format (on|off)|IWYU'
      ;;
    java|kotlin)
      LANG_EXCLUDE_RE='(^|/)(\.git|target|\.gradle)/'
      LANG_OUTPUT_RE='(^|/)build/'
      LANG_SUPPRESS_RE='@Suppress(Warnings)?\(|NOSONAR|noinspection|CHECKSTYLE:OFF|ktlint-disable|detekt:'
      LANG_COMMENT_RE='(//|/[*])'
      LANG_DIRECTIVE_RE='noinspection|CHECKSTYLE|NOSONAR|@formatter:|ktlint-|detekt:'
      ;;
    ruby)
      LANG_EXCLUDE_RE='(^|/)(\.git|vendor/bundle|tmp)/'
      LANG_SUPPRESS_RE='rubocop:disable|steep:ignore'
      LANG_COMMENT_RE='(#|=begin)'
      LANG_DIRECTIVE_RE='rubocop:|frozen_string_literal|encoding:|#!'
      ;;
    shell)
      LANG_EXCLUDE_RE='(^|/)(\.git)/'
      LANG_SUPPRESS_RE='shellcheck disable'
      LANG_COMMENT_RE='#'
      LANG_DIRECTIVE_RE='shellcheck|#!'
      ;;
    typescript|javascript)
      LANG_EXCLUDE_RE='(^|/)(\.git|node_modules|dist)/'
      LANG_SUPPRESS_RE='eslint-disable|@ts-(ignore|expect-error|nocheck)|biome-ignore'
      LANG_COMMENT_RE='(//|/[*])'
      LANG_DIRECTIVE_RE='eslint-|@ts-|prettier-ignore|biome-ignore|/// *<reference|#!'
      ;;
    csharp)
      LANG_EXCLUDE_RE='(^|/)(\.git|bin|obj)/'
      LANG_SUPPRESS_RE='#pragma warning disable|\[SuppressMessage'
      LANG_COMMENT_RE='(//|/[*])'
      LANG_DIRECTIVE_RE='ReSharper|#pragma'
      ;;
    other|custom)
      # A language with no row of its own: every common comment marker and
      # suppression spelling, so the review needs no row per language.
      LANG_EXCLUDE_RE='(^|/)(vendor|\.git|node_modules|\.venv|target)/'
      LANG_OUTPUT_RE='(^|/)(build|dist)/'
      LANG_SUPPRESS_RE='nolint|noqa|pylint:\s*disable|eslint-disable|#\[allow\(|@SuppressWarnings|type:\s*ignore|NOSONAR|rubocop:disable|shellcheck disable'
      LANG_COMMENT_RE='(//|#|/[*]|--|""")'
      LANG_DIRECTIVE_RE='//go:|nolint|#\s*(noqa|type:|pragma|!)|eslint-|@ts-|pragma'
      ;;
    *) return 2 ;;
  esac
  return 0
}

lang_is_test() {
  [[ -n "${OPT_TEST_RE:-}" ]] && { printf '%s\n' "$1" | grep -qE -- "$OPT_TEST_RE"; return; }
  case "$LANG_ID" in
    go) [[ "$1" == *_test.go ]] ;;
    python)
      case "$1" in
        *_test.py|test_*.py|*/test_*.py|conftest.py|*/conftest.py|tests/*|*/tests/*) return 0 ;;
      esac
      return 1 ;;
    d)
      case "$1" in
        *_test.d|test/*|*/test/*|tests/*|*/tests/*|testing/*|*/testing/*) return 0 ;;
      esac
      return 1 ;;
    rust)
      case "$1" in
        *_test.rs|tests/*|*/tests/*|benches/*|*/benches/*) return 0 ;;
      esac
      return 1 ;;
    java|kotlin)
      case "$1" in
        *Test.java|*Tests.java|*IT.java|*Test.kt|*Tests.kt|src/test/*|*/src/test/*|src/*Test/*|*/src/*Test/*) return 0 ;;
      esac
      return 1 ;;
    ruby)
      case "$1" in
        *_spec.rb|*_test.rb|spec/*|*/spec/*|test/*|*/test/*) return 0 ;;
      esac
      return 1 ;;
    csharp)
      case "$1" in
        *Test.cs|*Tests.cs|*.Tests/*|*/*.Tests/*|test/*|*/test/*|tests/*|*/tests/*) return 0 ;;
      esac
      return 1 ;;
    *)
      case "$1" in
        *_test.*|*.test.*|*.spec.*|*Test.*|test_*|*/test_*|test/*|*/test/*|tests/*|*/tests/*|spec/*|*/spec/*|__tests__/*|*/__tests__/*) return 0 ;;
      esac
      return 1 ;;
  esac
}
# ================== end language block: any language ==================

# ==================== skipped paths ====================
# Which source files are never reviewed or measured, and why. The same in every
# plugin's scripts. LANG_EXCLUDE_RE names paths that are never the
# repository's own code. LANG_OUTPUT_RE names folders that hold build output in
# many repositories and source in others, so git decides: a file that git tracks
# or does not ignore is source.
#
#   load_git_ignored    reads paths on stdin, once, before the first skip_reason;
#                       one git call answers for all of them
#   skip_reason <path>  prints why the path is skipped; exit 1, and no text,
#                       when it is not
ASK_GIT=0
GIT_IGNORED=""
load_git_ignored() {
  ASK_GIT=0; GIT_IGNORED=""
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 0
  ASK_GIT=1
  GIT_IGNORED=$(git -c core.quotepath=off check-ignore --stdin 2>/dev/null)
  return 0
}

skip_reason() {
  if [[ "$1" =~ $LANG_EXCLUDE_RE ]]; then
    printf 'a dependency, tool or generated path: %s' "$(printf '%s' "${BASH_REMATCH[0]}" | sed 's|^/||; s|/$||')"
    return 0
  fi
  [[ -n "$LANG_OUTPUT_RE" && "$1" =~ $LANG_OUTPUT_RE ]] || return 1
  if (( ! ASK_GIT )); then printf 'build output folder, no git to ask'; return 0; fi
  case $'\n'"$GIT_IGNORED"$'\n' in
    *$'\n'"$1"$'\n'*) printf 'build output that git ignores'; return 0 ;;
  esac
  return 1
}
# ================== end skipped paths ==================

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

# ---------- output ----------
# A threshold line is for the reader of the report; with --tsv the rows are
# the output and the threshold lines go to stderr.
say() { if (( TSV )); then printf '%s\n' "$*" >&2; else printf '%s\n' "$*"; fi; }
finding() { # <path> <message>
  if (( TSV )); then printf '%s\t0\t%s\n' "$1" "$2"; else printf '%s: %s\n' "$1" "$2"; fi
}
finding_at() { # <path> <line> <message>
  if (( TSV )); then printf '%s\t%s\t%s\n' "$1" "$2" "$3"; else printf '%s:%s: %s\n' "$1" "$2" "$3"; fi
}

# ---------- the repository override ----------
# override <key> — the key's value in .ldd-lint.yaml, "" when absent; a value
# that is not a positive integer ends the run, because the file is the
# repository's own statement of its limits.
override() {
  [[ -f "$OVERRIDE_FILE" ]] || return 0
  local v
  v=$(awk -v k="$1" -v q="'" '
    { line = $0; sub(/#.*/, "", line) }
    line ~ "^[[:space:]]*" k "[[:space:]]*:" {
      sub("^[[:space:]]*" k "[[:space:]]*:[[:space:]]*", "", line)
      gsub("[\"" q "[:space:]]", "", line)
      print line; exit
    }' "$OVERRIDE_FILE")
  [[ -z "$v" ]] && return 0
  [[ "$v" =~ ^[0-9]+$ ]] && (( v > 0 )) || die "$OVERRIDE_FILE: $1 must be a positive integer, got: $v"
  printf '%s' "$v"
}

# ---------- the agreement record ----------
# The record is the flat lists of .ldd-lint.yaml; this script reads no other
# structure from it. An item is one double-quoted scalar on a line "- ".

# record_has <key> — exit 0 when the record has the key, with items or as "[]"
record_has() {
  [[ -f "$OVERRIDE_FILE" ]] && grep -qE -- "^$1[[:space:]]*:" "$OVERRIDE_FILE"
}

# record_items <key> — each item of the key's list, unquoted and unescaped,
# one per line; nothing when the key or the file is absent. An item is a line
# "- <value>", with or without an indent. The value is double-quoted, with a
# backslash that escapes the next character; or single-quoted, with '' for a
# quote; or plain, up to a " #" comment. The list skips blank lines and comment
# lines, and ends at the next line that starts in column 0 and is not an item:
# the next key. A "#" inside the quotes is data. Each other line under the key
# gives one warning on stderr, with the file and the line number, and is
# ignored. With LINT_TMP set, a run warns once per key.
record_items() {
  [[ -f "$OVERRIDE_FILE" ]] || return 0
  local warn=1 mark=""
  if [[ -n "${LINT_TMP:-}" ]]; then
    mark="$LINT_TMP/warned.$1"
    [[ -e "$mark" ]] && warn=0
    : > "$mark"
  fi
  awk -v k="$1" -v w="$warn" -v q="'" '
    function skip(why) {
      if (w) print FILENAME " line " NR ": " why " of the list " k "; the line is ignored" | "cat 1>&2"
    }
    # item(rest) — the value of an item, or "\n" (no value) when the line is
    # not a whole item
    function item(s,   out, i, c, n) {
      c = substr(s, 1, 1); n = length(s); out = ""
      if (c == "\"") {
        for (i = 2; i <= n; i++) {
          c = substr(s, i, 1)
          if (c == "\\" && i < n) { out = out substr(s, ++i, 1); continue }
          if (c == "\"") break
          out = out c
        }
      } else if (c == q) {
        for (i = 2; i <= n; i++) {
          c = substr(s, i, 1)
          if (c == q && substr(s, i + 1, 1) == q) { out = out q; i++; continue }
          if (c == q) break
          out = out c
        }
      } else {
        sub(/[ \t]#.*$/, "", s); sub(/[ \t]+$/, "", s)
        if (s == "" || c == "#") return "\n"
        return s
      }
      if (i > n || substr(s, i + 1) !~ /^([ \t]+(#.*)?)?$/) return "\n"
      return out
    }
    BEGIN { cr = sprintf("%c", 13) }
    substr($0, length($0)) == cr { $0 = substr($0, 1, length($0) - 1) }
    on && /^[ \t]*$/ { next }
    on && /^[ \t]*#/ { next }
    on && /^[ \t]*-([ \t]|$)/ {
      rest = $0; sub(/^[ \t]*-[ \t]*/, "", rest)
      v = item(rest)
      if (v == "\n") skip("not a whole item"); else print v
      next
    }
    on && /^[ \t]/ { skip("not an item"); next }
    on { exit }
    $0 ~ "^" k "[ \t]*:" { on = 1 }
  ' "$OVERRIDE_FILE"
}

# record_linters — the linters the record names, one per line: each item of
# linters, and the first word of each item of agreed, lint_fingerprint and
# lint_config
record_linters() {
  { record_items linters; record_items agreed; record_items lint_fingerprint; record_items lint_config; } \
    | awk 'NF { print $1 }' | LC_ALL=C sort -u
}

# record_agreed <linter> <rule> — the agreed value of that rule, "" when the
# rule is not agreed. An item is "<linter> <rule> = <value> | <reason>": the
# rule runs to the first " = " and may hold a space; a reason may hold " | ",
# so the value ends at the first one.
record_agreed() {
  record_items agreed | LINTER="$1" RULE="$2" awk '
    {
      p = index($0, " = ")
      if (p == 0 || substr($0, 1, p - 1) != ENVIRON["LINTER"] " " ENVIRON["RULE"]) next
      v = substr($0, p + 3)
      q = index(v, " | ")
      print q ? substr(v, 1, q - 1) : v
      exit
    }'
}

# agreed_state <state> — exit 0 when a row in that state can turn agreed
agreed_state() {
  case "$1" in
    runs|missing|"limit looser"|"limit stricter"|"options differ"|named) return 0 ;;
  esac
  return 1
}

# agreed_by_value <state> <current> <value> — exit 0 when a row of a linter
# that reports settings is agreed: the value is org; or the rule is missing and
# agreed off; or the rule runs and the value equals current. A missing rule has
# the current "-", so an item agreed at "-" for a rule that ran never agrees it.
agreed_by_value() {
  [[ "$3" == org ]] && return 0
  if [[ "$1" == missing ]]; then [[ "$3" == off ]]; else [[ "$2" == "$3" ]]; fi
}

# agreed_by_name <state> <value> — exit 0 when a row of a linter that reports
# no setting is agreed: the value is org, or the rule is missing and agreed off,
# or the rule runs and is agreed at any value but off
agreed_by_name() {
  [[ "$2" == org ]] && return 0
  if [[ "$1" == missing ]]; then [[ "$2" == off ]]; else [[ "$2" != off ]]; fi
}

# agreed_row <linter> <rule> <state> <recommended> <current> — prints the
# row's state and current, as the record changes them, joined by a tab
agreed_row() {
  local v=""
  [[ -f "$OVERRIDE_FILE" ]] && v=$(record_agreed "$1" "$2")
  if [[ -z "$v" ]] || ! agreed_state "$3"; then printf '%s\t%s\n' "$3" "$5"; return 0; fi
  if lint_reports_settings "$1"; then
    agreed_by_value "$3" "$5" "$v" && { printf 'agreed\t%s\n' "$5"; return 0; }
  else
    agreed_by_name "$3" "$v" && { printf 'agreed\t%s\n' "$5"; return 0; }
  fi
  printf '%s\t%s; agreed: %s\n' "$3" "$5" "$v"
}

# record_line <text> — prints the text as one record item: a double-quoted
# scalar on a line "  - ", with a backslash and a quote escaped
record_line() {
  local t="$1"
  t=${t//\\/\\\\}; t=${t//\"/\\\"}
  printf '  - "%s"\n' "$t"
}

# ---------- doctor --brief ----------
# brief_projects — the projects of the run, one directory per line: the root,
# then each directory with a tracked record file
brief_projects() {
  printf '.\n'
  { if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
      git -c core.quotepath=off ls-files -- "*/$OVERRIDE_FILE"
    else
      find . -mindepth 2 -type f -name "$OVERRIDE_FILE" -not -path './.git/*' -not -path '*/node_modules/*' 2>/dev/null | sed 's|^\./||'
    fi
  } | sed 's|/[^/]*$||' | LC_ALL=C sort -u
}

# brief_line <dir> — the nudge line of one project; nothing when the project
# has no record, when the record names no linter, when its doctor does not exit
# 0, or when nothing differs. Only the rows of a linter that the record names
# count: the other linters belong to a plugin whose setup did not run. A linter
# that cannot verify counts only for a cause that is the same in every clone:
# a linter that is not installed on this machine gives no line. The
# changed-config count reads the doctor's own stderr line, so the text of that
# line and the pattern below stay equal.
brief_line() {
  local d="$1" out code differ cannot changed layers label what named err="$LINT_TMP/brief-err"
  (cd "$d" 2>/dev/null && record_has agreed) || return 0
  named=$(cd "$d" && record_linters 2>/dev/null | tr '\n' ' ')
  [[ -n "$named" ]] || return 0
  out=$(LDD_LINT_BRIEF_SCOPE=1 "$BASH" "$SELF" doctor --tsv --root "./$d" 2>"$err"); code=$?
  (( code == 0 )) || return 0
  differ=$(printf '%s\n' "$out" | NAMED="$named" awk -F'\t' '
    BEGIN { n = split(ENVIRON["NAMED"], a, " "); for (i = 1; i <= n; i++) named[a[i]] = 1; n = 0 }
    !($2 in named) { next }
    $4 == "missing" || $4 == "limit looser" || $6 ~ /; agreed: / { n++ }
    END { print n + 0 }')
  # a linter that cannot verify, for a cause that is the same in every clone
  cannot=0
  while IFS= read -r st; do
    lint_cannot_local "$st" || cannot=$(( cannot + 1 ))
  done < <(printf '%s\n' "$out" | NAMED="$named" awk -F'\t' '
    BEGIN { n = split(ENVIRON["NAMED"], a, " "); for (i = 1; i <= n; i++) named[a[i]] = 1 }
    ($2 in named) && $3 == "-" && $4 ~ /^cannot verify/ { print $4 }')
  changed=$(grep -c '^doctor: .* changed since the setup was agreed$' "$err")
  layers=$(grep -c '^doctor: .* the layer map was agreed without it$' "$err")
  differ=$(( differ + changed + layers ))
  label="$d"; [[ "$d" == . ]] || label="$d/"
  if (( cannot > 0 )); then
    what="the linter cannot check this project"
  elif (( differ == 1 )); then
    what="1 rule differs from what the team agreed"
  elif (( differ > 1 )); then
    what="$differ rules differ from what the team agreed"
  else
    return 0
  fi
  printf '⚙️ Lint setup (%s): %s — run /ldd-setup\n' "$label" "$what"
}

run_brief() {
  local d
  while IFS= read -r d; do brief_line "$d"; done < <(brief_projects)
  exit 0
}

# canonical_path <path> — a path as the import map writes it: no leading
# "./", no "//", no "/." segment, no trailing "/"; "." for the root
canonical_path() {
  local p="$1"
  while [[ "$p" == ./* ]]; do p=${p#./}; done
  while [[ "$p" == *//* ]]; do p=${p//\/\//\/}; done
  while [[ "$p" == */./* ]]; do p=${p//\/.\//\/}; done
  p=${p%/.}; p=${p%/}
  printf '%s' "${p:-.}"
}

# ---------- agree --record ----------
# run_agree_record — checks one item of a layer-map or convention key and
# prints it as a record line; exits 2 with the reason when the item is wrong
run_agree_record() {
  local k="$AGREE_RECORD_KEY" t="$AGREE_RECORD_TEXT" a b
  [[ "$AGREE_SET" == " --record" ]] || die "agree --record takes no other agree option"
  [[ "$t" != *$'\n'* && -n "${t// /}" ]] || die "agree --record $k: the text is empty or holds a line break"
  a=${t%% *}; b=""; [[ "$t" == *" "* ]] && b=${t#* }
  case "$k" in
    error_convention)
      # "<language> <part> <value>": one repository can hold several languages
      [[ "$a" =~ ^[a-z][a-z0-9-]*$ && "$b" == *" "* ]] \
        || die "agree --record error_convention: \"<language> <part> <value>\", got: $t"
      local part=${b%% *} val=${b#* }
      case "$part" in errors|wrap|logger|policy) ;; *) die "agree --record error_convention: the part is errors, wrap, logger or policy, got: $part" ;; esac
      [[ -n "${val// /}" ]] || die "agree --record error_convention: $part needs a value"
      [[ "$part" != policy ]] || case "$val" in fail|retry|degrade) ;; *) die "agree --record error_convention: the policy is fail, retry or degrade, got: $val" ;; esac ;;
    layers)
      case "$a" in core|adapter|edge) ;; *) die "agree --record layers: the role is core, adapter or edge, got: $a" ;; esac
      [[ -n "$b" ]] || die "agree --record layers: no such path under the root: (none)"
      b=$(canonical_path "$b")
      [[ "$b" != ../* && "$b" != .. && "$b" != /* ]] || die "agree --record layers: no such path under the root: $b"
      if [[ "$b" == *"*"* ]]; then
        # a glob of adapter or edge files inside a core package
        [[ "$a" != core ]] || die "agree --record layers: a glob names adapter or edge files, not core ones: $b"
        # a tracked file that is deleted from the working tree matches no glob
        { git ls-files -co --exclude-standard 2>/dev/null || find . -type f | sed 's|^\./||'; } \
          | while IFS= read -r f; do [[ -e "./$f" ]] && printf '%s\n' "$f"; done | awk -v g="$b" '
          BEGIN { r = ""; for (i = 1; i <= length(g); i++) { c = substr(g, i, 1)
            if (substr(g, i, 3) == "**/") { r = r "(.*/)?"; i += 2 } else if (c == "*") r = r "[^/]*"
            else if (index(".+?()[]{}^$|\\", c)) r = r "\\" c; else r = r c }; r = "^" r "$" }
          $0 ~ r { found = 1; exit } END { exit !found }' \
          || die "agree --record layers: the glob matches no file under the root: $b"
      else
        [[ -e "./$b" ]] || die "agree --record layers: no such path under the root: $b"
      fi
      t="$a $b" ;;
    infrastructure)
      [[ -z "$b" ]] || die "agree --record infrastructure: one module name, got: $t" ;;
    boundary_debt)
      [[ -n "$b" && "$b" != *" "* ]] || die "agree --record boundary_debt: \"<unit> <module>\", got: $t"
      a=$(canonical_path "$a")
      [[ "$a" != ../* && "$a" != /* && -e "./$a" ]] || die "agree --record boundary_debt: no such unit under the root: $a"
      t="$a $b" ;;
    boundary_rules)
      [[ "$t" =~ ^[^[:space:]].*\ =\ (off|org)\ \|\ [^[:space:]] ]] \
        || die "agree --record boundary_rules: \"<rule> = <off|org> | <reason>\", got: $t" ;;
    *) die "agree --record: the key is error_convention, layers, infrastructure, boundary_debt or boundary_rules, got: $k" ;;
  esac
  record_line "$t"
  exit 0
}
[[ "$SUBCOMMAND" != agree || -z "$AGREE_RECORD_KEY" ]] || run_agree_record

# ---------- the scope ----------
# SCOPE: one "id TAB path" line per source file the run measures. INVENTORY:
# the same for every source file of the repository, which a directory count
# reads, so a scoped run still counts a directory's files outside its list.
# Both come from git when the root is a repository, so an ignored file is in
# neither. Sorted, so two runs over one tree print the same thing.
list_repo() {
  if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    git ls-files -co --exclude-standard
  else
    find . -type f -not -path './.git/*' | sed 's|^\./||'
  fi
}

list_candidates() {
  if [[ -n "$FILES_LIST" ]]; then
    sed -e 's/ (not bundled:.*$//' -e 's|^\./||' "$FILES_LIST"
  else
    list_repo
  fi
}

# by_language — reads paths, prints "id TAB path" for this plugin's languages
by_language() {
  local f id
  while IFS= read -r f; do
    [[ -n "$f" && -f "$f" ]] || continue
    id=$(lang_of_path "$f")
    [[ -n "$id" ]] || continue
    # The "other" group holds many languages with different comment markers,
    # so its line counts and file counts are not reliable: never measured.
    [[ "$id" == other ]] && continue
    case " $LANG_NATIVE " in *" $id "*) ;; *) continue ;; esac
    printf '%s\t%s\n' "$id" "$f"
  done | LC_ALL=C sort -u
}

# list_by_extension <extensions> — the files of the repository whose names end
# in one of those extensions, as list_repo lists them
list_by_extension() {
  local e pats=() names=()
  for e in $1; do pats+=("*.$e"); names+=(-o -name "*.$e"); done
  if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    git ls-files -co --exclude-standard -- "${pats[@]}"
  else
    find . -type f -not -path './.git/*' \( "${names[@]:1}" \) | sed 's|^\./||'
  fi
}

# brief_scope — the scope of the doctor run of one --brief project: for each
# language of this plugin with a recommended linter config, every file whose
# name ends in one of its extensions, when one of them is a file. A full run
# finds the language of each file of the repository; this run asks git (or
# find) for the files of each extension. The languages and the sample files
# are the ones of a full run.
brief_scope() {
  local id exts alt f
  for id in $LANG_NATIVE; do
    [[ -n "$(lint_doctor_linter "$id")" ]] || continue
    exts=$(lint_doctor_extensions "$id")
    [[ -n "$exts" ]] || continue
    alt=$(printf '%s' "$exts" | tr ' ' '|')
    list_by_extension "$exts" | grep -E -- "[.]($alt)\$" | LC_ALL=C sort -u > "$LINT_TMP/brief-scope"
    while IFS= read -r f; do
      [[ -f "$f" ]] || continue
      awk -v id="$id" '{ print id "\t" $0 }' "$LINT_TMP/brief-scope"
      break
    done < "$LINT_TMP/brief-scope"
  done | LC_ALL=C sort -u
}

SCOPE=$(mktemp)
INVENTORY=$(mktemp)
LINT_TMP=$(mktemp -d)
trap 'rm -rf "$SCOPE" "$INVENTORY" "$LINT_TMP"' EXIT
(( ! BRIEF )) || run_brief
if [[ -n "${LDD_LINT_BRIEF_SCOPE:-}" && "$SUBCOMMAND" == doctor ]]; then
  brief_scope > "$SCOPE"
else
  list_candidates | by_language > "$SCOPE"
  if [[ -n "$FILES_LIST" ]]; then list_repo | by_language > "$INVENTORY"; else cp "$SCOPE" "$INVENTORY"; fi
fi
load_git_ignored < <(cat "$SCOPE" "$INVENTORY" | cut -f2)

# dir_of <path> — the directory part of a relative path, "." for a file at
# the root. A function, because bash 3.2 misreads a case pattern's ")" inside
# a process substitution.
dir_of() {
  case "$1" in
    */*) printf '%s\n' "${1%/*}" ;;
    *)   printf '.\n' ;;
  esac
}

# measured <path> — exit 0 when the file counts for this language: not a
# skipped path, not a test, not generated. Every path the script
# hands to find, head or awk starts with "./", and a directory is cut from a
# path by parameter expansion, so a name that starts with "-" is never read as
# an option.
measured() {
  skip_reason "$1" >/dev/null && return 1
  lang_is_test "$1" && return 1
  head -20 "./$1" 2>/dev/null | grep -qE -- "$LANG_GENERATED_RE" && return 1
  return 0
}

# ---------- file-length ----------
# code_lines <id> <path> — the lines that keep code after comments are removed
code_lines() {
  lint_strip_comments "$(lint_comment_style "$1")" "./$2" | awk '/[^ \t\r]/ { n++ } END { print n + 0 }'
}

# held_label <skip comments> <skip blanks> — what the held linter's count is
# of; "code lines" only when it skips comment-only and blank lines both
held_label() {
  if (( $1 && $2 )); then printf 'code lines'
  elif (( $1 )); then printf 'lines without comment lines'
  elif (( $2 )); then printf 'lines without blank lines'
  else printf 'lines'; fi
}

# held_lines <id> <path> <skip comments> <skip blanks> — the lines that count
# as the held linter counts: every line, less the comment-only lines when
# <skip comments> is 1 and less the blank lines when <skip blanks> is 1
held_lines() {
  awk -v sc="$3" -v sb="$4" '
    FNR == NR { raw[FNR] = ($0 ~ /[^ \t\r]/); next }
    { code = ($0 ~ /[^ \t\r]/)
      if (!raw[FNR]) { if (!sb) n++ }
      else if (!code) { if (!sc) n++ }
      else n++ }
    END { print n + 0 }' "./$2" <(lint_strip_comments "$(lint_comment_style "$1")" "./$2")
}

# run_held_file_length <id> <rule> — the repository's linter holds the limit
# and the review runs none: measure against the limit the config sets
run_held_file_length() {
  local id="$1" rule="$2" cfg="${2##* in }" max sc sb label src f n
  read -r max sc sb <<< "$(lint_file_length_setting "$id" "$rule")"
  if [[ "$max" != "-" ]]; then
    label=$(held_label "$sc" "$sb"); src="$rule"
    say "threshold: $id file length — held by $rule, limit $max $label; this script measured the files against that limit because the review runs no linter"
  else
    max="$DEFAULT_FILE_MAX_LINES"; sc=1; sb=1; label="code lines"; src="profile default"
    say "threshold: $id file length — held by $rule, but this script cannot read its limit from $cfg; it measured the files at the profile default ($max code lines) because the review runs no linter"
  fi
  while IFS=$'\t' read -r _ f; do
    measured "$f" || continue
    n=$(held_lines "$id" "$f" "$sc" "$sb")
    (( n > max )) && finding "$f" "$n $label (limit $max, $src)"
  done < <(awk -F'\t' -v id="$id" '$1 == id' "$SCOPE")
}

run_file_length() { # <id> — every measured file of that language
  local id="$1" rule max src f n o
  rule=$(lint_file_length_rule "$id")
  if [[ -n "$rule" ]]; then
    if (( MEASURE_HELD )); then
      run_held_file_length "$id" "$rule"
    else
      say "threshold: $id file length — held by $rule; the repository's linter reports long files, so this script measures none"
    fi
    return 0
  fi
  o=$(override file_max_lines) || exit 2
  if [[ -n "$o" ]]; then
    max="$o"; src="$OVERRIDE_FILE"
    say "threshold: $id file length — set by $OVERRIDE_FILE ($max code lines)"
  else
    max="$DEFAULT_FILE_MAX_LINES"; src="profile default"
    say "threshold: $id file length — profile default ($max code lines); the repository's linter does not hold it; $(lint_file_length_proposal "$id")"
  fi
  while IFS=$'\t' read -r _ f; do
    measured "$f" || continue
    n=$(code_lines "$id" "$f")
    (( n > max )) && finding "$f" "$n code lines (limit $max, $src)"
  done < <(awk -F'\t' -v id="$id" '$1 == id' "$SCOPE")
}

# ---------- error-text ----------
# run_error_text <id> — every measured file of that language, comments removed
# so a comment that quotes a check is not a finding; string literals stay
run_error_text() {
  local id="$1" re f hit n text
  re=$(lint_error_text_re "$id")
  if [[ -z "$re" ]]; then
    say "threshold: $id error text — no pattern for this language; its linter config or the review's question holds it"
    ERROR_TEXT_UNMEASURED="$ERROR_TEXT_UNMEASURED $id"
    return 0
  fi
  say "threshold: $id error text — a test on an error's message text (R13)"
  while IFS=$'\t' read -r _ f; do
    measured "$f" || continue
    while IFS= read -r hit; do
      n=${hit%%:*}
      text=$(printf '%s' "${hit#*:}" | sed 's/^[[:space:]]*//' | cut -c1-120)
      finding_at "$f" "$n" "error inspected by its text: $text"
    done < <(lint_strip_comments "$(lint_comment_style "$id")" "./$f" | grep -nE -- "$re" || true)
  done < <(awk -F'\t' -v id="$id" '$1 == id' "$SCOPE")
}

# ---------- error-exposure ----------
# run_error_exposure <id> — every measured file of that language: a code line
# (comments removed) that the language's pattern matches and that is not a
# log call, or, for a language read by its syntax tree, each sink the reader
# finds
run_error_exposure() {
  local id="$1" mode re skip f hit n text
  mode=$(lint_error_exposure_mode "$id")
  if [[ -z "$mode" ]]; then
    say "threshold: $id error exposure — no check for this language; the review's question on I1 holds it"
    ERROR_EXPOSURE_UNMEASURED="$ERROR_EXPOSURE_UNMEASURED $id"
    return 0
  fi
  if [[ "$mode" == ast ]] && ! command -v python3 >/dev/null 2>&1; then
    say "threshold: $id error exposure — python3 is not on PATH, so the syntax tree cannot be read"
    ERROR_EXPOSURE_UNMEASURED="$ERROR_EXPOSURE_UNMEASURED $id"
    return 0
  fi
  say "threshold: $id error exposure — an error's default text in a response, a status or a view (R13 I1); log lines are left out"
  if [[ "$mode" == ast ]]; then
    while IFS=$'\t' read -r f n text; do
      finding_at "$f" "$n" "error text crosses a trust boundary: $text"
    done < <(awk -F'\t' -v id="$id" '$1 == id { print $2 }' "$SCOPE" | while IFS= read -r f; do
               if measured "$f"; then printf '%s\n' "$f"; fi; done | lint_error_exposure_ast)
    return 0
  fi
  re=$(lint_error_exposure_re "$id"); skip=$(lint_error_exposure_skip_re "$id")
  while IFS=$'\t' read -r _ f; do
    measured "$f" || continue
    while IFS= read -r hit; do
      n=${hit%%:*}
      text=$(printf '%s' "${hit#*:}" | sed 's/^[[:space:]]*//' | cut -c1-120)
      [[ -n "$skip" ]] && printf '%s\n' "$text" | grep -qE -- "$skip" && continue
      finding_at "$f" "$n" "error text crosses a trust boundary: $text"
    done < <(lint_strip_comments "$(lint_comment_style "$id")" "./$f" | grep -nE -- "$re" || true)
  done < <(awk -F'\t' -v id="$id" '$1 == id' "$SCOPE")
}

# ---------- boundaries ----------
# boundaries_rows <id> [by-file] — "language TAB unit TAB import TAB origin"
# for every measured file of that language, unsorted; the caller sorts. A Go
# unit is the package directory. With by-file, the unit is the file, and a
# fifth column names the package unit.
boundaries_rows() {
  local id="$1" byfile="${2:-}" f unit spec parent plus other
  LINT_LOCAL_NAMES=$(lint_local_names "$id")
  [[ "$id" == python ]] && lint_py_std_load
  while IFS=$'\t' read -r _ f; do
    measured "$f" || continue
    if [[ "$id" == go ]]; then unit=$(dir_of "$f"); else unit="$f"; fi
    # a "+a.b" line follows the line of its module a. When each name of
    # "from a import b, c" is a submodule, a itself is not a row of its own:
    # "import a.b" gives no row a either
    parent="" plus=0 other=0
    while IFS= read -r spec; do
      [[ -n "$spec" ]] || continue
      if [[ "$spec" == +* ]]; then
        spec=${spec#+}; plus=1
        if lint_py_submodule "$spec" "$(lint_import_origin "$id" "$spec")"; then
          boundaries_row "$id" "$unit" "$spec" "$f" "$byfile"
        else other=1; fi
        continue
      fi
      [[ -n "$parent" ]] && (( !plus || other )) && boundaries_row "$id" "$unit" "$parent" "$f" "$byfile"
      parent="$spec" plus=0 other=0
    done < <(lint_imports "$id" "./$f")
    [[ -n "$parent" ]] && (( !plus || other )) && boundaries_row "$id" "$unit" "$parent" "$f" "$byfile"
  done < <(awk -F'\t' -v id="$id" '$1 == id' "$SCOPE")
  return 0
}

boundaries_row() { # <id> <unit> <import> <file> [by-file]
  local origin; origin=$(lint_import_origin "$1" "$3")
  if [[ -n "${5:-}" ]]; then printf '%s\t%s\t%s\t%s\t%s\n' "$1" "$4" "$3" "$origin" "$2"
  else printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$origin"; fi
}

# boundaries_mapped <id> — exit 0 when the linter table reads the language's
# imports
boundaries_mapped() {
  case "$1" in go|python|typescript|javascript) return 0 ;; esac
  return 1
}

run_boundaries() { # <id>
  local id="$1"
  if ! boundaries_mapped "$id"; then
    echo "boundaries: $id — no import reader for this language" >&2
    BOUNDARIES_UNMAPPED="$BOUNDARIES_UNMAPPED $id"
    return 0
  fi
  boundaries_rows "$id" by-file | cut -f1-4 >> "$LINT_TMP/boundaries"
  if [[ "$id" == python ]] && grep -q $'\tunknown$' "$LINT_TMP/boundaries"; then
    echo "boundaries: python — python3 is not on PATH, so a module that is not local has the origin unknown" >&2
  fi
}

# ---------- the layer map ----------
# report_layers — the doctor's drift lines for the layer map of the record:
# an import of an infrastructure module in a file under a core path that no
# boundary_debt item names, and a policy item with an unknown value. An adapter
# or edge item inside a core path takes its files out of the check: a path
# below the core path, or a glob such as features/**/store*.<ext> that names the
# adapter files of a package that also holds core files.
report_layers() {
  [[ -f "$OVERRIDE_FILE" ]] || return 0
  local item v cores others infra debt id
  while IFS= read -r item; do
    # "<language> policy <value>"
    [[ "$item" == *" policy "* ]] || continue
    v=${item#* policy }
    case "$v" in
      fail|retry|degrade) ;;
      *) echo "doctor: $OVERRIDE_FILE: error_convention policy must be fail, retry or degrade, got: $v" >&2 ;;
    esac
  done < <(record_items error_convention)
  cores=$(record_items layers | while IFS= read -r item; do
    [[ "$item" == "core "* ]] && canonical_path "${item#core }" && printf '\n'; done)
  others=$(record_items layers | while IFS= read -r item; do
    [[ "$item" == "adapter "* || "$item" == "edge "* ]] && canonical_path "${item#* }" && printf '\n'; done)
  infra=$(record_items infrastructure)
  [[ -n "$cores" && -n "$infra" ]] || return 0
  debt=$(record_items boundary_debt | while IFS= read -r item; do
    [[ "$item" == *" "* ]] && printf '%s %s\n' "$(canonical_path "${item%% *}")" "${item#* }"; done)
  : > "$LINT_TMP/layer-rows"
  for id in $ids; do
    boundaries_mapped "$id" || continue
    # each language's own exclusions and test pattern, not the last one's
    lang_configure "$id" || continue
    boundaries_rows "$id" by-file >> "$LINT_TMP/layer-rows"
    # a package unit is split by the files of the whole inventory, also a file
    # with no import or one that --files leaves out: a row with no import
    [[ "$id" == go ]] || continue
    while IFS=$'\t' read -r _ f; do
      measured "$f" && printf 'go\t%s\t\t\t%s\n' "$f" "$(dir_of "$f")"
    done < <(awk -F'\t' '$1 == "go"' "$INVENTORY") >> "$LINT_TMP/layer-rows"
  done
  # a row is "language file import origin unit"; a line names the unit once
  LC_ALL=C sort -u "$LINT_TMP/layer-rows" | CORES="$cores" OTHERS="$others" INFRA="$infra" DEBT="$debt" awk -F'\t' '
    function under(u, p) { return p == "." || u == p || index(u, p "/") == 1 }
    # a module and the modules below it; "database/sql$" is that module only
    function is_infra(m, x) {
      if (x ~ /\$$/) return m == substr(x, 1, length(x) - 1)
      return m == x || index(m, x "/") == 1 || index(m, x ".") == 1
    }
    # a debt item names a module and the modules below it
    function in_debt(u, m,   k, x) {
      for (k in debt) { if (index(k, u " ") != 1) continue
        x = substr(k, length(u) + 2); if (m == x || index(m, x "/") == 1 || index(m, x ".") == 1) return 1 }
      return 0
    }
    # glob_re — "**/" is any number of directories, "*" any text in one name
    function glob_re(g,   r, i, c) {
      r = ""
      for (i = 1; i <= length(g); i++) {
        c = substr(g, i, 1)
        if (substr(g, i, 3) == "**/") { r = r "(.*/)?"; i += 2 }
        else if (c == "*") r = r "[^/]*"
        else if (index(".+?()[]{}^$|\\", c)) r = r "\\" c
        else r = r c
      }
      return "^" r "$"
    }
    function not_core(f, c,   i) {
      for (i = 1; i <= no; i++) {
        if (other[i] == "") continue
        if (index(other[i], "*")) { if (f ~ glob_re(other[i])) return 1 }
        else if (other[i] != c && under(f, other[i]) && under(other[i], c)) return 1
      }
      return 0
    }
    BEGIN {
      nc = split(ENVIRON["CORES"], core, "\n"); ni = split(ENVIRON["INFRA"], inf, "\n")
      no = split(ENVIRON["OTHERS"], other, "\n")
      nd = split(ENVIRON["DEBT"], d, "\n"); for (i = 1; i <= nd; i++) debt[d[i]] = 1
    }
    {
      incore = 0; out = 0
      for (i = 1; i <= nc; i++) if (core[i] != "" && under($2, core[i])) {
        if (not_core($2, core[i])) out = 1; else incore = 1
      }
      # a package that loses a file to an adapter or edge item is named file by file
      if (out && !incore) split_unit[$5] = 1
      if ($3 == "") next
      if (!incore || in_debt($5, $3) || in_debt($2, $3)) next
      for (i = 1; i <= ni; i++) if (inf[i] != "" && is_infra($3, inf[i])) { hit[++nh] = $5 "\t" $2 "\t" $3; break }
    }
    END {
      for (i = 1; i <= nh; i++) {
        split(hit[i], h, "\t"); u = (h[1] in split_unit) ? h[2] : h[1]
        print "doctor: " u " imports " h[3] ", infrastructure, in the core (R13 I2); the layer map was agreed without it"
      }
    }' | LC_ALL=C sort -u >&2
  return 0
}

# ---------- package-size ----------
run_package_size() { # <id> — every directory that holds a measured file of that language
  local id="$1" warn lim src ow om skip d n
  ow=$(override package_warn_files) || exit 2
  om=$(override package_max_files) || exit 2
  warn="${ow:-$DEFAULT_PACKAGE_WARN_FILES}"; lim="${om:-$DEFAULT_PACKAGE_MAX_FILES}"
  (( warn < lim )) || die "$OVERRIDE_FILE: package_warn_files ($warn) must be below package_max_files ($lim)"
  if [[ -n "$ow$om" ]]; then src="$OVERRIDE_FILE"; else src="profile default"; fi
  say "threshold: $id package size — $src (warning at $warn source files per directory, limit $lim); no linter counts files per directory"
  skip=$(lint_package_skip_re "$id")
  local counts; counts=$(mktemp)
  # one "dir TAB count" line per directory of the inventory
  awk -F'\t' -v id="$id" '$1 == id { print $2 }' "$INVENTORY" | while IFS= read -r f; do
    [[ -n "$skip" ]] && printf '%s\n' "$f" | grep -qE -- "$skip" && continue
    measured "$f" || continue
    dir_of "$f"
  done | LC_ALL=C sort | uniq -c | awk '{ n = $1; sub(/^[ \t]*[0-9]+[ \t]/, ""); print $0 "\t" n }' > "$counts"
  while IFS= read -r d; do
    n=$(awk -F'\t' -v d="$d" '$1 == d { print $2; exit }' "$counts")
    n="${n:-0}"
    if (( n >= lim )); then
      finding "$d" "$n source files (limit $lim, $src)"
    elif (( ! OVER_LIMIT && n >= warn )); then
      finding "$d" "$n source files (warning at $warn, $src)"
    fi
  done < <(awk -F'\t' -v id="$id" '$1 == id { print $2 }' "$SCOPE" | while IFS= read -r f; do
             measured "$f" && dir_of "$f"
           done | LC_ALL=C sort -u)
  rm -f "$counts"
}

# ---------- doctor ----------
# root_relative <path> — the path from the working directory, which is the
# project root: an absolute path gets "../" steps when it is above the root; a
# relative path stays as it is, without a leading "./". A record that holds the
# path then reads the same in every clone.
root_relative() {
  local p="$1" dir base root up=""
  [[ "$p" == /* ]] || { printf '%s' "${p#./}"; return 0; }
  base=${p##*/}
  dir=$(cd -P "${p%/*}/" 2>/dev/null && pwd -P) || { printf '%s' "$p"; return 0; }
  root=$(pwd -P)
  while [[ "$dir" != "$root" && "$dir" != "$root"/* && "$root" != / ]]; do
    root=$(dirname "$root"); up="../$up"
  done
  if [[ "$dir" == "$root" ]]; then printf '%s%s' "$up" "$base"
  elif [[ "$root" == / ]]; then printf '%s%s/%s' "$up" "${dir#/}" "$base"
  else printf '%s%s/%s' "$up" "${dir#"$root"/}" "$base"; fi
}

# physical_path <path> — the path of the file with every link of its
# directory resolved; the path as it is when its directory does not exist
physical_path() {
  local p="$1" d="." dir
  [[ "$p" == */* ]] && d=${p%/*}
  [[ "$p" == /* && -z "$d" ]] && d=/
  dir=$(cd -P "$d" 2>/dev/null && pwd -P) || { printf '%s' "$p"; return 0; }
  printf '%s/%s' "${dir%/}" "${p##*/}"
}

# outside_repo <path> — exit 0 when the file is outside the git work tree of
# the project root; exit 1 when it is inside, or when the root is not in a git
# work tree
outside_repo() {
  local top p
  top=$(git rev-parse --show-toplevel 2>/dev/null) || return 1
  top=$(cd -P "$top" 2>/dev/null && pwd -P) || return 1
  p=$(physical_path "$1")
  [[ "$p" != "$top"/* ]]
}

DOCTOR_DONE=""
# The run keeps what agree and the unmatched-line warning read: one line per
# row, "linter TAB rule TAB state TAB current" with the current setting as the
# linter reports it, before the record changes it; and one line per config
# file the doctor compared, "linter TAB path".
DOCTOR_ROWS="$LINT_TMP/rows"
DOCTOR_CONFIGS="$LINT_TMP/configs"
# one line per linter whose compared config is outside the git work tree
DOCTOR_OUTSIDE="$LINT_TMP/outside"
row() { # <id> <linter> <rule> <state> <recommended> <current> <source>
  if (( TSV )); then printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$@"
  else printf '%s %s %s: %s; recommended: %s; current: %s; source: %s\n' "$@"; fi
}

# config_dirs <linter> — "<dir> TAB <config>" for each directory below the
# project root that holds a config of the linter (lint_config_names, checked by
# lint_config_file), from one listing of the repository; nothing when the
# linter reads one config for the whole project. In one directory, the first
# name of lint_config_names wins.
config_dirs() {
  local names n f pats=() fargs=()
  names=$(lint_config_names "$1")
  [[ -n "$names" ]] || return 0
  for n in $names; do pats+=("*/$n"); fargs+=(-o -name "$n"); done
  { if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
      git ls-files -co --exclude-standard -- "${pats[@]}"
    else
      find . -mindepth 2 -type f -not -path './.git/*' \( "${fargs[@]:1}" \) | sed 's|^\./||'
    fi
  } | NAMES="$names" awk '
      BEGIN { n = split(ENVIRON["NAMES"], a, " "); for (i = 1; i <= n; i++) rank[a[i]] = i }
      { b = $0; sub("^.*/", "", b) }
      index($0, "/") && (b in rank) { print rank[b] "\t" $0 }' \
    | LC_ALL=C sort -t $'\t' -k2,2 -k1,1n | cut -f2 | while IFS= read -r f; do
      [[ -f "$f" ]] && lint_config_file "$1" "$f" && printf '%s\t%s\n' "${f%/*}" "$f"
    done
}

# sample_file <id> — "<file> TAB <nearer config>": the source file a linter
# resolves its config for. The files with no config of the linter (config_dirs)
# in a directory between them and the project root come first; among them, the
# first that fits best: a measured file in a subdirectory that is not a tool's
# own config (*.config.*), outside hidden directories (a linter may skip
# those); else a measured file outside hidden directories; else a measured
# file; else any file of the language. When each file has a nearer config, the
# same choice among all files, and the nearest config of that file. One awk
# pass finds the nearest config of each file.
sample_file() {
  local cands="$LINT_TMP/sample.$1" f
  config_dirs "$(lint_doctor_linter "$1")" > "$LINT_TMP/config-dirs.$1"
  awk -F'\t' -v id="$1" -v dirs="$LINT_TMP/config-dirs.$1" '
    BEGIN { while ((getline line < dirs) > 0) { split(line, p, "\t"); if (!(p[1] in c)) c[p[1]] = p[2] } }
    $1 == id {
      d = $2; n = ""
      while (index(d, "/")) { sub("/[^/]*$", "", d); if (d in c) { n = c[d]; break } }
      print $2 "\t" n
    }' "$SCOPE" > "$cands"
  f=$(sample_pick "$cands" free)
  [[ -z "$f" ]] || { printf '%s\t' "$f"; return 0; }
  f=$(sample_pick "$cands" all)
  printf '%s\t%s' "$f" "$(F="$f" awk -F'\t' '$1 == ENVIRON["F"] { print $2; exit }' "$cands")"
}

# sample_pick <candidates> <free|all> — the choice of sample_file among the
# lines "<file> TAB <nearer config>"; with free, among the files with no
# nearer config
sample_pick() {
  local f n first="" measured_one="" plain=""
  while IFS=$'\t' read -r f n; do
    [[ -f "$f" ]] || continue
    [[ "$2" == all || -z "$n" ]] || continue
    [[ -z "$first" ]] && first="$f"
    measured "$f" || continue
    [[ -z "$measured_one" ]] && measured_one="$f"
    [[ "/$f" == */.* ]] && continue
    [[ -z "$plain" ]] && plain="$f"
    [[ "$f" == */* && "${f##*/}" != *.config.* ]] && { printf '%s' "$f"; return 0; }
  done < "$1"
  printf '%s' "${plain:-${measured_one:-$first}}"
}

# config_for <linter> — the config file the doctor compares for that linter:
# --config when it applies to that linter, else the linter's item of
# lint_config; nothing when there is none
config_for() {
  if [[ -n "$OPT_CONFIG" && ( -z "$CONFIG_LINTER" || "$1" == "$CONFIG_LINTER" ) ]]; then
    printf '%s' "$OPT_CONFIG"; return 0
  fi
  record_items lint_config | L="$1" awk '
    { p = index($0, " ")
      if (p == 0 || substr($0, 1, p - 1) != ENVIRON["L"]) next
      print substr($0, p + 1); exit }'
}

# left_to_plugin <id> — exit 0 when this is the generic plugin and the plugin
# written for the language is installed: that plugin checks the language
left_to_plugin() {
  [[ "$PLUGIN_NAME" == "$GENERIC_PLUGIN" ]] || return 1
  local d; d=$(dedicated_plugin_for "$1")
  [[ -n "$d" && -n "$(installed_plugin_dir "$d")" ]]
}

# run_doctor <id> — exit 0 when the language has a recommended config, 1 when
# it has none, 3 when an installed plugin checks the language instead
run_doctor() {
  local id="$1" linter kind a b c d e f other sample nearer
  if left_to_plugin "$id"; then
    other=$(dedicated_plugin_for "$id")
    say "doctor: $id — $other is installed and checks this language; run /$(plugin_cmd_prefix "$other")-setup"
    return 3
  fi
  linter=$(lint_doctor_linter "$id")
  if [[ -z "$linter" ]]; then
    say "doctor: $id — the plugin recommends no linter config for this language"
    return 1
  fi
  case " $DOCTOR_DONE " in *" $linter "*) return 0 ;; esac
  # one linter serves both: a TypeScript repository is reported as typescript
  [[ "$id" == javascript ]] && printf '%s\n' "$ids" | grep -qx typescript && return 0
  DOCTOR_DONE="$DOCTOR_DONE $linter"
  sample=$(sample_file "$id"); nearer=${sample#*$'\t'}; sample=${sample%%$'\t'*}
  [[ -z "$nearer" ]] \
    || say "doctor: $id — each $id file has a config nearer than the project root: the doctor resolves the settings for $sample, under $nearer"
  while IFS=$'\t' read -r kind a b c d e f; do
    case "$kind" in
      note) say "doctor: $id — $a" ;;
      row)  printf '%s\t%s\t%s\t%s\n' "$a" "$b" "$c" "$e" >> "$DOCTOR_ROWS"
            IFS=$'\t' read -r c e < <(agreed_row "$a" "$b" "$c" "$d" "$e")
            row "$id" "$a" "$b" "$c" "$d" "$e" "$f" ;;
      config) b=$(root_relative "$b")
              printf '%s\t%s\n' "$a" "$b" >> "$DOCTOR_CONFIGS"
              if outside_repo "$b"; then
                printf '%s\n' "$a" >> "$DOCTOR_OUTSIDE"
                say "doctor: $id — the linter reads $(physical_path "$b"), outside this repository"
              fi ;;
    esac
  done < <(lint_doctor "$id" "$SETUP_DIR" "$sample" "$(config_for "$linter")")
}

# warn_unmatched — a line on stderr for each item of "agreed" that names a
# linter this run reported and a rule it has no row for. An item of another
# linter belongs to another plugin's run, and a linter that cannot verify has
# no rows to match, so neither is named.
warn_unmatched() {
  [[ -s "$DOCTOR_ROWS" ]] || return 0
  local item head l r
  while IFS= read -r item; do
    [[ "$item" == *" = "* ]] || continue
    head=${item%% = *}
    [[ "$head" == *" "* ]] || continue
    l=${head%% *}; r=${head#* }
    [[ -n "$(L="$l" R="$r" awk -F'\t' '
      $1 == ENVIRON["L"] { seen = 1 }
      $1 == ENVIRON["L"] && $2 == "-" && $3 ~ /^cannot verify/ { cannot = 1 }
      $1 == ENVIRON["L"] && $2 == ENVIRON["R"] { matched = 1 }
      END { if (seen && !cannot && !matched) print "warn" }' "$DOCTOR_ROWS")" ]] \
      && echo "doctor: $OVERRIDE_FILE: no row for $l $r; the line is ignored" >&2
  done < <(record_items agreed)
  return 0
}

# report_changed — a line on stderr for each config file whose hash is not the
# one of its item of "lint_fingerprint", or that is gone. An item is
# "<linter> <path> <hash>": the path may hold a space, the hash is the last
# word. An item of a linter this run did not report belongs to another plugin's
# run, so it is not checked. An item of a linter that reports its settings is
# not checked either: its rows show a changed value, and a change elsewhere in
# the file (a dependency in a package manifest) is no drift.
report_changed() {
  [[ -s "$DOCTOR_ROWS" ]] || return 0
  local item rest linter path want
  while IFS= read -r item; do
    [[ "$item" == *" "*" "* ]] || continue
    linter=${item%% *}; rest=${item#* }
    want=${rest##* }; path=${rest% *}
    L="$linter" awk -F'\t' '$1 == ENVIRON["L"] { f = 1 } END { exit !f }' "$DOCTOR_ROWS" || continue
    lint_reports_settings "$linter" && continue
    if [[ ! -f "$path" || "$(file_hash "$path")" != "$want" ]]; then
      echo "doctor: $path changed since the setup was agreed" >&2
    fi
  done < <(record_items lint_fingerprint)
  return 0
}

# ---------- agree ----------
# file_hash <path> — git hash-object of the file, else the first field of cksum
file_hash() {
  git hash-object -- "$1" 2>/dev/null || cksum < "$1" | cut -d' ' -f1
}

# fingerprint_line <linter> <path> — the record line for one config file
fingerprint_line() {
  record_line "$1 $2 $(file_hash "$2")"
}

# outside_linter <linter> — exit 0 when the doctor found that the linter reads
# a config outside the git work tree
outside_linter() {
  [[ -s "$DOCTOR_OUTSIDE" ]] && grep -qxF -- "$1" "$DOCTOR_OUTSIDE"
}

# agree_outside <linter> — dies when the linter reads a config outside the git
# work tree: a record line must name a file of the repository
agree_outside() {
  outside_linter "$1" \
    && die "agree: $1: the linter reads a config outside this repository; add a repository config first"
  return 0
}

# agree_cannot [<linter>] — dies with the cause when the doctor could not
# verify that linter, or any linter: a "cannot verify" row of rule "-". A row
# of a named rule that cannot verify blocks that rule only.
agree_cannot() {
  local why
  why=$(L="${1:-}" awk -F'\t' '$2 == "-" && $3 ~ /^cannot verify/ && (ENVIRON["L"] == "" || $1 == ENVIRON["L"]) { print $1 " " $3; exit }' "$DOCTOR_ROWS")
  [[ -z "$why" ]] || die "agree: $why"
}

run_agree_rule() {
  local reason="$AGREE_REASON" value state sel
  [[ -n "$AGREE_LINTER" ]] || die "agree needs --linter"
  [[ -n "$AGREE_RULE" ]] || die "agree needs --rule"
  [[ -n "$AGREE_REASON" ]] || die "agree needs --reason, and it is empty"
  case "$AGREE_DECISION" in
    current|off|org) ;;
    *) die "agree needs --decision current, off or org, got: ${AGREE_DECISION:-nothing}" ;;
  esac
  agree_cannot "$AGREE_LINTER"
  agree_outside "$AGREE_LINTER"
  sel=$(L="$AGREE_LINTER" R="$AGREE_RULE" awk -F'\t' '
    $1 == ENVIRON["L"] && $2 == ENVIRON["R"] { print $3 "\t" $4; found = 1; exit }
    END { exit !found }' "$DOCTOR_ROWS") || die "agree: no doctor row for $AGREE_LINTER $AGREE_RULE"
  state=${sel%%$'\t'*}; value=${sel#*$'\t'}
  [[ "$state" != "cannot verify"* ]] \
    || die "agree: $AGREE_LINTER $AGREE_RULE $state; the installed linter cannot report this setting: upgrade the linter"
  [[ "$AGREE_DECISION" == current && "$state" == missing ]] \
    && die "agree: $AGREE_LINTER $AGREE_RULE does not run, so it has no setting to keep; use --decision off"
  [[ "$AGREE_DECISION" == current ]] || value="$AGREE_DECISION"
  reason=${reason//$'\n'/ }; reason=${reason//$'\r'/ }; reason=${reason//$'\t'/ }
  while [[ "$reason" == *" | "* ]]; do reason=${reason/ | / / }; done
  record_line "$AGREE_LINTER $AGREE_RULE = $value | $reason"
}

# run_agree_fingerprint — the lines of the linters that report no setting; a
# linter that reports its settings shows a changed value in its rows
run_agree_fingerprint() {
  local linter path
  agree_cannot
  [[ ! -s "$DOCTOR_CONFIGS" ]] || while IFS=$'\t' read -r linter path; do
    outside_linter "$linter" && continue
    lint_reports_settings "$linter" || fingerprint_line "$linter" "$path"
  done < "$DOCTOR_CONFIGS"
  # a linter the run reports, with no config file compared, or with one outside
  # the git work tree: no line, and a note
  while IFS= read -r linter; do
    if outside_linter "$linter"; then
      echo "agree: $linter reads a config outside this repository, so there is no fingerprint line for it" >&2
      continue
    fi
    lint_reports_settings "$linter" && continue
    L="$linter" awk -F'\t' '$1 == ENVIRON["L"] { f = 1 } END { exit !f }' "$DOCTOR_CONFIGS" 2>/dev/null \
      || echo "agree: no config file of $linter was compared, so there is no fingerprint line for it" >&2
  done < <(cut -f1 "$DOCTOR_ROWS" | LC_ALL=C sort -u)
  return 0
}

# run_agree_linters — one line per linter that has rows in this run and no row
# that cannot verify; a note on stderr for each linter left out, and one more
# when no linter gets a line
run_agree_linters() {
  local linter named=0 skipped=""
  if [[ -s "$DOCTOR_ROWS" ]]; then
    while IFS= read -r linter; do
      if outside_linter "$linter"; then
        skipped="$skipped $linter"
        echo "agree: $linter reads a config outside this repository, so there is no linters line for it" >&2
        continue
      fi
      if L="$linter" awk -F'\t' '$1 == ENVIRON["L"] && $2 == "-" && $3 ~ /^cannot verify/ { f = 1 } END { exit !f }' "$DOCTOR_ROWS"; then
        skipped="$skipped $linter"
        echo "agree: $linter cannot be checked, so there is no linters line for it" >&2
        continue
      fi
      record_line "$linter"; named=1
    done < <(cut -f1 "$DOCTOR_ROWS" | LC_ALL=C sort -u)
  fi
  (( named )) || echo "agree: no linter of this run could be checked, so there is no linters line${skipped:+ (left out:$skipped)}" >&2
  return 0
}

# ---------- run ----------
if [[ "$SUBCOMMAND" == agree ]]; then
  # with --config, --linter names the linter of that file, so alone it is no
  # rule option
  modes=$(( AGREE_FINGERPRINT + AGREE_LINTERS ))
  [[ -n "$AGREE_CONFIG_LINTER" ]] && modes=$(( modes + 1 ))
  rule_opts=0
  (( LINTER_SET )) && [[ -z "$OPT_CONFIG" ]] && rule_opts=1
  for o in --rule --decision --reason; do
    case " $AGREE_SET " in *" $o "*) rule_opts=1 ;; esac
  done
  modes=$(( modes + rule_opts ))
  (( modes <= 1 )) || die "agree takes one of --fingerprint, --lint-config, --linters or the rule options"
  [[ -z "$AGREE_CONFIG_LINTER" ]] || (( ! LINTER_SET )) || die "agree --lint-config takes no --linter"
  if [[ -n "$AGREE_CONFIG_LINTER" ]]; then
    known=$(for id in $LANG_NATIVE; do lint_doctor_linter "$id"; printf '\n'; done | awk 'NF && !seen[$0]++' | tr '\n' ' ')
    case " $known " in
      *" $AGREE_CONFIG_LINTER "*) ;;
      *) die "agree --lint-config: $AGREE_CONFIG_LINTER is not a linter of this plugin; it checks: ${known% }" ;;
    esac
    [[ -f "$AGREE_CONFIG_PATH" ]] || die "agree --lint-config: not a file: $AGREE_CONFIG_PATH"
    ! outside_repo "$AGREE_CONFIG_PATH" \
      || die "agree --lint-config: $AGREE_CONFIG_PATH is outside this repository; add a repository config first"
    record_line "$AGREE_CONFIG_LINTER $(root_relative "$AGREE_CONFIG_PATH")"
    exit 0
  fi
fi
ids=$(cut -f1 "$SCOPE" | LC_ALL=C sort -u)
if [[ -z "$ids" ]]; then
  say "$SCRIPT_NAME: no source file in scope"
  [[ "$SUBCOMMAND" == doctor || "$SUBCOMMAND" == agree ]] && exit 2
  exit 0
fi
[[ "$SUBCOMMAND" != doctor && "$SUBCOMMAND" != agree || -d "$SETUP_DIR" ]] || die "no recommended configs at $SETUP_DIR"
# linter_names — the distinct linters this run reports, one per line; a
# language left to another installed plugin has none
linter_names() {
  local id
  for id in $ids; do
    left_to_plugin "$id" && continue
    lint_doctor_linter "$id"; printf '\n'
  done | awk 'NF && !seen[$0]++'
}
# CONFIG_LINTER — the linter --config applies to: the one of --linter, else the
# one linter of the run
if [[ -n "$OPT_CONFIG" ]]; then
  names=$(linter_names | tr '\n' ' '); names=${names% }
  if (( LINTER_SET )); then
    case " $names " in
      *" $AGREE_LINTER "*) CONFIG_LINTER=$AGREE_LINTER ;;
      *) die "--linter $AGREE_LINTER: this run reports no such linter; it reports: ${names:-no linter}" ;;
    esac
  elif [[ "$names" == *" "* ]]; then
    die "--config needs --linter <name> in a run with two or more linters; this run reports: $names"
  else
    CONFIG_LINTER=$names
  fi
fi
checked=0 left=0 no_config=0
ERROR_TEXT_UNMEASURED=""
ERROR_EXPOSURE_UNMEASURED=""
BOUNDARIES_UNMAPPED=""
# tally_doctor <status of run_doctor> — counts the language by what the doctor did
tally_doctor() {
  case "$1" in
    0) checked=1 ;;
    3) left=1 ;;
    *) no_config=1 ;;
  esac
}
for id in $ids; do
  lang_configure "$id" || continue
  case "$SUBCOMMAND" in
    file-length)  run_file_length "$id" ;;
    package-size) run_package_size "$id" ;;
    error-text)   run_error_text "$id" ;;
    error-exposure) run_error_exposure "$id" ;;
    boundaries)   run_boundaries "$id" ;;
    doctor)       run_doctor "$id"; tally_doctor $? ;;
    agree)        run_doctor "$id" > /dev/null 2>&1; tally_doctor $? ;;
  esac
done
if [[ "$SUBCOMMAND" == doctor ]] && (( ! checked )); then
  (( left && ! no_config )) && exit 3
  say "doctor: no language in scope has a recommended linter config"
  exit 2
fi
if [[ "$SUBCOMMAND" == agree ]]; then
  if (( ! checked )); then
    (( left && ! no_config )) && die "agree: every language in scope belongs to an installed plugin; run its setup command"
    die "agree: no language in scope has a recommended linter config"
  fi
  if (( AGREE_LINTERS )); then run_agree_linters
  elif (( AGREE_FINGERPRINT )); then run_agree_fingerprint
  else run_agree_rule; fi
  exit 0
fi
if [[ "$SUBCOMMAND" == doctor ]]; then warn_unmatched; report_changed; report_layers; fi
if [[ "$SUBCOMMAND" == boundaries ]]; then
  [[ -f "$LINT_TMP/boundaries" ]] && LC_ALL=C sort -u "$LINT_TMP/boundaries"
  if [[ -n "$BOUNDARIES_UNMAPPED" ]]; then
    echo "boundaries: not mapped:$BOUNDARIES_UNMAPPED" >&2
    exit 2
  fi
fi
if [[ "$SUBCOMMAND" == error-exposure && -n "$ERROR_EXPOSURE_UNMEASURED" ]]; then
  say "error-exposure: not measured:$ERROR_EXPOSURE_UNMEASURED"
  exit 2
fi
if [[ "$SUBCOMMAND" == error-text && -n "$ERROR_TEXT_UNMEASURED" ]]; then
  say "error-text: not measured:$ERROR_TEXT_UNMEASURED"
  exit 2
fi
exit 0
