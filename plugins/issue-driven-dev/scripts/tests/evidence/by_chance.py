"""Bodies put together by chance, the seed fixed: after `rows add` and `rows set` what stood in the body still stands
there, in the same order, and the gate reads every row that was added. Called by test.sh with the program and a folder."""
import importlib.util
import json
import os
import random
import sys

spec = importlib.util.spec_from_file_location("evidence", sys.argv[1])   # in one process: many bodies, few seconds
ev = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ev)
given = os.path.join(sys.argv[2], "chance.json")
rng = random.Random(625)
HEAD = ev.em.HEADING + "\n\n" + ev.em.HEADER
PIECES = ["## Actual", "", "text | with a bar", "| a | b |", "|---|---|", "- item", "```\n" + HEAD + "\n| 1 | x | y | open |\n```",
          "> quote", "### Impact", "café 字", "    code", "<!-- idd:edit -->", "*****", "`| x`", "\\| y"]
TEXT = ["a|b", "c\\|d", "two\\\\|e", "x\ny", "字 `code|`", "plain", "| edge |", "back\\", "  space  "]
bad = 0
for turn in range(300):
    held = rng.choice([0, 1, 2])
    body = "\n".join(rng.choice(PIECES) for _ in range(rng.randint(0, 9)))
    if held:
        body += "\n\n" + HEAD + "".join(f"\n| {i} | old {i} | w | open |" for i in range(1, held + 1))
    body += rng.choice(["", "\n", "\n\n---\n\n## Current Status\n\n**Phase**: open\n"])
    body = body.replace("\n", "\r\n") if rng.random() < .3 else body
    claims = [{"claim": f"{rng.choice(TEXT)} n{i}", "why": rng.choice(TEXT)} for i in range(rng.randint(1, 3))]
    with open(given, "w") as fh:
        json.dump(claims, fh)
    wrong = []
    try:
        out = ev.add(body, ev.read_claims(given))
        now = iter(out.split("\n"))
        if not all(any(line.rstrip("\r") == other.rstrip("\r") for other in now) for line in body.split("\n") if line.strip()):
            wrong.append("a line of the body is gone or changed")
        if len(ev.em.open_rows(out)) != held + len(claims):
            wrong.append(f"{len(ev.em.open_rows(out))} open rows, not {held + len(claims)}")
        done = ev.settle(out, held + 1, "withdrawn", None)
        if sum(a != b for a, b in zip(out.split("\n"), done.split("\n"))) != 1 or out.count("\n") != done.count("\n"):
            wrong.append("more than one line changed when a row was settled")
        if len(ev.em.open_rows(done)) != held + len(claims) - 1:
            wrong.append("the settled row is still open")
    except Exception as exc:   # noqa: BLE001 — any refusal here is a failure of the test
        wrong.append(repr(exc))
    if wrong:
        bad += 1
        print(f"turn {turn}: {'; '.join(wrong)}\n  {body!r}")
sys.exit(bad > 0)
