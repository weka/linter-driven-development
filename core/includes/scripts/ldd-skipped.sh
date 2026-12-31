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
