#!/usr/bin/env python3
"""cases.py — drive lib/intent.py's check_intent for test.sh (#605).

Usage: cases.py <scripts-dir> <case>
Prints `OK <n>` when check_intent returns, or `STOP <message>` when it raises
Stop. Everything check_intent reads from GitHub or from a shell is replaced:
every author can write, no clarity row is open, the Diagnosis has a tier. What
is left is the part under test — which comments answer a skipped-confirmation
record, and what the stop says.
"""
import os
import sys

scripts, case = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(scripts, "lib"))
import intent  # noqa: E402

intent.can_write = lambda repo, login: True
intent.open_clarity_row = lambda issue: None
intent.latest_diagnosis = lambda comments, repo=None: "## Diagnosis\n\n### Complexity\nSimple\n"
intent.run_cmd = lambda *a, **k: (0, "Simple\n", "")

LIT = "unattended-auto-Step-4-choice-default"


def comment(cid, when, body, html, kind="User"):
    return {"id": cid, "node_id": f"IC_{cid}", "html_url": "u", "login": "me", "type": kind, "assoc": "OWNER",
            "created_at": when, "updated_at": when, "body": body, "body_html": html}


DIAG = comment(80, "2026-11-22T01:00:00Z", "## Diagnosis\n\n### Complexity\nSimple\n",
               "<h2>Diagnosis</h2><h3>Complexity</h3><p>Simple</p>")
RECORD = comment(81, "2026-11-22T02:00:00Z", f"### Choice\n\n- **Reason**: {LIT}\n",
                 f"<h3>Choice</h3><ul><li><strong>Reason</strong>: {LIT}</li></ul>")


def decision(cid, when, quote, kind="User", head="## Decision"):
    body = f"{head}\n\n{quote}\n\n### 決定\n維持，只寫明邊界。\n"
    return comment(cid, when, body, "<h2>Decision</h2><blockquote><p>x</p></blockquote><h3>決定</h3><p>y</p>", kind)


PROPER = "> **Original** (2026-11-22)：\n> 「維持，只寫明邊界」"
BARE = "> 維持，只寫明邊界"
LATER, LATER2, EARLIER = "2026-11-22T03:00:00Z", "2026-11-22T04:00:00Z", "2026-11-22T01:30:00Z"

CASES = {
    "no-decision": [DIAG, RECORD],
    "proper-decision": [DIAG, RECORD, decision(90, LATER, PROPER)],
    "heading-only": [DIAG, RECORD, decision(91, LATER, BARE)],
    "heading-only-emoji": [DIAG, RECORD, decision(92, LATER, BARE, head="## \U0001F3AF Decision")],
    "heading-only-before-record": [DIAG, decision(93, EARLIER, BARE), RECORD],
    "heading-only-bot": [DIAG, RECORD, decision(94, LATER, BARE, kind="Bot")],
    "two-heading-only": [DIAG, RECORD, decision(95, LATER, BARE), decision(96, LATER2, BARE)],
    "heading-only-then-proper": [DIAG, RECORD, decision(97, LATER, BARE), decision(98, LATER2, PROPER)],
    "quote-without-heading": [DIAG, RECORD, comment(99, LATER, "notes\n\n" + BARE + "\n", "<p>notes</p>")],
}

if case == "predicates":
    d_ok, d_bare = decision(1, LATER, PROPER), decision(2, LATER, BARE)
    print("proper", bool(intent.is_decision(d_ok)), bool(intent.is_heading_only_decision(d_ok)))
    print("bare", bool(intent.is_decision(d_bare)), bool(intent.is_heading_only_decision(d_bare)))
    print("record", bool(intent.is_decision(RECORD)), bool(intent.is_heading_only_decision(RECORD)))
    sys.exit(0)

try:
    n = intent.check_intent("o/r", 7, {}, CASES[case], {"body": "", "body_html": ""})
    print(f"OK {n}")
except intent.Stop as stop:
    print(f"STOP {stop}")
