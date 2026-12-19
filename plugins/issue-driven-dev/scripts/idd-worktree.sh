#!/usr/bin/env bash
# idd-worktree.sh — git-worktree lifecycle helper for parallel IDD (Case B)
#
# Lets multiple IDD pipelines run concurrently in separate Claude Code windows
# without working-tree / branch / staging collision. Each issue gets its own
# worktree at `.claude/worktrees/idd-<N>/` on a feature branch, driven via the
# existing `--cwd` flag (e.g. `idd-implement #N --cwd <path>`).
#
# See: plugins/issue-driven-dev/references/worktree-isolation.md
#      PsychQuant/issue-driven-development#167
#
# Usage:
#   idd-worktree.sh create  <N> [--slug <s>] [--repo-root <path>]
#   idd-worktree.sh cleanup <N> [--force]    [--repo-root <path>]
#   idd-worktree.sh list                     [--repo-root <path>]
#
# create stdout (success): the absolute worktree path (for `--cwd`). Nothing else.
# All diagnostics go to stderr.
#
# Exit codes:
#   0  success (incl. idempotent re-create / cleanup no-op — a cleanup no-op
#      prints a `note:` line on stderr, and lists worktrees that look like
#      issue <N> but are not `idd-<N>`, #323)
#   1  generic error
#   2  usage error (bad subcommand / non-numeric or missing N)
#   3  target is not a git repository
#   4  branch-name conflict (idd/<N>-* already checked out on a DIFFERENT worktree)
#   5  cleanup refused — the worktree, or a submodule in it, holds work that is
#      nowhere else (uncommitted changes; in a submodule also commits on no
#      remote and stashes), or a check for that failed, and --force not given
#   6  create: the submodules could not be initialized (#461). No path on
#      stdout. A worktree and branch made by this call are removed again; ones
#      that were already there are kept.
#
# Env:
#   IDD_WORKTREE_NO_GH=1   skip the gh-title slug derivation (offline / hermetic)

set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/runtime-ignore.sh"

PROG="$(basename "$0")"
GH_REST="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/gh-rest.sh"

err()   { printf '%s\n' "$*" >&2; }
usage() {
  err "Usage:"
  err "  $PROG create  <N> [--slug <s>] [--repo-root <path>]"
  err "  $PROG cleanup <N> [--force]    [--repo-root <path>]"
  err "  $PROG list                     [--repo-root <path>]"
}

# --- arg parse ----------------------------------------------------------------

SUBCMD="${1:-}"
[ -n "$SUBCMD" ] || { usage; exit 2; }
shift || true

N=""
SLUG=""
FORCE=""
REPO_ROOT_FLAG=""

# First positional (the issue number) is only consumed for create/cleanup.
case "$SUBCMD" in
  create|cleanup)
    # Peek: the next non-flag token is N.
    if [ "${1:-}" != "" ] && [ "${1#-}" = "$1" ]; then
      N="$1"; shift
    fi
    ;;
esac

while [ "$#" -gt 0 ]; do
  case "$1" in
    --slug)      shift; SLUG="${1:-}" ;;
    --slug=*)    SLUG="${1#--slug=}" ;;
    --force)     FORCE=1 ;;
    --repo-root) shift; REPO_ROOT_FLAG="${1:-}" ;;
    --repo-root=*) REPO_ROOT_FLAG="${1#--repo-root=}" ;;
    -* )         err "Unknown flag: $1"; usage; exit 2 ;;
    * )          err "Unexpected argument: $1"; usage; exit 2 ;;
  esac
  shift || true
done

# --- repo root resolution -----------------------------------------------------

