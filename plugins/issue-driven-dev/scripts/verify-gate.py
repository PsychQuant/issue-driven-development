#!/usr/bin/env python3
"""verify-gate.py — decide whether a verify round lets /idd-all merge and close (#392).

Reads one verify master comment AS GITHUB RENDERS IT (the comment's `body_html`)
and prints one JSON line:

    {"status": "clean" | "not_clean" | "unparseable",
     "verdict": "PASS" | "FAIL" | null,
     "blocking": int | null, "in_scope": int | null, "follow_up": int | null,
     "rejected": int | null, "needs_decision": int | null,
     "needs_decision_rows": [{"row": str, "finding": str}] | null,
     "in_scope_rows": [{"row": str, "severity": str, "finding": str}] | null, "low_in_scope": int | null, "high_in_scope": int | null,
     "high_follow_up": int | null, "process_gaps": bool | null,
     "loop": str | null,      (why the rounds go round in circles: the `Convergence:` line, #782)
     "cross_model": "completed" | "not completed" | "not run" | null,
     "severity_checked": bool | null, "max_severity": str | null, "only_quota_gap": bool | null, "reason": str}

Exit codes: clean 0 · not_clean 1 · unparseable 2 (also when the file cannot be
read) · usage error 64.

This is the only judgement that sends code to the default branch without a
person in the loop, so it fails closed: whatever it cannot read, or whatever
contradicts itself, is `unparseable` — never `clean`.

Why the rendered HTML and not the markdown: rounds 3 and 4 of #392's verify
found, one after another, report layouts that GitHub draws as a table while a
markdown parser written here did not (HTML blocks, fences inside list items, a
one-line comment holding a raw table, a continuation row). Each fix left the
next gap. GitHub's renderer is the thing a person reads, so the gate reads its
output: a table is a table exactly when GitHub drew one.

What it reads (idd-verify Step 4 / Step 5a):

- lines: every run of visible text in a block (paragraph, list item, heading,
  summary, details, quote, cell), split at `<br>` (GitHub turns a single
  newline in a comment into `<br>`) — scripts/lib/rendered.py. Code blocks
  are not read.
- the verdict line: a line that opens with a bold upper-case word, e.g.
  `**PASS** — 0 blocking, 0 in-scope fix, 2 follow-up`. Exactly one
  verdict-like line may exist anywhere outside table cells, it must be in a
  top-level paragraph (not in a quote, list, table or `<details>`), and its
  word must be PASS or FAIL (CONDITIONAL, or the unfilled template
  `**PASS / FAIL**`, is unparseable). Verdict-like (r7 #3): a line whose bold
  upper-case opener stands after an emoji or inside italics, a line that
  starts with PASS, PASSED, FAIL, FAILED or CONDITIONAL in upper case, a line
  that starts with `Verdict:` (or 判定、結論), and a heading that holds one of
  those words. The same words in the middle of a sentence are not read.
- the Reviewed line: one line opening with bold `Reviewed`, then
  `base..head` (or a single commit), also top level.
- the findings tables: every table GitHub drew whose header's last cell is
  `Action`, wherever it is (a table inside a collapsed `<details>` counts too).
  Every row's Action cell must be exactly `Blocking`, `In-scope fix`,
  `Follow-up`, `Rejected` (a finding the orchestrator judged not to stand;
  /idd-all never merges past one, close-stage.py decides that) or
  `Needs decision` (a finding that only a maintainer can settle, #676: the
  report is not clean, and `needs_decision_rows` names the rows).
- what is clean (decision of 2026-11-10 on #392): the verdict is PASS, no
  Blocking row, and every In-scope fix row is LOW, INFO or P3. A row's
  severity is the most severe word in its Severity cell. `low_in_scope` counts
  the In-scope fix rows that did not hold the merge.
- a finding class outside the tables (r7 #12): a line, heading or bold label
  that starts with Blocking, In-scope fix, Follow-up or Rejected (plural forms
  too, any case, after an emoji) is unparseable, and so is a table with a
  Severity column and no Action column.
- the coverage line `X / Y requirements addressed`: a clean report must have
  exactly one, with X == Y and Y above 0.
- the reviewers line `X / Y reviewers completed` (r7 #14): a PASS report must
  have exactly one, with Y above 0 and X not above Y; X below Y is reported as
  `process_gaps`.
- reported, not judged (close-stage.py stops on them): `high_follow_up`, the
  Follow-up rows whose Severity is CRITICAL, HIGH, P0 or P1 (a reviewer's
  serious finding filed as out of scope), and `process_gaps`: the words
  `process gaps`, or one of the two titles of a cross-model seat without a
  result, anywhere in the visible text, in any case, or a reviewers line with
  X below Y (a degraded verify). The titles (#966, scripts/lib/quotaseat.py):
  `cross-model pass incomplete`, codex-call reported a failure, and
  `cross-model agent did not complete`, the agent that drives codex-call did
  not get to its end (an error, or it was skipped).
- the line verify-round.py writes before the report is posted (#632, #537):
  `Round check: cross-model <state>; severity <N / N covered | not checked>`.
  `cross_model` is its state, and any state but `completed` is a degraded
  verify (`process_gaps`). `severity_checked` is true only for `N / N covered`.
  Both are null when there is not exactly one such line that reads; the status
  does not change, close-stage.py does not merge on it.
- `only_quota_gap` (#890): true when all that is missing in the report is the
  cross-model seat, and for its quota (quota_gap_only). It lets nothing through
  by itself: close-stage.py asks for it when a person decided to merge without
  that seat, next to the record verify-round.py left.
"""

