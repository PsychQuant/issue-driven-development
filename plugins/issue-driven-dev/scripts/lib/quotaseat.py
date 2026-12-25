"""quotaseat.py — the one gap a person's decision can set aside: no cross-model seat, because its quota was used up (#890).

A report is a comment, and its words can be written by hand. So `verify-round.py check` leaves a record in the state folder
of the checkout when all of this holds: the probe of the round said that the quota is used up, the seat was recorded as left
out for that, and verify-gate.py finds no other gap in the report. The record names the commit and the digest of the whole
report, so it speaks of that one text. `close-stage.py` reads it when a decision says to merge without the seat.
"""
import contextlib
import hashlib
import json
import os
import re
import tempfile
import time

import rendered

REASON = "its quota is used up"                     # what `seat --skipped quota` records
ROUND = f"Round check: cross-model not run ({REASON});"   # … and how the line of the report begins then
# The titles of the INFO finding that stands for a cross-model seat without a result (#966): codex-call reported a failure (its
# reason is in the body), or the agent that drives codex-call did not get to its end (an error, or it was skipped). Only the
# first can be a used-up quota; the second is a gap like any other, and STAND_IN_RE below reads it as one.
PASS_INCOMPLETE, AGENT_INCOMPLETE = "cross-model pass incomplete", "cross-model agent did not complete"
GAP = f"codex: {PASS_INCOMPLETE} — {REASON}"    # the one item below `### Process Gaps`
# The end of the probe's line may follow (codexprobe.classify), and nothing else: another gap must not hide in this item.
GAP_RE = re.compile(re.escape(GAP) + r"(?:; it resets at \d{4}-\d{2}-\d{2} \d{2}:\d{2}[+-]\d{4}|; the answer gives no reset time)?")
# Words that say, or may say, that someone else did the review of a seat that failed (idd-verify Step 2.5c and 2.5d). A report
# with one of them anywhere is no proof that only the cross-model seat is missing: it is wider than needed on purpose.
STAND_IN_RE = re.compile(
    r"coordinator|orchestrator|self\W{0,3}review|(?<![a-z])st(?:and|ood)(?:s|ing)?\W{0,3}in(?![a-z])|fall\W?back\W{0,3}review|"
    r"(?:agent|reviewer|seat)s?\W{1,3}(?:(?:has|have|had)\W)?(?:failed|errored|crashed|died|timed out|returned nothing|gave no|did not (?:return|finish|complete|answer))|"
    r"代審|代為審|代替審|自審|自行審|自己審", re.IGNORECASE)
SELF_REVIEW_RE = re.compile(r"coordinator\W{0,3}self\W{0,3}review", re.IGNORECASE)   # the first line Step 2.5c gives such a report
NAME_RE = re.compile(r"verify-quota-seat-[0-9a-f]{40}-[0-9a-f]{64}\.json")
KEEP_DAYS = 14


def folder(cwd):
    """The state folder of the checkout, or None: no run was recorded here, or a link leads to it."""
    d = os.path.join(os.path.realpath(cwd), ".claude", ".idd", "state")
    return d if os.path.isdir(d) and os.path.realpath(d) == d else None


def digest(text):
    """Of the report as written and as GitHub gives it back: line ends, and blank space at either end, do not count."""
    return hashlib.sha256(text.replace("\r\n", "\n").strip().encode("utf-8", "surrogatepass")).hexdigest()


def path_of(d, head, text):
    """One file for each report of a commit: a second verify of the commit leaves the record of the first report alone."""
    return os.path.join(d, f"verify-quota-seat-{head}-{digest(text)}.json")


def drop(d, head, text):
    with contextlib.suppress(FileNotFoundError):
        os.unlink(path_of(d, head, text))


def names_missing_seat(text):
    """Whether a text holds one of the two titles, in any case."""
    return any(title in text.lower() for title in (PASS_INCOMPLETE, AGENT_INCOMPLETE))


def stand_in(text):
    """Whether a text says, or may say, that someone stood in for a reviewer."""
    return bool(STAND_IN_RE.search(rendered.norm(text)))


def opens_as_stand_in(text):
    """The same of the report of one seat, by its start (the comments it opens with, and ten lines with text) and by the fixed
    words of Step 2.5c wherever they are. Further down a reviewer may write of such things as part of the change."""
    lead = re.match(r"(?:\s*<!--.*?-->)*", text, re.DOTALL).group(0)
    start = [line for line in text[len(lead):].splitlines() if line.strip()][:10]
    return stand_in(lead + "\n" + "\n".join(start)) or bool(SELF_REVIEW_RE.search(rendered.norm(text)))


def write(d, head, text, probe):
    """Leave the record, in one step, and remove those of rounds long over."""
    for name in os.listdir(d):
        old = os.path.join(d, name)
        with contextlib.suppress(OSError):
            if NAME_RE.fullmatch(name) and os.lstat(old).st_mtime < time.time() - KEEP_DAYS * 86400:
                os.unlink(old)
    fd, tmp = tempfile.mkstemp(dir=d, prefix="verify-quota-seat-", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump({"head": head, "report_sha256": digest(text), "missing": "cross-model", "reason": REASON, "probe": probe},
                      fh, ensure_ascii=False)
        os.replace(tmp, path_of(d, head, text))
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise


def read(cwd, head, text):
    """What the probe said, from the record for this very report and commit. ValueError, with the reason, without one."""
    d = folder(cwd)
    if d is None:
        raise ValueError("there is no state folder in this checkout, so no record of the round")
    try:
        with open(os.open(path_of(d, head, text), os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), encoding="utf-8") as fh:
            rec = json.load(fh)
    except FileNotFoundError:
        raise ValueError(f"verify-round.py left no record for commit {head[:12]} and this text of the report in this checkout")
    except (OSError, ValueError) as exc:
        raise ValueError(f"the record of verify-round.py cannot be read ({exc.__class__.__name__})")
    if not isinstance(rec, dict) or (rec.get("head"), rec.get("missing"), rec.get("reason")) != (head, "cross-model", REASON) \
            or not isinstance(rec.get("probe"), str):
        raise ValueError("the record of verify-round.py does not say that the seat is missing for its quota")
    if rec.get("report_sha256") != digest(text):
        raise ValueError("the record of verify-round.py is about another text than this report")
    return rec["probe"]
