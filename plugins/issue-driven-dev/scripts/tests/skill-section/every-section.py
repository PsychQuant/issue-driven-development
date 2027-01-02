"""every-section.py PLUGIN — can every section of every skill be read with skill-section.py? (#905)

One line per skill: `<skill>: <sections> sections, <pages> pages, <n> wrong`. For each heading that the script lists, all
pages are read with the command that the page before names. A section is wrong when one page is longer than PAGE bytes,
or when the pages put together are not the lines of the file from the heading to the next one of the same or a higher
level. The script is loaded once instead of being started about a thousand times.
"""
import glob
import importlib.util
import os
import shlex
import sys

sys.dont_write_bytecode = True
PAGE = 28000
NOTE = "── skill-section: "
NEXT = "Next page: "

plugin = os.path.abspath(sys.argv[1])
spec = importlib.util.spec_from_file_location("skill_section", os.path.join(plugin, "scripts/skill-section.py"))
script = importlib.util.module_from_spec(spec)
spec.loader.exec_module(script)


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
    heads = []                                                         # (line, level, title)
    for row in script.answer([skill])[1].splitlines():
        cells = row.split(None, 3)
        if len(cells) == 4 and cells[0].isdigit() and set(cells[2]) == {"#"}:
            heads.append((int(cells[0]), len(cells[2]), cells[3]))
    pages = wrong = 0
    for i, (line, level, title) in enumerate(heads):
        end = next((at for at, lv, _ in heads[i + 1:] if lv <= level), len(raw) + 1)
        same = [h for h in heads if h[2] == title]
        text, n, short = read([skill, title] + (["--from", str(line)] if len(same) > 1 else []))
        pages += n
        wrong += not (short and text == raw[line - 1:end - 1])
    print("%s: %d sections, %d pages, %d wrong" % (skill, len(heads), pages, wrong if heads else 1))
