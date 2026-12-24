#!/usr/bin/env python3
"""diagnosis-resume.py — may /idd-all #N go on from the Diagnosis the issue has, or is it diagnosed again? (#350)

    diagnosis-resume.py body-digest --repo R --issue N          idd-diagnose Step 1, before it reads the issue
    diagnosis-resume.py stamp --digest HEX < comment > stamped  idd-diagnose Step 5, when the diagnosis is finished
    diagnosis-resume.py check --repo R --issue N --cwd DIR      idd-all Phase 2

The body of an issue is changed by every phase: idd-update rewrites `## Current Status`, often with the account of the
maintainer. So neither the time of the last edit nor its author says whether the issue asks for something new. Two marks
do, and both are read from text that REST returns (a cloud session has no GraphQL, and so no edit history):

  the stamp   `<!-- idd:diagnosed-body sha256=… -->`, right below the heading of the Diagnosis comment (at its end
              it would be read as part of the last section, `### Residue` for one): a digest of the body the diagnosis
              was made from, without the Current Status block. idd-diagnose writes it as its last step, so a diagnosis
              that was broken off has none.
  the seal    `<!-- idd:status sha256=… -->`, below the heading `## Current Status`: idd-update writes it, and it agrees
              with the block only as long as nothing else changed the block (lib/current_status_splice.py).

The body without that block is what idd-update keeps: the digest is of the body idd-update would write with an empty
block, so its own work (the block, the blank lines around it, an audit block it moves up) never changes the digest. A
body idd-update does not write (HTML above the block, two such headings) has no part of its own: the digest is of all of it.

check goes on from the Diagnosis only when every condition holds; anything else, and anything that cannot be read, means
that the issue is diagnosed again. The reasons are a closed list:
  unchanged      go on
  rest           DIR is a folder of a rest run: a run without an issue number diagnoses every issue
  no-diagnosis   no Diagnosis by an author who counts (lib/diagnosis.py)
  closed-before  the newest comment of a phase is a Closing Summary: the issue was opened again
  not-stamped    the newest Diagnosis has no stamp: it was broken off, was written by hand, or is from before the stamp
  no-tier        it is not a meeting, and its Complexity names no tier (missing, unreadable, or a deferral)
  body-changed   the body is not the one that was diagnosed
  status-changed the Current Status block is not as idd-update wrote it: what a person wrote there is not told apart
  clarity-open   clarity-gate.py refuses the body: idd-diagnose says what is open

Which phase the issue is in is taken from the newest comment of a phase by an author who counts, never from the Phase
field of the body. When the two disagree, a line says so and that the comment counts.

Stdout of check: `resume #N: VERDICT=go-on|diagnose REASON=… NEWEST=… BODY_PHASE=…`, then lines that begin with `→ `; for
go-on also the text of the Diagnosis between `diagnosis<<<` and `>>>diagnosis`, the address of every comment after it, and
the text of each such comment that is not one of a phase nor the dashboard, between `comment<<<` and `>>>comment`. Each line
of a text is indented. idd-diagnose would have read all of it, and the session that goes on may never have. It is data.

Exit: 0 done (check: go on) · 1 check: diagnose again; stamp: the comment cannot be stamped · 2 usage · 3 GitHub or a
helper could not be read. A caller skips the diagnosis on 0 only.
"""

import argparse
import contextlib
import io
import os
import re
import subprocess
import sys

SCRIPTS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(SCRIPTS, "lib"))
import current_status_splice as splice  # noqa: E402
import diagnosis  # noqa: E402
from commentauthor import Rule  # noqa: E402
from ghread import Stop, gh_json, gh_paginated, operator_login  # noqa: E402

STAMP_RE = re.compile(r"<!-- idd:diagnosed-body sha256=([0-9a-f]{64}) -->")
REST_FOLDER_RE = re.compile(r"/\.claude/worktrees/rest-[0-9]+(/|$)")
PHASE_RE = re.compile(r"(?m)^\*\*Phase\*\*: *([a-z-]+)")
# The comments that move the phase, as idd-update Step 2 lists them, and what it writes for each. The Diagnosis is not
# matched by its heading here but by lib/diagnosis.py, the one rule for it.
PHASES = {
    "diagnosis": ("diagnosed",),
    "implementation plan": ("planning", "planned"),
    "meeting plan": ("planning", "planned"),
    "plan aborted": ("diagnosed",),
    "implementation complete": ("implemented",),
    "verify": ("verified", "needs-fix"),
    "closing summary": ("closed",),
}
KNOWN_PHASES = {p for phases in PHASES.values() for p in phases} | {"created", "filed", "tracking", "unknown"}
STEP_RE = re.compile(r"^[^\w]*(" + "|".join(k for k in PHASES if k != "diagnosis") + r")\b", re.IGNORECASE)


