#!/usr/bin/env python3
"""attach-upload.py — what happens to the files a source brings along (#430, #415, #420).

usage:
  attach-upload.py --repo OWNER/REPO --issue N --scrub-level LEVEL
                   [--release NAME] [--public-policy upload|skip] [--create-release own|yes]
                   [--record-file PATH] [--mention-attested LOGINS]
                   [--email-attested ADDRESSES] [--shown DIGEST]
                   [--no-upload yes|no] [--cwd DIR]
                   [--check] [--file PATH [--desc TEXT]]...

Each --file is one attachment; the --desc after it is the short description that goes into the asset name
(`issue_<N>_<desc>.<ext>`, ASCII only, #286). Without --desc the name is `issue_<N>_attachment_<index>.<ext>`:
the file's own name can say what nobody meant to publish, so it is never used.

--mention-attested, --email-attested and --shown are handed to gh-egress.sh as they are, for the edit of the issue body.
In a cloud session that edit can be held back until a person saw the whole body (#778). The script then exits 1, keeps
the text in a file of the temporary directory and names it on stderr, next to the digest: after the person agreed, the
same call with --shown DIGEST sends it. No digest: a person has to clear the hold first, or the text is never sent.

The script decides before it calls gh. Only these four outcomes, no fifth is inferred:

  nothing to do   no --file was given. gh is not called. Exit 0.
  uploaded        every file is uploaded to the release NAME (default `attachments`) of the repository; the
                  release is created when it is missing (but see 6. below). A name that an asset already has is changed, never
                  overwritten; when the assets cannot be listed, nothing more is uploaded (exit 1). stdout, one line a file:  uploaded<TAB>asset name<TAB>URL
                  The URL names the host gh uploaded to: HOST of --repo, else GH_HOST, else github.com (#831).
                  A release that is created is a prerelease and not marked as the latest, so releases/latest of the
                  repository does not lead to it; one that is there already is not changed (#945).
  not uploaded    nothing is created or uploaded. The files are listed (asset name, bytes, SHA-256; never a local
                  path, never the original file name) in the issue body through gh-egress.sh, or, with
                  --record-file, written to that file for the caller to put into its own comment.
                  stdout, one line a file:  not-uploaded<TAB>asset name<TAB>bytes<TAB>SHA-256
                  stderr: one line with the reason, then where each file is on this machine.
  kept here       nothing is created or uploaded. Each file is copied to .claude/.idd/attachments/issue-<N>/ of the
                  working tree, where git ignores it and tracks only the manifest (`process-attachments.sh
                  register-local`, #420), and the table of lib/local_attachments.py goes where the list of `not
                  uploaded` goes; rows that are there already stay.
                  stdout, one line a file:  local<TAB>asset name<TAB>path<TAB>bytes<TAB>SHA-256

No upload is wanted when `--no-upload yes` was given, or when the IDD configuration in effect in DIR (--cwd, else the
current directory; find-idd-config.sh) sets `attachments_mode` to `local`: in the candidate whose github_repo is
OWNER/REPO, else at its top. The script reads the setting itself: a caller that does not know it cannot upload by
mistake, and neither --public-policy upload nor --create-release yes lifts it. The files are then kept here, but in
cases 1 and 2 below.
In a linked worktree, and in a clone that idd-clone.py or rest-queue.py made, the configuration in effect at the same
place of the main folder counts as well: `local` there means no upload, whatever is said here. The user's configuration is
not tracked, so such a folder often lacks it, or has a copy of the one at the top only. When none is found here and it
cannot be told which folder the main one is, the script stops (exit 2). It stops as well when the main folder does not have
the folder of DIR and says `local` in another folder there: a branch can have renamed the folder with the setting.
A configuration that git tracks can come with a pull request: it never lifts a `local` of a folder above it.
A setting that nothing would read stops the script (exit 2) instead of ending as an upload: a key that is a misspelling
of attachments_mode (MODE_WORDS), the key anywhere but at the top or in an entry of `candidates`, and, when the file in
effect has no attachments_mode at the top and it is the top that counts, one in a file of the same folder that ranks
below it, or in a legacy .md on the way there.

Files are neither uploaded nor kept here in exactly these six cases, looked at in this order:
  1. no write access   LEVEL is anything but `warn` or `light` (so `enforce`, an empty value and an unknown
                       value all count). Checked first; the repository is not asked.
  2. another repository  no upload is wanted, and DIR is not of OWNER/REPO (`find-idd-config.sh repo` names another one,
                       or none). The folder has only the number of the issue in its name: the files would stand under
                       an issue of the other repository.
  3. cloud session     an upload is wanted in a Claude Code cloud session (#958): gh reads a release through GraphQL
                       there, which is blocked, and its 403 is not "no such release". No flag allows it.
  4. whose setting?    an upload is wanted under --public-policy skip, DIR is no clone of OWNER/REPO, and the
                       configuration in effect in DIR does not name OWNER/REPO (as github_repo or tracking_upstream,
                       wherever in the file). Its own clone may say `local`, so it is not known.
  5. public repository --public-policy skip was given and the repository is not known to be private (it is
                       public, or it could not be read). Read over REST (`gh-rest.sh repo-view`).
  6. no release        the release is not there, and the repository does not belong to the account that runs this
                       (the OWNER part is not the login of `gh api user`, letter case aside, or the login could not
                       be read). Creating a release notifies the watchers of somebody's repository. Allowed with
                       --create-release yes. A release that is there is used, whoever owns the repository.

--check answers what the same call without it would do, writes nothing, and prints one line,
`plan<TAB>WORD<TAB>REASONS`. WORD is one of these five and no other:
  nothing        no --file was given; gh is not called
  upload         every file would be uploaded
  local          every file would be kept here
  not-uploaded   REASONS is no-write-access, other-repo or cloud-session: there is nothing a person could allow
  ask            REASONS (separated by commas) are what a person can allow; while nobody does, nothing is uploaded.
                   mode-unknown  allowed with --public-policy upload
                   public-repo   allowed with --public-policy upload
                   new-release   allowed with --create-release yes
The caller asks once about all of them and then makes one call without --check (rules/process-attachments.md).

Exit 0: one of the four outcomes above, or an answer of --check. Exit 1: an upload or a copy failed, or the list could not be written to the
issue body (then nothing says where the files went, so this is a failure; the same call made again adds no second copy).
Exit 2: a wrong call, or a configuration that cannot be read or sets attachments_mode to anything but release and local;
nothing was done.
"""
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, os.path.join(HERE, "lib"))
import cloudsession  # noqa: E402
import gh_rest  # noqa: E402
from current_status_splice import add_above  # noqa: E402
import configsource  # noqa: E402
import local_attachments as local  # noqa: E402
import mainworktree  # noqa: E402
import workdirs  # noqa: E402

