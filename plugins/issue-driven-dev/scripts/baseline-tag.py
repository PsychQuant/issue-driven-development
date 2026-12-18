#!/usr/bin/env python3
"""baseline-tag.py — where idd-issue's baseline tag is made, and making it on another repository (#645).

Step 3.6 of idd-issue tags `idd-<N>-baseline` with `git tag` and `git push` in the current directory. With
`--target <owner/repo>` the issue can be in another repository than the clone the command runs in; the tag then
landed in the wrong repository, under the number of an issue that repository does not have, and the repository
of the issue got none.

Usage:
    baseline-tag.py place  --repo R [--remote NAME]
    baseline-tag.py remote --repo R --tag TAG

R is the repository of the issue: OWNER/REPO, HOST/OWNER/REPO or a repository URL (gh_rest.split_repo).

place — prints one word and exits 0:
    cwd   the current directory is inside a git work tree, and every destination of the remote NAME names R
    api   every other case. Only these, and each is `api`: the directory is not inside a git work tree; there
          is no remote NAME, or it has no URL; a destination is not the URL of a repository on a GitHub host; a
          destination names another repository or another host; NAME begins with `-` or is empty.
  NAME is the remote Step 3.6 fetches from and pushes to (`auto_tag.push_remote`; `origin` when not given). Its
  destinations are the URL written for it (`remote.NAME.url`, what a fetch reads) and every push URL written
  for it (`remote.NAME.pushurl`, where a push goes instead when one is set). Comparing `origin` alone tagged
  another repository when the push remote was not origin, or when origin pushed somewhere else than it fetched
  from. Each is compared with R without regard to letter case and with or without `.git`. A bare OWNER/REPO is on gh's default host (GH_HOST, else github.com).
  Exit 2 on a usage error, with nothing on stdout: the caller then makes no tag at all.

remote — makes TAG in R through the REST API, on the commit R's default branch points to now. Nothing is
  written in the current directory and nothing is pushed.
    exit 0, stdout one line: the tag was made, or it already exists in R (idempotent: it is left as it is)
    exit 1, stderr the reason: the tag could not be made (no permission, R unreachable, a bad tag name, …)
    exit 2: usage error
  The steps: is `refs/tags/TAG` there already → R's default branch → the commit of that branch → create the ref.
  A name that comes from GitHub enters the request path encoded.

Test override: IDD_GH_BIN (gh_rest.gh_bin).
"""
import argparse
import os
import re
import sys
import urllib.parse

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "lib"))
import gh_rest  # noqa: E402
import ghread  # noqa: E402

TAG_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._/-]*")
SHA_RE = re.compile(r"[0-9a-f]{40}([0-9a-f]{24})?")


class Fail(Exception):
    pass


def default_host():
    return gh_rest._host(os.environ.get("GH_HOST") or "github.com")


def destinations(name):
    """The URLs written for remote `name` of the work tree the current directory is in — the one a fetch reads,
    then every push URL — or None when there is no work tree, no such remote, or a value cannot be read."""
    if not name or name.startswith("-") or any(ch.isspace() for ch in name):
        return None
    try:
        rc, out, _ = ghread.run_cmd(["git", "rev-parse", "--is-inside-work-tree"])
        if rc != 0 or out.strip() != "true":
            return None
        rc, out, _ = ghread.run_cmd(["git", "config", "--get-all", f"remote.{name}.url"])
        urls = [l.strip() for l in out.splitlines()] if rc == 0 else []
        if len(urls) != 1 or not urls[0]:
            return None   # no URL, or several: which one a fetch reads is not this script's guess
        rc, out, _ = ghread.run_cmd(["git", "config", "--get-all", f"remote.{name}.pushurl"])
    except ghread.Stop:
        return None
    if rc not in (0, 1):   # 1: no pushurl is set
        return None
    pushes = [l.strip() for l in out.splitlines()] if rc == 0 else []
    if any(not p for p in pushes):
        return None
    return urls + pushes


