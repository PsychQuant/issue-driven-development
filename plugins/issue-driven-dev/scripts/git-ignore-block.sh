#!/usr/bin/env bash
# git-ignore-block.sh — idempotent, marker-delimited git ignore-block writer.
#
# Shared primitive for:
#   - idd-issue Step 0.5.E third-party clone setup (#192) — direction=exclude,
#     target .git/info/exclude (keep IDD config out of an upstream you don't own)
#   - idd-issue Stage 4.5 jsonl carve-out (#55) — direction=re-include,
#     target .gitignore (re-include a run-log path whose parent dir is excluded)
#
# See: openspec/changes/archive/2027-01-02-add-third-party-clone-setup/design.md D4.
#
# Usage:
#   git-ignore-block.sh --target <file> --marker <marker-line> \
#                       --direction <exclude|re-include> [--] PATH_OR_PATTERN...
#
#   direction=exclude    : args written verbatim as ignore patterns.
#   direction=re-include : each arg is a path; expanded to the parent-dir
#                          carve-out chain (!a / a/* / !a/b / a/b/* / !a/b/c)
#                          so the path is trackable even when an ancestor is
#                          excluded (git "cannot re-include a file if a parent
#                          directory of that file is excluded" rule).
#
# Idempotent: same marker + body → no-op; same marker, different body → the old
# block is removed and the new one goes to the end of the file; surrounding user
# content preserved. The block is bracketed by BEGIN/END sentinels derived from
# the marker, so the removal is exact (no fragile pattern state-machine).
#
# Targets (#194, #431, #447) — the helper only writes git ignore files:
#   <git-dir>/info/exclude  the git dir must be a real directory that git
#                           accepts; info/ is created when missing, one level.
#   <dir>/.gitignore        <dir> must already exist and lie inside a git work
#                           tree (not in a git dir); no directory is created.
# In both, neither the target nor info/ may be a symlink, an existing target must
# be a regular file, and a target that starts with '-', ends with '/' or holds a
# control character is refused. GIT_DIR, GIT_WORK_TREE and GIT_COMMON_DIR from
# the caller are ignored, so only the target path decides.
#
# Exit: 0 written or no-op, 1 a write failed (the file may be left as it was or
# with the old block removed and the new one missing), 2 usage error, target
# refused, or a BEGIN sentinel without its END in the target (nothing written).

set -u
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR

TARGET="" MARKER="" DIRECTION=""
PATTERNS=()
need_val() { [ "$1" -ge 2 ] || { echo "✗ git-ignore-block: $2 needs a value" >&2; exit 2; }; }
while [ $# -gt 0 ]; do
  case "$1" in
    --target)    need_val $# --target;    TARGET="$2";    shift 2 ;;
    --marker)    need_val $# --marker;    MARKER="$2";    shift 2 ;;
    --direction) need_val $# --direction; DIRECTION="$2"; shift 2 ;;
    --)          shift; while [ $# -gt 0 ]; do PATTERNS+=("$1"); shift; done ;;
    -*)          echo "✗ git-ignore-block: unknown option: $1" >&2; exit 2 ;;
    *)           PATTERNS+=("$1"); shift ;;
  esac
done

[ -n "$TARGET" ] || { echo "✗ git-ignore-block: --target required" >&2; exit 2; }
[ -n "$MARKER" ] || { echo "✗ git-ignore-block: --marker required" >&2; exit 2; }
[ ${#PATTERNS[@]} -gt 0 ] || { echo "✗ git-ignore-block: at least one pattern/path required" >&2; exit 2; }
case "$DIRECTION" in
  exclude|re-include) ;;
  *) echo "✗ git-ignore-block: --direction must be exclude|re-include (got '${DIRECTION}')" >&2; exit 2 ;;
esac

# A control character in --target is refused before anything else: `$(dirname …)`
# strips trailing newlines, so the allowlist below could check one path while the
# write lands on another (#431 verify).
case "$TARGET" in
  *[[:cntrl:]]*) echo "✗ git-ignore-block: --target contains a control character (refusing to write)." >&2; exit 2 ;;