import json
import os
import re
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))
import quotaseat  # noqa: E402  (scripts/lib/quotaseat.py: how a round without the cross-model seat says so)
import rendered  # noqa: E402  (scripts/lib/rendered.py, shared with close-stage.py)

CLASSES = {"Blocking": "blocking", "In-scope fix": "in_scope", "Follow-up": "follow_up", "Rejected": "rejected",
           "Needs decision": "needs_decision"}
CLASS_WORDS = {name.lower() for name in CLASSES}   # a person reads `blocking` as Blocking (#481 r7 #20)
VERDICT_WORD_RE = re.compile(r"^[A-Z]+(?: / [A-Z]+)*$")
COUNT_RE = re.compile(r"(\d+)\s+(blocking|in-scope fix|follow-up|rejected|needs? decision)\b", re.IGNORECASE)
REVIEWED_RE = re.compile(r"^Reviewed\s*[:：]\s*(?:([0-9a-fA-F]+)\.\.)?([0-9a-fA-F]+)(?![0-9a-zA-Z])")
COVERAGE_RE = re.compile(r"^(\d+)\s*/\s*(\d+)\s+requirements?\s+addressed", re.IGNORECASE)
REVIEWERS_RE = re.compile(r"^(\d+)\s*/\s*(\d+)\s+reviewers?\s+completed\b", re.IGNORECASE)
REVIEWERS_EXACT_RE = re.compile(r"([0-9]+) / ([0-9]+) reviewers completed")   # #890: words after it can tell of another gap
REVIEWERS_COUNT_RE = re.compile(r"\d\s*/\s*\d+\s*reviewers?\b", re.IGNORECASE)
ROUND_RE = re.compile(r"^Round check: cross-model (completed|not completed|not run)(?: \([^()]*\))?; "
                      r"severity (?:(\d+) / (\d+) covered|not checked(?: \(.*\))?)$")
# A second verdict a person reads (r7 #3). Upper case only: "Pass rate" or "fails when" in a sentence is prose.
VERDICT_START_RE = re.compile(r"^(?:PASS(?:ED)?|FAIL(?:ED)?|CONDITIONAL)\b")
VERDICT_LABEL_RE = re.compile(r"^(?:verdict|判定|結論)\s*[:：]", re.IGNORECASE)
VERDICT_ANY_RE = re.compile(r"\b(?:PASS(?:ED)?|FAIL(?:ED)?|CONDITIONAL)\b")
# A line that starts with a finding class is a finding a person reads (r7 #12).
CLASS_START_RE = re.compile(r"^(?:blocking|in-scope fix(?:es)?|follow-ups?|rejected|needs? decisions?)\b", re.IGNORECASE)
SEVERITY_HEADERS = {"severity", "嚴重度"}
LOW_SEVERITIES = {"LOW", "INFO", "P3"}
SHA_ARG_RE = re.compile(r"^[0-9a-f]{40}$")
# Severities a reviewer uses for a finding that must not be filed away as out of scope (#392 verify r5 #4).
HIGH_SEVERITIES = {"CRITICAL", "HIGH", "P0", "P1"}


