#!/usr/bin/env python3
"""route-candidates.py — the agents `idd-route recommend` is asked about, read from the recorded rounds (#950).

    route-candidates.py <stats file> [<stats file> ...]

Prints one line for `--candidates`: the names, comma separated. No model name is written here or in a skill, so a new
model becomes a candidate with its first record.

  candidates   every agent of the given JSONL files. idd-route puts the minor versions of one major version in one
               family (`claude-opus-4.7` and `claude-opus-4.8` are both `claude-opus-4.x`) and scores each candidate
               with the records of its family. So one name a family is given, the one recorded last: two would score
               the same records twice and halve the confidence. Of two records with the same time the later line counts.
  order        codex agents, then Claude agents, then others; in each group the one recorded last comes first.
               idd-route's static rubric takes the first codex or the first Claude candidate, and a tie goes to codex.
  no record    `codex-xhigh` or `claude` is added when no codex or no Claude agent is recorded, so that the static
               rubric can choose between the two sides. Neither names a model generation.
  not listed   `codex-gpt-5.5-xhigh`, the name `codex-xhigh` had before #251: its records are history.

A file that does not exist holds no record. A line that is no record with a usable agent name is left out.

Exit  0 the line was printed · 1 a file exists and cannot be read (one line on stderr) · 64 usage.
"""
import json
import re
import sys

FORMER_NAMES = ("codex-gpt-5.5-xhigh",)
AGENT_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]*")


def family(agent):
    """RecommendationEngine.familyOf of idd-route-swift."""
    return re.sub(r"([0-9]+)\.[0-9]+", r"\1.x", agent)


def side(agent):
    """The side StaticHeuristic.pick of idd-route-swift counts the agent on."""
    if "codex" in agent or "gpt" in agent:
        return 0
    return 1 if "claude" in agent else 2


def records(path):
    """(time, agent) of each record of the file."""
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            lines = fh.read().split("\n")
    except FileNotFoundError:
        return
    for line in lines:
        try:
            row = json.loads(line)
        except (ValueError, RecursionError):
            continue
        agent = row.get("agent") if isinstance(row, dict) else None
        if isinstance(agent, str) and AGENT_RE.fullmatch(agent) and agent not in FORMER_NAMES:
            yield str(row.get("ts") or ""), agent


def candidates(paths):
    last = {}
    for path in paths:
        for seen in records(path):
            key = family(seen[1])
            if key not in last or seen[0] >= last[key][0]:
                last[key] = seen
    names = [agent for _, agent in sorted(last.values(), reverse=True)]
    for number, default in enumerate(("codex-xhigh", "claude")):
        if not any(side(name) == number for name in names):
            names.append(default)
    return sorted(names, key=side)


def main(argv):
    if not argv or any(arg.startswith("-") or not arg for arg in argv):
        print("usage: route-candidates.py <stats file> [<stats file> ...]", file=sys.stderr)
        return 64
    try:
        print(",".join(candidates(argv)))
    except OSError as exc:
        print(f"route-candidates: {exc.filename} could not be read ({exc.__class__.__name__})", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
