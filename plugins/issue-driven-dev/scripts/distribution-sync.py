#!/usr/bin/env python3
"""distribution-sync.py — does this repository ship its changes, and the audit of it in the closing comment (#45, #781).

The mechanical half of idd-close Step 6.5 (references/distribution-detection.md). It stood in the skill as bash until
#781; what it finds and what it writes did not change. The skill keeps the question to the person, the gate on remote CI
and the skills that publish.

usage:
  distribution-sync.py detect --cwd=DIR --issue=N [--github-repo=R] [--repo-root=DIR]
  distribution-sync.py record --repo=R --detected=FILE --scrub-attested=LEVEL [--comment-id=ID]
                       [--choice=chain|skip|not-applicable|held|TEXT] [--candidate=K] [--note=TEXT]... [--mention-attested=LIST]
Write a value with `=`: after a blank, one that begins with `-` is taken for an option.

detect judges the repository the command runs in (the top of its working tree, else the current directory), or the one of
--repo-root. --cwd says which of several plugins is meant, and it names the clone no-repo-change.py reads (#866). A DIR of
--cwd that is not there and an N that is no number do not stop it. R is the repository the issue lives in. It writes nothing
but its own answer, one JSON object on stdout, which it also keeps in a file for `record`:
  type        plugin | mcp | cli | plugin+mcp | plugin+cli | n/a
  plugin      the plugin that is meant: the first candidate, or ""
  candidates  every plugin of this repository that the marketplace scan names, the one nearest to --cwd first
  detected    the text of the `- **Detected**:` line of the audit
  notes       further lines of the audit: what the scan did not judge, which commits it read
  ask         true: a person decides what is done. false: nothing to ask, `record` is called without --choice
  chain       with ask: the skills that publish, in the order they are invoked
  options     with ask: for each answer `--choice` takes from a person, the label to offer
  choice      without ask, when IDD_DISTRIBUTION_SYNC_PROMPT=false switched the question off: the `- **Choice**:` line
  saved       the file with this answer

record appends the `### Distribution Sync` audit to the closing comment ID, through gh-egress.sh.
  --choice           what was decided, only when ask is true: one of the three answers, `held` when remote CI is not green,
                     or TEXT: the answer of the person in their own words
  --candidate        the plugin that was picked, as its place in `candidates` (1 is the first, which is the default)
  --note             one more line of the audit, such as `**Remote CI**: none, the user confirmed it`; can be given again
  TEXT               any one line, written as it is; only bytes that are not UTF-8 become U+FFFD
  --mention-attested the names Step 4 confirmed: the whole comment is sent again, and without them it is refused (exit 11)
A comment that cannot be read or changed is a warning on stderr and exit 0: the issue is closed already, and a lost audit
does not hold anything. After exit 16 or 17 of the wrapper (a cloud session that shows its texts first, #778) the text is
kept, and the command that sends it is printed.

Exit: 0 · 2 a wrong call, with nothing on stdout, nothing read from GitHub and nothing written. A value with `<` or `>` in it
is one: a placeholder of the skill that was not filled in.
"""
import argparse
import datetime
import importlib.util
import json
import os
import re
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
# abspath, not realpath: the scripts beside this one are those of the plugin root it was called by
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "lib"))
import gh_rest  # noqa: E402

# A wrapper: a file directly in bin/, of any name (#344), that downloads from a GitHub release. The address is often put
# together in a variable, so a line that holds one of these counts. New forms: references/distribution-detection.md.
RELEASE = (r"gh release download|gh api[[:space:]]+.*/releases|api\.github\.com/.*/releases"
           r"|github\.com/.*/releases/(download|tags|latest)")
DEPLOY = {"mcp": "/harness-devtools:mcp-deploy", "cli": "/harness-devtools:cli-deploy"}
TYPES = ("plugin", "mcp", "cli", "plugin+mcp", "plugin+cli")
# how an answer begins, and what the audit then says of it; the person's own words can begin like one of them, or like none
OUTCOME = (("chain to ", "invoked `%s`, see chained skill output above"), ("skip", "pending — run `%s` when ready"),
           ("not applicable", "this fix doesn't reach user-facing distribution surface"))
