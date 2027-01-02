#!/usr/bin/env python3
"""random_specs.py (#912, #913) — specs made at random from trace blocks, texts that only begin one, fences and lists.

  random_specs.py <links | settle | names> <seed> <before | after> <repository>   write the specs of this moment
  random_specs.py <links | names> <seed> check <answer>     is it what the slow reading, or the names in the blocks, say?
  random_specs.py settle <seed> check <repository>          the same for the specs that are left

links: `after` changes some lines of `before`. settle: `after` is what an archive of the change idd-7-x leaves. names: the
same with a block of that change in every capability, which lists private files (`secret…`), one of them with an odd name
that breaks the block or not. make-cases.py of spec-change-parity takes the same specs, to compare the two versions.

The check prints the seed and the requirement of the first wrong answer and ends with 1. What belongs to a trace block is
decided by `blocks` below, which looks at every line behind an opening line and uses nothing of the program.
"""
import json
import random
import re
import sys
from pathlib import Path

CAPABILITIES, NAMES = 12, [f"R{number}" for number in range(1, 9)]
OPEN, CLOSE, OWN = "<!-- @trace", "-->", "idd-7-x"
# What an odd name holds. A line feed with other text behind it is not here: it breaks no block, and that text stays in it,
# as it did before.
HARMLESS, BREAKING = ("\r", "--!>"), (" --> ", "\n# ", "\n-->", "\n```", "\n<!-- @trace\n", "\n### Requirement: R1\n")
SPECS, ARCHIVE = "openspec/specs", "openspec/changes/archive/2026-01-02-idd-7-x/specs"


# ── making ──────────────────────────────────────────────────────────────────

class Maker:
    def __init__(self, seed, *headings):
        """headings: lines that the text of a requirement can hold beside the others"""
        self.random, self.count, self.headings = random.Random(seed), 0, headings

    def number(self):
        self.count += 1
        return self.count

    def block(self, source):
        names = [f"  - file{self.number()}.py" for _ in range(self.random.randint(1, 3))]
        return [OPEN, f"source: {source}", "updated: 2026-01-01", "code:", *names, CLOSE]

    def beginning(self):
        """What shows how a block begins: cut short, or with its end behind the name of a file"""
        lines = self.block(self.random.choice(("idd-1-a", OWN)))[:-1]
        return lines[:self.random.randint(1, len(lines))] + self.random.choice(
            ([], ["..."], [f"  - file{self.number()}.py {CLOSE}"]))

    def text(self):
        return self.random.choice((
            [f"The server SHALL refuse request {self.number()}."],
            [f"- request {self.number()}", f"  - without token {self.number()}", f"  - with token {self.number()}"],
            [f"#### Request {self.number()}"], ["<!-- a note -->"],
            ["<!-- a note", f"  - of part {self.number()}", CLOSE], ["---"], [""], *([line] for line in self.headings),
        ))

    def fence(self):
        mark = self.random.choice(("```", "~~~~", "  ```"))
        inside = [self.random.choice((self.beginning, self.text, lambda: self.block(self.random.choice(("idd-1-a", OWN)))))()
                  for _ in range(self.random.randint(1, 3))]
        return [mark + self.random.choice(("", "markdown")), *sum(inside, []), mark]

    def body(self):
        """The lines of a requirement below its heading"""
        parts = [self.random.choice((self.text, self.text, self.text, self.fence, self.fence, self.beginning))()
                 for _ in range(self.random.randint(1, 6))]
        return sum(([""] + part for part in parts), [""] + [f"It SHALL do {self.number()}."])

    def with_blocks(self, body):
        """The same with the blocks of earlier changes behind it"""
        for source in self.random.sample(("idd-1-a", "idd-2-b", "idd-3-c"), self.random.choice((0, 1, 1, 2))):
            body = body + ["", ""] + self.block(source)
        return body