RESOLVE_FROM="${REPO_ROOT_FLAG:-$PWD}"
[ -d "$RESOLVE_FROM" ] || { err "✗ path does not exist: $RESOLVE_FROM"; exit 3; }
git -C "$RESOLVE_FROM" rev-parse --git-dir >/dev/null 2>&1 || {
  err "✗ not a git repository: $RESOLVE_FROM (pass --repo-root /path/to/repo)"
  exit 3
}
# Anchor on the MAIN worktree root (where .claude/worktrees/ physically lives),
# NOT the current linked worktree. `git worktree list` shares the repo's worktree
# set, and its first entry is always the main worktree regardless of which
# worktree we're invoked from. Using `rev-parse --show-toplevel` instead would
# return the *current* linked worktree when called from inside one (e.g. idd-close
# GC running with --cwd <worktree>), making cleanup/list look in the wrong tree
# and silently no-op. (#167 verify P2 — codex fixture)
REPO_ROOT="$(git -C "$RESOLVE_FROM" worktree list --porcelain 2>/dev/null \
  | awk '/^worktree /{print substr($0, 10); exit}')"
[ -n "$REPO_ROOT" ] || {
  err "✗ could not resolve main worktree root from $RESOLVE_FROM"
  exit 3
}

WT_BASE="$REPO_ROOT/.claude/worktrees"

# --- shared helpers -----------------------------------------------------------

# Validate N is a positive integer. Strict — blocks path-injection via the
# worktree dir name (Scoundrel lens: `create ../../etc` must never resolve).
require_numeric_n() {
  case "$N" in
    "" )            err "✗ missing issue number"; usage; exit 2 ;;
    *[!0-9]* | 0* ) err "✗ issue number must be a positive integer: '$N'"; exit 2 ;;
  esac
}

# Default base branch for new feature branches: prefer origin/HEAD's target,
# then a local main/master, else current HEAD.
default_base() {
  local ref
  ref="$(git -C "$REPO_ROOT" symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null)"
  if [ -n "$ref" ]; then printf '%s\n' "${ref#refs/remotes/}"; return; fi
  for b in main master; do
    if git -C "$REPO_ROOT" show-ref --verify --quiet "refs/heads/$b"; then
      printf '%s\n' "$b"; return
    fi
  done
  printf 'HEAD\n'
}

# slugify: lowercase, non-alnum runs → '-', trim, cap 40 chars.
slugify() {
  printf '%s' "$1" \
    | tr '[:upper:]' '[:lower:]' \
    | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//' \
    | cut -c1-40 \
    | sed -E 's/-+$//'
}

# Resolve slug: --slug, else gh issue title (unless disabled / unavailable), else "".
resolve_slug() {
  if [ -n "$SLUG" ]; then slugify "$SLUG"; return; fi
  if [ -z "${IDD_WORKTREE_NO_GH:-}" ] && command -v gh >/dev/null 2>&1; then
    local title repo
    # REST through lib/gh-rest.sh (the porcelain issue read is GraphQL, which Claude Code cloud
    # sessions block — #416). The repository and its host are named: those of the origin the worktree's
    # branch starts from, not whatever another remote or GH_REPO says.
    repo="$(git -C "$REPO_ROOT" remote get-url origin 2>/dev/null)" || repo=""
    case "$repo" in https://*|ssh://*|git@*) ;; *) repo="" ;; esac   # a path or a proxy names no host
    title="$(cd "$REPO_ROOT" && bash "$GH_REST" issue-view "$N" ${repo:+--repo "$repo"} --json title 2>/dev/null \
      | python3 -I -c 'import json,sys; print(json.load(sys.stdin).get("title") or "")' 2>/dev/null)" || title=""
    if [ -n "$title" ]; then slugify "$title"; return; fi
  fi
  printf ''   # bare → branch idd/<N>
}