MARK_OPEN = "<!-- idd:attachments-not-uploaded -->"
MARK_CLOSE = "<!-- /idd:attachments-not-uploaded -->"
REASONS = {   # closed: the six cases of the docstring
    "no-write-access": "沒有這個 repo 的寫入權，未上傳（no write access to this repository: the files were not uploaded）。",
    "other-repo": "設定不上傳，而執行時的資料夾不屬於這個 repo，檔案沒有上傳，也沒有複製到資料夾"
                  "（not uploaded by configuration or by request, and not kept: the working tree is of another repository）。",
    "cloud-session": "在 Claude Code 雲端 session 裡不上傳附件，檔案沒有留在這張 issue 上；要留下來，請在本機附上"
                     "（the files were not uploaded: this was done in a cloud session, which uploads no attachment. "
                     "Attach them from a local session to keep them）。",
    "mode-unknown": "執行時的資料夾不是這個 repo 的 clone，那裡的設定也沒有提到這個 repo，所以不知道這個 repo 的附件可不可以上傳，"
                    "檔案未上傳（the files were not uploaded: it is not known whether this repository keeps its attachments "
                    "off GitHub, because they were attached from a folder that is no clone of it and does not name it）。",
    "public-repo": "公開 repo，未上傳（public repository: the files were not uploaded）。",
    "new-release": "這個 repo 沒有放附件的 release，而且不在執行者的帳號底下，沒有自動建立，檔案未上傳"
                   "（no release for attachments here, and the repository belongs to another account: none was created）。",
}
VALUE_FLAGS = ("--repo", "--issue", "--scrub-level", "--release", "--public-policy", "--create-release", "--record-file",
               "--mention-attested", "--email-attested", "--shown", "--no-upload", "--cwd")


MODE_KEY = "attachments_mode"
MODE_WORDS = ("attachmentsmode", "attachmentmode", "attachementsmode", "attachementmode", "attachmentsmodes",
              "attachmentmodes", "noupload")   # closed; a key counts by its letters alone, in any case
