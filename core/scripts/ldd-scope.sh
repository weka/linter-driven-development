#!/usr/bin/env bash
# Scope bundle of the pre-commit review for the {{.Plugin}} plugin.
#
# Resolves the review's scope from the rung the caller names, splits it by the
# language of each file, writes one bundle per language group — the bundle the
# hunters and the comment critic read — and prints one summary line per group
# plus a last line whose last word is the path to hand to ldd-detect.sh. The
# bundles are the only thing the review writes.
#
# Usage:  bash scripts/ldd-scope.sh [options] [<file>...]
#   Rungs — the first that applies:
#     <file>...            an explicit scope — files, or directories expanded
#                          to the source files under them; the diff is the
#                          working tree against HEAD for those files
#     --base <ref>         the branch against its base: <ref>...HEAD
#     --all                every source file of the repository; no diff
#     (none)               the working tree against HEAD, plus untracked files
#   --root <dir>           the reviewed repository (default: cwd)
#   --out <dir>            write the bundle here (default: a new mktemp -d)
#   --max-lines <n>        a file longer than this is listed, not bundled
#                          (default 2000)
#   --glob <pattern>       review only the files matching this glob, as one
#                          group of a language the table does not know
#   --test-re <ERE>        test-file pattern over relative paths, every group
#   --lang <id>            review only this language group, here, with no
#                          routing — the flag a plugin passes when it routes a
#                          group to this one
#
# Languages: a file's language is told by its extension (the language table
# below). A code file of a language with no row of its own is in the group
# "other", which the linter-driven-development plugin reviews. A file with no
# source extension is not in scope; stderr names its extension, or that it has
# none. Every language
# group goes to the plugin that reviews it: a language this plugin's block
# serves is bundled here; a language another installed plugin is written for
# goes to that plugin's ldd-scope.sh, which writes the group's bundle; a
# language with no installed plugin of its own is bundled here when this block
# has a row for it, else by the linter-driven-development plugin when it is
# installed, else the group is excluded and every one of its files is named on
# stderr with the reason. A plugin is found as installed_plugin_dir in the
# language table says: its folder in LDD_PLUGIN_DIRS, else an entry of the
# installed-plugins file; with jq, only an entry for the user or this project
# that the settings do not disable.
#
# One group reviewed here writes the bundle flat under --out. Several groups,
# or one group another plugin reviews, write groups.txt under --out and one
# bundle per group in --out/<id>/:
#   groups.txt     "<id> TAB <plugin> TAB <plugin dir> TAB <bundle dir> TAB <note>"
#                  per group, ids sorted; an excluded group has "-" in the
#                  plugin, dir and bundle columns and its reason in the note
#
# The bundle:
#   language.txt   the group's language id; "custom TAB <glob>" under --glob
#   test-re.txt    the --test-re pattern, when one was passed, so ldd-detect.sh
#                  tells test files the same way
#   docs.txt       on a scoped rung, the markdown files the rung touches, one
#                  relative path per line, deleted ones included: the docs the
#                  R9 gate checks in full; --all writes none
#   files.txt      the scope, one relative path per line. A file left out of
#                  scope/ keeps its line with the reason: (not bundled: deleted),
#                  (not bundled: binary), (not bundled: <n> lines) over the
#                  limit, (not bundled: generated) by the language's markers
#   skipped.txt    the source files of the group that are out of scope,
#                  "<path> TAB <reason>": a dependency or generated path, or a
#                  build output folder whose file git ignores; no file when
#                  nothing is skipped
#   diff.patch     on a scoped rung, git's unified diff over the scope's source
#                  files, paths relative to --root (git diff --relative); untracked files have no diff and appear under scope/
#                  only; --all writes none
#   scope/<path>.txt  one per bundled file: a "==> <path> <==" header, then the
#                  text with its own line numbers (cat -n), so a finding read
#                  from the bundle anchors like a grep -n hit
#   dirs.txt       on --all: "<dir> TAB <files> TAB <lines>" per source
#                  directory, for the hunters' reading orders
#   comments.txt   the comment lines the critic judges, "file:line:text ⏎ code",
#                  the code being the first non-blank, non-comment line below
#                  the comment — the declaration it documents, so the critic
#                  can tell a comment's subject without opening the file: on a
#                  scoped rung the diff's added lines that carry the language's
#                  comment marker, plus every comment line of a bundled file the
#                  diff does not touch (an untracked file, or a committed file
#                  named on the command line); on --all every comment line of
#                  the bundled files — minus directive lines (pragmas, build
#                  tags, the linter's suppression directive, doc-test output
#                  markers)
#
# Summary lines (stdout, last word of the last line the path for ldd-detect.sh):
#   ldd-scope: <n> files bundled, <m> listed not bundled, diff <k> lines, <c> comment lines → <bundle>
#   with "<s> skipped, " after "not bundled, " when files are skipped; stderr
#   names the first 20: "ldd-scope: skipped <path> (<reason>)"
#   and with several groups, one line per group first:
#   ldd-scope[<id> via <plugin>]: <n> files bundled, … → <bundle>
#   ldd-scope[<id>]: <n> files excluded: no language block matched (.<ext>)
#   ldd-scope: <g> language groups (<ids>), <x> excluded → <dir>
#   when skipping leaves nothing to review, stderr also gives the count and the
#   list: "ldd-scope: skipped <s> file(s) in all, listed in <dir>/skipped.txt"
# An empty scope writes no bundle and prints "ldd-scope: nothing to review";
# the caller reports that, never a clean verdict.
#
# Exit codes: 0 bundle written (or nothing to review) · 1 every group was
#             excluded: the scope holds source files no installed plugin
#             reviews, named on stderr · 2 usage error, not a git repository on
#             a rung that needs one, or a --out that is not an empty directory
#
# Uses only POSIX-portable tools plus git: grep, sed, awk, sort, wc, cat, head.

