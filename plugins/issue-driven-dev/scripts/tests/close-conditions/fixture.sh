# fixture.sh — an issue on which all twelve conditions of /idd-close hold (#918). Sourced by the suites close-conditions and
# close-cloud, which set $W (a temporary folder) and $PLUGIN first and source assert-helpers.sh and git-fixture-helpers.sh.
#
#   cond_repo        $W/o/r.git with the commit and the squash-merged pull request 9 of #7, and the clone $W/clone
#   cond_state PY    write the state of the stand-in for gh; PY changes it: `d` is the state, `issue`, `comments`, `pr`
#                    (number 9), `verify` and `ic` are parts of it, `note(body, login, association, when)` a comment.
#                    `@HEAD@` in the text of a report is the head of pull request 9
COND_HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

cond_repo() {
  local o="$W/o/r.git" s="$W/cond-seed"
  mkdir -p "$W/o" "$W/bin" "$W/gh"
  git_fixture_init "$o" --bare -b main; git_fixture_init "$s" -b main
  git -C "$s" remote add origin "$o"
  echo base > "$s/f.txt"; git -C "$s" add -A; git -C "$s" commit -q -m base
  git -C "$s" checkout -q -b idd/7-x; mkdir "$s/tests"; echo t > "$s/tests/a_test.sh"; echo fix > "$s/crash.txt"
  git -C "$s" add -A; git -C "$s" commit -q -m "stop the crash (#7)"; COND_HEAD="$(git -C "$s" rev-parse HEAD)"
  git -C "$s" push -q origin HEAD:refs/pull/9/head
  git -C "$s" checkout -q main; git -C "$s" merge -q --squash idd/7-x; git -C "$s" commit -q -m "stop the crash (#7) (#9)"
  COND_MERGE="$(git -C "$s" rev-parse HEAD)"; git -C "$s" push -q origin main; git clone -q "$o" "$W/clone"
  printf '#!/usr/bin/env bash\nexec python3 "%s/../cloud-session/fake-gh.py" "$@"\n' "$COND_HERE" > "$W/bin/gh"; chmod +x "$W/bin/gh"
}

cond_state() {
  : > "$CLOUD_GH/calls.log"; rm -f "$CLOUD_GH/fail"
  python3 -I - "$CLOUD_GH/state.json" "$COND_HEAD" "${COND_MERGE}" "$PLUGIN/scripts/tests/verify-gate/fixtures" "${1:-}" <<'PY'
import json, sys
path, head, merge, fixtures, change = sys.argv[1:6]
count = [0]
def note(body, login="me", association="OWNER", when="2026-02-01T12:00:00Z", **more):
    count[0] += 1
    return {"id": count[0], "node_id": f"IC_{count[0]}", "html_url": f"https://github.com/o/r/issues/7#issuecomment-{count[0]}",
            "user": {"login": login, "type": "User"}, "author_association": association, "created_at": when, "updated_at": when,
            "body": body, "body_html": "", "minimized": None, **more}
def report(name, **more):
    md, html = (open(f"{fixtures}/{name}.{e}", encoding="utf-8").read() for e in ("md", "html"))
    made = note(md.replace("#42", "#7"), when=more.pop("when", "2026-02-01T18:00:00Z"), **more)
    html = html.replace("#42", "#7").replace("<h3", f'<p dir="auto"><strong>Reviewed</strong>: <code>{"0" * 40}..@HEAD@</code></p>\n<h3', 1)
    return dict(made, body_html=html)
ic = note("## Implementation Complete\n\n### Checklist\n\n- [x] stop the crash in `crash.txt`\n- [x] add tests for it\n- [~] the old logs — deferred to a later issue\n\n**Spec**: no behaviour change\n")
verify = report("clean-empty")
comments = [note("## Diagnosis\n\n### Type\nbug\n\n### Residue\n\n- old logs stay\n", when="2026-01-02T00:00:00Z"),
            note("## Implementation Plan\n\n- [ ] stop the crash\n", when="2026-01-03T00:00:00Z"), ic, verify,
            note("## Diagnosis\n\n### Type\nmeeting\n", "stranger", "NONE", "2026-01-04T00:00:00Z")]
issue = {"number": 7, "title": "Crash", "state": "open", "body": "## Problem\n\nIt crashes.\n", "labels": [{"name": "bug"}],
         "assignees": [], "repository_url": "https://api.github.com/repos/o/r", "html_url": "https://github.com/o/r/issues/7",
         "user": {"login": "me"}, "author_association": "OWNER", "created_at": "2026-01-01T00:00:00Z", "milestone": None}
def pull(n, state, body, sha, merged):
    return {"number": n, "title": "t", "body": body, "state": state, "draft": False, "html_url": f"https://github.com/o/r/pull/{n}",
            "user": {"login": "me"}, "created_at": "2026-02-01T00:00:00Z", "updated_at": "2026-02-02T00:00:00Z",
            "closed_at": merged, "merged_at": merged, "merge_commit_sha": merged and merge, "merged_by": merged and {"login": "me", "type": "User"}, "mergeable": True,
            "author_association": "OWNER", "head": {"ref": "idd/7-x", "sha": sha, "repo": {"id": 1}},
            "base": {"ref": "main", "repo": {"id": 1}}}
pr = pull(9, "closed", "Refs #7", head, "2026-02-02T00:00:00Z")
d = {"repo": {"id": 1, "full_name": "o/r", "name": "r", "owner": {"login": "o"}, "default_branch": "main", "fork": False, "private": True,
              "html_url": "https://github.com/o/r", "permissions": {"admin": True, "push": True, "pull": True}},
     "issues": {"7": issue}, "comments": {"7": comments}, "pulls": [pr], "events": {}, "reviews": {}, "review_comments": {}}
exec(change)
with open(path, "w", encoding="utf-8") as fh:
    fh.write(json.dumps(d).replace("@HEAD@", pr["head"]["sha"]))
PY
}
