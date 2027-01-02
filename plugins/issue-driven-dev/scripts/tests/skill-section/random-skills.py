"""random-skills.py FOLDER SEED COUNT — COUNT random skills as FOLDER/r<n>/SKILL.md, for every-section.py (#905)

Each file is a heading and then random lines of the kinds below, without any order: a code block is ended by the next
line that fits, or by none. The texts of the headings repeat and begin alike, so that sections with the same text stand
next to each other and inside each other, and some lines are long, so that sections have more than one page.
"""
import os
import random
import sys

TITLES = ("Phase 1", "Phase 1: read", "Phase 1b", "Step 0.5", "Step 0.5.1: more", "Output", "核心原則")
folder, seed, count = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
rng = random.Random(seed)


def heading():
    return "#" * rng.randint(1, 4) + " " + rng.choice(TITLES)


def fence():
    return rng.choice("`~") * rng.randint(3, 5) + rng.choice(("", "", "bash", "markdown"))


def text():
    return rng.choice(("python3 ${CLAUDE_PLUGIN_ROOT}/x.py", "text", "規則" * 20, "text" * 1500, "規則" * 900))


def line():
    kind = rng.choice((heading, heading, fence, text, text, text, str))
    return rng.choice(("", "", "", "  ", "> ")) + kind()


for n in range(count):
    os.makedirs(os.path.join(folder, "r%d" % n))
    with open(os.path.join(folder, "r%d" % n, "SKILL.md"), "w", encoding="utf-8") as f:
        f.write("\n".join([heading()] + [line() for _ in range(rng.randint(5, 80))]) + "\n")
