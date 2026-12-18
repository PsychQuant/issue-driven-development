#!/usr/bin/env python3
"""issue-labels.py — which labels a new issue can carry, checked against the repository (#439, #411), and
which type an existing issue's labels and body declare (#385).

`gh issue create --label X` and gh-egress's REST transport both refuse the whole create when X does not exist
in the repository. `idd-issue` passed the issue type as a label, and three of the five types (`feature`,
`refactor`, `docs`, plus `meeting`) are not in GitHub's default label set, so on a default repository the
issue was not created at all. This script answers, before the create, which labels exist.

Usage:
    issue-labels.py resolve --repo R [--type T] [--label L]…
    issue-labels.py exists  --repo R -- NAME
    issue-labels.py type-signals --repo R --issue N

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

type-signals — reads issue N (`GET repos/R/issues/N`) and prints one line: what its labels and its body
`## Type` say the issue type is. It is the table above read the other way: a label name of a row is that row's
type, and so is the same word as a body value. `idd-diagnose` Step 1 prints this line before it writes
`### Type`; `idd-close` reads DECLARES_MEETING from it. The line is

    #N type signals: LABEL=… LABEL_NAMES=… BODY=… DECLARES_MEETING=… RESOLVED=…

  LABEL        the type of the issue's type labels: one of the five types · `none` (no label of the table) ·
               `conflict` (labels of two or more different types — `bug` with `enhancement` is two; `feature`
               with `enhancement` is one type, feature).
  LABEL_NAMES  the labels of the table the issue carries, lower-cased, in table order, comma-separated; `-`
               when there is none.
  BODY         the first non-empty line under the first `## Type` heading outside a code fence: one of the
               five types · `none` (no heading, or nothing under it) · `out-of-set` (the line does not start
               with a word of the table: `chore`, `bugfix`, the unfilled `{bug / feature / …}`) ·
               `ambiguous` (it starts with one and names a different one before the first bracket:
               `bug / feature`). The leading word is read as `idd_diagnosis_type` reads `### Type`: after
               spaces and a run of `*` `_` backtick, the ASCII letters, then not a letter, digit, `_` or `-`.
  DECLARES_MEETING  `yes` when a label is `meeting`, or the Type line has the word meeting anywhere; else `no`.
  RESOLVED     what the two signals settle, in this order and no other:
                 LABEL is a type            → that type (a `meeting` label is meeting)
                 BODY is bug/feature/refactor/docs → that type
                 BODY is meeting            → `body-meeting`: meeting only if the issue author is trusted
                                              (idd-diagnose Step 1 decides; this script does not)
                 anything else              → `infer`: no signal; the type comes from the content and is
                                              never meeting
  No field ever holds text taken from the issue: every value is from the closed sets above.

  Exit 0 the line was printed · 1 the issue could not be read (stdout: `#N type signals: unavailable`,
  stderr: the reason) · 2 usage error (N is not a number, no --repo; nothing on stdout, no request).

Test override: IDD_GH_BIN (gh_rest.gh_bin).
"""
import argparse
import os
import re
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

# The same table read the other way: label name (or body word) → type. Built from TYPE_LABELS, never kept by hand.
NAME_TYPE = {name: typ for typ, names in TYPE_LABELS.items() for name in names}
NAME_ORDER = [name for names in TYPE_LABELS.values() for name in names]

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


_FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})(.*)$")
# The word Type and no more: `## TypeScript compatibility` and `## Types` are other headings.
_TYPE_HEADING = re.compile(r"^##[ \t]+Type(?![A-Za-z0-9_-])[ \t]*:?[ \t]*(.*)$")
_LEAD = re.compile(r"^[ \t]*[*_`]*([A-Za-z]+)[*_`]*(.?)")