def spec(bodies, end="\n"):
    lines = ["## Purpose", "", "Why.", "", "## Requirements", ""]
    for name, body in bodies.items():
        lines += [f"### Requirement: {name}", *body, "", "---"]
    return end.join(lines[:-2] + [""])


def links(seed):
    """({path: spec before}, {path: spec after})"""
    make, before, after = Maker(seed), {}, {}
    for number in range(CAPABILITIES):
        old = {name: make.with_blocks(make.body()) for name in NAMES}
        new = {}
        for name, body in old.items():
            body = list(body)
            places = [i for i, line in enumerate(body) if re.search(r"\d", line) and not line.startswith(("source:", "updated:"))]
            if make.random.random() < 0.5:
                i = make.random.choice(places)
                body[i] = re.sub(r"\d+", lambda m: "9" + m.group(0), body[i])
            elif make.random.random() < 0.5:
                body += ["", ""] + make.block("idd-4-d")
            new[name] = body
        end = make.random.choice(("\n", "\n", "\r\n"))
        path = f"{SPECS}/cap-{number}/spec.md"
        before[path], after[path] = spec(old, end), spec(new, end)
    return before, after


def settle(seed):
    """({path: spec at HEAD}, {path: file that the archive leaves})"""
    make, before, after = Maker(seed, "### Part", "# Part"), {"a.py": "1\n"}, {}
    for number in range(CAPABILITIES):
        old = {name: make.with_blocks(make.body()) for name in NAMES}
        new, delta = dict(old), {}
        for name in make.random.sample(NAMES, make.random.randint(1, 4)):
            delta[name] = new[name] = make.body()
            if make.random.random() < 0.4:   # Spectra writes the files of the working tree when it holds any
                new[name] = new[name] + ["", "", *make.block(OWN)]
        lines = ["## MODIFIED Requirements", ""]
        for name, body in delta.items():
            lines += [f"### Requirement: {name}", *body, ""]
        before[f"{SPECS}/cap-{number}/spec.md"] = spec(old)
        after[f"{SPECS}/cap-{number}/spec.md"] = spec(new)
        after[f"{ARCHIVE}/cap-{number}/spec.md"] = "\n".join(lines)
    return before, after


def names(seed):
    """The same as settle. Every capability has one requirement that the change modifies or only renames, with a block."""
    make, before, after = Maker(seed, "### Part", "# Part"), {"a.py": "1\n"}, {}
    for number in range(CAPABILITIES):
        old = {name: make.with_blocks(make.body()) for name in NAMES}
        odd = [make.random.choice(make.random.choice((HARMLESS, BREAKING))), "", ""]
        make.random.shuffle(odd)
        private = [f"  - secret{make.number()}{part}x.md" for part in odd]
        own = ["", "", OPEN, f"source: {OWN}", "updated: 2026-01-01", "code:", "  - a.py", *private, CLOSE]
        name = make.random.choice(NAMES)
        if make.random.random() < 0.5:
            body = make.body()
            new = {**old, name: body + own}
            delta = ["## MODIFIED Requirements", "", f"### Requirement: {name}", *body, ""]
        else:
            new = {"New" if key == name else key: body + own if key == name else body for key, body in old.items()}
            delta = ["## RENAMED Requirements", "", f"- FROM: ### Requirement: {name}", "  TO: ### Requirement: New", ""]
        before[f"{SPECS}/cap-{number}/spec.md"], after[f"{SPECS}/cap-{number}/spec.md"] = spec(old), spec(new)
        after[f"{ARCHIVE}/cap-{number}/spec.md"] = "\n".join(delta)
    return before, after


# ── reading ─────────────────────────────────────────────────────────────────

def blocks(lines):
    """[(first line, last line)] of the trace blocks, found in the slowest way"""
    found = []
    for first, line in enumerate(lines):
        if line != OPEN:
            continue
        for last in range(first + 1, len(lines)):
            line = lines[last]
            if line == CLOSE:
                found.append((first, last))
            if CLOSE in line or line == OPEN or line.startswith("#") or line.strip()[:3] in ("```", "~~~"):
                break
    return found


