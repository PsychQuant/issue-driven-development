"""Any file name goes through three verify rounds and is still the same file (#981).

    any-path.py <verify-round.py> <comment.py> <round folder> <empty git repository>

COUNT names are made at random, with one seed: letters and digits among characters that Markdown, GitHub or the reader of a
report treats in a way of its own. A few fixed names come before them. One defect is in each file in rounds 1 and
2. The fix after round 2 renames every second file. The rounds run in a subfolder, through a symbolic link, and in the
subfolder through that link, and each place is written in one of the ways that mean the same file there. Every report is
written by `check` and read back by `history` from what the stand-in for GitHub draws. The table of round 3 has to list every
file of rounds 1 and 2 as git names it. For the first LOOPS names, round 3 has the defect in that file only, and has to say
that the rounds go round, with the names of the files, and the gate has to hand that on: one report says it of one defect, so
each takes a report of its own. Prints what did not hold, with the seed, and exits 1."""
import json
import os
import random
import subprocess
import sys
import unicodedata

vr, comment, folder, repo = sys.argv[1:5]
SEED, COUNT, LOOPS = 981, 40, 8
PLAIN = "abcz0129"
ODD = list("_*~()[]!<>&;#@:$\\'\"+=-., \t") + ["__", "**", "--", "  ", "&lt;", "（", "）", "＿", "：", "１", "é", "e\u0301", "\u200d", "\u00ad", "規", "🙂"]
rnd = random.Random(SEED)


def git(*args, stdin=None):
    return subprocess.run(["git", "-C", repo, *args], input=stdin, stdout=subprocess.PIPE, check=True, encoding="utf-8").stdout.strip()


def levelled(name):
    """What is left of a name when full-width letters, spaces and characters without a width are levelled: two names that
    differ in nothing else may be taken for each other, so only one of them is used."""
    return "".join(c for c in unicodedata.normalize("NFKC", name) if unicodedata.category(c) != "Cf" and not c.isspace()).casefold()


def part():
    return "".join(rnd.choice(ODD) if rnd.random() < 0.6 else rnd.choice(PLAIN) for _ in range(rnd.randint(2, 9)))


names, seen = ["pkg/__init__.py", "src/__tests__/day.js", "docs/規則（一）.md", "src/index.ts", ":(top) a.txt ",
               "a Convergence: no loop seen ｜｀.txt", "  _b_ "], set()
while len(names) < COUNT:
    parts = [part() for _ in range(rnd.randint(1, 3))]
    if all(p.strip(". \t\u200d\u00ad") and p.casefold() != ".git" for p in parts):
        names.append("/".join(parts))
names = [n for n in names if not (levelled(n) in seen or seen.add(levelled(n)))]
# one more file for each name with a space: a report gives its name back as that of the other, and no table can show it
twins = [n.replace(" ", "\u3000\n", 1).replace("｜", "|").replace("｀", "`") for n in names if " " in n]


def commit(files):
    """A commit that holds `files` ({name: text}), made without writing them into the folder: not every file system has every name."""
    blobs = {text: git("hash-object", "-w", "--stdin", stdin=text) for text in set(files.values())}
    git("rm", "-r", "-q", "--cached", "--ignore-unmatch", ".")
    git("update-index", "-z", "--add", "--index-info", stdin="".join(f"100644 {blobs[t]}\t{n}\0" for n, t in files.items()))
    git("commit", "-q", "--allow-empty", "-m", "x")
    return git("rev-parse", "HEAD")


def kind(i):
    """The name of the defect in file `i`. One holds what Markdown draws in bold, in a file with a plain name."""
    return f"kind {i}" + (" of __this__" if i == 3 else "")


def line(i):
    """Where it is in the file. Every fifth place names the file only, unless its name ends as a place with a line does."""
    return "" if i % 5 == 4 and not names[i].rpartition(":")[2].isdigit() else ":1"


git("config", "core.precomposeunicode", "false")   # macOS: `e` with its accent apart stays two characters
moved = {n: f"new/{k}.txt" if k % 2 == 0 else n for k, n in enumerate(names)}
# `pkg` also holds a file of each name: in that folder too, the name git has comes first
old = {n: "old\n" for n in ["zz-old.sh", *twins, *(f"pkg/{n}" for n in names)]}
base = commit(old)
heads = [commit({**old, **{n: "one\n" for n in names}}), commit({**old, **{n: "one\ntwo\n" for n in names}}),
         commit({**old, **{moved[n]: "one\ntwo\n" for n in names}})]
