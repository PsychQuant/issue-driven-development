"""beside.py VERIFY_ROUND REPO BASE OLD NEW: what lies in the checkout beside the commits under review decides whether the kept round
OLD is gone on with (#417). Every row of the table is tried in every position: it was so when OLD was prepared, when NEW was, or both
times. The rounds have the same inputs; `history`, `partial` and `resumable` are the real ones. Called by checkpoint.sh."""
import contextlib
import importlib.util
import io
import json
import os
import shutil
import subprocess
import sys

spec = importlib.util.spec_from_file_location("vr", sys.argv[1])
vr = importlib.util.module_from_spec(spec)
spec.loader.exec_module(vr)
repo, base, old, new = sys.argv[2:]
WRITTEN = ("history.json", "settled.md")
IDD, REASON = ".claude/.idd", "the checkout held only the commits under review and IDD's own files"
# True: nothing of it hides what a seat can have read, so the kept round is gone on with. The repository tracks, in `part`, each of
# the files that count as IDD's own only when git does not track them, and routing-stats.jsonl
TABLE = [
    (True, "nothing else", ":"),
    (True, "a file of IDD's state", f"mkdir -p {IDD}/state; echo x > {IDD}/state/run.json"),
    (True, "a local.json git does not track", f"mkdir -p {IDD}; echo '{{}}' > {IDD}/local.json"),
    (True, "… in a folder of the repository", f"mkdir -p sub/{IDD}; echo '{{}}' > sub/{IDD}/local.json"),
    (True, "the attachments `process-attachments.sh download` brought", '"$DOWNLOAD" download 7 --repo o/r; git status --porcelain -uall | grep -q "issue-7/req.docx"'),
    (True, "a routing-stats.jsonl git does not track", f"mkdir -p {IDD}; echo '{{}}' > {IDD}/routing-stats.jsonl"),
    (True, "… one it tracks, with one line more", f"echo '{{}}' >> part/{IDD}/routing-stats.jsonl"),
    (True, "… that git was told to pass over", f"git update-index --assume-unchanged part/{IDD}/routing-stats.jsonl; echo '{{}}' >> part/{IDD}/routing-stats.jsonl"),
    (True, "a file that a sparse checkout leaves out", "git update-index --skip-worktree a.sh; rm a.sh"),
    (False, "a changed file", "echo x >> a.sh"),
    (False, "a staged change", "echo x >> a.sh; git add a.sh"),
    (False, "a file that is gone", "rm a.sh"),
    (False, "a file git does not track", "echo x > helper.py"),
    (False, "… and git is told not to show such files", "echo x > helper.py; git config status.showUntrackedFiles no"),
    (False, "… beside IDD's own", f"mkdir -p {IDD}/state; echo x > {IDD}/state/run.json; echo '{{}}' > {IDD}/local.json; echo x > helper.py"),
    (False, "a changed file marked skip-worktree", "git update-index --skip-worktree a.sh; echo x >> a.sh"),
    (False, "… or assume-unchanged", "git update-index --assume-unchanged a.sh; echo x >> a.sh"),
    (False, "… or assume-unchanged and gone", "git update-index --assume-unchanged a.sh; rm a.sh"),
    (False, "another commit is checked out", "git checkout -q HEAD~1"),
    (False, "a tracked local.json that changed", f"echo x >> part/{IDD}/local.json"),
    (False, "a local.json that was added to the index", f"mkdir -p {IDD}; echo '{{}}' > {IDD}/local.json; git add -f {IDD}/local.json"),
    (False, "a tracked attachment that changed", f"echo x >> part/{IDD}/attachments/issue-7/a.txt"),
    (False, "a staged change of routing-stats.jsonl", f"echo '{{}}' >> part/{IDD}/routing-stats.jsonl; git add part"),
    (False, "a file in a folder of its own among the attachments", f"mkdir -p {IDD}/attachments/issue-7/sub; echo x > {IDD}/attachments/issue-7/sub/a"),
    (False, "another file where IDD keeps its own", f"mkdir -p {IDD}; echo x > {IDD}/notes.md"),
]
# the same while the change under review is not committed: nothing can be told of it
UNDER_REVIEW = [(False, "changes under review that are not committed", "echo x >> a.sh; echo x > helper.py"),
                (False, "… only new files", "echo x > helper.py")]


def sh(script, **env):
    subprocess.run(["bash", "-ec", script], cwd=repo, check=True, stdout=subprocess.DEVNULL, env={**os.environ, **env})


def run(*args):
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        code = vr.main(list(args))
    assert not code, (code, args)
    return out.getvalue()


def prepared(script, start):
    """What `history` writes for a round that is prepared with the checkout in this state: its files, without the ones it leaves out."""
    sh(f"rm -f .git/index; git config --unset status.showUntrackedFiles || :; git checkout -qf {head}; git reset -q --hard; git clean -fdxq")
    sh(script)
    run("history", "--dir", new, "--repo", "o/r", "--issues", "7", "--base", start or head, "--head", head, "--cwd", repo)
    return {n: open(os.path.join(new, n), encoding="utf-8").read() for n in WRITTEN if os.path.exists(os.path.join(new, n))}


def put(d, files):
    for name in WRITTEN:
        if name in files:
            with open(os.path.join(d, name), "w", encoding="utf-8") as fh:
                fh.write(files[name])
        elif os.path.exists(os.path.join(d, name)):
            os.unlink(os.path.join(d, name))


sh(f"""mkdir -p part/{IDD}/attachments/issue-7; for f in local.json routing-stats.jsonl attachments/issue-7/a.txt; do echo '{{}}' > part/{IDD}/$f; done
git add -f part; git commit -qm 'files of IDD that are tracked'""")
head = subprocess.run(["git", "-C", repo, "rev-parse", "HEAD"], capture_output=True, text=True, check=True).stdout.strip()
clean, wrong, tried = prepared(":", base), [], 0
shutil.copytree(old, old + ".kept", symlinks=True)
unknown = {**clean, "history.json": clean["history.json"].replace('"committed": true', f'"committed": {json.dumps(vr.all_committed("/", base, head))}')}
rows = [(*row, base) for row in TABLE] + [(*row, None) for row in UNDER_REVIEW] + [(False, "git cannot say", None, base)]
for fits, label, script, start in rows:
    so = prepared(script, start) if script else unknown
    for position, was, now in (("kept", so, clean), ("new", clean, so), ("both", so, so)):
        shutil.rmtree(old)
        shutil.copytree(old + ".kept", old, symlinks=True)
        put(old, was)
        put(new, now)
        promised = "to go on from what was saved" in run("partial", "--dir", old, "--stopped", "wf_1")
        got = json.loads(run("resumable", "--dir", new))
        which = "kept" if position != "new" else "new"
        tried += 1
        if (got["round"] == old) != fits or promised != (fits or position == "new"):
            wrong.append(f"{label}, {position}: gone on with is {got['round'] == old}, promised is {promised}")
        elif not fits and f"when the {which} round was prepared" not in got["why"] or not fits and REASON not in got["why"]:
            wrong.append(f"{label}, {position}: the reason is {got['why']}")
shutil.rmtree(old + ".kept")
print(f"{tried} tried, {len(wrong)} wrong", *wrong, sep="\n")
