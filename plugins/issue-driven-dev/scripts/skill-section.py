#!/usr/bin/env python3
"""skill-section.py — print one section of a skill, so that it can be read again after a context compaction (#905).

Claude Code puts back only the beginning of each skill when it compacts the context, and the skills used first may be
gone altogether. The later steps of a long skill are then missing, and loading the skill again would bring all of it.

usage:
  skill-section.py SKILL                          the path of the file and its headings: line, characters, heading
  skill-section.py SKILL "HEADING" [--from LINE]  the section of the heading that begins with HEADING

The file is skills/SKILL/SKILL.md of the plugin this script is in, whatever the working directory is.

A section runs from its heading to the next heading of the same or a higher level. A line of the frontmatter or of a
code block is not a heading. Only headings that begin with # are known, and code blocks whose fence is the first text on
its line or in a quotation: a skill must not use another form that changes its headings (suite skill-section). HEADING is
compared without its #s. It has to end where a word or a number ends: `Step 0.5` does not mean `Step 0.5.1`. A heading
that is HEADING and nothing more comes before one that only begins with it, and with #s a heading of that level before
the others.

`${CLAUDE_PLUGIN_ROOT}` is printed as the folder of the plugin, as Claude Code does when it loads a skill: a command in
the section runs as it stands.

A section longer than PAGE bytes is printed in pages. A page ends at the end of a line and not inside a code block,
unless the block does not fit on a page beside the room kept for the first and the last line of a page; then the next
page says so at its top. The last line of a page names the command for the next one. Without that line the section ends
there. --from LINE begins at that line of the file, and the first line of a page says so when it is not the line of the
heading. When several headings begin with HEADING, it picks the section that has the line, and the innermost one of
sections inside each other.

Exit: 0 printed · 1 no such skill, or not exactly one such heading (stderr lists what there is) · 2 usage.
"""
import os
import re
import shlex
import sys

# The Bash tool of Claude Code puts a longer output into a file and shows only its first lines. Seen on 2027-01-02: 29,200
# bytes were shown, and 40,600 bytes were not although they were 13,600 characters. So a page is measured in bytes.
PAGE = 28000
NOTE = "── skill-section: "
SKILL_RE = re.compile(r"[a-z0-9-]+")
HEADING_RE = re.compile(r" {0,3}(#{1,6})[ \t]+(\S.*)$")
QUOTE_RE = re.compile(r"(?: {0,3}> ?)*")
FENCE_RE = re.compile(r"\s*(`{3,}|~{3,})(.*)$")
WORD_GOES_ON = re.compile(r"[A-Za-z0-9_]|\.[A-Za-z0-9]")


class Refused(Exception):
    """(exit code, message for stderr)"""


def scan(lines):
    """(headings, block). A heading is (index, level, title). block[i] is the index of the line that opens the code block
    which line i continues or ends, and None for every other line."""
    headings, block, opened, run, depth = [], [], None, "", 0
    body = 0
    if lines[0] == "---" and "---" in lines[1:]:
        body = lines.index("---", 1) + 1
    for i, line in enumerate(lines):
        if i < body:
            block.append(None)
            continue
        prefix = QUOTE_RE.match(line).group()
        quoted, rest = prefix.count(">"), line[len(prefix):]
        fence = FENCE_RE.match(rest)
        if opened is not None and quoted < depth:      # the quotation ends, and a code block in it with it
            opened = None
        if opened is not None:
            block.append(opened)
            if fence and quoted == depth and fence.group(1).startswith(run) and not fence.group(2).strip():
                opened = None
            continue
        block.append(None)
        if fence and not (fence.group(1)[0] == "`" and "`" in fence.group(2)):
            opened, run, depth = i, fence.group(1), quoted
            continue
        heading = HEADING_RE.match(line)
        if heading:
            headings.append((i, len(heading.group(1)), heading.group(2).strip()))
    return headings, block


def size(lines):
    return sum(len(line.encode("utf-8")) + 1 for line in lines)


