"""platforms.py — which of the platforms a repository asks for have a commit passed on? (#919)

The platforms stand in .claude/.idd/repo.json (lib/reposettings.py). Two things say that a commit passed on one of them
(closed list), and both are about that one commit:

  a record   the newest record of the CI gate on the issue that names the commit and the platform (idd-ci-gate.sh
             write_record), posted by an account that can write to the repository, says pass
  a check    the field names a check for the platform, and every newest run of that name on the commit ended in success.
             One that was skipped, was cancelled or never started (#888) is no pass

A newest record that says anything but pass holds the platform back whatever the check says: somebody saw it fail. The text
of a pull request is never read for this. close-stage.py run asks before a merge or a push, rest-queue.py next before it
spends a verify on an open pull request, platform-evidence.py for the text of the pull request.
"""

import commentauthor
import openpr
from ghread import RUNS_JQ, Stop, can_write, gh_paginated, operator_login

PASS, FAIL, GOING, WAITING = "pass", "fail", "going", "waiting"


def newest_records(repo, sha, comments):
    """{platform: (result, URL)} of the newest record of `sha` for each platform, of those whose author can write."""
    rule, found = commentauthor.Rule(operator_login), {}
    for c in comments:
        said = openpr.ci_record(c.get("body"))
        # the association of a comment is not enough here: a member or a collaborator may only be able to read
        if said and said[1] == sha and said[2] and rule.counts(c) and can_write(repo, c.get("login")):
            found[said[2]] = (said[0], c.get("html_url") or "")
    return found


def newest_runs(repo, sha):
    """{name of a check: [(status, conclusion) of its newest runs]} on `sha`. Stop when the list cannot be read whole."""
    what = f"the checks of {sha[:7]}"
    answer = gh_paginated(f"repos/{repo}/commits/{sha}/check-runs?filter=latest&per_page=100", RUNS_JQ, what)
    totals, runs = [x for x in answer if not isinstance(x, dict)], [x for x in answer if isinstance(x, dict)]
    if not totals or any(t != len(runs) for t in totals) or any(r.get("head_sha") != sha for r in runs):
        raise Stop(f"could not read {what}: the answer is not whole")
    found = {}
    for run in runs:
        found.setdefault(run.get("name"), []).append((run.get("status"), run.get("conclusion")))
    return found


def states(repo, sha, needed, comments):
    """[(platform, PASS, FAIL, GOING or WAITING, why in a few words, the URL of a record)] for [(platform, check)] of
    reposettings.platforms. Stop when something that decides it cannot be read."""
    if not needed:
        return []
    records, out = newest_records(repo, sha, comments), []
    runs = newest_runs(repo, sha) if any(check and name not in records for name, check in needed) else {}
    for name, check in needed:
        said, url = records.get(name, ("", ""))
        if said:
            out.append((name, PASS if said == "pass" else FAIL, f"its CI record on the issue says {' '.join(said.split())[:40]}", url))
        elif not check:
            out.append((name, WAITING, "no CI record of this commit for it is on the issue", ""))
        elif not runs.get(check):
            out.append((name, WAITING, f"the check `{check}` has not run on this commit", ""))
        elif any(status != "completed" for status, _ in runs[check]):
            out.append((name, GOING, f"the check `{check}` has not ended", ""))
        else:
            bad = next((str(ended) for _, ended in runs[check] if ended != "success"), "")
            out.append((name, WAITING if bad else PASS, f"the check `{check}` ended with {bad or 'success'}", ""))
    return out


def open_ones(found):
    """What is left of `states` once the passes are taken out."""
    return [s for s in found if s[1] != PASS]


def reason(found, sha, n):
    """Why a commit is not merged yet, for a list that open_ones gives."""
    failed = [s for s in found if s[1] == FAIL]
    if failed:
        return f"{' and '.join(s[0] for s in failed)} did not pass on commit {sha[:7]} ({'; '.join(s[2] for s in failed)})"
    return (f"waiting for {' and '.join(s[0] for s in found)}: commit {sha[:7]} has not passed there ("
            + "; ".join(f"{s[0]}: {s[2]}" for s in found) + f"). On such a machine run /idd-all #{n}, or run the CI gate on the commit "
            "and post its record on the issue; then run the close stage again")