set -u

SCRIPT_NAME="ldd-scope"
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
PLUGIN_DIR=$(cd "$SCRIPT_DIR/.." && pwd)
PLUGIN_NAME="{{.Plugin}}"
ROOT="$(pwd)"
OUT=""
MAX_LINES=2000
OPT_GLOB=""
OPT_TEST_RE=""
OPT_LANG=""
RUNG="worktree"
BASE=""
EXPLICIT=()

usage() { sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
die() { echo "$SCRIPT_NAME: $*" >&2; exit 2; }

# value <option> <remaining argument count> — a value-taking option needs one
value() { (( $2 >= 2 )) || die "$1 needs a value"; }

while (( $# > 0 )); do
  case "$1" in
    --root)      value "$1" $#; ROOT="$2"; shift 2 ;;
    --out)       value "$1" $#; OUT="$2"; shift 2 ;;
    --max-lines) value "$1" $#; MAX_LINES="$2"; shift 2 ;;
    --glob)      value "$1" $#; OPT_GLOB="$2"; shift 2 ;;
    --test-re)   value "$1" $#; OPT_TEST_RE="$2"; shift 2 ;;
    --lang)      value "$1" $#; OPT_LANG="$2"; shift 2 ;;
    --base)      value "$1" $#; RUNG="base"; BASE="$2"; shift 2 ;;
    --all)       RUNG="all"; shift ;;
    -h|--help)   usage ;;
    --)          shift; while (( $# > 0 )); do EXPLICIT+=("$1"); shift; done ;;
    --*)         die "unknown option: $1" ;;
    *)           EXPLICIT+=("$1"); shift ;;
  esac
