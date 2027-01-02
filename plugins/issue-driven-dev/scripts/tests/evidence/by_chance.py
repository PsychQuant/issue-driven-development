"""Texts put together by chance, the seed fixed. Called by test.sh with the program and a folder.
  rows      after `rows add` and `rows set` what stood in the body still stands there, in the same order, and the gate reads
            every row that was added
  a body    an open row below the title is never passed over, whatever a hand did to the lines around it
  pointers  each one is given back, and one that is not written in its form never counts as one to open
  keys      a key that is the field but for two letters is taken for the field"""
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


def report(turn, wrong, text):
    global bad
    if wrong:
        bad += 1
        print(f"turn {turn}: {wrong}\n  {text!r}")


ROWS = ["| {} | settled | w | withdrawn 2026-11-27 |", "| {} | sure | w | sourced 2026-11-27: `[document: smith, p. 3]` |", "| {} | OPEN | w | open |"]
NOISE = ["", "", "text", "#### A", "\n### Next", "###### B | c", "| a | b |", "|---|---|", "| # | Claim | Why no source yet | Status |", "> quote", "```", "<!-- x -->"]
TITLES = ["### Unsourced claims"] * 6 + ["## Unsourced claims", "### **Unsourced claims**", "### 2. Unsourced Claims", "Unsourced claims", "> ### Unsourced claims", "###  unsourced  claims:"]
for turn in range(1500):
    block = [rng.choice(TITLES), ""] + ev.em.HEADER.split("\n") + [row.format(k) for k, row in enumerate([rng.choice(ROWS) for _ in range(3)] + [ROWS[2]], 1)]
    fence = False
    for _ in range(rng.randint(0, 3)):
        k, how = rng.randrange(1, len(block)), rng.choice(["noise", "noise", "swap", "double", "indent"])
        if how == "noise":
            line = rng.choice([x for x in NOISE if not (fence and x == "```")])   # two fences would hide what is between them
            fence = fence or line == "```"
            block.insert(k, line)
        elif how == "swap":
            j = rng.randrange(1, len(block))
            block[k], block[j] = block[j], block[k]
        elif how == "double" and block[k] != "```":
            block.insert(k, block[k])
        elif how == "indent":
            block[k] = rng.choice([" ", "  ", "> ", "- "]) + block[k]
    text = "## Actual\n\ntext\n\n" + "\n".join(block) + "\n\n## Current Status\n"
    report(turn, "" if ev.em.open_rows(text) else "an open row was passed over", text)

GOOD = ["[command: make test]", "[document: smith2020, p. 3]", "[document: a/b c.pdf, § 3.2]", "[web: https://example.org/a_(b), read 2026-11-26, copy: a.html]",
        "[said: 「yes [sic]」, 2026-11-26]"]
SPOIL = [lambda p: p.replace("[", "[ ", 1), lambda p: p[:2].upper() + p[2:], lambda p: p.replace(": ", ":", 1), lambda p: p[:-1], lambda p: p + "]",
         lambda p: p.replace(": ", ":  ", 1) if "command" not in p else p[:-1], lambda p: p.replace("[", "[[", 1).replace("[[", "[", 1)[:-1] + "[]"]
for turn in range(1500):
    text, want = "", []
    for _ in range(rng.randint(1, 4)):
        good = rng.choice(GOOD)
        spoilt = rng.random() < .5
        text += rng.choice(["a ", "`", "(", "- ", "| "]) + (rng.choice(SPOIL)(good) if spoilt else good) + rng.choice([" b", "`", ")", ".", " |"])
        want.append("broken" if spoilt else "open it")
    got = [p["result"] for p in ev.em.pointers(text + "\n\n```\nout\n```\n", sys.argv[2])]
    report(turn, "" if got == want else f"{got}, not {want}", text)

for turn in range(2000):
    key = list(ev.em.KEY)
    for _ in range(rng.randint(1, 2)):
        k = rng.randrange(len(key))
        key[k:k + 1] = rng.choice([[], [key[k]] * 2, [rng.choice("abcdefghijklmnopqrstuvwxyz-_ ")], [key[k].upper()]])
    report(turn, "" if ev.em.meant("".join(key)) else "the key is taken for another field", "".join(key))
sys.exit(bad > 0)
