#!/usr/bin/env python3
"""run-question-guard.py — no question window while a /idd-all run is going on (#918).

AskUserQuestion and EnterPlanMode hold the run until somebody clicks. In a run the question is printed and recorded
instead (scripts/run-questions.py), and the run goes on. This PreToolUse hook denies the two tools while the question
list of this very session says that a run is going on: it can be read, it has not ended, and it was written to in the
last 24 hours. The session is the one the input names; when that one never had a list, the one the environment names
(CLAUDE_CODE_SESSION_ID, which run-questions.py goes by; in a cloud container the two have been seen to differ). Both are
names of this session, never of another. Anything else (no list, another session, a list that cannot be read, input it does not know) is silence
and exit 0: outside a run the hook never comes between a person and a question.
"""
import json
import os
import sys

PLUGIN = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOLS = {"AskUserQuestion", "EnterPlanMode"}
REASON = (
    "A /idd-all run is going on in this session, and a question window would hold it (#918). Print the question instead: "
    "`python3 \"%s\" ask --site <site> --issue <N>`, copy what it prints into the "
    "reply, and go on (references/run-questions.md). A plan is printed the same way, with --site plan-approval. Only when "
    "you know that the run is over or was broken off, because a person called this skill and no step of the run did, "
    "run `run-questions.py end` and call the tool again. That the UNATTENDED MODE line is missing does not show it: a call "
    "inside the run can have lost that line."
)


def main():
    d = json.load(sys.stdin)
    if not isinstance(d, dict) or d.get("hook_event_name") != "PreToolUse" or d.get("tool_name") not in TOOLS:
        return
    sys.dont_write_bytecode = True
    sys.path.insert(0, os.path.join(PLUGIN, "scripts", "lib"))
    import runquestions as rq
    data = rq.last(d.get("session_id"))
    if data is None and os.environ.get("CLAUDE_CODE_SESSION_ID"):
        data = rq.last(os.environ["CLAUDE_CODE_SESSION_ID"])
    if rq.active(data):
        json.dump({"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "deny",
                                          "permissionDecisionReason": REASON % os.path.join(PLUGIN, "scripts", "run-questions.py")}}, sys.stdout)
        sys.stdout.write("\n")


if __name__ == "__main__":
    try:
        main()
    except Exception:  # noqa: BLE001 — a list that cannot be read holds nobody's question
        pass
    sys.exit(0)