SEVERITY_RANK = ["CRITICAL", "P0", "HIGH", "P1", "MEDIUM", "P2", "LOW", "P3", "INFO"]   # most severe first


def max_severity(found):
    """The most severe level of all rows of the findings tables, whatever their Action: `NONE` without a row, `UNKNOWN`
    when a row gives none that reads. close-stage.py run --accept-report compares it with its limit (#641)."""
    if not found:
        return "NONE"
    return "UNKNOWN" if "" in found else min(found, key=SEVERITY_RANK.index)


def emit(status, reason, verdict=None, counts=None, extra=None):
    counts = counts or {}
    out = {
        "status": status,
        "verdict": verdict,
        "blocking": counts.get("blocking"),
        "in_scope": counts.get("in_scope"),
        "follow_up": counts.get("follow_up"),
        "rejected": counts.get("rejected"),
        "needs_decision": counts.get("needs_decision"),
        "needs_decision_rows": (extra or {}).get("needs_decision_rows"),
        "in_scope_rows": (extra or {}).get("in_scope_rows"),
        "low_in_scope": (extra or {}).get("low_in_scope"),
        "high_in_scope": (extra or {}).get("high_in_scope"),
        "high_follow_up": (extra or {}).get("high_follow_up"),
        "loop": (extra or {}).get("loop"),
        "process_gaps": (extra or {}).get("process_gaps"),
        "cross_model": (extra or {}).get("cross_model"),
        "severity_checked": (extra or {}).get("severity_checked"),
        "coverage_complete": (extra or {}).get("coverage_complete"),
        "reviewers_complete": (extra or {}).get("reviewers_complete"),
        "max_severity": (extra or {}).get("max_severity"),
        "only_quota_gap": (extra or {}).get("only_quota_gap"),
        "reason": reason,
    }
    print(json.dumps(out, ensure_ascii=False))
    return {"clean": 0, "not_clean": 1, "unparseable": 2}[status]


def usage(msg):
    print(f"verify-gate: {msg}\nusage: verify-gate.py --html-file <path> [--expect-sha <40-hex commit> [--expect-base <40-hex commit>]]",
          file=sys.stderr)
    return 64


def parse_args(argv):
    """Return (path, expect_sha, expect_base) or None on a usage error."""
    got = {}
    i = 0
    while i < len(argv):
        flag = argv[i]
        if flag not in ("--html-file", "--expect-sha", "--expect-base") or flag in got \
                or i + 1 >= len(argv) or not argv[i + 1]:
            return None
        val = argv[i + 1]
        if flag != "--html-file":
            val = val.lower()
            if not SHA_ARG_RE.match(val):
                return None
        got[flag] = val
        i += 2
    if "--html-file" not in got or ("--expect-base" in got and "--expect-sha" not in got):
        return None
    return got["--html-file"], got.get("--expect-sha"), got.get("--expect-base")


class Unparseable(Exception):
    pass


def labelled(root):
    """[(label, text, top_level, block_tag)] for every line that opens with bold text."""
    out = []
    for el, run, top in rendered.lines(root):
        label = rendered.leading_strong(run)
        if label is not None:
            out.append((label, rendered.line_text(run), top, el.tag))
    return out


def verdict_like(root):
    """[(word, text, top_level, canonical)] for every line outside table cells a person reads as a verdict (r7 #3).

    canonical: the line opens directly with bold text that is an upper-case word (the form the report template
    asks for). The others are a second verdict in another dress: the bold opener after an emoji or inside italics,
    a line that starts with a verdict word in upper case, a `Verdict:` label, a heading that holds a verdict word.
    """
    out = []
    for el, run, top in rendered.lines(root):
        if el.tag in ("td", "th"):
            continue
        text = rendered.line_text(run)
        lead = rendered.lead_text(text)
        direct = rendered.leading_strong(run)
        if direct is not None and VERDICT_WORD_RE.match(direct):
            out.append((direct, text, top, True))
            continue
        opener = rendered.opening_strong(run)
        if opener is not None and VERDICT_WORD_RE.match(opener):
            out.append((opener, text, top, False))
        elif VERDICT_START_RE.match(lead) or VERDICT_LABEL_RE.match(lead):
            out.append((lead.split()[0].rstrip(":："), text, top, False))
        elif el.tag in rendered.HEADINGS and VERDICT_ANY_RE.search(text):
            out.append((VERDICT_ANY_RE.search(text).group(0), text, top, False))
    return out