MODE_IN_TEXT = re.compile(rb"attache?ments?[ _-]?modes?|no[ _-]?upload[\"' ]*:", re.I)   # the same, in a file nothing parses here
CONFIG_FILES = (".claude/.idd/local.json", ".claude/issue-driven-dev.local.json", ".claude/issue-driven-dev.local.md")
UPLOAD_TRIES = 5   # turns for one file when its name is taken between the list and the upload


class Usage(Exception):
    pass


def host_of(repo):
    """The host gh asks for this repository."""
    return gh_rest._host(repo.split("/")[0] if repo.count("/") == 2 else os.environ.get("GH_HOST") or "github.com")


def parse(argv):
    opts, files, i = {}, [], 0
    while i < len(argv):
        if argv[i] == "--check":
            opts["--check"] = True
            i += 1
            continue
        key, eq, val = argv[i].partition("=")   # `--flag value` or `--flag=value`
        if key not in VALUE_FLAGS + ("--file", "--desc"):
            raise Usage(f"unknown argument {key!r}")
        if eq:
            i += 1
        elif i + 1 >= len(argv):
            raise Usage(f"{key} needs a value")
        else:
            val = argv[i + 1]
            i += 2
        if key == "--file":
            files.append({"path": val, "desc": None})
        elif key == "--desc":
            if not files or files[-1]["desc"] is not None:
                raise Usage("--desc belongs after the --file it describes, once")
            files[-1]["desc"] = val
        elif key in opts:
            raise Usage(f"{key} given twice")
        else:
            opts[key] = val
    for need in ("--repo", "--issue", "--scrub-level"):
        if need not in opts:
            raise Usage(f"missing {need}")
    if not re.fullmatch(r"(?:[A-Za-z0-9.-]+/)?[A-Za-z0-9._-]+/[A-Za-z0-9._-]+", opts["--repo"]):
        raise Usage("--repo is OWNER/REPO or HOST/OWNER/REPO")
    if not re.fullmatch(r"[1-9][0-9]*", opts["--issue"]):
        raise Usage("--issue is a number")
    if not gh_rest._HOST.fullmatch(host_of(opts["--repo"])):
        raise Usage("GH_HOST is not a host name")
    opts.setdefault("--release", "attachments")
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", opts["--release"]):
        raise Usage("--release is a tag name of letters, digits, '.', '_' and '-'")
    opts.setdefault("--public-policy", "upload")
    if opts["--public-policy"] not in ("upload", "skip"):
        raise Usage("--public-policy is upload or skip")
    opts.setdefault("--create-release", "own")
    if opts["--create-release"] not in ("own", "yes"):
        raise Usage("--create-release is own or yes")
    if not re.fullmatch(r"[0-9a-f]{64}", opts.get("--shown", "0" * 64)):
        raise Usage("--shown is the digest that was printed for the text the person saw")
    opts.setdefault("--no-upload", "no")
    if opts["--no-upload"] not in ("yes", "no"):   # a placeholder that was not filled in, or an empty variable
        raise Usage("--no-upload is yes or no")
    opts.setdefault("--cwd", ".")
    if not os.path.isdir(opts["--cwd"]):
        raise Usage(f"--cwd is not a directory: {opts['--cwd']}")
    for f in files:
        if not os.path.isfile(f["path"]):
            raise Usage(f"not a file: {f['path']}")
    return opts, files


def fold(text, keep):
    """ASCII fold as Step 4 did it (#286): every byte outside `keep` becomes `_`, runs collapse, ends are cut."""
    out = "".join(chr(b) if chr(b) in keep else "_" for b in text.encode("utf-8"))
    return re.sub(r"_+", "_", out).strip("_")


ALNUM = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"


def describe(files, number):
    """Asset name, size and SHA-256 of each file. GitHub strips non-ASCII characters from an asset name, so two
    descriptions in Chinese would end up as one name; a description that folds to nothing gets its number."""
    for idx, f in enumerate(files, 1):
        ext = os.path.splitext(os.path.basename(f["path"]))[1]
        ext = fold(ext.lstrip("."), ALNUM)[:10] or "bin"
        desc = fold(f["desc"] or "", ALNUM + "._-") or f"attachment_{idx:03d}"
        f.update(idx=idx, ext=ext, stem=desc, name=f"issue_{number}_{desc}.{ext}")
        h = hashlib.sha256()
        with open(f["path"], "rb") as fh:
            for chunk in iter(lambda: fh.read(1 << 20), b""):
                h.update(chunk)
        f.update(sha=h.hexdigest(), size=os.path.getsize(f["path"]))


def run(cmd, **kw):
    return subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, **kw)


