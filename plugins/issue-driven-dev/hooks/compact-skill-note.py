#!/usr/bin/env python3
"""compact-skill-note.py — after a context compaction, name the IDD skills whose later steps are gone (#905).

Claude Code puts back only the beginning of each skill when it compacts the context, out of one budget for all of them
that starts with the skill used last. So /idd-all, which is started first and then starts the others, may be gone
altogether, and with it the paragraph at its top that says how to read a step back. This hook says it instead.

Wired in hooks.json on SessionStart with the matcher `compact`. It reads in the transcript of the session which skills of
this plugin were started, by the Skill tool or typed by the user, and prints one line: their names, the last used one
first, and the command of scripts/skill-section.py. From the transcript nothing is printed but names that are folders of
this plugin. When no skill was used, or the input or the transcript cannot be read, it prints nothing; it always exits 0.

The line counts toward the five lines of all SessionStart hooks (session-start-commit-rule.sh).
"""
import json
import os
import re
import shlex
import stat
import sys

PLUGIN = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# Of a transcript longer than both together, only the beginning (where /idd-all was started) and the end are read.
HEAD, TAIL = 8 * 1024 * 1024, 24 * 1024 * 1024
# What Claude Code writes for a typed command begins with these tags, in either order.
TYPED = re.compile(r"\s*(?:<command-message>[^<]*</command-message>\s*)?<command-name>/?([a-z0-9:-]+)</command-name>")


def lines(path):
    # Python on Windows has neither flag
    fd = os.open(path, os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0))
    with os.fdopen(fd, "rb") as f:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode):
            return []
        if info.st_size <= HEAD + TAIL:
            return f.read(HEAD + TAIL).split(b"\n")
        first = f.read(HEAD).split(b"\n")
        f.seek(info.st_size - TAIL)
        return first + f.read(TAIL).split(b"\n")


def started(d):
    """The skills that one line of the transcript says were started. A line of a subagent is not of this context."""
    message = d.get("message")
    content = message.get("content") if isinstance(message, dict) else None
    if d.get("isSidechain"):
        return
    parts = [{"type": "text", "text": content}] if isinstance(content, str) else content
    for part in parts if isinstance(parts, list) else []:
        if not isinstance(part, dict):
            continue
        if d.get("type") == "assistant" and part.get("type") == "tool_use" and part.get("name") == "Skill":
            if isinstance(part.get("input"), dict):
                yield part["input"].get("skill")
        elif d.get("type") == "user" and part.get("type") == "text":
            typed = TYPED.match(str(part.get("text")))
            if typed:
                yield typed.group(1)


def used(path):
    """The skills of this plugin that the transcript names as started, the last used one first."""
    skills = os.path.join(PLUGIN, "skills")
    known = {n: n for n in os.listdir(skills) if os.path.isfile(os.path.join(skills, n, "SKILL.md"))}
    known.update({"issue-driven-dev:" + n: n for n in list(known)})
    found = []
    for line in lines(path):
        if b'"Skill"' not in line and b"<command-name>" not in line:
            continue
        try:
            d = json.loads(line)
        except (ValueError, RecursionError):                  # RecursionError: nested very deep
            continue
        for name in started(d) if isinstance(d, dict) else []:
            skill = known.get(name) if isinstance(name, str) else None
            if skill:
                found = [skill] + [f for f in found if f != skill]
    return found


def main():
    d = json.loads(sys.stdin.buffer.read())
    path = d.get("transcript_path") if d.get("source") == "compact" else None
    skills = used(path) if isinstance(path, str) else []
    if skills:
        command = "python3 -I %s %s" % (shlex.quote(os.path.join(PLUGIN, "scripts", "skill-section.py")), skills[0])
        note = ("IDD（#905）：context 剛壓縮過，只留下每份 skill 的開頭，較早用的可能整份不見。這個 session 用過的 IDD skill："
                "%s。不要憑摘要的記憶做：做每一步之前，先讀那一節。`%s` 印目錄，後面加上標題的開頭（用引號包起來）就印那一節；"
                "別的 skill 換掉最後的名稱。\n" % ("、".join(skills), command))
        os.write(1, note.encode("utf-8"))                      # no buffer that would fail again when Python ends


if __name__ == "__main__":
    try:
        main()
    except Exception:  # noqa: BLE001 — a note must never stop a session
        pass
    sys.exit(0)