def read_tables(root):
    """Return (findings_tables, [(action, severity, row number, finding)]). Fail closed on anything ambiguous."""
    count, values = 0, []
    for table in rendered.tables([root]):
        rows = rendered.table_rows(table)
        if not rows:
            continue
        header = rows[0][1] if rows[0][0] else []
        body = rows[1:] if rows[0][0] else rows
        last = header[-1] if header else ""
        if last != "Action" and last.lower().startswith("action"):
            raise Unparseable(f"a table header ends in '{last}', which is not exactly Action")
        if "Action" in header[:-1]:
            raise Unparseable("a table has an Action column that is not its last column")
        if last != "Action" and any(h.strip().lower() in SEVERITY_HEADERS for h in header):
            raise Unparseable("a table has a Severity column but no Action column: findings a person reads that the gate cannot count")
        if last == "Action":
            count += 1
            sev = header.index("Severity") if "Severity" in header else None
            what = header.index("Finding") if "Finding" in header else None
            for _, cells in body:
                if len(cells) != len(header):
                    raise Unparseable(f"a findings row has {len(cells)} cells but its header has {len(header)}")
                if sev is None:
                    raise Unparseable("a findings table has no Severity column (r6 #11)")
                # Every severity word in the cell, most severe first: "LOW (one reviewer says HIGH)" reads HIGH.
                words = re.findall(r"\b(CRITICAL|HIGH|MEDIUM|LOW|INFO|P[0-3])\b", cells[sev].upper())
                if not words and cells[-1] in ("Follow-up", "In-scope fix", "Needs decision"):
                    raise Unparseable(f"a {cells[-1]} row has Severity '{cells[sev]}', which is not readable")
                values.append((cells[-1], min(words, key=SEVERITY_RANK.index) if words else "", cells[0].strip("# "),
                               cells[what] if what is not None else ""))
            continue
        for _, cells in rows:
            for cell in cells:
                if any(cell.lower().startswith(c.lower()) for c in CLASSES):
                    raise Unparseable(f"a table without an Action column has a cell '{cell}': a findings row outside a findings table")
    # A findings row GitHub did not draw as a table row shows as text with pipes —
    # in a paragraph, a list item, a summary, raw text in a details block. The
    # author meant a finding; the gate cannot count it, so it refuses the report
    # (#392 verify r5 #3). Cells are excluded: they are inside a table already.
    for el, run, _ in rendered.lines(root):
        if el.tag in ("td", "th"):
            continue
        # A heading, a bold label or a plain line that starts with a class word is a finding a person reads
        # (r6 #17; r7 #12: plural forms, a count after it, an emoji before it). The verdict line starts with
        # PASS or FAIL, so it is not caught here.
        lead = rendered.lead_text(rendered.line_text(run))
        if CLASS_START_RE.match(lead):
            raise Unparseable(f"'{lead[:60]}' names a finding class outside a findings table")
        for text in rendered.raw_line_texts(run):
            if "|" in text and any(cell.strip().lower() in CLASS_WORDS for cell in text.split("|")):
                raise Unparseable(f"a findings row stands outside a findings table: {text[:80]}")
    return count, values


def loop_of(lines):
    """What the `Convergence:` line says (#782): the reason when the rounds go round in circles, "" when it says
    anything else, None without exactly one such line. It decides how the next fix is made, never a merge."""
    said = [t for t in lines if t.startswith("Convergence:")]
    m = re.match(r"^Convergence: going round \((.+)\)$", said[0]) if len(said) == 1 else None
    return None if len(said) != 1 else m.group(1) if m else ""


def texts(node):
    """Every piece of text below a node, code blocks too."""
    for c in node.children:
        if isinstance(c, str):
            yield c
        else:
            yield from texts(c)


def heading_alone(node):
    """A heading, also in GitHub's div around one. A div that holds more than its heading is none: what else a person reads
    in it would be passed over."""
    if isinstance(node, str) or rendered.heading_level(node) is None:
        return False
    head = node if node.tag in rendered.HEADINGS else next(c for c in node.children if not isinstance(c, str))
    return rendered.norm(rendered.text_of(node)) == rendered.norm(rendered.text_of(head))