def refuse_mode_in(path, why):
    """A file of the configuration that is not read for the mode: Usage when it names one, or cannot be looked at."""
    try:
        with open(path, "rb") as fh:
            named = MODE_IN_TEXT.search(fh.read())
    except OSError as exc:
        raise Usage(f"{path} could not be read ({type(exc).__name__}), and it may say that the files are not to be uploaded")
    if named:
        raise Usage(f"{MODE_KEY} is not read from {path} ({why}): write it in .claude/.idd/local.json")


def find_config(what, cwd):
    """The answer of find-idd-config.sh for `cwd`, None when there is none. Raises Usage when it cannot be told."""
    p = run(["bash", os.path.join(HERE, "find-idd-config.sh"), what, "--cwd", cwd])
    said = p.stderr.decode("utf-8", "replace")
    if p.returncode not in (0, 1):
        sys.stderr.write(said)
        raise Usage("the IDD configuration could not be read, so it is not known whether the files may be uploaded")
    # The legacy .md is read for its github_repo only, and one that the lookup passed on its way is nearer than its answer.
    for old in re.findall(r"^ℹ (.*/issue-driven-dev\.local\.md) is the legacy form", said, re.M):
        refuse_mode_in(old, "the legacy form")
    if p.returncode == 1:
        sys.stderr.write(said)   # such as: a configuration above this repository is there and is not used
        return None
    return p.stdout.decode("utf-8", "replace").rstrip("\n")


def key_places(node, wanted, at_top=True):
    """(key, whether it stands at the top or in an entry of candidates, value) for every key of a JSON value whose
    letters are in `wanted`."""
    if isinstance(node, list):
        for item in node:
            yield from key_places(item, wanted, False)
    elif isinstance(node, dict):
        for key, val in node.items():
            if re.sub(r"[^a-z]", "", key.lower()) in wanted:
                yield key, at_top, val
            if at_top is True and key == "candidates" and isinstance(val, list):
                for item in val:
                    yield from key_places(item, wanted, "candidate")
            else:
                yield from key_places(val, wanted, False)


def same_repo(a, b):
    return a.split("/")[-2:] == b.split("/")[-2:]


def main_places(cwd):
    """(the place `cwd` has in the main folder its working tree was made from, whether it is there), then the same in the one
    that was made from, …; the nearest folder above it when it is not there. Raises NoMain (workdirs.made_from)."""
    seen = set()
    while True:
        step = workdirs.made_from(cwd)
        if step is None:
            return
        top, main = (os.path.realpath(d) for d in step)
        cwd = os.path.join(main, os.path.relpath(os.path.realpath(cwd), top))
        there = os.path.isdir(cwd)
        while not os.path.isdir(cwd):
            cwd = os.path.dirname(cwd)
        if main in seen:
            return
        seen.add(main)
        yield cwd, there


def local_below(folder, repo):
    """The nearest folder below `folder` whose configuration says `local` for the repository, or None. Not looked into: git
    directories and working trees of their own."""
    for here, dirs, files in os.walk(folder):
        dirs[:] = sorted(d for d in dirs if d != ".git" and not os.path.lexists(os.path.join(here, d, ".git")))
        if here != folder and any(os.path.lexists(os.path.join(here, name)) for name in CONFIG_FILES) and mode_at(here, repo)[0] == "local":
            return here
    return None


def no_upload_wanted(opts):
    """--no-upload yes, or attachments_mode of the configuration (#420). Raises Usage when it cannot be told."""
    if opts["--no-upload"] == "yes":
        return True
    mode, opts["config"] = mode_at(opts["--cwd"], opts["--repo"])
    try:
        for place, found in main_places(opts["--cwd"]):
            if mode == "local":
                break
            there, _ = mode_at(place, opts["--repo"])
            below = None if found or there == "local" else local_below(place, opts["--repo"])
            if below:   # a branch can have renamed the folder that has the setting
                raise Usage(f"the main folder has no {opts['--cwd']} and {MODE_KEY} is local in {below}, so it is not known whether "
                            "the files may be uploaded: say --no-upload yes, or name a folder that the main folder has with --cwd")
            if there == "local":
                print(f"ℹ attachments_mode is local in the main folder, at {place}: no upload from here either", file=sys.stderr)
            mode = there if there == "local" else mode or there
    except mainworktree.NoMain as why:
        if mode is None:
            raise Usage(f"no IDD configuration was found here, and the one of the main folder could not be asked whether the "
                        f"files may be uploaded: {why}")
    return mode == "local"