done
[[ "$MAX_LINES" =~ ^[0-9]+$ ]] || die "--max-lines takes a number, got: $MAX_LINES"
[[ -d "$ROOT" ]] || die "not a directory: $ROOT"
if (( ${#EXPLICIT[@]} > 0 )); then
  [[ "$RUNG" == "worktree" ]] || die "an explicit file list and --$RUNG do not combine"
  RUNG="explicit"
fi
[[ -n "$OPT_GLOB" && -n "$OPT_LANG" ]] && die "--glob and --lang do not combine"
if [[ -n "$OUT" ]]; then
  OUT=$(mkdir -p "$OUT" && cd "$OUT" && pwd) || die "cannot create --out: $OUT"
  [[ -z "$(ls -A "$OUT")" ]] || die "--out is not empty: $OUT"
fi
cd "$ROOT" || exit 2
ROOT=$(pwd)

{{include "scripts/ldd-langs.sh"}}

{{include "scripts/ldd-lang.sh"}}

{{include "scripts/ldd-skipped.sh"}}

is_native() { case " $LANG_NATIVE " in *" $1 "*) return 0 ;; esac; return 1; }
if [[ -n "$OPT_LANG" ]]; then
  is_native "$OPT_LANG" || die "this plugin has no language block for $OPT_LANG"
fi

in_git() { git rev-parse --is-inside-work-tree >/dev/null 2>&1; }
need_git() { in_git || die "not a git repository: $ROOT (pass files, or --all)"; }

# ---------- the candidates, per rung ----------
# Every file the rung names, before any language is told; deleted files stay,
# they are listed with their reason.
CANDIDATES=$(mktemp)
trap 'rm -f "$CANDIDATES" "${CLASSIFIED:-}" "${SKIPPED:-}"' EXIT
DIFF_ARGS=()
case "$RUNG" in
  explicit)
    # a directory argument stands for the source files under it
    for f in "${EXPLICIT[@]}"; do
      if [[ -d "$f" ]]; then
        if in_git; then git ls-files --cached --others --exclude-standard -- "$f"
        else find "$f" -type f; fi
      else
        printf '%s\n' "$f"
      fi
    done > "$CANDIDATES"
    in_git && DIFF_ARGS=(--relative HEAD --)
    ;;
  base)
    need_git
    git rev-parse --verify --quiet "$BASE^{commit}" >/dev/null || die "no such base ref: $BASE"
    git diff --name-only --relative "$BASE...HEAD" > "$CANDIDATES"
    DIFF_ARGS=(--relative "$BASE...HEAD" --)
    ;;
  all)
    if in_git; then git ls-files --cached --others --exclude-standard > "$CANDIDATES"
    else find . -type f -not -path './.git/*' > "$CANDIDATES"; fi
    ;;
  worktree)
    need_git
    { git diff --name-only --relative HEAD; git ls-files --others --exclude-standard; } > "$CANDIDATES"
    DIFF_ARGS=(--relative HEAD --)
    ;;
esac

# ---------- the groups: one per language in the scope ----------
# CLASSIFIED holds "<id> TAB <path>" per source file, sorted and unique.
CLASSIFIED=$(mktemp)
n_candidates=0
unknown_exts=""
n_unknown=0
no_ext=""
while IFS= read -r f; do
  f="${f#./}"
  [[ -z "$f" ]] && continue
  n_candidates=$((n_candidates + 1))
  id=$(lang_of_path "$f")
  if [[ -z "$id" ]]; then
    # Every file that is not source is counted and named by its extension,
    # read from the base name so a dotted directory is not taken for one; a
    # file with none (a Makefile, a script with a shebang) is named as such.
    n_unknown=$((n_unknown + 1))
    base="${f##*/}"
    case "$base" in
      *.*) ext=".${base##*.}"; case " $unknown_exts " in *" $ext "*) ;; *) unknown_exts="$unknown_exts $ext" ;; esac ;;
      *)    no_ext=1 ;;
    esac
    continue
  fi
  [[ -n "$OPT_LANG" && "$id" != "$OPT_LANG" ]] && continue
  printf '%s\t%s\n' "$id" "$f" >> "$CLASSIFIED"
done < "$CANDIDATES"
LC_ALL=C sort -u -o "$CLASSIFIED" "$CLASSIFIED"
# not_source_kinds — the extensions of the files that are not source, comma
# separated, with "no extension" last when such a file was seen
not_source_kinds() {
  local kinds="${unknown_exts# }"
  kinds="${kinds// /, }"
  [[ -n "$no_ext" ]] && kinds="${kinds:+$kinds, }no extension"
  printf '%s' "$kinds"
}

GROUP_IDS=$(cut -f1 "$CLASSIFIED" | LC_ALL=C sort -u)
if [[ -z "$GROUP_IDS" ]]; then
  echo "$SCRIPT_NAME: nothing to review"
  if (( n_unknown > 0 )) && [[ -z "$OPT_LANG" && -z "$OPT_GLOB" ]]; then
    echo "$SCRIPT_NAME: $n_candidates file(s) in the rung, none with a source extension the language table knows ($(not_source_kinds)); pass --glob '<pattern>' to review one of them as a language of its own" >&2
  fi
  exit 0