def quota_gap_only(root, lines, round_lines):
    """Whether the one gap of the report is the cross-model seat whose quota was used up (#890). All of it holds: the Round
    check line says so; the one line that counts reviewers is `R / T reviewers completed` and nothing else, with R one less than
    T; `process gaps` stands in one place, a heading of its own, with a list of one item in the words of quotaseat.GAP and
    nothing else below it; and nothing a person sees, code blocks too, reads as if someone had stood in for a reviewer."""
    if len(round_lines) != 1 or not round_lines[0].startswith(quotaseat.ROUND):
        return False
    counted = [t for t in lines if REVIEWERS_COUNT_RE.search(t)]
    exact = REVIEWERS_EXACT_RE.fullmatch(counted[0]) if len(counted) == 1 else None
    if not exact or not 0 < int(exact.group(1)) == int(exact.group(2)) - 1:
        return False
    if quotaseat.stand_in(" ".join(texts(root))):
        return False
    if sum("process gaps" in t.lower() for t in lines) != 1:
        return False
    top = [c for c in root.children if not isinstance(c, str) or c.strip()]
    at = [k for k, c in enumerate(top) if heading_alone(c)
          and rendered.norm(rendered.text_of(c)).lower() in ("process gaps", "process gaps (if any)")]
    if len(at) != 1:
        return False
    below = top[at[0] + 1:]
    end = next((k for k, c in enumerate(below) if heading_alone(c)), len(below))
    if end != 1 or isinstance(below[0], str) or below[0].tag != "ul":
        return False
    items = [c for c in rendered.walk(below[0]) if c.tag == "li"]
    return len(items) == 1 and bool(quotaseat.GAP_RE.fullmatch(rendered.norm(rendered.text_of(below[0]))))


def check_reviewed(found_lines, expect_sha, expect_base):
    found = [(t, top) for label, t, top in found_lines if label == "Reviewed"]
    if not found:
        raise Unparseable("the report has no **Reviewed** line naming the commit it reviewed")
    if len(found) > 1:
        raise Unparseable(f"the report has {len(found)} **Reviewed** lines; expected exactly one")
    text, top = found[0]
    if not top:
        raise Unparseable("the **Reviewed** line is inside a quote, list or details block; it must stand on its own")
    m = REVIEWED_RE.match(text)
    if not m:
        raise Unparseable(f"the **Reviewed** line does not name a commit: {text[:80]}")
    base, head = (x.lower() if x else None for x in m.groups())
    if head != expect_sha:
        raise Unparseable(f"the report's **Reviewed** commit {head} is not the full commit being merged ({expect_sha})")
    if expect_base and base != expect_base:
        shown = base or "(a single commit, no range)"
        raise Unparseable(f"the report's **Reviewed** range starts at {shown}, not at {expect_base}: the reviewed range is not the range being merged")