LINE_BREAK = re.compile(r"[\r\n]")
NOT_ASKED = "prompt skipped (IDD_DISTRIBUTION_SYNC_PROMPT=false, per IC_R011-style rollback)"


def warn(text):
    print("WARN: " + text, file=sys.stderr)


def command(name, *args):
    return [sys.executable, "-I", os.path.join(HERE, name), *args]


# ── detect ──────────────────────────────────────────────────────────────────
def repo_root():
    """The top of the working tree the command runs in, else the current directory; None when that is gone."""
    try:
        here = os.getcwd()
    except OSError:
        return None
    try:
        top = subprocess.run(["git", "rev-parse", "--show-toplevel"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except OSError:
        return here
    return (os.fsdecode(top.stdout).rstrip("\n") if top.returncode == 0 else "") or here


def scan(root, cwd, issue, repo):
    """{key: [the second column of its rows]} of marketplace-members.py (#549); {} when it did not run."""
    if root is None:
        return {}
    done = subprocess.run(command("marketplace-members.py", "scan", "--repo-root", root, "--cwd", cwd, "--issue", issue,
                                  "--github-repo", repo), stdout=subprocess.PIPE)
    rows = {}
    for line in done.stdout.decode("utf-8", "replace").split("\n") if done.returncode == 0 else []:
        key, _, rest = line.partition("\t")
        rows.setdefault(key, []).append(rest.split("\t")[0])
    return rows


def wrapper_files(root):
    """The regular files directly in bin/, hidden ones aside."""
    folder = os.path.join(root, "bin") if root else ""
    try:
        names = sorted(n for n in os.listdir(folder) if not n.startswith("."))
    except OSError:
        return []
    return [p for p in (os.path.join(folder, n) for n in names) if os.path.isfile(p)]


def has_binary_wrapper(root):
    """Does a file in bin/ download a release. grep -I: a compiled binary that holds such an address is no wrapper.

    One grep for each file: the names of all of them can be more than one command takes."""
    return any(subprocess.run(["grep", "-qIE", "-e", RELEASE, "--", path], stderr=subprocess.DEVNULL).returncode == 0
               for path in wrapper_files(root))


def infer_distribution_type(is_plugin, root):
    kind = ""
    if has_binary_wrapper(root):
        kind = "mcp" if any("mcp" in os.path.basename(p) for p in wrapper_files(root)) else "cli"
    return "+".join((["plugin"] if is_plugin else []) + ([kind] if kind else [])) or "n/a"


def chain_of(kind, plugin):
    """The skills that publish, in their order: the binary first, then the plugin that points at it (D3)."""
    return [DEPLOY[k] for k in kind.split("+") if k in DEPLOY] + (
        ["/harness-devtools:plugin-update " + plugin] if kind.startswith("plugin") else [])


def options_of(chain):
    return {"chain": "chain to %s now" % " → ".join(chain), "skip": "skip — I'll sync manually later",
            "not-applicable": "not applicable — this issue doesn't ship"}


def detect(args):
    root = args.repo_root or repo_root()
    if root is None or not os.path.isdir(root):
        warn("the repository of Step 6.5 cannot be resolved: the folder this command runs in is gone")
        root = None
    repo, cwd = args.github_repo or "", args.cwd or "."
    rows = scan(root, cwd, args.issue, repo)
    candidates = rows.get("candidate", [])
    is_plugin = any(candidates)
    kind = infer_distribution_type(is_plugin, root)
    detected = next(iter(rows.get("detected", [])), "") or "not determined: the marketplace check gave no answer (skipped)"
    if kind != "n/a" and subprocess.run(command("no-repo-change.py", "--cwd", cwd, "--repo", repo, "--issue", args.issue),
                                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0:
        # done without a change in the repository: nothing can be published (#866)
        kind, detected = "n/a", "no change in the repository (skipped)"
    plugin = candidates[0] if kind.startswith("plugin") else ""
    if kind.startswith("plugin") and not plugin:
        warn("distribution type=%s but plugin name unresolvable — demoting to n/a" % kind)
        kind = "n/a"
        detected = "not determined: a marketplace lists this repository but the plugin name could not be read (skipped)"
    answer = {"type": kind, "plugin": plugin, "candidates": candidates, "detected": detected if kind == "n/a" else kind,
              "notes": rows.get("note", []), "ask": kind != "n/a"}
    if kind != "n/a" and os.environ.get("IDD_DISTRIBUTION_SYNC_PROMPT") == "false":
        answer.update(ask=False, choice=NOT_ASKED)
    if answer["ask"]:
        answer["chain"] = chain_of(kind, plugin)
        answer["options"] = options_of(answer["chain"])
    try:
        fd, answer["saved"] = tempfile.mkstemp(prefix="idd-distribution-sync-", suffix=".json")
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(answer, f)
    except OSError:
        warn("the answer could not be kept in a file, so its audit cannot be recorded")
        answer["saved"] = ""
    print(json.dumps(answer, ensure_ascii=False, indent=2))
    return 0


# ── record ──────────────────────────────────────────────────────────────────
def saved_answer(path):
    """What detect kept in this file, or None when it lacks something of what is read below."""
    try:
        with open(path, encoding="utf-8") as f:
            a = json.load(f)
        text = "".join([a["detected"], a.get("choice", "")] + a["candidates"] + a["notes"])   # a TypeError for any other type
        text.encode("utf-8")   # a ValueError for half of a surrogate pair
        ok = (not LINE_BREAK.search(text) and isinstance(a["ask"], bool)
              and (a["type"] in TYPES or a["type"] == "n/a" and not a["ask"])
              and (len(a["candidates"]) > 0 or not a["type"].startswith("plugin")))
    except (OSError, ValueError, KeyError, TypeError, RecursionError):
        return None
    return a if ok else None


def audit(answer, choice, candidate, notes):
    """(the block that is appended, ""), or (None, why) when the call does not fit the answer."""
    kind, names = answer["type"], answer["candidates"]
    if not answer["ask"]:
        if choice is not None or candidate is not None:
            return None, "nothing was asked about this repository: call it without --choice and --candidate"
        lines = ["**Detected**: " + answer["detected"]] + (["**Choice**: " + answer["choice"]] if "choice" in answer else [])
    else:
        if choice is None:
            return None, "--choice is missing: the answer of the person, or held"
        if candidate is not None and not (kind.startswith("plugin") and 1 <= candidate <= len(names)):
            return None, "--candidate %d is not in the list of %d" % (candidate, len(names) if kind.startswith("plugin") else 0)
        lines = ["**Detected**: " + kind]
        if choice == "held":
            lines[0] += "; held, remote CI not green"
        else:
            chain = chain_of(kind, names[(candidate or 1) - 1] if kind.startswith("plugin") else "")
            label = options_of(chain).get(choice, choice)
            outcome = next((text for start, text in OUTCOME if label.startswith(start)), "")
            lines += ["**Choice**: " + label, "**Outcome**: " + outcome.replace("%s", " → ".join(chain))]
    lines += answer["notes"] + notes
    now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    return "\n\n### Distribution Sync\n\n" + "".join("- %s\n" % line for line in lines + ["**At**: " + now]), ""


def quoted(value):
    """The value in single quotes, for a command that is printed to be run."""
    return "'" + value.replace("'", "'\\''") + "'"


def remove(path):
    try:
        os.unlink(path)
    except OSError:
        pass


def append(args, text):
    """Append the text to the closing comment; True when it was sent, or kept for the person to see first."""
    if not args.comment_id:
        warn("no closing comment was named (--comment-id) — audit trail PATCH skipped")
        return False
    got = None
    try:
        got = subprocess.run([gh_rest.gh_bin(), "api", "/repos/%s/issues/comments/%s" % (args.repo, args.comment_id), "-q", ".body"],
                             stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except OSError:
        pass
    if got is None or got.returncode != 0:
        warn("gh api fetch failed for comment %s — audit trail PATCH skipped" % args.comment_id)
        return False
    try:
        fd, body = tempfile.mkstemp(prefix="idd-close-patch-")
        with os.fdopen(fd, "wb") as f:
            f.write(got.stdout.rstrip(b"\n") + text)
    except OSError:
        warn("cannot create a scratch file — audit trail PATCH skipped")
        return False
    rc = subprocess.run(["bash", os.path.join(HERE, "gh-egress.sh"), "edit-comment", args.comment_id, "--repo", args.repo,
                         "--body-file", body, "--scrub-attested", args.scrub_attested]
                        + (["--mention-attested", args.mention_attested] if args.mention_attested else []),
                        stdout=subprocess.DEVNULL).returncode
    if rc:
        warn("the closing comment was not updated (gh-egress exit %d) — audit trail incomplete" % rc)
    if rc in (16, 17):   # a cloud session that shows its texts first (#778): the exact text is kept, to be sent after the person agreed
        print("The text is kept in %s. Only when the message above names a --shown value: show the person the whole text and, "
              "after they agree, send exactly that file: gh-egress.sh edit-comment %s --repo %s --body-file %s --shown THAT_VALUE "
              "--scrub-attested %s%s" % (body, args.comment_id, args.repo, quoted(body), args.scrub_attested,
                                         " --mention-attested " + quoted(args.mention_attested) if args.mention_attested else ""),
              file=sys.stderr)
    else:
        remove(body)
    return rc in (0, 16, 17)


def record(args):
    answer = saved_answer(args.detected)
    if answer is None:
        return wrong("--detected is not an answer of `detect`: %s" % args.detected)
    text, why = audit(answer, args.choice, args.candidate, args.note)
    if text is None:
        return wrong(why)
    if append(args, text.encode("utf-8")):
        remove(args.detected)
    return 0


# ── the call ────────────────────────────────────────────────────────────────
def wrong(why):
    print("distribution-sync: " + why, file=sys.stderr)
    return 2


def block_values():
    """block-values.py: the one check of the values a bash block of a skill carries (#414)."""
    spec = importlib.util.spec_from_file_location("idd_block_values", os.path.join(HERE, "block-values.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def one_line(value):
    """TEXT of --choice and --note. Bytes that are not UTF-8 become U+FFFD: gh-egress.sh sends nothing else."""
    text = os.fsencode(value).decode("utf-8", "replace")   # fsencode: argv was decoded as the locale says
    if not text or LINE_BREAK.search(text):
        raise argparse.ArgumentTypeError("a text of one line is needed")
    return text


def main(argv):
    sys.stdout.reconfigure(encoding="utf-8", errors="backslashreplace")
    ap = argparse.ArgumentParser(prog="distribution-sync.py", allow_abbrev=False)
    sub = ap.add_subparsers(dest="what", required=True)
    d = sub.add_parser("detect", allow_abbrev=False)
    d.add_argument("--cwd", required=True)
    d.add_argument("--issue", required=True)
    d.add_argument("--github-repo")
    d.add_argument("--repo-root")
    r = sub.add_parser("record", allow_abbrev=False)
    r.add_argument("--repo", required=True)
    r.add_argument("--comment-id", default="")
    r.add_argument("--detected", required=True)
    r.add_argument("--scrub-attested", required=True)
    r.add_argument("--choice", type=one_line)
    r.add_argument("--candidate", type=int)
    r.add_argument("--note", type=one_line, action="append", default=[])
    r.add_argument("--mention-attested", default="")
    args = ap.parse_args(argv)
    check = block_values()
    for name, value in vars(args).items():
        for text in value if isinstance(value, list) else [value]:
            why = check.unfilled(text) if isinstance(text, str) else None
            if why:
                return wrong("--%s %s" % (name.replace("_", "-"), why))
    if args.what == "detect":   # any other value is for the scan to judge, as it always was
        return detect(args)
    for name, kind in (("repo", "repo"), ("scrub_attested", "scrub")):
        why = check.problem(kind, getattr(args, name))
        if why:
            return wrong("--%s %s" % (name.replace("_", "-"), why))
    if args.comment_id and not re.fullmatch(r"[0-9]{1,20}", args.comment_id):
        return wrong("--comment-id is not the number of a comment: %r" % args.comment_id[:40])
    return record(args)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