fi
n_groups=$(printf '%s\n' "$GROUP_IDS" | grep -c .)
if (( n_unknown > 0 )) && [[ -z "$OPT_LANG" && -z "$OPT_GLOB" ]]; then
  echo "$SCRIPT_NAME: $n_unknown file(s) not reviewed: not source by the language table ($(not_source_kinds))" >&2
fi

# ---------- one bundle ----------
# write_bundle <out> <file>... — the bundle of one language group, with the
# language block configured for it. Sets BUNDLED_N, LISTED_N, DIFF_LINES and
# COMMENT_N for the caller's summary line.
write_bundle() {
  local OUT="$1"; shift   # the bundle directory; the nested helpers read it
  local SCOPE=("$@")
  mkdir -p "$OUT/scope"
  if [[ "$GROUP_ID" == "custom" ]]; then printf 'custom\t%s\n' "$OPT_GLOB" > "$OUT/language.txt"
  else printf '%s\n' "$GROUP_ID" > "$OUT/language.txt"; fi
  [[ -n "$OPT_TEST_RE" ]] && printf '%s\n' "$OPT_TEST_RE" > "$OUT/test-re.txt"
  if [[ "$RUNG" != "all" ]]; then
    sed 's|^\./||' "$CANDIDATES" | grep -E '\.md$' | LC_ALL=C sort -u > "$OUT/docs.txt"
  fi

  # not_bundled_reason <file> — prints the reason, or nothing when it is bundled
  not_bundled_reason() {
    local f="$1" n
    [[ -e "$f" ]] || { printf 'deleted'; return; }
    [[ -f "$f" ]] || { printf 'not a regular file'; return; }
    if [[ -s "$f" ]] && ! grep -Iq . -- "$f" 2>/dev/null; then printf 'binary'; return; fi
    n=$(wc -l < "$f" | tr -d ' ')
    (( n > MAX_LINES )) && { printf '%s lines' "$n"; return; }
    head -5 -- "$f" | grep -qE -- "$LANG_GENERATED_RE" && { printf 'generated'; return; }
    return 0
  }

  local BUNDLED=() f reason
  LISTED_N=0
  : > "$OUT/files.txt"
  for f in "${SCOPE[@]}"; do
    reason=$(not_bundled_reason "$f")
    if [[ -n "$reason" ]]; then
      printf '%s (not bundled: %s)\n' "$f" "$reason" >> "$OUT/files.txt"
      LISTED_N=$((LISTED_N + 1))
      continue
    fi
    printf '%s\n' "$f" >> "$OUT/files.txt"
    BUNDLED+=("$f")
    mkdir -p "$OUT/scope/$(dirname "$f")"
    { printf '==> %s <==\n' "$f"; cat -n -- "$f"; } > "$OUT/scope/$f.txt"
  done
  BUNDLED_N=${#BUNDLED[@]}

  DIFF_LINES=0
  if (( ${#DIFF_ARGS[@]} > 0 )); then
    git diff "${DIFF_ARGS[@]}" "${SCOPE[@]}" > "$OUT/diff.patch" 2>/dev/null || : > "$OUT/diff.patch"
    DIFF_LINES=$(wc -l < "$OUT/diff.patch" | tr -d ' ')
  fi

  if [[ "$RUNG" == "all" ]] && (( ${#BUNDLED[@]} > 0 )); then
    for f in "${BUNDLED[@]}"; do
      printf '%s\t%s\n' "$(dirname "$f")" "$(wc -l < "$f" | tr -d ' ')"
    done | awk -F'\t' '{ files[$1]++; lines[$1] += $2 } END { for (d in files) printf "%s\t%d\t%d\n", d, files[d], lines[d] }' \
         | LC_ALL=C sort > "$OUT/dirs.txt"
  fi

  # comments.txt — the critic's inventory: on a scoped rung the diff's added
  # comment lines plus every comment line of a bundled file the diff does not
  # touch (untracked, or committed and named on the command line); every comment
  # line of the bundle on --all; directives never count.
  # comment_filter — keeps the "file:line:text" lines whose text carries a
  # comment marker at the line start or after whitespace, with every
  # double-quoted string literal blanked first, so a # or // inside a trace
  # format string is not a comment; a """ docstring marker is kept
  comment_filter() {
    LC_ALL=C awk -v re="(^|[[:space:]])($LANG_COMMENT_RE)" '{
      i = index($0, ":"); rest = substr($0, i + 1); t = substr(rest, index(rest, ":") + 1)
      gsub(/"""/, "\001", t)
      gsub(/"([^"\\]|\\.)*"/, "\"\"", t)
      gsub(/\001/, "\"\"\"", t)
      if (t ~ re) print
    }'
  }
  # comment_lines_of <file>... — every comment line of the files, grep -nH shape
  comment_lines_of() {
    (( $# > 0 )) || return 0
    LC_ALL=C grep -nH -e '' -- "$@" 2>/dev/null | comment_filter | LC_ALL=C grep -vE -- "$LANG_DIRECTIVE_RE"
  }
  : > "$OUT/comments.txt"
  if [[ "$RUNG" == "all" ]]; then
    comment_lines_of ${BUNDLED[@]+"${BUNDLED[@]}"} > "$OUT/comments.txt"
  else
    if [[ -s "$OUT/diff.patch" ]]; then
      awk '
        /^\+\+\+ / { f = $2; sub(/^b\//, "", f); next }
        /^--- / { next }
        /^@@ / { s = $3; sub(/^\+/, "", s); sub(/,.*$/, "", s); n = s - 1; next }
        /^\+/ { n++; print f ":" n ":" substr($0, 2); next }
        /^-/ { next }
        { n++ }
      ' "$OUT/diff.patch" | comment_filter | LC_ALL=C grep -vE -- "$LANG_DIRECTIVE_RE" >> "$OUT/comments.txt"
    fi
    # a bundled file the diff does not touch has no added lines: every comment
    # line of it is the critic's (an untracked file, or a committed file named
    # on the command line on a clean tree)
    if (( ${#BUNDLED[@]} > 0 )); then
      local touched b UNTOUCHED=()
      touched=$(awk '/^\+\+\+ / { f = $2; sub(/^b\//, "", f); print f }' "$OUT/diff.patch" 2>/dev/null)
      for b in "${BUNDLED[@]}"; do
        printf '%s\n' "$touched" | grep -qxF -- "$b" || UNTOUCHED+=("$b")
      done
      comment_lines_of ${UNTOUCHED[@]+"${UNTOUCHED[@]}"} >> "$OUT/comments.txt"
    fi
  fi
  # Each comment line gets the first code line below it (" ⏎ <code>"): the
  # declaration a doc comment documents, or the statement an in-body comment
  # names. Files are read once each, in comments.txt order.
  if [[ -s "$OUT/comments.txt" ]]; then
    LC_ALL=C sort -t: -k1,1 -k2,2n "$OUT/comments.txt" | awk -v cre="^[ \t]*($LANG_COMMENT_RE)" '
      {
        i = index($0, ":"); f = substr($0, 1, i - 1); rest = substr($0, i + 1)
        j = index(rest, ":"); l = substr(rest, 1, j - 1) + 0
        if (f != cur) { cur = f; n = 0; delete buf; while ((getline line < f) > 0) buf[++n] = line; close(f) }
        code = ""
        for (k = l + 1; k <= n; k++) {
          s = buf[k]
          if (s ~ /^[ \t]*$/ || s ~ cre) continue
          gsub(/\t/, " ", s); sub(/^ +/, "", s); sub(/ +$/, "", s); code = substr(s, 1, 160); break
        }
        print $0 (code == "" ? "" : " ⏎ " code)
      }' > "$OUT/comments.tmp" && mv "$OUT/comments.tmp" "$OUT/comments.txt"
  fi
  COMMENT_N=$(wc -l < "$OUT/comments.txt" | tr -d ' ')
}

summary_body() { printf '%s files bundled, %s listed not bundled, %sdiff %s lines, %s comment lines → %s' "$BUNDLED_N" "$LISTED_N" "$SKIPPED_NOTE" "$DIFF_LINES" "$COMMENT_N" "$1"; }

# group_files <id> — the group's paths, one per line
group_files() { awk -F'\t' -v id="$1" '$1 == id { print $2 }' "$CLASSIFIED"; }

# name_skipped — the skipped files on stderr, the first 20 by name
MAX_SKIPPED_NAMES=20
name_skipped() {
  awk -F'\t' -v me="$SCRIPT_NAME" -v max="$MAX_SKIPPED_NAMES" '
    NR <= max { printf "%s: skipped %s (%s)\n", me, $1, $2 }
    END { if (NR > max) printf "%s: skipped %d more file(s)\n", me, NR - max }' "$SKIPPED" >&2
}

# keep_skipped <dir> — removes what a plugin left there for a group it does not
# review, but keeps the list of the skipped files
keep_skipped() {
  [[ -f "$1/skipped.txt" ]] || { rm -rf "$1"; return; }
  find "$1" -mindepth 1 -maxdepth 1 ! -name skipped.txt -exec rm -rf {} +
}

# bundle_here <id> <out> — the group reviewed by this plugin; exit 1 when the
# block's exclusions leave nothing: <out> then holds only skipped.txt
bundle_here() {
  GROUP_ID="$1"
  lang_configure "$1" || return 2
  local files=() f reason n_skipped=0
  : > "$SKIPPED"
  rm -f "$2/skipped.txt"
  while IFS= read -r f; do
    if reason=$(skip_reason "$f"); then
      printf '%s\t%s\n' "$f" "$reason" >> "$SKIPPED"
      n_skipped=$((n_skipped + 1))
    else
      files+=("$f")
    fi
  done < <(group_files "$1")
  name_skipped
  if (( ${#files[@]} == 0 )); then
    (( n_skipped > 0 )) || return 1
    mkdir -p "$2" && cp "$SKIPPED" "$2/skipped.txt" \
      && echo "$SCRIPT_NAME: skipped $n_skipped file(s) in all, listed in $2/skipped.txt" >&2
    return 1
  fi
  SKIPPED_NOTE=""
  (( n_skipped > 0 )) && SKIPPED_NOTE="$n_skipped skipped, "
  write_bundle "$2" "${files[@]}"
  (( n_skipped == 0 )) || cp "$SKIPPED" "$2/skipped.txt"
}

SKIPPED=$(mktemp)
load_git_ignored < <(cut -f2 "$CLASSIFIED")

# ---------- one group reviewed here: the flat bundle ----------
# reviewed_here <id> — this plugin reviews the group without asking another:
# its block has the row, and no plugin written for the language is installed
# (or this plugin was handed the group by one).
reviewed_here() {
  is_native "$1" || return 1
  [[ -n "$OPT_LANG" ]] && return 0
  local d; d=$(dedicated_plugin_for "$1")
  [[ -z "$d" || "$d" == "$PLUGIN_NAME" ]] && return 0
  [[ -z "$(installed_plugin_dir "$d")" ]]
}
only_id=$(printf '%s\n' "$GROUP_IDS" | head -1)
if (( n_groups == 1 )) && reviewed_here "$only_id"; then
  [[ -n "$OUT" ]] || OUT=$(mktemp -d)
  if ! bundle_here "$only_id" "$OUT"; then
    echo "$SCRIPT_NAME: nothing to review"
    exit 0
  fi
  echo "$SCRIPT_NAME: $(summary_body "$OUT")"
  exit 0
fi

# ---------- several groups, or a group another plugin reviews ----------
[[ -n "$OUT" ]] || OUT=$(mktemp -d)
rung_args=()
case "$RUNG" in
  base)     rung_args=(--base "$BASE") ;;
  all)      rung_args=(--all) ;;
  explicit) rung_args=(-- "${EXPLICIT[@]}") ;;
esac
pass_args=(--root "$ROOT" --max-lines "$MAX_LINES")
[[ -n "$OPT_TEST_RE" ]] && pass_args+=(--test-re "$OPT_TEST_RE")

# route_to <plugin dir> <id> <out> — the group's bundle written by that
# plugin's ldd-scope.sh. Prints its summary body, and passes on the skipped
# files it names; exit 1 when it found nothing to review, 2 when it could not run.
route_to() {
  local dir="$1" id="$2" out="$3" line err code
  [[ -f "$dir/scripts/ldd-scope.sh" ]] || return 2
  err=$(mktemp)
  line=$(bash "$dir/scripts/ldd-scope.sh" "${pass_args[@]}" --out "$out" --lang "$id" ${rung_args[@]+"${rung_args[@]}"} 2>"$err"); code=$?
  grep "^$SCRIPT_NAME: skipped " "$err" >&2
  rm -f "$err"
  (( code == 0 )) || return 2
  case "$line" in
    *'nothing to review') return 1 ;;
    "$SCRIPT_NAME: "*) printf '%s' "${line#"$SCRIPT_NAME: "}"; return 0 ;;
  esac
  return 2
}

n_excluded=0
n_bundled_groups=0
: > "$OUT/groups.txt"
for id in $GROUP_IDS; do
  dedicated=$(dedicated_plugin_for "$id")
  plugin="" plugin_dir="" bundle="" note="" body=""
  # 1. a plugin written for the language, installed and able to take the group
  if [[ -n "$dedicated" && "$dedicated" != "$PLUGIN_NAME" ]]; then
    dir=$(installed_plugin_dir "$dedicated")
    if [[ -n "$dir" ]]; then
      if body=$(route_to "$dir" "$id" "$OUT/$id"); then
        plugin="$dedicated" plugin_dir="$dir" bundle="$OUT/$id"
      else
        case $? in
          1) note="$dedicated found nothing to review in this group" ;;
          2) [[ -f "$dir/scripts/ldd-scope.sh" ]] && note="$dedicated at $dir could not take the group" || note="$dedicated has no review scripts" ;;
        esac
        keep_skipped "$OUT/$id"
      fi
    else
      note="$(plugin_absence_reason "$dedicated")"
    fi
  fi
  # 2. this plugin's own block
  if [[ -z "$plugin" ]] && is_native "$id"; then
    if bundle_here "$id" "$OUT/$id"; then
      plugin="$PLUGIN_NAME" plugin_dir="$PLUGIN_DIR" bundle="$OUT/$id"
      body=$(summary_body "$bundle")
      [[ -n "$note" ]] && note="$note; reviewed here"
    else
      keep_skipped "$OUT/$id"
      note="${note:+$note; }nothing to review after this block's exclusions"
      n_excluded=$((n_excluded + 1))
      printf '%s\t-\t-\t-\t%s\n' "$id" "$note" >> "$OUT/groups.txt"
      echo "$SCRIPT_NAME[$id]: $note"
      continue
    fi
  fi
  # 3. the plugin that reviews any language
  if [[ -z "$plugin" && "$PLUGIN_NAME" != "$GENERIC_PLUGIN" ]]; then
    dir=$(installed_plugin_dir "$GENERIC_PLUGIN")
    if [[ -z "$dir" ]]; then
      note="${note:+$note; }$(plugin_absence_reason "$GENERIC_PLUGIN")"
    elif body=$(route_to "$dir" "$id" "$OUT/$id"); then
      plugin="$GENERIC_PLUGIN" plugin_dir="$dir" bundle="$OUT/$id"
    else
      case $? in
        1) note="${note:+$note; }$GENERIC_PLUGIN found nothing to review in this group" ;;
        *) note="${note:+$note; }$GENERIC_PLUGIN at $dir could not take the group" ;;
      esac
      keep_skipped "$OUT/$id"
    fi
  fi
  # 4. nobody: the group is excluded, every file named
  if [[ -z "$plugin" ]]; then
    n=0
    while IFS= read -r f; do
      [[ -n "$f" ]] || continue
      n=$((n + 1))
      echo "$f: no language block matched (.${f##*.})" >&2
    done < <(awk -F'\t' -v id="$id" '$1 == id { print $2 }' "$CLASSIFIED")
    ext=$(awk -F'\t' -v id="$id" '$1 == id { print $2; exit }' "$CLASSIFIED"); ext=".${ext##*.}"
    note="no language block matched ($ext)${note:+; $note}"
    n_excluded=$((n_excluded + 1))
    printf '%s\t-\t-\t-\t%s\n' "$id" "$note" >> "$OUT/groups.txt"
    echo "$SCRIPT_NAME[$id]: $n files excluded: $note"
    continue
  fi
  n_bundled_groups=$((n_bundled_groups + 1))
  printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$plugin" "$plugin_dir" "$bundle" "$note" >> "$OUT/groups.txt"
  label="$id"
  [[ "$plugin" != "$PLUGIN_NAME" ]] && label="$id via $plugin"
  [[ -n "$note" ]] && label="$label ($note)"
  echo "$SCRIPT_NAME[$label]: $body"
done

ids=$(printf '%s\n' "$GROUP_IDS" | tr '\n' ' '); ids="${ids% }"
echo "$SCRIPT_NAME: $n_groups language groups (${ids// /, }), $n_excluded excluded → $OUT"
(( n_bundled_groups > 0 )) || exit 1
exit 0