link = os.path.join(os.path.dirname(os.environ["COMMENTS"]), "any-path-link")
os.symlink(repo, link)
os.mkdir(os.path.join(repo, "pkg"))
cwds = [os.path.join(repo, "pkg"), link, os.path.join(link, "pkg")]   # where --cwd points, round by round


def run(*args):
    done = subprocess.run([sys.executable, vr, *args], capture_output=True, encoding="utf-8")
    if done.returncode:
        sys.exit(f"any-path.py: seed {SEED}: {args[0]} exited {done.returncode}: {done.stderr.strip()[-600:]}\nnames: {names!r}")
    return done.stdout


def spelled(name, cwd):
    """The place as a coordinator may write it: all of these name the same file when `check` runs in `cwd`."""
    ways = [name, "./" + name, os.path.join(repo, name), os.path.join(link, name)]
    return rnd.choice(ways + [os.path.relpath(name, "pkg")] * 2 if cwd.endswith("pkg") else ways)


def check(head, places, cwd):
    """`check` writes the report about `head`, in `cwd`: one Blocking row for each of `places` ([path, line, kind])."""
    rows = "".join(f"| {k} | HIGH | x | logic | Blocking |\n" for k in range(1, len(places) + 1))
    report = os.path.join(folder, "master.md")
    with open(report, "w", encoding="utf-8") as fh:
        fh.write(f"## Verify: #7\n\n### Engine\nmanual\n6 / 6 reviewers completed\n\n### Aggregate\n**FAIL** — {len(places)} blocking, 0 in-scope fix, 0 "
                 f"follow-up\n\n**Reviewed**: `{base}..{head}`\n\n### 要求覆蓋率\n1 / 1 requirements addressed\n\n### Findings（合併後）\n"
                 f"| # | Severity | Finding | Source | Action |\n|---|---|---|---|---|\n{rows}\n### Scope Check\nnone\n")
    with open(os.path.join(folder, "places.json"), "w", encoding="utf-8") as fh:
        json.dump({str(k): {"at": spelled(path, cwd) + line, "kind": kind} for k, (path, line, kind) in enumerate(places, 1)}, fh)
    said = json.loads(run("check", "--dir", folder, "--report", report, "--repo", "o/r", "--rows", os.path.join(folder, "rows.json"), "--places",
                          os.path.join(folder, "places.json"), "--cwd", cwd, "--expect-base", base, "--expect-sha", head).strip().splitlines()[-1])
    with open(report, encoding="utf-8", newline="\n") as fh:
        return fh.read(), said


posted = []
for k, (head, cwd) in enumerate(zip(heads, cwds)):
    with open(os.environ["COMMENTS"], "w", encoding="utf-8") as fh:
        subprocess.run([sys.executable, comment, *posted], stdout=fh, check=True)
    run("history", "--dir", folder, "--repo", "o/r", "--issues", "7", "--base", base, "--head", head, "--cwd", cwd)
    if k < 2:
        text, _ = check(head, [(n, line(i), kind(i)) for i, n in enumerate(names)], cwd)
        path = os.path.join(folder, f"round{k + 1}.md")
        with open(path, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(text)
        posted += [str(k + 1), "me", "OWNER", path]

bad = []   # compared without the marks of a code span: what counts is the name, not how the report writes it
for i, n in enumerate(names[:LOOPS]):
    text, said = check(heads[2], [(moved[n], line(i), kind(i)), ("zz-old.sh", ":1", "older")], cwds[i % 3])
    why = f"{kind(i)} in ./{n}" + (f", then ./{moved[n]}" if moved[n] != n else "") + " in each of the last three rounds"
    text = text.replace("`", "")
    if f"\nConvergence: going round ({why})\n" not in text:
        bad.append(f"{n!r} → {moved[n]!r}: {text[text.rindex('Convergence:'):].strip()}")
    elif levelled(said.get("loop") or "") != levelled(why):   # as GitHub shows it: that is what the next fix is told
        bad.append(f"{n!r}: the gate does not hand on why: {said.get('loop')!r}")
    bad += [f"{m!r} is not in the table of round 3 as it is, for round {k}, in {cwds[i % 3]}" for k in (1, 2) for j, m in enumerate(names)
            if f"| {k} | {j + 1} | ./{m}{line(j)} | {kind(j)} |" not in text]
if bad:
    sys.exit(f"any-path.py: seed {SEED}, {len(bad)} did not hold:\n" + "\n".join(bad))
print(f"{len(names)} names")