class Skill:
    def __init__(self, plugin, name):
        self.name = name
        folder = os.path.join(plugin, "skills")
        self.path = os.path.join(folder, name, "SKILL.md")
        if not os.path.isfile(self.path):
            there = [d for d in sorted(os.listdir(folder)) if os.path.isfile(os.path.join(folder, d, "SKILL.md"))]
            raise Refused(1, "the plugin has no skill %s. It has: %s" % (name, ", ".join(there)))
        with open(self.path, encoding="utf-8") as f:
            text = f.read().replace("${CLAUDE_PLUGIN_ROOT}", plugin)
        self.lines = text[:-1].split("\n") if text.endswith("\n") else text.split("\n")
        self.headings, self.block = scan(self.lines)

    def end(self, heading):
        """The index after the last line of the section."""
        at, level, _ = heading
        return next((i for i, lv, _ in self.headings if i > at and lv <= level), len(self.lines))

    def listing(self, headings):
        rows = []
        for heading in headings:
            at, level, title = heading
            characters = sum(len(line) + 1 for line in self.lines[at:self.end(heading)])
            rows.append("%6d %8s  %s %s\n" % (at + 1, format(characters, ","), "#" * level, title))
        return "".join(rows)

    def find(self, wanted, line):
        """The one heading that begins with the wanted text."""
        level = len(re.match(r"\s*(#*)", wanted).group(1))
        text = re.sub(r"^\s*#+\s+", "", wanted).strip()
        if not text:
            raise Refused(2, "the heading is empty")
        found = [h for h in self.headings if h[2] == text] or [
            h for h in self.headings if h[2].startswith(text) and not WORD_GOES_ON.match(h[2], len(text))]
        found = [h for h in found if h[1] == level] or found
        if not found:
            raise Refused(1, "no heading of %s begins with: %s\nIts headings (line, characters, heading):\n%s"
                          % (self.name, text, self.listing(self.headings)))
        if line is not None:
            inside = [h for h in found if h[0] <= line < self.end(h)]
            if not inside:
                raise Refused(1, "line %d is not in the section. Line, characters, heading:\n%s"
                              % (line + 1, self.listing(found)))
            found = inside[-1:]                                # sections with a line in common lie inside each other
        if len(found) > 1:
            raise Refused(1, "%d headings begin with: %s\nGive more of the heading, or --from with its line (line, "
                             "characters, heading):\n%s" % (len(found), text, self.listing(found)))
        return found[0]

    def page(self, heading, start, script):
        """The section from the line `start` on: all that is left of it, or one page."""
        stop = self.end(heading)
        head = ""
        if start > heading[0]:
            head = "%sthis page begins at line %d, inside the section that starts at line %d" % (NOTE, start + 1, heading[0] + 1)
            if self.block[start] is not None:
                head += " and the code block that starts at line %d" % (self.block[start] + 1)
            head += "\n"

        def tail(end):
            title = "#" * heading[1] + " " + heading[2]        # a heading inside the section can have the same text
            command = ["python3", "-I", script, self.name, title, "--from", str(end + 1)]
            return "%slines %d to %d of %d to %d; the section goes on. Next page: %s\n" % (
                NOTE, start + 1, end, heading[0] + 1, stop, " ".join(shlex.quote(c) for c in command))

        room = PAGE - len(head.encode("utf-8"))
        end = stop
        if size(self.lines[start:stop]) > room:
            room -= len(tail(stop).encode("utf-8"))            # no page has a longer last line than this
            end = start + 1                                    # one line at least, also a very long one
            used = size(self.lines[start:end])
            while end < stop and used + size(self.lines[end:end + 1]) <= room:
                used += size(self.lines[end:end + 1])
                end += 1
            opener = self.block[end] if end < stop else None
            if opener is not None and opener > start:          # a block that has room on a page is left to the next one
                block = [line for i, line in enumerate(self.lines) if i == opener or self.block[i] == opener]
                end = opener if size(block) <= room else end
        return head + "".join(line + "\n" for line in self.lines[start:end]) + (tail(end) if end < stop else "")


def answer(args):
    """(exit code, stdout, stderr) for the arguments."""
    script = os.path.abspath(__file__)
    usage = "usage: skill-section.py SKILL [\"HEADING\" [--from LINE]]"
    try:
        line = None
        if len(args) == 4 and args[2] == "--from" and re.fullmatch(r"[1-9][0-9]{0,8}", args[3]):
            line = int(args[3]) - 1
        elif len(args) not in (1, 2) or "--from" in args:
            raise Refused(2, usage)
        if not SKILL_RE.fullmatch(args[0]):
            raise Refused(2, "not the name of a skill\n" + usage)
        skill = Skill(os.path.dirname(os.path.dirname(script)), args[0])
        if len(args) == 1:
            return 0, "%s\nline, characters of the section, heading:\n%s" % (skill.path, skill.listing(skill.headings)), ""
        heading = skill.find(args[1], line)
        return 0, skill.page(heading, heading[0] if line is None else line, script), ""
    except Refused as r:
        return r.args[0], "", "skill-section: %s\n" % r.args[1].rstrip("\n")


if __name__ == "__main__":
    code, out, err = answer(sys.argv[1:])
    sys.stdout.buffer.write(out.encode("utf-8", "replace"))
    sys.stdout.buffer.flush()
    sys.stderr.buffer.write(err.encode("utf-8", "replace"))
    sys.exit(code)
