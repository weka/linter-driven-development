#!/usr/bin/env bash
# Gap linter of the {{.Plugin}} plugin.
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
#                          know ({{.Lang}} block below)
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
#      .ldd-lint.yaml, else the plugin's default, {{.FileMaxLines}} code lines (blank and
#      comment-only lines are not counted); with the default, the line also
#      prints the linter setting that would hold the limit, as a proposal for
#      the repository's owners: a run of this script never edits a config
#   package-size: no linter counts files per directory. package_warn_files and
#      package_max_files in .ldd-lint.yaml, else the plugin's defaults: a
#      warning at {{.PackageWarnFiles}} source files per directory and the limit at {{.PackageMaxFiles}}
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
#       one name), such as features/**/store*{{.SrcExt}}; infrastructure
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
#   ⚙️ Lint setup (<dir>): 1 rule differs from what the team agreed — run /{{.CmdPrefix}}-setup
#   ⚙️ Lint setup (<dir>): <n> rules differ from what the team agreed — run /{{.CmdPrefix}}-setup
#   ⚙️ Lint setup (<dir>): the linter cannot check this project — run /{{.CmdPrefix}}-setup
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
PLUGIN_NAME="{{.Plugin}}"
DEFAULT_FILE_MAX_LINES={{.FileMaxLines}}
DEFAULT_PACKAGE_WARN_FILES={{.PackageWarnFiles}}
DEFAULT_PACKAGE_MAX_FILES={{.PackageMaxFiles}}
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

{{include "scripts/ldd-langs.sh"}}

{{include "scripts/ldd-lang.sh"}}

{{include "scripts/ldd-skipped.sh"}}

{{include "scripts/ldd-strip-comments.sh"}}

{{include "scripts/ldd-lint-langs.sh"}}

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
  printf '⚙️ Lint setup (%s): %s — run /{{.CmdPrefix}}-setup\n' "$label" "$what"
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
# below the core path, or a glob such as features/**/store*{{.SrcExt}} that names the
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