def body_digest(body):
    """The digest of a body without its Current Status block."""
    with contextlib.redirect_stderr(io.StringIO()):   # why idd-update would not write this body is not asked here
        code, text = splice.splice(body, "---\n\n## Current Status")
    return splice.text_digest((text if code == 0 else body).split("\n")), code == 0


def headings(body):
    """The text of the top-level headings of level 1 and 2: not one in a code block, a quote or a list."""
    tokens = splice.parse(body)
    return [tokens[i + 1].content.strip() for i, t in enumerate(tokens)
            if t.type == "heading_open" and t.level == 0 and t.tag in ("h1", "h2")]


def step_of(body):
    """The phase comment a comment is, or None. A Closing Summary that was written into another comment counts (#295)."""
    found = [m.group(1).lower() for m in map(STEP_RE.match, headings(body)) if m]
    if "closing summary" in found:
        return "closing summary"
    return "diagnosis" if diagnosis.is_diagnosis(body) else (found[0] if found else None)


def stamp_of(body):
    """The digest of the one stamp of a comment, or None: a stamp in a code block is text, two are no answer."""
    stamps = [m.group(1) for m in (STAMP_RE.fullmatch(t.content.strip()) for t in splice.parse(body)
                                   if t.type == "html_block" and t.level == 0) if m]
    return stamps[0] if len(stamps) == 1 else None


def stamped(body, digest):
    """The comment with this stamp right below its heading, in place of an earlier one; None when it is no Diagnosis or
    the stamp would not read back."""
    if "\r" in body.replace("\r\n", ""):   # the parser counts it as a line break and the lines below do not
        return None
    tokens = splice.parse(body)
    old = {t.map[0] for t in tokens if t.type == "html_block" and t.level == 0 and STAMP_RE.fullmatch(t.content.strip())}
    lines = [l for k, l in enumerate(body.split("\n")) if k not in old]
    at = next((k for k in range(1, len(lines) + 1) if diagnosis.is_diagnosis("\n".join(lines[:k]))), None)
    if at is None:
        return None
    text = "\n".join(lines[:at] + ["<!-- idd:diagnosed-body sha256=%s -->" % digest] + lines[at:])
    return text if diagnosis.is_diagnosis(text) and stamp_of(text) == digest else None


def quoted(name, text):
    """A text of GitHub as lines that no line of this script looks like: indented, without control characters."""
    return ([name + "<<<"] + ["  │ " + "".join(c for c in l if c == "\t" or c.isprintable()) for l in text.split("\n")]
            + [">>>" + name])


def helper(cmd, stdin=None):
    try:
        got = subprocess.run(cmd, input=stdin, capture_output=True, text=True, encoding="utf-8")
    except OSError as exc:
        raise Stop(f"could not run {cmd[0]}: {exc.strerror or exc}")
    return got.returncode, got.stdout.strip()


def routable(report):
    """The Diagnosis is of a meeting, or its Complexity names a tier (lib/actionability.sh, the readers of the gate)."""
    lib = os.path.join(SCRIPTS, "lib", "actionability.sh")
    rc, kind = helper(["bash", "-c", '. "$1" && idd_diagnosis_type "$2"', "_", lib, report])
    if rc != 0:
        raise Stop("could not read the type of the Diagnosis")
    if kind == "meeting":
        return True
    rc, _ = helper(["bash", "-c", '. "$1" && idd_parse_complexity "$2"', "_", lib, report])
    if rc not in (0, 3, 4, 5):
        raise Stop("could not read the Complexity of the Diagnosis")
    return rc == 0