def tracked(folder, name):
    """Whether git tracks the file `name` below `folder`, or a link or a submodule on the way to it: then a commit brought it,
    not the user. In any letter case, as a file system can serve it (lib/configsource.py)."""
    parts = name.split("/")
    ways = {configsource.norm("/".join(parts[:k])) for k in range(1, len(parts) + 1)}
    rc, out, _ = workdirs.git(folder, "ls-files", "-z", "--", f":(icase){parts[0]}")
    return rc == 0 and any(configsource.norm(entry) in ways for entry in out.split("\0"))


def mode_at(cwd, repo):
    """(attachments_mode for the repository, the configuration) in effect in `cwd`; (None, None) when there is none. A
    configuration git tracks can come with somebody's pull request: it can say `local`, and it does not lift the `local`
    of a folder above it in the same working tree, nor hide the setting of a file beside it that ranks below it."""
    path = find_config("path", cwd)
    if path is None:
        return None, None   # find_config looked into the legacy .md files
    try:
        with open(path, encoding="utf-8-sig") as fh:
            conf = json.load(fh)
        for key, read, _ in key_places(conf, MODE_WORDS):
            if key != MODE_KEY or not read:
                raise Usage(f"nothing reads the key {key!r} where it stands in {path}: the setting is {MODE_KEY!r}, "
                            "at the top or in an entry of candidates")
        repo = repo.lower()
        places = [c for c in conf.get("candidates") or [] if "attachments_mode" in c
                  and same_repo(str(c.get("github_repo", "")).lower(), repo)] or [conf]
        modes = {place.get("attachments_mode", "release") for place in places}
    except (OSError, ValueError, AttributeError, TypeError) as exc:
        raise Usage(f"the IDD configuration {path} could not be read ({type(exc).__name__})")
    if not modes <= {"release", "local"}:
        raise Usage(f"attachments_mode in {path} is release or local")
    rank = [path.endswith("/" + name) for name in CONFIG_FILES].index(True)
    folder = path[:-len(CONFIG_FILES[rank])]
    theirs = "local" not in modes and tracked(folder, CONFIG_FILES[rank])
    if theirs or places == [conf] and MODE_KEY not in conf:
        for name in CONFIG_FILES[rank + 1:]:
            if os.path.lexists(folder + name):
                refuse_mode_in(folder + name, f"{CONFIG_FILES[rank]} is there and ranks above it")
    if theirs and os.path.realpath(workdirs.git(folder, "rev-parse", "--show-toplevel")[1] or folder) != os.path.realpath(folder):
        if mode_at(os.path.dirname(folder.rstrip("/")), repo)[0] == "local":
            print(f"ℹ attachments_mode is local above {path}, which git tracks: no upload", file=sys.stderr)
            return "local", conf
    return ("local" if "local" in modes else "release"), conf


def of_repo(opts):
    """find-idd-config.sh names OWNER/REPO, on the host gh asks for it, as the target in DIR."""
    here, repo = find_config("repo", opts["--cwd"]), opts["--repo"]
    return bool(here) and same_repo(here.lower(), repo.lower()) and host_of(here) == host_of(repo)


def setting_counts(opts):
    """Whether what the configuration of DIR says, or does not say, about an upload is said about OWNER/REPO."""
    if of_repo(opts):
        return True
    named = [val for _, _, val in key_places(opts.get("config"), ("githubrepo", "trackingupstream"))]
    if any(isinstance(val, str) and same_repo(val.lower(), opts["--repo"].lower()) for val in named):
        return True
    p = run([sys.executable, "-I", os.path.join(HERE, "baseline-tag.py"), "place", "--repo", opts["--repo"]], cwd=opts["--cwd"])
    return p.returncode == 0 and p.stdout.strip() == b"cwd"   # its origin is OWNER/REPO, whatever its configuration targets


def keep_here(opts, files):
    """Each file into the folder of the issue, through the one place that writes there. True when all of them are."""
    for f in files:
        p = run(["bash", os.path.join(HERE, "process-attachments.sh"), "register-local", opts["--issue"],
                 "--cwd", opts["--cwd"], "--file", os.path.abspath(f["path"]), "--name", f["name"],
                 "--source", f["desc"] or f["name"]])
        sys.stderr.write(p.stderr.decode("utf-8", "replace"))
        said = p.stdout.decode("utf-8", "replace").rstrip("\n").split("\t")
        if p.returncode != 0 or len(said) != 5 or said[0] != "local" or said[4] != f["sha"]:
            print(f"✗ {f['path']} was not kept, and nothing was uploaded. The files before it were copied; "
                  "the same call made again goes on from here.", file=sys.stderr)
            return False
        f.update(name=said[1], kept=said[2])
    return True