# Print the worktree path checked out on a branch matching idd/<N> or idd/<N>-*,
# if any. Empty if none. Uses porcelain for robust parsing.
worktree_for_issue() {
  git -C "$REPO_ROOT" worktree list --porcelain 2>/dev/null | awk -v n="$N" '
    /^worktree / { path = substr($0, 10) }
    /^branch /   {
      b = substr($0, 8); sub(/^refs\/heads\//, "", b)
      if (b == "idd/" n || b ~ ("^idd/" n "-")) { print path; exit }
    }
  '
}

# Is PATH a registered worktree of this repo?
is_registered_worktree() {
  git -C "$REPO_ROOT" worktree list --porcelain 2>/dev/null \
    | grep -qxF "worktree $1"
}

ensure_gitignore() {
  idd_ignore_runtime_paths "$REPO_ROOT" || \
    err "⚠ could not install local runtime excludes for $REPO_ROOT; check untracked state before staging"
}

# One path per line, relative to $1: the submodules of worktree $1, at any depth,
# that have no content. Nothing when there is no .gitmodules; git submodule is
# not called then. Returns non-zero when git cannot list them.
missing_submodules() {
  [ -e "$1/.gitmodules" ] || return 0
  local out
  out="$(git -C "$1" submodule status --recursive)" || return 1
  printf '%s\n' "$out" | sed -n 's/^-[0-9a-f]* //p'
}

# #461: `git worktree add` leaves submodule directories empty, so a build that
# needs one fails on its first run. Only submodules without content are touched:
# in a worktree that is already there, somebody may be working in the others.
# Like the CI gate's own step (#655, idd-ci-gate.sh), without a password prompt.
init_submodules() {
  local missing path top left
  missing="$(missing_submodules "$1")" || return 1
  [ -n "$missing" ] || return 0
  while IFS= read -r path; do
    top="$(git -C "$1/$path/.." rev-parse --show-toplevel)" || return 1
    ( cd "$top" && \
      GIT_TERMINAL_PROMPT=0 git submodule --quiet update --init --recursive -- "${path#"${top#"$1"/}"/}" ) </dev/null >&2 || return 1
  done <<EOF
$missing
EOF
  left="$(missing_submodules "$1")" || return 1
  # git skips a submodule the configuration turns off (update=none) and reports success
  [ -z "$left" ] || err "⚠ submodule(s) git skipped, without content in the worktree: $(printf '%s' "$left" | tr '\n' ',')"
  return 0
}

# Whether removing worktree $1 loses nothing of its submodules. Their repositories
# are in the worktree's own git directory, under modules/, and go with it. All of
# them are read, not only the submodules of the commit checked out now: after a
# switch to a commit without the submodule its repository is still there. Prints
# what is in the way and returns non-zero: work that is nowhere else (a commit on
# no remote branch and no tag, reachable from HEAD, a branch or the reflog; a
# stash; uncommitted changes), or anything that could not be read. Every git
# command's exit status counts; empty output of a failed one is not "nothing".
submodules_removable() {
  local gd links link list dir repo out
  gd="$(git -C "$1" rev-parse --absolute-git-dir)" || { printf 'the git directory of the worktree could not be read\n'; return 1; }
  # a submodule that keeps its repository in its own folder is not below modules/
  links="$(git -C "$1" -c core.quotePath=false ls-files -s)" || { printf 'the index of the worktree could not be read\n'; return 1; }
  while IFS= read -r link; do
    case "$link" in 160000\ *) ;; *) continue ;; esac
    link="${link#*$'\t'}"
    [ ! -d "$1/$link/.git" ] || { printf '%s: its repository is in its own folder; check it by hand\n' "$link"; return 1; }
  done <<EOF
$links
EOF
  [ -d "$gd/modules" ] || return 0
  list="$(find "$gd/modules" -type d -name objects -prune -print)" || { printf 'the submodule repositories could not be listed\n'; return 1; }
  [ -n "$list" ] || { printf 'no repository found below %s\n' "$gd/modules"; return 1; }
  while IFS= read -r dir; do
    dir="${dir%/objects}"; repo="${dir#"$gd/modules/"}"
    out="$(git --git-dir="$dir" rev-list --max-count=1 HEAD --branches --reflog --not --remotes --tags)" \
      || { printf '%s: its commits could not be read\n' "$repo"; return 1; }
    [ -z "$out" ] || { printf '%s: a commit that is on no remote branch and no tag\n' "$repo"; return 1; }
    out="$(git --git-dir="$dir" stash list)" || { printf '%s: its stash could not be read\n' "$repo"; return 1; }
    [ -z "$out" ] || { printf '%s: a stash\n' "$repo"; return 1; }
    out="$(git --git-dir="$dir" status --porcelain --ignore-submodules=none)" \
      || { printf '%s: its working tree could not be read\n' "$repo"; return 1; }
    [ -z "$out" ] || { printf '%s: uncommitted changes\n' "$repo"; return 1; }
  done <<EOF
$list
EOF
  return 0
}

# --- subcommands --------------------------------------------------------------

cmd_create() {
  require_numeric_n
  local wt_dir="$WT_BASE/idd-$N"

  # 1. Idempotent: canonical worktree already registered AND on this issue's
  #    branch → print path, done. A canonical path registered on a wrong branch
  #    (idd/999-*) is a conflict, not idempotent success — returning exit 0 there
  #    would mislead the caller into using a worktree on the wrong issue's branch.
  #    (#167 verify P2 — codex + agents:logic cross-confirmed)
  if is_registered_worktree "$wt_dir"; then
    local cur_branch
    cur_branch="$(git -C "$wt_dir" branch --show-current 2>/dev/null)"
    case "$cur_branch" in
      "idd/$N" | "idd/$N-"*)
        if ! init_submodules "$wt_dir"; then
          err "✗ the submodules could not be initialized in $wt_dir (git's message is above)."
          err "  The worktree was already there and is kept."
          return 6
        fi
        printf '%s\n' "$wt_dir"
        return 0
        ;;
      *)
        err "✗ worktree $wt_dir exists but is on branch '$cur_branch' (expected idd/$N or idd/$N-*)."
        err "  It does not belong to issue #$N — resolve manually or clean it up first."
        return 4
        ;;
    esac
  fi

  # 2. Conflict: issue N already checked out on a DIFFERENT worktree → refuse.
  local existing
  existing="$(worktree_for_issue)"
  if [ -n "$existing" ] && [ "$existing" != "$wt_dir" ]; then
    err "✗ issue #$N is already checked out on a worktree at: $existing"
    err "  (a branch idd/$N-* is in use elsewhere). Use that worktree, or clean it up first."
    return 4
  fi

  ensure_gitignore
  mkdir -p "$WT_BASE"

  local slug branch made=""
  slug="$(resolve_slug)"
  branch="idd/$N${slug:+-$slug}"

  # 3. Reuse: branch exists but not checked out anywhere (e.g. left by cleanup).
  if git -C "$REPO_ROOT" show-ref --verify --quiet "refs/heads/$branch"; then
    if ! git -C "$REPO_ROOT" worktree add -q "$wt_dir" "$branch" 2>/dev/null; then
      err "✗ failed to attach worktree to existing branch $branch"
      return 1
    fi
  else
    # 4. Fresh: create the feature branch from the default base.
    local base; base="$(default_base)"
    if ! git -C "$REPO_ROOT" worktree add -q -b "$branch" "$wt_dir" "$base" 2>/dev/null; then
      err "✗ failed to create worktree $wt_dir on new branch $branch (base $base)"
      return 1
    fi
    made="$(git -C "$wt_dir" rev-parse HEAD 2>/dev/null)"
  fi

  if ! init_submodules "$wt_dir"; then
    # Taken back, so that nothing that cannot build is left looking ready, and the next create starts anew.
    git -C "$REPO_ROOT" worktree remove --force "$wt_dir" >/dev/null 2>&1 \
      || err "⚠ could not remove $wt_dir; remove it by hand: git worktree remove --force $wt_dir"
    [ -z "$made" ] || git -C "$REPO_ROOT" update-ref -d "refs/heads/$branch" "$made" 2>/dev/null
    err "✗ the submodules could not be initialized (git's message is above); no worktree was made for issue #$N."
    return 6
  fi

  printf '%s\n' "$wt_dir"
  return 0
}