def place(a):
    host, repo = gh_rest.split_repo(a.repo)
    urls = destinations(a.remote)

    def names_repo(url):
        parsed = gh_rest.parse_repo_url(url)
        if not parsed:
            return False
        url_host = gh_rest._ssh_host(parsed[0]) if parsed[2] else parsed[0]
        return parsed[1].lower() == repo.lower() and url_host == (host or default_host())

    print("cwd" if urls and all(names_repo(u) for u in urls) else "api")
    return 0


def get(path, host, what, subj):
    """Parsed JSON of a GET, None on HTTP 404, Fail on anything else."""
    try:
        return gh_rest.api(path, host, what, subj)
    except gh_rest.GhError as exc:
        if "HTTP 404" in str(exc):
            return None
        raise Fail(str(exc))


def valid_tag(tag):
    return bool(TAG_RE.fullmatch(tag)) and ".." not in tag and "//" not in tag and not tag.endswith(("/", ".", ".lock"))


def remote(a):
    host, repo = gh_rest.split_repo(a.repo)
    tag = a.tag
    if not valid_tag(tag):
        raise Fail(f"'{tag}' is not a tag name this script sends (letters, digits, . _ / -)")
    quote = lambda name: urllib.parse.quote(name, safe="/")   # noqa: E731 — a ref name keeps its slashes
    if get(f"repos/{repo}/git/ref/tags/{quote(tag)}", host, f"the lookup of tag {tag}", repo) is not None:
        print(f"→ {tag} already exists in {repo} — skip (idempotent)")
        return 0
    info = get(f"repos/{repo}", host, f"reading {repo}", repo)
    branch = info.get("default_branch") if isinstance(info, dict) else None
    if not isinstance(branch, str) or not branch:
        raise Fail(f"could not read the default branch of {repo}")
    ref = get(f"repos/{repo}/git/ref/heads/{quote(branch)}", host, f"reading {branch} of {repo}", repo)
    sha = ((ref or {}).get("object") or {}).get("sha") if isinstance(ref, dict) else None
    if not isinstance(sha, str) or not SHA_RE.fullmatch(sha):
        raise Fail(f"could not read the commit of {branch} in {repo}")
    try:
        r = gh_rest.run_gh(["api", "-X", "POST", f"repos/{repo}/git/refs", "-f", f"ref=refs/tags/{tag}",
                            "-f", f"sha={sha}"] + (["--hostname", host] if host else []))
    except gh_rest.GhError as exc:
        raise Fail(str(exc))
    if r.returncode != 0:
        err = (r.stderr or "").strip()
        if "HTTP 422" in err and "already exists" in err.lower():   # made by someone else since the lookup
            print(f"→ {tag} already exists in {repo} — skip (idempotent)")
            return 0
        raise Fail(f"creating {tag} in {repo} failed: {(err.splitlines() or [f'gh exited {r.returncode}'])[0]}")
    print(f"→ tagged {tag} at {repo}@{branch} ({sha}) through the API — no tag in this directory, nothing pushed")
    return 0


class _Parser(argparse.ArgumentParser):
    def error(self, message):
        raise gh_rest.UsageError(message)


def main(argv):
    p = _Parser(prog="baseline-tag.py", allow_abbrev=False)
    sub = p.add_subparsers(dest="cmd", parser_class=_Parser)
    for name, fn in (("place", place), ("remote", remote)):
        s = sub.add_parser(name, allow_abbrev=False)
        s.add_argument("--repo", required=True)
        if name == "remote":
            s.add_argument("--tag", required=True)
        else:
            s.add_argument("--remote", default="origin")
        s.set_defaults(fn=fn)
    try:
        a = p.parse_args(argv)
        if not getattr(a, "fn", None):
            raise gh_rest.UsageError("missing subcommand (place | remote)")
        if not a.repo:
            raise gh_rest.UsageError("--repo is empty")
        return a.fn(a)
    except gh_rest.UsageError as exc:
        print(f"baseline-tag: {exc}", file=sys.stderr)
        return 2
    except Fail as exc:
        print(f"baseline-tag: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