def is_private(repo):
    """True only when the repository answered that it is private. Not read, or anything else: False."""
    p = run(["bash", os.path.join(HERE, "lib", "gh-rest.sh"), "repo-view", "--repo", repo, "--json", "isPrivate"])
    if p.returncode != 0:
        return False
    return re.search(rb'"isPrivate"\s*:\s*true\b', p.stdout) is not None


def owned(repo):
    """True only when the account of this gh session is the OWNER of the repository."""
    parts = repo.split("/")
    cmd = ["gh", "api", "user", "--jq", ".login"] + (["--hostname", parts[0]] if len(parts) == 3 else [])
    p = run(cmd)
    return p.returncode == 0 and p.stdout.decode("utf-8", "replace").strip().lower() == parts[-2].lower()


def may_create(opts):
    return opts["--create-release"] == "yes" or owned(opts["--repo"])


def has_release(repo, rel):
    return run(["gh", "release", "view", rel, "--repo", repo]).returncode == 0


def asset_names(repo, rel):
    """The names of the assets the release has. None, with gh's reason on stderr, when they could not be read."""
    p = run(["gh", "release", "view", rel, "--repo", repo, "--json", "assets", "--jq", ".assets[].name"])
    if p.returncode != 0:
        sys.stderr.write(p.stderr.decode("utf-8", "replace"))
        return None
    return set(p.stdout.decode("utf-8", "replace").split())


def upload(opts, files):
    """0 or 1 as the exit status, or the reason of REASONS when the release went away since blockers() looked and may
    not be created: the permission is asked where the release is created, not only before."""
    repo, rel, number = opts["--repo"], opts["--release"], opts["--issue"]
    if not has_release(repo, rel):
        if not may_create(opts):
            return "new-release"
        # --prerelease is what keeps it out of releases/latest: with --latest=false alone GitHub still answers with it in
        # a repository that has no other release (#945). --latest needs gh 2.19.0
        made = run(["gh", "release", "create", rel, "--repo", repo, "--title", "Attachments",
                    "--notes", "Issue attachments and figures", "--prerelease", "--latest=false"])
        if made.returncode != 0:
            sys.stderr.write(made.stderr.decode("utf-8", "replace"))
            print(f"✗ could not create the release {rel} on {repo}", file=sys.stderr)
            return 1
    for f in files:
        name, n = f["name"], f["idx"]
        for _ in range(UPLOAD_TRIES):
            taken = asset_names(repo, rel)
            if taken is None:   # not "no asset": the name could be one that is there
                print(f"✗ the assets of the release {rel} on {repo} could not be listed: {name} and the files after "
                      "it were not uploaded", file=sys.stderr)
                return 1
            while name in taken:   # never overwrite an asset that is already there
                name = f"issue_{number}_{f['stem']}_{n:03d}.{f['ext']}"
                n += 1
            if name != f["name"]:
                print(f"note: asset name collision — uploading as {name} instead", file=sys.stderr)
            # `gh release upload FILE#TEXT` sets a display label, not the asset name: the asset takes the basename
            # of the file on disk. So a copy under the wanted name is what gets uploaded. No --clobber: gh refuses
            # a name that was taken since the list was read, and the next turn of this loop takes another one.
            staging = tempfile.mkdtemp(prefix="idd-attach-")
            try:
                shutil.copyfile(f["path"], os.path.join(staging, name))
                up = run(["gh", "release", "upload", rel, os.path.join(staging, name), "--repo", repo])
            finally:
                shutil.rmtree(staging, ignore_errors=True)
            if up.returncode == 0 or b"already exists" not in up.stderr:
                break
        if up.returncode != 0:
            sys.stderr.write(up.stderr.decode("utf-8", "replace"))
            print(f"✗ upload failed: {name}", file=sys.stderr)
            return 1
        path = "/".join(repo.split("/")[-2:])
        print(f"uploaded\t{name}\thttps://{host_of(repo)}/{path}/releases/download/{rel}/{name}")
    return 0


