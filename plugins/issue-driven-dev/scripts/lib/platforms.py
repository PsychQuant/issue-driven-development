"""platforms.py — which of the platforms a repository asks for have a commit passed on? (#919)

The platforms stand in .claude/.idd/repo.json (lib/reposettings.py). Two things say that a commit passed on one of them
(closed list), and both are about that one commit:

  a record   the newest record of the CI gate on the issue that names the commit and the platform (idd-ci-gate.sh
             write_record), posted by an account that can write to the repository, says pass
  a check    the field names a check for the platform, and every newest run of that name on the commit ended in success.
             One that was skipped, was cancelled or never started (#888) is no pass

Either of the two that says it failed holds the platform back whatever the other says: a newest record that says anything but
pass, or a newest run of the named check that ended in failure (one GitHub never started did not fail, #888). The text
of a pull request is never read for this. close-stage.py run asks before a merge or a push, rest-queue.py next before it
spends a verify on an open pull request, platform-evidence.py for the text of the pull request.
"""

import commentauthor
import openpr
from ghread import RUNS_JQ, Stop, can_write, gh_paginated, never_started, operator_login

PASS, FAIL, GOING, WAITING = "pass", "fail", "going", "waiting"
NO_RECORD = "no CI record of this commit for it is on the issue"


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
    """{name of a check: [its newest runs]} on `sha`. Stop when the list cannot be read whole."""
    what = f"the checks of {sha[:7]}"
    answer = gh_paginated(f"repos/{repo}/commits/{sha}/check-runs?filter=latest&per_page=100", RUNS_JQ, what)
    totals, runs = [x for x in answer if not isinstance(x, dict)], [x for x in answer if isinstance(x, dict)]
    if not totals or any(t != len(runs) for t in totals) or any(r.get("head_sha") != sha for r in runs):
        raise Stop(f"could not read {what}: the answer is not whole")
    found = {}
    for run in runs:
        found.setdefault(run.get("name"), []).append(run)
    return found


def ran_and_failed(repo, sha, run):
    """Whether a check run ended in failure. A job GitHub never started (#888) says nothing about the commit, so it did not."""
    if run.get("status") != "completed" or run.get("conclusion") not in ("failure", "timed_out"):
        return False
    return not never_started(repo, sha, {"name": run.get("name"), "bucket": "fail", "event": "any", "link": run.get("link")})


def by_check(repo, sha, check, runs):
    """(PASS, FAIL, GOING or WAITING, why) as the check named for a platform says."""
    mine = runs.get(check)
    if not mine:   # a job behind `needs:` gets its check run only when the jobs before it have ended
        others = any(r.get("status") != "completed" for of_name in runs.values() for r in of_name)
        return GOING if others else WAITING, f"the check `{check}` has not run on this commit" + (", and others still run" if others else "")
    failed = next((r for r in mine if ran_and_failed(repo, sha, r)), None)
    if failed:
        return FAIL, f"the check `{check}` ended with {failed['conclusion']}"
    if any(r.get("status") != "completed" for r in mine):
        return GOING, f"the check `{check}` has not ended"
    bad = next((str(r.get("conclusion")) for r in mine if r.get("conclusion") != "success"), "")
    return WAITING if bad else PASS, f"the check `{check}` ended with {bad or 'success'}"


def states(repo, sha, needed, comments):
    """[(platform, PASS, FAIL, GOING or WAITING, why in a few words, the URL of a record)] for [(platform, check)] of
    reposettings.platforms. Stop when something that decides it cannot be read. A named check is read whatever the record
    says: one that failed is a failure."""
    if not needed:
        return []
    records, out = newest_records(repo, sha, comments), []
    runs = newest_runs(repo, sha) if any(check for _, check in needed) else {}
    for name, check in needed:
        said, url = records.get(name, ("", ""))
        state, why = by_check(repo, sha, check, runs) if check else (WAITING, NO_RECORD)
        if said and (said != "pass" or state != FAIL):
            state, why = PASS if said == "pass" else FAIL, f"its CI record on the issue says {' '.join(said.split())[:40]}"
        else:
            url = ""
        out.append((name, state, why, url))
    return out


def open_ones(found):
    """What is left of `states` once the passes are taken out."""
    return [s for s in found if s[1] != PASS]


def reason(found, sha, n, unposted="", only_here=False):
    """Why a commit is not merged yet, for a list that open_ones gives. `unposted`: the platform of this machine, when its own
    CI gate passed just now and no record of that is on the issue. `only_here`: the commit is in this clone alone (the
    direct-commit path), so no other machine can run anything on it."""
    failed = [s for s in found if s[1] == FAIL]
    if failed:
        return f"{' and '.join(s[0] for s in failed)} did not pass on commit {sha[:7]} ({'; '.join(s[2] for s in failed)})"
    missing = [s for s in found if s[0] == unposted]
    others = [s for s in found if s not in missing]
    text = (f"waiting for {' and '.join(s[0] for s in found)}: commit {sha[:7]} has not passed there ("
            + "; ".join(f"{s[0]}: {s[2]}" for s in found) + ")")
    if missing:
        text += (f". The CI gate passed on this machine ({unposted}), but its record is not on the issue: post it "
                 "(references/config-protocol.md, `platforms`)")
    if others and only_here:
        text += (". The commit is only in this clone, so no other machine can run anything on it and this path cannot finish: "
                 f"a pull request is needed (/idd-all #{n} --pr)")
    elif others:
        text += (f". On {'a machine with ' + ' or '.join(s[0] for s in others) if missing else 'such a machine'} run /idd-all #{n}, "
                 "or run the CI gate on the commit and post its record on the issue; then run the close stage again")
    else:
        text += "; then run the close stage again"
    return text
