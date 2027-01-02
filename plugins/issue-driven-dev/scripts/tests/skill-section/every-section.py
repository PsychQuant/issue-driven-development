"""every-section.py PLUGIN — can every section of every skill be read with skill-section.py? (#905)

One line per skill: `<skill>: <sections> sections, <pages> pages, <n> wrong`, before the last comma the lines of the wrong
ones. Which headings a file has is read by a CommonMark parser (markdown-it-py), not by the script: a heading that only
one of the two finds is wrong. Each section is read with the line of its heading, and its pages with the command that the
page before names; when no other heading has the same text, the heading alone has to give the same. A section is wrong
when one page is longer than PAGE bytes, or when the pages put together are not the lines of the file from the heading to
the next one of the same or a higher level. The script is loaded once instead of being started about a thousand times.
"""
import glob
import importlib.util
import os
import shlex
import sys

from markdown_it import MarkdownIt

sys.dont_write_bytecode = True
PAGE = 28000
NOTE = "── skill-section: "
NEXT = "Next page: "

plugin = os.path.abspath(sys.argv[1])
spec = importlib.util.spec_from_file_location("skill_section", os.path.join(plugin, "scripts/skill-section.py"))
script = importlib.util.module_from_spec(spec)
spec.loader.exec_module(script)


def headings(raw):
    """(line, level, title) of each heading outside the frontmatter, quotations and lists."""
    body = raw.index("---", 1) + 1 if raw[0] == "---" else 0
    tokens = MarkdownIt("commonmark").parse("\n" * body + "\n".join(raw[body:]))
    return [(t.map[0] + 1, int(t.tag[1]), tokens[i + 1].content) for i, t in enumerate(tokens)
            if t.type == "heading_open" and t.level == 0]


def read(args):
    """The text of all pages, how many there were, and whether each was short enough."""
    text, pages, short = [], 0, True
    while args and pages < 99:
        code, out, err = script.answer(args)
        pages += 1
        if code or err:
            return err, pages, False
        short = short and len(out.encode("utf-8")) <= PAGE
        lines, args = out.split("\n")[:-1], None                       # a page ends with a newline
        if lines[-1].startswith(NOTE):
            args = shlex.split(lines.pop().split(NEXT, 1)[1])[3:]      # python3 -I <script> <args>
        if lines and lines[0].startswith(NOTE):
            lines.pop(0)
        text += lines
    return text, pages, short


for path in sorted(glob.glob(os.path.join(plugin, "skills/*/SKILL.md"))):
    skill = os.path.basename(os.path.dirname(path))
    with open(path, encoding="utf-8") as f:
        raw = f.read().replace("${CLAUDE_PLUGIN_ROOT}", plugin).split("\n")
    raw = raw[:-1] if raw[-1] == "" else raw
    heads, listed = headings(raw), []
    for row in script.answer([skill])[1].splitlines():
        cells = row.split(None, 3)
        if len(cells) == 4 and cells[0].isdigit() and set(cells[2]) == {"#"}:
            listed.append((int(cells[0]), len(cells[2]), cells[3]))
    pages, wrong = 0, {line for line, _, _ in set(heads) ^ set(listed)}
    for i, (line, level, title) in enumerate(heads):
        end = next((at for at, lv, _ in heads[i + 1:] if lv <= level), len(raw) + 1)
        with_line = [skill, title, "--from", str(line)]
        text, n, short = read(with_line)
        pages += n
        alone = [h[2] for h in heads].count(title) == 1
        if not short or text != raw[line - 1:end - 1] or alone and script.answer([skill, title]) != script.answer(with_line):
            wrong.add(line)
    print("%s: %d sections, %d pages, %s%d wrong" % (skill, len(heads), pages, "".join("line %d, " % n for n in sorted(wrong)),
                                                     len(wrong) if heads else 1))