esac
# A leading '-' would be read as an option by basename/dirname/touch, and a
# trailing '/' makes basename name the directory while touch fails on it (#447).
case "$TARGET" in
  -*) echo "✗ git-ignore-block: --target '$TARGET' starts with '-' (refusing to write; prefix it with ./)." >&2; exit 2 ;;
  */) echo "✗ git-ignore-block: --target '$TARGET' ends with '/' (refusing to write)." >&2; exit 2 ;;
esac
# The append below follows a symlink, so a symlinked target (dangling or not)
# would write wherever it points — e.g. .git/hooks/pre-commit (#447). An existing
# target must be a regular file: grep on a directory fails, on a FIFO it blocks.
if [ -L "$TARGET" ]; then
  echo "✗ git-ignore-block: --target '$TARGET' is a symlink (refusing to write through it)." >&2
  exit 2
fi
if [ -e "$TARGET" ] && [ ! -f "$TARGET" ]; then
  echo "✗ git-ignore-block: --target '$TARGET' exists but is not a regular file (refusing to write)." >&2
  exit 2
fi

# Target allowlist (#194) — the helper only ever writes git ignore files. Reject
# any other --target so a future caller passing untrusted input can't write to an
# executable path like .git/hooks/pre-commit (which git RUNS). The legitimate
# targets are `<dir>/.gitignore` in a work tree and `<git-dir>/info/exclude`.
TARGET_BASE="$(basename "$TARGET")"
case "$TARGET_BASE" in
  .gitignore|exclude) ;;
  *) echo "✗ git-ignore-block: --target basename '$TARGET_BASE' not allowed — only '.gitignore' or 'exclude' (refusing to write outside git ignore files)." >&2; exit 2 ;;
esac
# An `exclude` target must sit in info/ under a real git dir (#431). The basename
# alone let any <dir>/exclude through — including /info/exclude, which callers
# produce when `git rev-parse --git-dir` prints nothing outside any repository —
# and a mkdir -p (removed in #447) then created its parent directories. The git dir must be
# a directory: `git --git-dir` also accepts a .git FILE (linked worktree,
# submodule) by following its gitdir: line, and nothing can be written under it.
TARGET_PARENT="$(dirname "$TARGET")"
if [ "$TARGET_BASE" = exclude ]; then
  TARGET_GIT_DIR="$(dirname "$TARGET_PARENT")"
  if [ "$(basename "$TARGET_PARENT")" != info ] || [ ! -d "$TARGET_GIT_DIR" ] \
     || ! git --git-dir="$TARGET_GIT_DIR" rev-parse --git-dir >/dev/null 2>&1; then
    echo "✗ git-ignore-block: --target '$TARGET' is not <git-dir>/info/exclude of a git repository (refusing to write)." >&2
    exit 2
  fi
  # info -> hooks would put the block in hooks/exclude (#447).
  if [ -L "$TARGET_PARENT" ]; then
    echo "✗ git-ignore-block: '$TARGET_PARENT' is a symlink (refusing to write through it)." >&2
    exit 2
  fi
  if [ ! -d "$TARGET_PARENT" ]; then
    mkdir "$TARGET_PARENT" \
      || { echo "✗ git-ignore-block: cannot create '$TARGET_PARENT'." >&2; exit 1; }
  fi
else
  # A .gitignore belongs in an existing directory of a work tree (#447): the
  # basename alone let /.gitignore through and mkdir -p created any parent. `git
  # -C` follows a symlinked parent, so a directory linked into .git/ answers
  # "false" here; inside a git dir rev-parse prints false and exits 0.
  if [ ! -d "$TARGET_PARENT" ] \
     || [ "$(git -C "$TARGET_PARENT" rev-parse --is-inside-work-tree 2>/dev/null || :)" != true ]; then
    echo "✗ git-ignore-block: --target '$TARGET' is not in an existing directory of a git work tree (refusing to write)." >&2
    exit 2
  fi