def blockers(opts):
    """Why the files may not be uploaded, the reasons of the docstring in their order. Empty: upload, or keep here.
    Without --check the first one is enough, and nothing is asked for the others."""
    repo, why = opts["--repo"], []
    if opts["--scrub-level"] not in ("warn", "light"):
        return ["no-write-access"]
    if opts["no upload"]:
        return [] if of_repo(opts) else ["other-repo"]
    if cloudsession.is_cloud():
        return ["cloud-session"]
    if opts["--public-policy"] == "skip" and not setting_counts(opts):
        why.append("mode-unknown")
    if (not why or opts.get("--check")) and opts["--public-policy"] == "skip" and not is_private(repo):
        why.append("public-repo")
    if (not why or opts.get("--check")) and not has_release(repo, opts["--release"]) and not may_create(opts):
        why.append("new-release")
    return why


def block(files, reason):
    rows = "\n".join(f"| `{f['name']}` | {f['size']} | `{f['sha']}` |" for f in files)
    return (f"{MARK_OPEN}\n### Attachments not uploaded（未上傳的附件）\n\n{REASONS[reason]}\n\n"
            f"| File | Bytes | SHA-256 |\n|---|---|---|\n{rows}\n{MARK_CLOSE}")


OTHER_PYTHON = """import json, sys
sys.path.insert(0, sys.argv[1])
from current_status_splice import add_above
print(json.dumps(add_above(*json.load(sys.stdin))))"""


def above_status(body, text):
    """add_above. Without a `## Current Status` line there is no such place, and the Markdown parser is not needed. This
    python3 can lack it, one at the front of PATH from a project's .venv/bin for example: then the first later one on PATH
    that has it is asked, as gh-egress.sh does (#580). Raises ImportError when none has."""
    if not re.search(r"(?m)^## Current Status\r?$", body):
        return None
    try:
        return add_above(body, text)
    except ImportError:
        for folder in os.environ.get("PATH", "").split(os.pathsep):
            other = os.path.join(folder, "python3")
            if os.path.isabs(folder) and os.path.isfile(other) and os.access(other, os.X_OK):
                p = run([other, "-I", "-c", OTHER_PYTHON, os.path.join(HERE, "lib")], input=json.dumps([body, text]).encode())
                if p.returncode == 0:
                    return json.loads(p.stdout)
        raise


def record_in_body(opts, make, marks):
    """make(body) is the text for the body; an earlier one, between the marks, is replaced. It goes above the Current
    Status block: the next idd-update writes that block again and takes away what stands below its heading (#350)."""
    repo, number = opts["--repo"], opts["--issue"]
    got = run(["bash", os.path.join(HERE, "lib", "gh-rest.sh"), "issue-view", number, "--repo", repo, "--json", "body"])
    if got.returncode != 0:
        sys.stderr.write(got.stderr.decode("utf-8", "replace"))
        return False
    try:
        body = json.loads(got.stdout.decode("utf-8")).get("body") or ""
    except (ValueError, AttributeError):
        return False
    text = make(body)
    a, b = body.find(marks[0]), body.find(marks[1])
    try:
        if 0 <= a < b:   # a list from an earlier run of this step: replaced, not repeated
            new = body[:a] + text + body[b + len(marks[1]):]
            if above_status(body[:a], text) is not None:   # that one stands below Current Status: it moves
                new = above_status(body[:a].rstrip("\r\n") + "\n\n" + body[b + len(marks[1]):].lstrip("\r\n"), text) or new
        else:
            new = above_status(body, text) or body.rstrip("\n") + "\n\n" + text + "\n"
    except ImportError:
        print("attach-upload: no python3 on PATH has markdown-it-py (scripts/requirements-egress.txt)", file=sys.stderr)
        return False
    level = opts["--scrub-level"] if opts["--scrub-level"] in ("warn", "light") else "enforce"
    fd, path = tempfile.mkstemp(prefix="idd-attach-body-", suffix=".md")   # mode 0600
    keep = False
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(new)
        cmd = ["bash", os.path.join(HERE, "gh-egress.sh"), "edit", number, "--repo", repo, "--body-file", path,
               "--scrub-attested", level]
        if opts.get("--mention-attested"):
            cmd.append(f"--mention-attested={opts['--mention-attested']}")
        if opts.get("--email-attested"):
            cmd.append(f"--email-attested={opts['--email-attested']}")
        if opts.get("--shown"):
            cmd.append(f"--shown={opts['--shown']}")
        sent = run(cmd)
        keep = sent.returncode != 0 and cloudsession.is_cloud()   # held back there (#778): the list must not be lost with it
    finally:
        if not keep:
            os.unlink(path)
    if sent.returncode != 0:
        sys.stderr.write(sent.stderr.decode("utf-8", "replace"))
        if keep:
            print(f"  The text is kept in {path}. When a digest was printed above and a person attends: show them the whole of "
                  "that file, and after they agree make the same call again with --shown and that digest.", file=sys.stderr)
        return False
    return True


