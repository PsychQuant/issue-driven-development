#!/usr/bin/env python3
"""diagnosis-resume.py — may /idd-all #N go on from the Diagnosis the issue has, or is it diagnosed again? (#350)

    diagnosis-resume.py body-digest --repo R --issue N --cwd DIR [--evidence MODE]   idd-diagnose Step 1, before it reads the issue
    diagnosis-resume.py stamp --digest HEX < comment > stamped  idd-diagnose Step 5, when the diagnosis is finished
    diagnosis-resume.py check --repo R --issue N --cwd DIR [--evidence MODE]         idd-all Phase 2
    diagnosis-resume.py newest --repo R --issue N [--after URL|none]   idd-all Phase 2, around idd-diagnose

The body of an issue is changed by every phase: idd-update rewrites `## Current Status`, often with the account of the
maintainer. So neither the time of the last edit nor its author says whether the issue asks for something new. Two marks
do, and both are read from text that REST returns (a cloud session has no GraphQL, and so no edit history):

  the stamp   `<!-- idd:diagnosed-body sha256=… -->`, right below the heading of the Diagnosis comment (at its end
              it would be read as part of the last section, `### Residue` for one): a digest of the body the diagnosis
              was made from, without the Current Status block. idd-diagnose writes it as its last step, so a diagnosis
              that was broken off has none.
  the seal    `<!-- idd:status sha256=… -->`, below the heading `## Current Status`: idd-update writes it, and it agrees
              with the block only as long as nothing else changed the block (lib/current_status_splice.py). When
              idd-update replaces a block that something else changed, a mark in the new one says so, and the digest of the
              body covers that mark: what a person wrote there is not lost without a diagnosis that read it.
              The seal has no key: it shows an edit by accident, not a forgery. Who may edit the body can seal a changed
              block again, and by that only hides text of the block from the diagnosis: the body above the block is held
              against the stamp, in a comment they cannot edit. For an issue whose author cannot write, check says that
              nothing is to be decided from the text of Current Status.

The body without that block is what idd-update keeps: the digest is of the body idd-update would write with an empty
block, so its own work (the block, the blank lines around it, an audit block it moves up) never changes the digest. A
body idd-update does not write (HTML above the block, two such headings) has no part of its own: the digest is of all of it.
For an issue that asks for sources (--evidence, its label, or the configuration in DIR; lib/evidencemode.py, #625) the heading
and the table of `### Unsourced claims` are left out as well, when they are exactly as IDD writes them: idd-diagnose adds rows
after it read the body, and a row that is settled asks for nothing new. That digest also holds the mode, so a Diagnosis that
was made without sources does not stand for an issue that asks for them, nor the other way round. For every other issue the
digest is what it was before there were two modes.

check goes on from the Diagnosis only when every condition holds; anything else, and anything that cannot be read, means
that the issue is diagnosed again. The reasons are a closed list:
  unchanged      go on
  rest           DIR is a folder of a rest run: a run without an issue number diagnoses every issue
  no-diagnosis   no Diagnosis by an author who counts (lib/diagnosis.py)
  closed-before  a Closing Summary by an author who counts stands in the Diagnosis comment or in a later one, or the issue
                 was opened again after the Diagnosis (its fix may have failed), or is not open now
  not-stamped    the newest Diagnosis has no stamp: it was broken off, was written by hand, or is from before the stamp
  type-differs   its `### Type` is not the type the labels and the body give now (issue-labels.py type-signals), the labels
                 are of two types, or the type cannot be told
  no-tier        it is not a meeting, and its Complexity names no tier (missing, unreadable, or a deferral)
  evidence-differs  the body is the one that was diagnosed, for the other of the two evidence modes
  body-changed   the body is not the one that was diagnosed
  status-changed the Current Status block is not as idd-update wrote it, or the one before it was not: what a person wrote
                 there is not told apart
  clarity-open   clarity-gate.py refuses the body: idd-diagnose says what is open

Which phase the issue is in is taken from the newest comment of a phase by an author who counts, never from the Phase
field of the body. When the two disagree, a line says so and that the comment counts. A comment is one of a phase when it
opens with the heading in the exact form the skills write (FORMS); any other text by an author who counts is printed. A
Closing Summary is looked for more widely, at any heading level and anywhere in a comment (#295): there the doubt leads to
a diagnosis.

Stdout of check: `resume #N: VERDICT=go-on|diagnose REASON=… NEWEST=… BODY_PHASE=…`, then lines that begin with `→ `; for
go-on also how old the Diagnosis is, its text between `diagnosis<<<` and `>>>diagnosis`, and every comment after it. Those
by an author who counts come first, with their address, and with their text between `comment<<<` and `>>>comment` when it is
the newest Verify, or no comment of a phase nor the dashboard. Of the others only the number, the authors and the
addresses follow (the newest OUTSIDERS_SHOWN). Each line of a text is indented. idd-diagnose would have read all of it, and
the session that goes on may never have. It is data.

newest prints `#N newest Diagnosis: <address of its comment | none>`, the Diagnosis the gate reads. With --after, the
address it printed before idd-diagnose was called, it exits 1 when there is no other one now: that call of idd-diagnose
posted none, for whatever reason it stopped, and the gate would read the old one.

Exit: 0 done (check: go on) · 1 check: diagnose again; stamp: the comment cannot be stamped; newest: no new one · 2 usage · 3 GitHub or a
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
import evidencemode  # noqa: E402
from commentauthor import TRUSTED, Rule, association, login  # noqa: E402
from ghread import Stop, gh_json, gh_paginated, in_window, iso, now, operator_login, ts  # noqa: E402
from verifyhistory import opening  # noqa: E402

ACTIONABILITY = os.path.join(SCRIPTS, "lib", "actionability.sh")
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
# The first line of each of those comments, exactly as the skills write it.
FORMS = {k: re.compile(form) for k, form in (
    ("implementation plan", r"## Implementation Plan(?: \((?:Plan tier|fix round [0-9]+)\))?"),   # idd-plan, idd-implement
    ("meeting plan", r"## Meeting Plan(?:: Issue #[0-9]+)?"),                                      # idd-plan
    ("plan aborted", r"## Plan Aborted"),                                                          # idd-plan
    ("implementation complete", r"## Implementation Complete"),                                    # idd-implement, idd-all
    ("verify", r"## Verify(?:: #[0-9]+| \(via PR #[0-9]+\)| Report — PR #[0-9]+)"),                # idd-verify
)}
SUMMARY_RE = re.compile(r"[^\w]*closing summary\b", re.IGNORECASE)
SIGNALS_RE = re.compile(r"#[0-9]+ type signals: LABEL=([a-z]+) .*\bRESOLVED=([a-z-]+)")
ADDRESS_RE = re.compile(r"https://\S+#issuecomment-[0-9]+")
OUTSIDERS_SHOWN = 20


def asks_for_sources(issue, repo, cwd, flag):
    try:
        return evidencemode.resolve(flag, repo, labels=[x["name"] for x in issue.get("labels") or []], cwd=cwd)[0] == "sourced"
    except evidencemode.Refused as why:
        raise Stop(f"the evidence mode is not known: {why}")


def body_digest(body, sourced=False, marked=True):
    """The digest of a body without its Current Status block; for an issue that asks for sources (`sourced`), of that mode
    and the body without its table of claims as well. `marked` False: also without the mark of a change that went with an
    earlier block."""
    if sourced:
        body = evidencemode.without_table(body)
    with contextlib.redirect_stderr(io.StringIO()):   # why idd-update would not write this body is not asked here
        code, text = splice.splice(body, "---\n\n## Current Status", marked)
    return splice.text_digest(["evidence mode: sourced"] * sourced + (text if code == 0 else body).split("\n")), code == 0


def has_summary(body):
    """Whether a comment has a heading Closing Summary, of any level: not one in a code block, a quote or a list."""
    tokens = splice.parse(body)
    return any(t.type == "heading_open" and t.level == 0 and SUMMARY_RE.match(tokens[i + 1].content)
               for i, t in enumerate(tokens))


def step_of(body):
    """The phase comment a comment is, or None. A Closing Summary that was written into another comment counts (#295)."""
    if has_summary(body):
        return "closing summary"
    if diagnosis.is_diagnosis(body):
        return "diagnosis"
    first = opening(body)
    return next((k for k, form in FORMS.items() if form.fullmatch(first)), None)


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


def diagnosis_type(report):
    """The type the Diagnosis names (lib/actionability.sh, the reader of the gate)."""
    rc, kind = helper(["bash", "-c", '. "$1" && idd_diagnosis_type "$2"', "_", ACTIONABILITY, report])
    if rc != 0:
        raise Stop("could not read the type of the Diagnosis")
    return kind


def routable(report, kind):
    """The Diagnosis is of a meeting, or its Complexity names a tier (the reader of the gate)."""
    if kind == "meeting":
        return True
    rc, _ = helper(["bash", "-c", '. "$1" && idd_parse_complexity "$2"', "_", ACTIONABILITY, report])
    if rc not in (0, 3, 4, 5):
        raise Stop("could not read the Complexity of the Diagnosis")
    return rc == 0


def type_holds(repo, n, issue, kind):
    """The type of the Diagnosis is the one idd-diagnose Step 1 would write from the labels and the body as they are now.
    A label is set or taken off after a diagnosis without any change of the body."""
    rc, out = helper([sys.executable, os.path.join(SCRIPTS, "issue-labels.py"), "type-signals", "--repo", repo, "--issue", str(n)])
    said = SIGNALS_RE.fullmatch(out)
    if rc != 0 or not said:
        raise Stop(f"could not read the type signals of #{n}")
    label, resolved = said.groups()
    if label == "conflict" or kind in ("unknown", "none"):
        return False
    if resolved == "body-meeting":   # adopted only from an author who can write
        return bool(association(issue)) and (kind == "meeting") == (association(issue) in TRUSTED)
    return kind != "meeting" if resolved == "infer" else kind == resolved


def closed_since(repo, n, issue, report):
    """The issue was opened again after this Diagnosis, or is not open. The events are read only when the issue says that
    it was opened again, or does not say."""
    if issue.get("state") != "open":
        return True
    if issue.get("state_reason", "unknown") is None:
        return False
    events = gh_paginated(f"repos/{repo}/issues/{n}/events", '[.[] | select(.event == "reopened") | {created_at}]',
                          f"the events of #{n}")
    if not events:   # none, and the issue does not say (an older server): never opened again. It says so: when is not known
        return "state_reason" in issue
    return any(in_window(e.get("created_at"), ts(report.get("created_at"))) for e in events)


def age(repo, report):
    """How old the Diagnosis is, and how much came to the default branch since: for the reader, nothing is decided by it."""
    since = ts(report.get("created_at"))
    if not since:
        return "its age cannot be told"
    days = int(max(0, now() - since) // 86400)
    try:
        commits = gh_json(["api", f"repos/{repo}/commits?since={iso(since)}&per_page=100"], "the commits since the Diagnosis")
        if not isinstance(commits, list):
            raise Stop("no list")
        came = "100 or more" if len(commits) >= 100 else str(len(commits))
    except Stop:
        came = "an unknown number of"
    return f"it is {days} days old, and {came} commits came to the default branch since"


def after(comments, at, rule):
    """The comments after the Diagnosis, as lines: those by an author who counts first, the others only by name."""
    lines, others = [], []
    trusted = []
    for c in comments[at + 1:]:
        (trusted if rule.counts(c) else others).append(c)
    steps = [step_of(c.get("body") or "") for c in trusted]
    verify = max((k for k, step in enumerate(steps) if step == "verify"), default=None)
    for k, (c, step) in enumerate(zip(trusted, steps)):
        text = c.get("body") or ""
        lines.append(f"→ A comment after it: {c.get('html_url')} ({'the newest verify' if k == verify else step or 'no phase'})")
        if k == verify or (step is None and not text.lstrip("\ufeff \t\r\n").startswith("<!-- idd:dashboard -->")):
            lines += quoted("comment", text)
    if others:
        lines.append(f"→ Comments after it by accounts that cannot write to the repository: {len(others)}. Their text is not "
                     "printed" + (f", and only the newest {OUTSIDERS_SHOWN} are named (cut)" if len(others) > OUTSIDERS_SHOWN else ""))
        lines += [f"→   {c.get('html_url')} by {re.sub(r'[^A-Za-z0-9_-]', '', login(c)) or 'an unknown account'}"
                  for c in others[-OUTSIDERS_SHOWN:]]
    return lines


def check(repo, n, cwd, flag=None):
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
    # the Diagnosis the gate reads (lib/diagnosis.py), also when it has a Closing Summary in it
    at = next((k for k, _ in reversed(steps) if diagnosis.is_diagnosis(comments[k].get("body") or "")), None)
    if at is None:
        return "no-diagnosis", lines, newest, phase
    report = comments[at].get("body") or ""
    if any(k >= at and step == "closing summary" for k, step in steps) or closed_since(repo, n, issue, comments[at]):
        return "closed-before", lines, newest, phase
    stamp = stamp_of(report)
    if stamp is None:
        return "not-stamped", lines, newest, phase
    kind = diagnosis_type(report)
    if not type_holds(repo, n, issue, kind):
        return "type-differs", lines, newest, phase
    if not routable(report, kind):
        return "no-tier", lines, newest, phase
    sourced = asks_for_sources(issue, repo, cwd, flag)
    digest, managed = body_digest(body, sourced)
    if digest != stamp:
        reason = ("evidence-differs" if body_digest(body, not sourced)[0] == stamp else
                  "status-changed" if body_digest(body, sourced, marked=False)[0] == stamp else "body-changed")
        return reason, lines, newest, phase
    if managed and splice.status_is_sealed(body) is False:
        return "status-changed", lines, newest, phase
    rc, _ = helper([sys.executable, "-I", os.path.join(SCRIPTS, "clarity-gate.py"), "--issue", str(n)], stdin=body + "\n")
    if rc not in (0, 1):
        raise Stop("could not ask clarity-gate.py about the body")
    if rc == 1:
        return "clarity-open", lines, newest, phase
    lines.append(f"→ #{n} is not diagnosed again: the Diagnosis of {comments[at].get('created_at')} is finished and the body has not "
                 f"changed since — {comments[at].get('html_url')}")
    lines.append(f"→ The Diagnosis is what was true when it was made: {age(repo, comments[at])}")
    if not rule.counts(issue):
        theirs = ["Current Status and seal it again"] * managed + [f"the table `{evidencemode.HEADING}`"] * (sourced and evidencemode.without_table(body) != body)
        lines += [f"→ The author of #{n} cannot write to the repository, and can change {what}: nothing is decided from its text" for what in theirs]
    return "unchanged", lines + quoted("diagnosis", report) + after(comments, at, rule), newest, phase


def newest_diagnosis(repo, n):
    """The address of the comment that is the Diagnosis (lib/diagnosis.py), or "none"."""
    comments = gh_paginated(f"repos/{repo}/issues/{n}/comments", "[.[] | {html_url, login: .user.login, author_association, "
                            "body}]", f"the comments of #{n}")
    if not all(isinstance(c, dict) for c in comments):
        raise Stop(f"GitHub's answer for #{n} is not a list of comments")
    rule = Rule(operator_login)
    found = next((c for c in reversed(comments) if diagnosis.is_diagnosis(c.get("body") or "") and rule.counts(c)), None)
    if found is None:
        return "none"
    if not ADDRESS_RE.fullmatch(found.get("html_url") or ""):
        raise Stop(f"the Diagnosis of #{n} has no address")
    return found["html_url"]


def main(argv):
    ap = argparse.ArgumentParser(prog="diagnosis-resume.py", allow_abbrev=False)
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name in ("body-digest", "stamp", "check", "newest"):
        p = sub.add_parser(name, allow_abbrev=False)
        if name == "stamp":
            p.add_argument("--digest", required=True)
            continue
        p.add_argument("--repo", required=True)
        p.add_argument("--issue", required=True)
        if name in ("body-digest", "check"):
            p.add_argument("--cwd", required=True)
            p.add_argument("--evidence")
        if name == "newest":
            p.add_argument("--after")
    args = ap.parse_args(argv)
    if args.cmd == "stamp":
        if not re.fullmatch(r"[0-9a-f]{64}", args.digest):
            ap.error("--digest is not the value body-digest printed")
    else:
        if not re.fullmatch(r"[1-9][0-9]*", args.issue):
            ap.error("--issue is not an issue number")
        if not re.fullmatch(r"[A-Za-z0-9._-]+/[A-Za-z0-9._-]+", args.repo):
            ap.error("--repo is not owner/name")
        if args.cmd in ("body-digest", "check") and not os.path.isdir(args.cwd):
            ap.error("--cwd is not a directory")
        if args.cmd == "newest" and args.after is not None and args.after != "none" and not ADDRESS_RE.fullmatch(args.after):
            ap.error("--after is not what newest printed before")
    try:
        if args.cmd != "newest":   # it reads headings by lib/diagnosis.py alone: no Markdown parser is needed for it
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
            sourced = asks_for_sources(issue, args.repo, args.cwd, args.evidence)
            print(f"#{args.issue} diagnosed-body: {body_digest(issue['body'] or '', sourced)[0]}")
            return 0
        if args.cmd == "newest":
            now_newest = newest_diagnosis(args.repo, args.issue)
            print(f"#{args.issue} newest Diagnosis: {now_newest}")
            if args.after is not None and now_newest in ("none", args.after):
                print(f"→ #{args.issue}: no new Diagnosis was posted")
                return 1
            return 0
        reason, lines, newest, phase = check(args.repo, args.issue, args.cwd, args.evidence)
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
