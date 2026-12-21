#!/usr/bin/env python3
"""permission-mode-note.py — say so when /idd-all starts in a session that is not in `auto` mode (#341).

An unattended /idd-all run (the PR path, rest mode, /loop) has nobody to answer a permission prompt.
`allowed-tools` cannot approve the multi-line Bash blocks of the skills (measured in
references/actionability-gate.md, "What `allowed-tools` can approve"), so outside `auto` mode such a run
stops at the first of them: a prompt nobody answers, or in `dontAsk` mode a denied call. A skill cannot read
the session's permission mode; a hook can (`permission_mode`, a common input field), so the check is here.

Wired twice in hooks.json: UserPromptSubmit (the user typed /idd-all) and PreToolUse on Skill (Claude or
another skill invoked it). It prints one line of context and nothing else. It never blocks and never fails:
any input it cannot read, an unknown event, or a missing mode is silence and exit 0.

Modes that need no line, a closed list: `auto` (a classifier judges what no rule covers) and
`bypassPermissions` (nothing is asked). Every other value that reads as a mode name (a letter, then letters,
digits, `_` or `-`, 40 characters at most), a new one included, gets the line; anything else is silence.
"""
import json
import re
import sys

QUIET = {"auto", "bypassPermissions"}
SKILLS = {"idd-all", "issue-driven-dev:idd-all"}
TYPED = re.compile(r"\s*/(?:issue-driven-dev:)?idd-all(?:\s|$)")


def starts_idd_all(d):
    event = d.get("hook_event_name")
    if event == "UserPromptSubmit":
        prompt = d.get("prompt")
        return isinstance(prompt, str) and TYPED.match(prompt) is not None
    if event == "PreToolUse" and d.get("tool_name") == "Skill":
        tool_input = d.get("tool_input")
        return isinstance(tool_input, dict) and tool_input.get("skill") in SKILLS
    return False


def note(mode):
    what = "呼叫會被拒絕" if mode == "dontAsk" else "會停在權限詢問"
    return (
        f"IDD permission-mode note (#341): 這個 session 的權限模式是 `{mode}`。/idd-all 無人值守時"
        f"（PR path、rest、/loop），skill 裡多行的 Bash 區塊在 `auto` 以外的模式{what}，run 到不了開 PR。"
        "要無人值守：用 `claude --permission-mode auto` 啟動，或在 settings 設 "
        '`permissions.defaultMode` 為 `"auto"`。有人在場回答權限詢問時照常跑。'
        "在第一個工具呼叫之前把這一行原樣告訴使用者；run 是 unattended 時也寫進 Phase 6 報告。"
    )


def main():
    try:
        d = json.load(sys.stdin)
    except (ValueError, OSError, UnicodeDecodeError):
        return
    if not isinstance(d, dict) or not starts_idd_all(d):
        return
    mode = d.get("permission_mode")
    if not isinstance(mode, str) or not mode or mode in QUIET:
        return
    if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_-]{0,39}", mode):  # the value is echoed into context: a mode name only
        return
    json.dump({"hookSpecificOutput": {"hookEventName": d["hook_event_name"], "additionalContext": note(mode)}},
              sys.stdout, ensure_ascii=False)
    sys.stdout.write("\n")


if __name__ == "__main__":
    try:
        main()
    except Exception:  # noqa: BLE001 — a note must never stop a prompt or a tool call
        pass
    sys.exit(0)