def record(opts, make, marks):
    """The list or the table where the caller wants it. Where it is, for the message; None when the body was not changed."""
    if opts.get("--record-file"):
        with open(opts["--record-file"], "w", encoding="utf-8") as fh:
            fh.write(make("") + "\n")
        return f"the list is in {opts['--record-file']}"
    if record_in_body(opts, make, marks):
        return f"the list was added to the body of #{opts['--issue']}"
    return None


def table(files, number):
    """The table of the files kept here, with the rows the body has already."""
    new = list(dict.fromkeys((f["name"], f["sha"]) for f in files))

    def make(body):
        a, b = body.find(local.MARK_OPEN), body.find(local.MARK_CLOSE)
        old = local.read(body[a:b], number)[0] if 0 <= a < b else []
        return local.block([row for row in dict.fromkeys(old) if row not in new] + new, number)
    return make


def main(argv):
    try:
        opts, files = parse(argv)
        opts["no upload"] = bool(files) and no_upload_wanted(opts)
        why = blockers(opts) if files else []
    except Usage as exc:
        print(f"attach-upload: {exc}. Nothing was done.\n"
              "usage: attach-upload.py --repo OWNER/REPO --issue N --scrub-level LEVEL [--release NAME] "
              "[--public-policy upload|skip] [--create-release own|yes] [--record-file PATH] [--mention-attested LOGINS] "
              "[--email-attested ADDRESSES] [--shown DIGEST] [--no-upload yes|no] [--cwd DIR] [--check] [--file PATH [--desc TEXT]]...", file=sys.stderr)
        return 2
    if opts.get("--check"):
        word = ("nothing" if not files else "local" if not why and opts["no upload"] else "upload" if not why
                else "not-uploaded" if why[0] in ("no-write-access", "other-repo", "cloud-session") else "ask")
        print(f"plan\t{word}\t{','.join(why)}")
        return 0
    if not files:
        print("ℹ no attachment: nothing to upload, gh was not called", file=sys.stderr)
        return 0
    describe(files, opts["--issue"])

    if not why and opts["no upload"]:
        if not keep_here(opts, files):
            return 1
        where = record(opts, table(files, opts["--issue"]), (local.MARK_OPEN, local.MARK_CLOSE))
        if where is None:
            print(f"✗ the files were kept in {local.folder(opts['--issue'])}, and the table could not be written to the body of "
                  f"#{opts['--issue']} on {opts['--repo']}. Nothing on the issue says the files exist. "
                  "The same call made again adds no second copy.", file=sys.stderr)
            return 1
        print(f"ℹ {len(files)} attachment(s) kept in {local.folder(opts['--issue'])}, not uploaded to {opts['--repo']}; "
              f"{where}. No release was touched.", file=sys.stderr)
        for f in files:
            print(f"local\t{f['name']}\t{f['kept']}\t{f['size']}\t{f['sha']}")
        return 0

    reason = why[0] if why else upload(opts, files)
    if reason not in REASONS:
        return reason

    where = record(opts, lambda body: block(files, reason), (MARK_OPEN, MARK_CLOSE))
    if where is None:
        print(f"✗ the files were not uploaded, and the list could not be written to the body of "
              f"#{opts['--issue']} on {opts['--repo']}. Nothing on the issue says the files exist.", file=sys.stderr)
        for f in files:
            print(f"   {f['name']}  ←  {f['path']}", file=sys.stderr)
        return 1
    why = {"no-write-access": "no write access to the repository (scrub level is not warn or light)",
           "other-repo": "no upload is wanted, and the working directory is not of that repository",
           "cloud-session": "a cloud session uploads no attachment, and the files are in this container only",
           "mode-unknown": "the working directory is no clone of that repository and its configuration does not name it, so "
                           "it is not known whether the files may be uploaded, and --public-policy is skip",
           "public-repo": "the repository is public or could not be read, and --public-policy is skip",
           "new-release": f"it has no release {opts['--release']!r} and does not belong to this account, and "
                          "--create-release is own"}[reason]
    print(f"ℹ {len(files)} attachment(s) not uploaded to {opts['--repo']}: {why}; {where}. No release was touched.",
          file=sys.stderr)
    for f in files:
        print(f"   {f['name']}  ←  {f['path']}", file=sys.stderr)
        print(f"not-uploaded\t{f['name']}\t{f['size']}\t{f['sha']}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
