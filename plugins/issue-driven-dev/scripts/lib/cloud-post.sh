#!/usr/bin/env bash
# cloud-post.sh — make a Claude Code cloud session ready to post, for every skill that does it itself (#779, #958).
#
# Source it; it defines two functions. scripts/cloud-close-prep.sh (/idd-close) and scripts/cloud-post-prep.sh
# (/idd-comment, /idd-edit, /idd-reorganize) call them; each says in its own words what was stopped.
#
#   idd_cloud_post_ready REPO [first]   exit 0 when a text can be posted to REPO from here. Exit 1 when not: the reason is
#                                       in $IDD_CLOUD_STOP, nothing was posted, and no check was skipped. In this order:
#        1. the session has a security hold (#778)        → stop
#        2. the repository cannot be read over REST       → stop, with the hint of gh-rest.sh (attach the repository)
#        3. no python3 on PATH loads the Markdown parser that gh-egress.sh scans with → install the versions pinned in
#           requirements-egress.txt into the first python3 on PATH, and look again; when that fails, stop. The container
#           is thrown away with the session. With `first`, for /idd-edit alone, the first python3 on PATH has to load it:
#           idd-edit-helper.py parses with the interpreter it runs on, where gh-egress.sh looks further on PATH (#580).
#   idd_cloud_parser_ready [first]      the question of 3 alone
#
# The gates of gh-egress.sh are unchanged: what this does not make ready, they refuse. The caller has asked
# idd_is_cloud_session before. Sourcing it fails when lib/cloud-session.sh is missing; the caller stops then, because a
# function that is not there would read as "not a cloud session". Contract: references/claude-code-remote-tools.md.

IDD_CLOUD_POST_SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." >/dev/null && pwd)"
. "$IDD_CLOUD_POST_SCRIPTS/lib/cloud-session.sh" || return 1

idd_cloud_parser_ready() {
  local IFS=: d
  for d in $PATH; do
    case "$d" in /*) ;; *) continue ;; esac
    [ -x "$d/python3" ] || continue
    "$d/python3" -I "$IDD_CLOUD_POST_SCRIPTS/lib/mention_scan_text.py" --probe </dev/null >/dev/null 2>&1 && return 0
    [ "${1:-}" != first ] || return 1
  done
  return 1
}

idd_cloud_post_ready() {
  local err out req="$IDD_CLOUD_POST_SCRIPTS/requirements-egress.txt"
  IDD_CLOUD_STOP=""
  if [ "$(idd_cloud_hold_kind)" = security ]; then
    IDD_CLOUD_STOP="an earlier run in this session found a security problem, and nothing is posted until a person checked it and cleared the hold: $(idd_cloud_hold_reason)"; return 1
  fi
  if ! err=$(bash "$IDD_CLOUD_POST_SCRIPTS/lib/gh-rest.sh" repo-view --repo "$1" --json nameWithOwner 2>&1 >/dev/null); then
    IDD_CLOUD_STOP="$1 cannot be read from this cloud session: $(printf '%s' "$err" | tr '\n' ' ')"; return 1
  fi
  idd_cloud_parser_ready "${2:-}" && return 0
  echo "→ Cloud session: installing the Markdown parser that checks every comment before it is posted ($(grep -v '^#' "$req" | tr '\n' ' ' | sed 's/ $//'))"
  # from / and without PYTHONPATH: `-m` looks in the working directory first, and that is the repository being worked on
  _idd_cloud_pip() { (cd / && env -u PYTHONPATH python3 -m pip install -q --disable-pip-version-check --only-binary :all: "$@" -r "$req" 2>&1); }
  out=$(_idd_cloud_pip) \
    || case "$out" in   # Debian and Ubuntu mark the system's Python; this one lives and dies with the container
         *externally-managed-environment*) out=$(_idd_cloud_pip --user --break-system-packages) ;;
       esac
  idd_cloud_parser_ready "${2:-}" && return 0
  IDD_CLOUD_STOP="the Markdown parser could not be installed, and no comment is posted unchecked: $(printf '%s' "$out" | grep . | tail -n 1 | cut -c1-300)"
  return 1
}