def type_line(body):
    """The first non-empty line under the first `## Type` heading outside a code fence, else ''."""
    fence, found = None, False
    for raw in (body or "").replace("\r\n", "\n").replace("\r", "\n").split("\n"):
        m = _FENCE.match(raw)
        if fence is not None:
            # A fence ends at a run of the same character that is at least as long as the one that opened it,
            # with nothing after it: three backticks inside a four-backtick fence are text.
            if m and m.group(1)[0] == fence[0] and len(m.group(1)) >= len(fence) and not m.group(2).strip():
                fence = None
            continue
        if m and not (m.group(1)[0] == "`" and "`" in m.group(2)):
            fence = m.group(1)
            continue
        if found:
            if raw.startswith("#"):
                return ""
            if raw.strip():
                return raw
            continue
        h = _TYPE_HEADING.match(raw)
        if h:
            if h.group(1).strip():
                return h.group(1)
            found = True
    return ""


def body_signal(body):
    """(BODY value, whether the Type line has the word meeting)."""
    line = type_line(body)
    if not line.strip():
        return "none", False
    words = {NAME_TYPE.get(w.lower()) for w in re.findall(r"[A-Za-z]+", line)}
    says_meeting = "meeting" in words
    m = _LEAD.match(line)
    lead = NAME_TYPE.get(m.group(1).lower()) if m and not re.match(r"[A-Za-z0-9_-]", m.group(2) or "") else None
    if lead is None:
        return "out-of-set", says_meeting
    head = re.split(r"[(（]", line, maxsplit=1)[0]
    named = {NAME_TYPE.get(w.lower()) for w in re.findall(r"[A-Za-z]+", head)} - {None}
    if named != {lead}:
        return "ambiguous", says_meeting
    return lead, says_meeting


def label_signal(names):
    """(LABEL value, the labels of the table the issue carries)."""
    have = {n.lower() for n in names}
    found = [n for n in NAME_ORDER if n in have]
    types = {NAME_TYPE[n] for n in found}
    if not types:
        return "none", found
    return (types.pop() if len(types) == 1 else "conflict"), found


def type_signals(a):
    if not re.fullmatch(r"[0-9]+", a.issue or ""):
        raise gh_rest.UsageError(f"--issue is not a number: {a.issue!r}")
    host, repo = gh_rest.split_repo(a.repo)
    try:
        data = gh_rest.api(f"repos/{repo}/issues/{a.issue}", host, "issue read", f"#{a.issue} of {gh_rest.subject(repo)}")
        if not isinstance(data, dict):
            raise gh_rest.GhError("issue read returned something that is not an issue")
        names = [l.get("name") if isinstance(l, dict) else l for l in (data.get("labels") or [])]
        names = [n for n in names if isinstance(n, str)]
        body = data.get("body") if isinstance(data.get("body"), str) else ""
    except gh_rest.GhError as exc:
        print(f"#{a.issue} type signals: unavailable")
        print(f"⚠ type signals: {exc}", file=sys.stderr)
        return 1
    label, found = label_signal(names)
    body_value, says_meeting = body_signal(body)
    if label in TYPE_LABELS:
        resolved = label
    elif body_value == "meeting":
        resolved = "body-meeting"
    elif body_value in TYPE_LABELS:
        resolved = body_value
    else:
        resolved = "infer"
    declares = "yes" if "meeting" in found or says_meeting else "no"
    print(f"#{a.issue} type signals: LABEL={label} LABEL_NAMES={','.join(found) or '-'} BODY={body_value} "
          f"DECLARES_MEETING={declares} RESOLVED={resolved}")
    return 0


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
    t = sub.add_parser("type-signals", allow_abbrev=False)
    t.add_argument("--repo", required=True)
    t.add_argument("--issue", required=True)
    t.set_defaults(fn=type_signals)
    try:
        a = p.parse_args(argv)
        if not getattr(a, "fn", None):
            raise gh_rest.UsageError("missing subcommand (resolve | exists | type-signals)")
        if not a.repo:
            raise gh_rest.UsageError("--repo is empty")
        return a.fn(a)
    except gh_rest.UsageError as exc:
        print(f"issue-labels: {exc}", file=sys.stderr)
        return 2 if getattr(locals().get("a"), "cmd", None) != "exists" else FAILED


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