def check(repo, n, cwd):
    """(reason, lines to print after the first one, the newest phase comment, the Phase field of the body)."""
    if REST_FOLDER_RE.search(os.path.realpath(cwd)):
        return "rest", [], "none", "none"
    comments = gh_paginated(f"repos/{repo}/issues/{n}/comments", "[.[] | {html_url, login: .user.login, author_association, "
                            "created_at, body}]", f"the comments of #{n}")
    # the body last: an edit made while the comments were read is seen
    issue = gh_json(["api", f"repos/{repo}/issues/{n}"], f"issue #{n}")
    if not isinstance(issue, dict) or "body" not in issue or not all(isinstance(c, dict) for c in comments):
        raise Stop(f"GitHub's answer for #{n} is not an issue with its comments")
    body, rule = issue["body"] or "", Rule(operator_login)
    steps = [(k, step_of(c.get("body") or "")) for k, c in enumerate(comments)]
    steps = [(k, step) for k, step in steps if step and rule.counts(comments[k])]
    newest = steps[-1][1] if steps else "none"
    field = PHASE_RE.search(body)
    phase = field.group(1) if field and field.group(1) in KNOWN_PHASES else "none"
    lines = []
    if steps and phase not in PHASES[newest]:
        lines.append(f"→ The Phase field of the body ({phase}) and the newest trusted comment of a phase ({newest}) disagree: "
                     "the comment counts")
    at = next((k for k, step in reversed(steps) if step == "diagnosis"), None)
    if newest == "closing summary":
        return "closed-before", lines, newest, phase
    if at is None:
        return "no-diagnosis", lines, newest, phase
    report = comments[at].get("body") or ""
    stamp = stamp_of(report)
    if stamp is None:
        return "not-stamped", lines, newest, phase
    if not routable(report):
        return "no-tier", lines, newest, phase
    digest, managed = body_digest(body)
    if digest != stamp:
        return "body-changed", lines, newest, phase
    if managed and splice.status_is_sealed(body) is False:
        return "status-changed", lines, newest, phase
    rc, _ = helper([sys.executable, "-I", os.path.join(SCRIPTS, "clarity-gate.py"), "--issue", str(n)], stdin=body + "\n")
    if rc not in (0, 1):
        raise Stop("could not ask clarity-gate.py about the body")
    if rc == 1:
        return "clarity-open", lines, newest, phase
    lines.append(f"→ #{n} is not diagnosed again: the Diagnosis of {comments[at].get('created_at')} is finished and the body has not "
                 f"changed since — {comments[at].get('html_url')}")
    lines += quoted("diagnosis", report)
    for k in range(at + 1, len(comments)):
        who = "" if rule.counts(comments[k]) else ", by an author who cannot write to the repository"
        text = comments[k].get("body") or ""
        step = step_of(text)
        lines.append(f"→ A comment after it: {comments[k].get('html_url')} ({step or 'no phase'}{who})")
        if step is None and not text.lstrip("\ufeff \t\r\n").startswith("<!-- idd:dashboard -->"):
            lines += quoted("comment", text)
    return "unchanged", lines, newest, phase


def main(argv):
    ap = argparse.ArgumentParser(prog="diagnosis-resume.py", allow_abbrev=False)
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name in ("body-digest", "stamp", "check"):
        p = sub.add_parser(name, allow_abbrev=False)
        if name == "stamp":
            p.add_argument("--digest", required=True)
            continue
        p.add_argument("--repo", required=True)
        p.add_argument("--issue", required=True)
        if name == "check":
            p.add_argument("--cwd", required=True)
    args = ap.parse_args(argv)
    if args.cmd == "stamp":
        if not re.fullmatch(r"[0-9a-f]{64}", args.digest):
            ap.error("--digest is not the value body-digest printed")
    else:
        if not re.fullmatch(r"[1-9][0-9]*", args.issue):
            ap.error("--issue is not an issue number")
        if not re.fullmatch(r"[A-Za-z0-9._-]+/[A-Za-z0-9._-]+", args.repo):
            ap.error("--repo is not owner/name")
        if args.cmd == "check" and not os.path.isdir(args.cwd):
            ap.error("--cwd is not a directory")
    try:
        splice.parse("")
        if args.cmd == "stamp":
            text = stamped(sys.stdin.read(), args.digest)
            if text is None:
                print("diagnosis-resume: this comment cannot carry a stamp that reads back (it is no Diagnosis, or it "
                      "has a lone carriage return)", file=sys.stderr)
                return 1
            print(text)
            return 0
        if args.cmd == "body-digest":
            issue = gh_json(["api", f"repos/{args.repo}/issues/{args.issue}"], f"issue #{args.issue}")
            if not isinstance(issue, dict) or "body" not in issue:
                raise Stop(f"GitHub's answer for #{args.issue} is not an issue")
            print(f"#{args.issue} diagnosed-body: {body_digest(issue['body'] or '')[0]}")
            return 0
        reason, lines, newest, phase = check(args.repo, args.issue, args.cwd)
    except (Stop, ImportError) as exc:
        print(f"diagnosis-resume: {exc}", file=sys.stderr)
        return 3
    verdict = "go-on" if reason == "unchanged" else "diagnose"
    print(f"resume #{args.issue}: VERDICT={verdict} REASON={reason} NEWEST={newest.replace(' ', '-')} BODY_PHASE={phase}")
    for line in lines:
        print(line)
    return 0 if verdict == "go-on" else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