def outside(lines):
    """What the lines say beside trace blocks, blank lines and separators"""
    inside = {i for first, last in blocks(lines) for i in range(first, last + 1)}
    return [line for i, line in enumerate(lines) if i not in inside and line.strip() and line != "---"]


def requirements(text):
    """{name: its lines}. No fence here holds a heading, and every fence closes with the mark that opened it."""
    found = {}
    for line in text.replace("\r\n", "\n").split("\n"):
        if line.startswith("### Requirement: "):
            found[line[17:]] = mine = []
        elif found:
            mine.append(line)
    return found


def sources(lines):
    """[(change, first line)] of the trace blocks outside code fences"""
    return [(lines[first + 1][8:], first) for first, _ in blocks(lines)
            if sum(line.strip()[:3] in ("```", "~~~") for line in lines[:first]) % 2 == 0]


def check_links(seed, answer):
    before, after = links(seed)
    said = {(x["capability"], x["requirement"]) for x in json.loads(answer)["missing"]}
    for path in before:
        old, new = requirements(before[path]), requirements(after[path])
        for name in new:
            place = (path.split("/")[2], name)
            if (outside(old[name]) != outside(new[name])) != (place in said):
                return f"{place} is {'' if place in said else 'not '}named", old[name] + ["=== and after ==="] + new[name]
    return None


def check_settle(seed, root):
    before, after = settle(seed)
    for path in (p for p in after if p.startswith(SPECS)):
        old, new = requirements(before[path]), requirements(after[path])
        now = requirements((Path(root) / path).read_bytes().decode("utf-8"))
        for name, lines in now.items():
            changed = f"### Requirement: {name}\n" in after[path.replace(SPECS, ARCHIVE)]
            own = [first for source, first in sources(lines) if source == OWN]
            copied = [first for source, first in sources(new[name]) if source == OWN]
            earlier = {source for source, _ in sources(old[name])} - {OWN}
            wrong = (
                "a line outside trace blocks changed" if outside(lines) != outside(new[name]) else
                "blocks of earlier changes are missing" if not earlier <= {source for source, _ in sources(lines)} else
                "not one block of the change" if changed and len(own) != (len(copied) or 1) else
                "the block is not behind the text" if changed and not copied and outside(lines[own[0]:]) else
                "a block of the change names another file" if any(
                    OWN in lines[first + 1] and {x for x in lines[first:last] if x.startswith("  - ")} != {"  - a.py"}
                    for first, last in blocks(lines)) else None)
            if wrong:
                return f"{path}, {name}: {wrong}", new[name] + ["=== and after archive-settle ==="] + lines
    return None


def check_names(seed, answer):
    """Is every capability named whose specs hold a name that breaks the block, and no other one?"""
    said = {line.split(":")[0] for line in json.loads(answer).get("mismatch", [])}
    _, after = names(seed)
    for path in (p for p in after if p.startswith(SPECS)):
        capability = path.split("/")[2]
        listed = after[path].split("  - a.py\n")[1].split(f"\n{CLOSE}\n")[0]
        if any(part in listed for part in BREAKING) != (capability in said):
            return f"{capability} is {'' if capability in said else 'not '}named", [repr(listed)]
    return None


def main(kind, seed, moment, place):
    make, check = {"links": (links, check_links), "settle": (settle, check_settle), "names": (names, check_names)}[kind]
    if moment != "check":
        for path, text in make(int(seed))[moment == "after"].items():
            path = Path(place) / path
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(text.encode("utf-8"))
        return 0
    wrong = check(int(seed), place)
    if wrong:
        print(f"seed {seed}: {wrong[0]}", *wrong[1], sep="\n")
    return 1 if wrong else 0


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:]))