def judge(html, expect_sha=None, expect_base=None):
    try:
        root = rendered.parse(html)
    except ValueError as exc:
        return emit("unparseable", f"the report HTML could not be read: {exc}")

    found = labelled(root)
    # A verdict-looking line anywhere a person reads text counts, except inside table cells
    # (a bold severity such as **HIGH** in a findings row is not a verdict) — r5 #10, r7 #3.
    verdicts = verdict_like(root)
    if not any(canonical for _, _, _, canonical in verdicts):
        if verdicts:
            return emit("unparseable", f"a verdict is stated ({verdicts[0][0]}) but not as a line starting with **PASS** or **FAIL**")
        return emit("unparseable", "no verdict line (a line starting with **PASS** or **FAIL**) was found")
    if len(verdicts) > 1:
        return emit("unparseable", f"{len(verdicts)} verdict lines were found ({', '.join(v[0] for v in verdicts)}); expected exactly one")
    verdict, verdict_text, top, _ = verdicts[0]
    if verdict not in ("PASS", "FAIL"):
        return emit("unparseable", f"the verdict is '{verdict}', not PASS or FAIL")
    if not top:
        return emit("unparseable", "the verdict line is inside a quote, list, table or details block; it must stand on its own", verdict)

    try:
        if expect_sha:
            check_reviewed([(l, t, top) for l, t, top, _ in found], expect_sha, expect_base)
        tables, values = read_tables(root)
    except Unparseable as exc:
        return emit("unparseable", str(exc), verdict)
    if tables == 0:
        return emit("unparseable", "no findings table (a table whose last column is Action) was found; "
                    "with no findings, keep the table with its header row only", verdict)

    counts = {"blocking": 0, "in_scope": 0, "follow_up": 0, "rejected": 0, "needs_decision": 0}
    high_follow_up = 0
    blocking_scope = 0
    low_in_scope = 0
    high_in_scope = 0   # In-scope fix rows of severity CRITICAL, HIGH, P0 or P1: a stop-mode merge leaves none (#595)
    for n, (value, severity, _, _) in enumerate(values, 1):
        if value not in CLASSES:
            shown = value if value else "(empty)"
            return emit("unparseable", f"findings row {n} has Action '{shown}', which is not Blocking, In-scope fix, Follow-up, Rejected or Needs decision", verdict)
        counts[CLASSES[value]] += 1
        if value == "Follow-up" and severity in HIGH_SEVERITIES:
            high_follow_up += 1
        # LOW, INFO and P3 In-scope fixes do not hold a merge back (decision of 2026-11-10, #392 comment 6761657951).
        if value == "In-scope fix":
            if severity in LOW_SEVERITIES:
                low_in_scope += 1
            else:
                blocking_scope += 1
            if severity in HIGH_SEVERITIES:
                high_in_scope += 1
    # A verify that ran degraded (a reviewer failed and the coordinator stood in) says so under
    # `### Process Gaps`; the close stage does not merge on it (r5 #22).
    # Read in any case, anywhere a person reads text — a heading, a bold label, a list item (r7 #11, #14).
    # Code blocks are not read: a quoted template does not make a report degraded.
    all_lines = [rendered.line_text(run) for _, run, _ in rendered.lines(root)]
    visible = " ".join(all_lines).lower()
    gaps = "process gaps" in visible
    # The default backend writes a missing cross-model pass as a row, not a section (r6 #8, #21).
    gaps = gaps or quotaseat.names_missing_seat(visible)
    # The report states how many reviewers completed; fewer than all is a degraded verify (r7 #14).
    reviewers = [m for m in (REVIEWERS_RE.match(t) for t in all_lines) if m]
    if any(int(m.group(1)) < int(m.group(2)) for m in reviewers):
        gaps = True
    # The line a program wrote, not the coordinator's wording, says whether the cross-model seat reviewed (#632) and
    # whether the table keeps the severities the reviewers gave (#537).
    round_lines = [t for t in all_lines if t.startswith("Round check:")]
    said = ROUND_RE.match(round_lines[0]) if len(round_lines) == 1 else None
    cross_model = said.group(1) if said else None
    severity_checked = (said.group(2) is not None and said.group(2) == said.group(3)) if said else None
    if cross_model is not None and cross_model != "completed":
        gaps = True
    # Whether the coverage line and the reviewers line are complete, read for every verdict (#595): a stop mode
    # can merge a FAIL round, and that merge passes the same coverage and reviewers checks as a clean one.
    cover = [m for m in (COVERAGE_RE.match(t) for t in all_lines) if m]
    coverage_complete = len(cover) == 1 and cover[0].group(1) == cover[0].group(2) and int(cover[0].group(2)) > 0
    reviewers_complete = (len(reviewers) == 1 and int(reviewers[0].group(2)) > 0
                          and int(reviewers[0].group(1)) == int(reviewers[0].group(2)))
    extra = {"loop": loop_of(all_lines), "high_follow_up": high_follow_up, "process_gaps": gaps, "low_in_scope": low_in_scope,
             "high_in_scope": high_in_scope, "cross_model": cross_model, "severity_checked": severity_checked,
             "coverage_complete": coverage_complete, "reviewers_complete": reviewers_complete,
             "max_severity": max_severity([sev for _, sev, _, _ in values]),
             "only_quota_gap": quota_gap_only(root, all_lines, round_lines),
             "needs_decision_rows": [{"row": row, "finding": text[:200]} for value, _, row, text in values if value == "Needs decision"],
             # the rows /idd-all-chain names when it goes on past them (#891)
             "in_scope_rows": [{"row": row, "severity": sev, "finding": text[:200]} for value, sev, row, text in values if value == "In-scope fix"]}

    pairs = [("needs decision" if k.lower().startswith("need") else k.lower(), int(v)) for v, k in COUNT_RE.findall(verdict_text)]
    stated = dict(pairs)
    if len(stated) != len(pairs):
        return emit("unparseable", "the verdict line states the same count twice", verdict, counts, extra)
    if "blocking" not in stated:
        return emit("unparseable", "the verdict line does not state its blocking count (e.g. '**PASS** — 0 blocking, 0 in-scope fix, 2 follow-up')", verdict, counts, extra)
    if counts["rejected"] and "rejected" not in stated:
        return emit("unparseable", f"the table has {counts['rejected']} Rejected finding(s) but the verdict line does not state the rejected count", verdict, counts, extra)
    if counts["needs_decision"] and "needs decision" not in stated:
        return emit("unparseable", f"the table has {counts['needs_decision']} Needs decision finding(s) but the verdict line does not state their count", verdict, counts, extra)
    for key, field in (("needs decision", "needs_decision"), ("blocking", "blocking"), ("in-scope fix", "in_scope"), ("follow-up", "follow_up"), ("rejected", "rejected")):
        if key in stated and stated[key] != counts[field]:
            return emit("unparseable", f"the verdict line says {stated[key]} {key} but the table has {counts[field]}", verdict, counts, extra)
    if verdict == "PASS" and counts["blocking"] > 0:
        return emit("unparseable", f"the verdict PASS contradicts the table, which has {counts['blocking']} Blocking finding(s)", verdict, counts, extra)
    if verdict == "PASS" and counts["needs_decision"] > 0:
        return emit("unparseable", f"the verdict PASS contradicts the table, which has {counts['needs_decision']} Needs decision finding(s)", verdict, counts, extra)
    if verdict == "FAIL" and counts["blocking"] == 0 and counts["in_scope"] == 0 and counts["needs_decision"] == 0:
        return emit("unparseable", "the verdict FAIL contradicts the table, which has no Blocking, In-scope fix or Needs decision finding", verdict, counts, extra)
    if verdict == "FAIL":
        return emit("not_clean", "the verdict is FAIL", verdict, counts, extra)
    if blocking_scope > 0:
        return emit("not_clean", f"{blocking_scope} In-scope fix finding(s) above LOW remain", verdict, counts, extra)
    # A clean report must state its requirements coverage, and it must be complete (r5 #41).
    if verdict == "PASS":
        cover = [COVERAGE_RE.match(rendered.line_text(run)) for _, run, _ in rendered.lines(root)]
        cover = [m for m in cover if m]
        if not cover:
            return emit("unparseable", "a PASS report has no coverage line ('X / Y requirements addressed')", verdict, counts, extra)
        if len(cover) > 1 or cover[0].group(1) != cover[0].group(2):
            shown = ", ".join(f"{m.group(1)} / {m.group(2)}" for m in cover)
            return emit("unparseable", f"the verdict PASS contradicts the coverage line ({shown} requirements addressed)", verdict, counts, extra)
        if int(cover[0].group(2)) == 0:   # a report that covers no requirement has no coverage to state (#481 r7 #29)
            return emit("unparseable", "the coverage line says 0 / 0 requirements addressed: the report names no requirement", verdict, counts, extra)
        # ... and how many reviewers completed (r7 #14): the gate does not infer a full ensemble from silence.
        if not reviewers:
            return emit("unparseable", "a PASS report has no reviewers line ('X / Y reviewers completed')", verdict, counts, extra)
        if len(reviewers) > 1:
            return emit("unparseable", f"the report has {len(reviewers)} reviewers lines; expected exactly one", verdict, counts, extra)
        done, total = int(reviewers[0].group(1)), int(reviewers[0].group(2))
        if total == 0 or done > total:
            return emit("unparseable", f"the reviewers line says {done} / {total} reviewers completed, which is not readable as a count", verdict, counts, extra)
    reason = "PASS with no Blocking finding and no In-scope fix finding above LOW"
    if low_in_scope:
        reason += f" ({low_in_scope} LOW In-scope fix finding(s) did not hold the merge)"
    return emit("clean", reason, verdict, counts, extra)


def main(argv):
    parsed = parse_args(argv)
    if parsed is None:
        return usage("expected --html-file <path>, optionally --expect-sha and --expect-base (each 40 hex digits), each once")
    path, expect_sha, expect_base = parsed
    try:
        with open(path, encoding="utf-8") as fh:
            html = fh.read()
    except (OSError, UnicodeDecodeError) as exc:
        return emit("unparseable", f"cannot read {path}: {exc.__class__.__name__}")
    try:
        return judge(html, expect_sha, expect_base)
    except Exception as exc:  # never exit 1 (not_clean) without JSON on a crash (r5 #46)
        return emit("unparseable", f"internal error: {exc.__class__.__name__}: {exc}")


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
