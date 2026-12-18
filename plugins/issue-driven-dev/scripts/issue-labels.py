#!/usr/bin/env python3
"""issue-labels.py — which labels a new issue can carry, checked against the repository (#439, #411).

`gh issue create --label X` and gh-egress's REST transport both refuse the whole create when X does not exist
in the repository. `idd-issue` passed the issue type as a label, and three of the five types (`feature`,
`refactor`, `docs`, plus `meeting`) are not in GitHub's default label set, so on a default repository the
issue was not created at all. This script answers, before the create, which labels exist.

Usage:
    issue-labels.py resolve --repo R [--type T] [--label L]…
    issue-labels.py exists  --repo R -- NAME

R is OWNER/REPO, HOST/OWNER/REPO or a repository URL (gh_rest.split_repo).

resolve — stdout: the labels to attach, one per line, in the repository's own spelling. stderr: one line for
every label that was asked for and left out, with the reason. Exit 0 also when every label was left out: a
missing label never fails the create. Exit 2 on a usage error.

  --type T   one of the five issue types. Each type has a closed list of label names, tried in order; the
             first that exists is attached. Only these five rows — no other name is derived from a type:

                 bug       bug
                 feature   feature, enhancement
                 refactor  refactor
                 docs      docs, documentation
                 meeting   meeting

             Any other value of T: no label, and a line on stderr.
  --label L  a label to attach as it is (a priority such as P0, `epic`, a custom one). Attached when it exists.

A lookup that fails (network, auth, rate limit) is not "missing": the label is left out and the line on stderr
says the lookup failed. For a type, the names after the one whose lookup failed are not tried.

exists — exit 0 the label exists · 1 it does not · 2 the lookup failed (stderr: gh's message). Nothing on
stdout. The contract of idd-issue's `label_exists()` (#411), which calls this.

The lookup is `GET repos/R/labels/NAME` through `gh api`: exact, not a search, REST (cloud sessions block
GraphQL). GitHub matches label names without regard to case. A name that is `.` or `..`, or has such a part or
an empty part between slashes, is never looked up and never exists: `labels/.` is the list endpoint.

Test override: IDD_GH_BIN (gh_rest.gh_bin).
"""
import argparse
import os
import sys
import urllib.parse

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "lib"))
import gh_rest  # noqa: E402

# The closed list. A type that is not a key here gets no label.
TYPE_LABELS = {
    "bug": ("bug",),
    "feature": ("feature", "enhancement"),
    "refactor": ("refactor",),
    "docs": ("docs", "documentation"),
    "meeting": ("meeting",),
}

EXISTS, MISSING, FAILED = 0, 1, 2


def addressable(name):
    """False for a name a REST path cannot address as one label (see the module text)."""
    return not any(part in ("", ".", "..") for part in name.split("/"))


def lookup(name, host, repo):
    """(EXISTS, the repository's spelling) | (MISSING, None) | (FAILED, gh's message)."""
    if not addressable(name):
        return MISSING, None
    path = f"repos/{repo}/labels/{urllib.parse.quote(name, safe='')}"
    try:
        r = gh_rest.run_gh(["api", path, "--jq", ".name"] + (["--hostname", host] if host else []))
    except gh_rest.GhError as exc:
        return FAILED, str(exc)
    if r.returncode == 0:
        spelled = (r.stdout or "").strip()
        return EXISTS, spelled if spelled and "\n" not in spelled else name
    err = (r.stderr or "").strip()
    if "HTTP 404" in err:
        return MISSING, None
    return FAILED, (err.splitlines() or [f"gh exited {r.returncode}"])[0]


def note(text):
    print(f"⚠ labels: {text}", file=sys.stderr)


def resolve(a):
    host, repo = gh_rest.split_repo(a.repo)
    subj = gh_rest.subject(repo)
    out = []

    def keep(name):
        if name.lower() not in [o.lower() for o in out]:
            out.append(name)

    if a.type is not None:
        names = TYPE_LABELS.get(a.type)
        if names is None:
            note(f"'{a.type}' is not one of the issue types ({', '.join(TYPE_LABELS)}) — no type label is attached")
        else:
            for name in names:
                state, detail = lookup(name, host, repo)
                if state == EXISTS:
                    keep(detail)
                    break
                if state == FAILED:
                    note(f"the lookup of '{name}' in {subj} failed ({detail}) — no label is attached for type "
                         f"'{a.type}'")
                    break
            else:
                tried = " or ".join(f"'{n}'" for n in names)
                note(f"{subj} has no label {tried} — the issue is created without a label for type '{a.type}'")
    for name in a.label or []:
        state, detail = lookup(name, host, repo)
        if state == EXISTS:
            keep(detail)
        elif state == FAILED:
            note(f"the lookup of '{name}' in {subj} failed ({detail}) — the issue is created without it")
        else:
            note(f"{subj} has no label '{name}' — the issue is created without it")
    for name in out:
        print(name)
    return 0


def exists(a):
    host, repo = gh_rest.split_repo(a.repo)
    state, detail = lookup(a.name, host, repo)
    if state == FAILED:
        print(f"⚠ label lookup for {a.name} failed: {detail}", file=sys.stderr)
    return state


class _Parser(argparse.ArgumentParser):
    def error(self, message):
        raise gh_rest.UsageError(message)


def main(argv):
    p = _Parser(prog="issue-labels.py", allow_abbrev=False)
    sub = p.add_subparsers(dest="cmd", parser_class=_Parser)
    r = sub.add_parser("resolve", allow_abbrev=False)
    r.add_argument("--repo", required=True)
    r.add_argument("--type")
    r.add_argument("--label", action="append")
    r.set_defaults(fn=resolve)
    e = sub.add_parser("exists", allow_abbrev=False)
    e.add_argument("--repo", required=True)
    e.add_argument("name")
    e.set_defaults(fn=exists)
    try:
        a = p.parse_args(argv)
        if not getattr(a, "fn", None):
            raise gh_rest.UsageError("missing subcommand (resolve | exists)")
        if not a.repo:
            raise gh_rest.UsageError("--repo is empty")
        return a.fn(a)
    except gh_rest.UsageError as exc:
        print(f"issue-labels: {exc}", file=sys.stderr)
        return 2 if getattr(locals().get("a"), "cmd", None) != "exists" else FAILED


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