fi

# --- Build block body ---------------------------------------------------------
BODY=()
if [ "$DIRECTION" = "exclude" ]; then
  for p in "${PATTERNS[@]}"; do BODY+=("$p"); done
else
  # re-include: expand each path into the parent-dir carve-out chain.
  for path in "${PATTERNS[@]}"; do
    path="${path#/}"; path="${path%/}"
    IFS='/' read -ra comps <<< "$path"
    prefix=""
    n=${#comps[@]}
    for ((i=0; i<n; i++)); do
      if [ -z "$prefix" ]; then prefix="${comps[i]}"; else prefix="$prefix/${comps[i]}"; fi
      BODY+=("!$prefix")
      if [ $((i+1)) -lt "$n" ]; then BODY+=("$prefix/*"); fi
    done
  done
fi

BEGIN="# >>> ${MARKER} >>>"
END="# <<< ${MARKER} <<<"

new_block() {
  printf '%s\n' "$BEGIN" && printf '%s\n' "${BODY[@]}" && printf '%s\n' "$END"
}
# A write that fails exits 1 (#447): callers (Stage 4.5, runtime-ignore.sh, the
# correction archive) decide from the exit code whether the block is in place.
write_failed() { echo "✗ git-ignore-block: $1" >&2; exit 1; }

touch "$TARGET" || write_failed "cannot create or open '$TARGET'."

# --- Idempotent write ---------------------------------------------------------
# grep exit 2 is a read error, not "no block": appending then would duplicate it.
# (Written so that `bash -e`, which runtime-ignore.sh uses, does not stop on 1.)
HAS_BLOCK=0
grep -qF "$BEGIN" "$TARGET" || HAS_BLOCK=$?
[ "$HAS_BLOCK" -le 1 ] || write_failed "cannot read '$TARGET'."
if [ "$HAS_BLOCK" -eq 0 ]; then
  # Refuse to edit a file with a BEGIN sentinel but no matching END — the stale
  # removal would otherwise delete from BEGIN to EOF and eat unrelated user
  # content (violating the "surrounding content preserved" guarantee). The tool
  # never produces such a file itself; this only fires on external corruption.
  if ! grep -qF "$END" "$TARGET"; then
    echo "✗ git-ignore-block: '$TARGET' has the BEGIN sentinel but no END sentinel." >&2
    echo "  Refusing to edit (would delete to EOF). Fix the block manually, then re-run." >&2
    exit 2
  fi
  existing="$(awk -v b="$BEGIN" -v e="$END" '$0==b{f=1} f{print} $0==e{f=0}' "$TARGET")"
  desired="$(new_block)"
  if [ "$existing" = "$desired" ]; then
    exit 0   # same marker + same body → no-op
  fi
  # Remove stale block (BEGIN..END inclusive), preserving everything else.
  # mktemp (not a predictable "$TARGET.tmp") avoids symlink-clobber / TOCTOU.
  tmp="$(mktemp "$TARGET_PARENT/.idd-ignore-block.XXXXXX")" \
    || write_failed "mktemp failed in $TARGET_PARENT"
  awk -v b="$BEGIN" -v e="$END" '
    $0==b{skip=1}
    !skip{print}
    $0==e{skip=0}
  ' "$TARGET" > "$tmp" || { rm -f "$tmp"; write_failed "cannot write the temp file for '$TARGET'."; }
  mv "$tmp" "$TARGET" || { rm -f "$tmp"; write_failed "cannot replace '$TARGET'."; }
fi

# Append fresh block, with a blank-line separator when the file already has
# content (and does not already end in a blank line).
if [ -s "$TARGET" ] && [ -n "$(tail -c1 "$TARGET")" ]; then
  printf '\n' >> "$TARGET" || write_failed "cannot append to '$TARGET'."
fi
new_block >> "$TARGET" || write_failed "cannot append to '$TARGET'."
exit 0