# Registered worktrees, other than idd-<N> itself, whose directory or branch
# names issue <N>: a directory `idd-<N>-…`, or a branch `idd/<N>-…` or
# `…idd-<N>-…`. One "<path>  [<branch>]" per line. Read-only.
lookalike_worktrees() {
  git -C "$REPO_ROOT" worktree list --porcelain 2>/dev/null | awk -v n="$N" '
    /^worktree / { path = substr($0, 10); branch = "" }
    /^branch /   { branch = substr($0, 8); sub(/^refs\/heads\//, "", branch) }
    /^$/         { emit() }
    END          { emit() }
    function emit(   base) {
      if (path == "") return
      base = path; sub(/.*\//, "", base)
      if (index(base, "idd-" n "-") == 1 || index(branch, "idd/" n "-") == 1 || index(branch, "idd-" n "-") > 0)
        printf "%s  [%s]\n", path, (branch == "" ? "detached" : branch)
      path = ""; branch = ""
    }
  '
}

cmd_cleanup() {
  require_numeric_n
  local wt_dir="$WT_BASE/idd-$N"

  # No-op if not a registered worktree (idempotent) — still exit 0, but SAY so
  # (#323). Exit 0 alone could not tell "removed" from "nothing here to
  # remove", and the two call for opposite follow-ups: a worktree made for this
  # issue by something other than `create` (the harness's own worktree
  # isolation names it idd-<N>-<slug>) was left in place while the caller read
  # "cleaned up". The note goes to stderr; nothing is removed on this path.
  if ! is_registered_worktree "$wt_dir"; then
    err "note: no worktree registered at $wt_dir — nothing removed."
    local others
    others=$(lookalike_worktrees)
    if [ -n "$others" ]; then
      err "  worktree(s) that look like issue #$N but were not created by this helper (left in place):"
      printf '%s\n' "$others" | while IFS= read -r line; do err "    $line"; done
      err "  remove one by hand with: git worktree remove <path>"
    fi
    return 0
  fi

  # Refuse dirty unless --force — own pre-check for a clean exit-5 (not git's
  # generic error), so callers can distinguish "blocked by uncommitted work".
  local force_flag="" state why
  if [ -n "$FORCE" ]; then
    force_flag="--force"
  else
    if ! state="$(git -C "$wt_dir" status --porcelain --ignore-submodules=none)"; then
      err "✗ could not read the state of $wt_dir; nothing removed."
      err "  re-run with --force to discard it."
      return 5
    fi
    if [ -n "$state" ]; then
      err "✗ worktree has uncommitted changes: $wt_dir"
      err "  commit/stash them, or re-run with --force to discard."
      return 5
    fi
    if ! why="$(submodules_removable "$wt_dir")"; then
      err "✗ a submodule in $wt_dir may hold work that is nowhere else; nothing removed:"
      err "    $why"
      err "  push or save it, or re-run with --force to discard."
      return 5
    fi
    # git refuses a worktree that holds submodule repositories unless forced; every one was read above.
    if [ -d "$(git -C "$wt_dir" rev-parse --absolute-git-dir)/modules" ]; then force_flag="--force"; fi
  fi
  if ! git -C "$REPO_ROOT" worktree remove $force_flag "$wt_dir" 2>/dev/null; then
    err "✗ git worktree remove failed for $wt_dir"
    return 1
  fi
  # Branch is intentionally left intact (an associated PR may be open/merged).
  return 0
}

cmd_list() {
  git -C "$REPO_ROOT" worktree list --porcelain 2>/dev/null | awk '
    /^worktree / { path = substr($0, 10); branch = "" }
    /^branch /   { branch = substr($0, 8); sub(/^refs\/heads\//, "", branch) }
    /^$/         { emit() }
    END          { emit() }
    function emit() {
      if (path == "") return
      # only IDD worktrees: .../.claude/worktrees/idd-<N>
      if (match(path, /\/\.claude\/worktrees\/idd-[0-9]+$/)) {
        n = path; sub(/.*\/idd-/, "", n)
        printf "%s\t%s\t%s\n", n, branch, path
      }
      path = ""; branch = ""
    }
  '
  return 0
}

case "$SUBCMD" in
  create)  cmd_create ;;
  cleanup) cmd_cleanup ;;
  list)    cmd_list ;;
  *)       err "Unknown subcommand: $SUBCMD"; usage; exit 2 ;;
esac
exit $?
