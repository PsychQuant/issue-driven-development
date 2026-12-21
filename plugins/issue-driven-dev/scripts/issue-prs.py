#!/usr/bin/env python3
"""issue-prs.py — the pull requests of an issue in the repository `origin` names, when that is another one (#813).

idd-close Step 1.5 (open pull requests), Step 1.55 (merged ones, for the merge-completeness check) and Step 4.5
(the routing outcome) asked only the repository the issue lives in. With a separate code repository the pull request
is opened in the code repository: Step 1.5 passed with it still open, Step 1.55 said "no merged PR", Step 4.5 fell
back to the commits. This prints what those steps add; the lookup is scripts/lib/issueprs.py.

usage:
  issue-prs.py --cwd DIR --repo R --issue N --state open|merged

R is the repository the issue lives in (OWNER/REPO, HOST/OWNER/REPO or a URL). `origin` of DIR decides, as
scripts/origin-repo.py reads it. stdout is tab-separated rows, exit 0; the first row is `status` with one of these
six, and no seventh is inferred:
  same        origin is R. Nothing more is printed: the steps' own lookups in R are the whole answer.
  unknown     no origin, or its URL does not read as a repository. Nothing more is printed, as before #813.
  checked     origin is another repository on github.com and its list was read whole. One `pr` row for each pull
              request there that cites the issue (none is an answer too), and a `say` row.
  cut         the same, but the list was not read whole (more than lib/issueprs.py reads). The `pr` rows found,
              and a `say` row that says so: "none found" is not "there is none".
  unread      origin is another repository on github.com and GitHub could not be read (the issue's creation time,
              the list). A `say` row: its pull requests were not looked at.
  not-github  origin is another repository on another host. A `say` row: its pull requests were not looked at.

In origin's repository a pull request cites the issue only by the full form `OWNER/REPO#N` of R. A bare `#N` there
is that repository's own issue or pull request and never counts. So a fork of R, or an unrelated clone used with
--repo, gives no false match: their pull requests do not write R's name in front of the number.

rows:
  status  <one of the six>
  say     <one sentence for the person; the caller prints it after its step name>
  pr      OWNER/REPO#NUMBER   HEAD-COMMIT   URL   HEAD-BRANCH   declared|mentions   MERGEABLE|CONFLICTING|UNKNOWN|-
          (the last column only with --state open; `-` otherwise)
A URL of the remote is never printed: it can hold a credential.

Exit 2: a usage error, with nothing on stdout. Test override: IDD_GH_BIN (lib/gh_rest.py); under
IDD_CLOSE_STAGE_TEST=1 an absolute local path as origin stands for github.com/<its last two names> (origin-repo.py).
"""
import os
import re
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "lib"))
import gh_rest   # noqa: E402
import issueprs  # noqa: E402


def rows_for(cwd, repo, n, state):
    home = gh_rest.split_repo(repo)[1]
    kind, where = issueprs.place(cwd, repo)
    if kind in ("same", "unknown"):
        return [("status", kind)]
    if kind == "not-github":
        return [("status", "not-github"),
                ("say", f"the pull requests of origin ({issueprs.shown(where)}) were not looked at: "
                        "it is not a repository on github.com")]
    name = issueprs.name_of(where)
    try:
        got = issueprs.lookup(cwd, repo, n, state)
    except (issueprs.Unread, gh_rest.GhError, OSError) as exc:
        return [("status", "unread"),
                ("say", f"the pull requests of origin ({name}) were not looked at: {issueprs.shown(exc, 160)}")]
    prs = sorted(got["prs"], key=lambda p: p["number"])
    out = [("status", "checked" if got["complete"] else "cut")]
    named = ", ".join(f"{name}#{p['number']}" for p in prs)
    count = f"{len(prs)} {state} pull request{'' if len(prs) == 1 else 's'} there cite{'s' if len(prs) == 1 else ''} {home}#{n}"
    if got["complete"]:
        out.append(("say", f"origin of this clone is {name}, not {home} — {count}" + (f": {named}" if prs else "")))
    else:
        out.append(("say", f"origin of this clone is {name}, not {home} — its pull requests were not read whole; "
                           f"{count} among those read" + (f": {named}" if prs else "")))
    for p in prs:
        out.append(("pr", f"{name}#{p['number']}", p["sha"], p["url"], p["head"],
                    "declared" if p["declared"] else "mentions",
                    issueprs.mergeable(where, p["number"]) if state == "open" else "-"))
    return out


def main(argv):
    allowed, opts, i = {"--cwd", "--repo", "--issue", "--state"}, {}, 0
    while i < len(argv):
        if argv[i] not in allowed or argv[i] in opts or i + 1 >= len(argv) or argv[i + 1] == "":
            break
        opts[argv[i]] = argv[i + 1]
        i += 2
    ok = (i == len(argv) and set(opts) == allowed and opts["--state"] in ("open", "merged")
          and re.fullmatch(r"[1-9][0-9]{0,8}", opts["--issue"]) is not None and os.path.isdir(opts["--cwd"]))
    if ok:
        try:
            gh_rest.split_repo(opts["--repo"])
        except gh_rest.UsageError:
            ok = False
    if not ok:
        print("issue-prs: usage: issue-prs.py --cwd DIR --repo R --issue N --state open|merged", file=sys.stderr)
        return 2
    rows = rows_for(opts["--cwd"], opts["--repo"], opts["--issue"], opts["--state"])
    sys.stdout.write("".join("\t".join(re.sub(r"[\t\r\n]", " ", str(cell)) for cell in row) + "\n" for row in rows))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
