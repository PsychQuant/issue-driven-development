#!/usr/bin/env python3
"""origin-repo.py — is the `origin` of this clone the repository an issue lives in? (#494)

`idd-close` Step 1.55 and Step 1.57 fetch the default branch from `origin`. They used to take that branch's NAME
from `gh repo view <GITHUB_REPO>`. With `--repo`, a config that points at another repository, or a separate code
repository, `origin` and GITHUB_REPO are two repositories: the name of one was fetched from the other.

usage:
  origin-repo.py --cwd DIR --repo R         which repository origin is, compared with R
  origin-repo.py default-branch --cwd DIR   the branch origin's HEAD points at

R is OWNER/REPO, HOST/OWNER/REPO or a repository URL (gh_rest.split_repo).

Comparison — stdout is one line, only these three, exit 0. No fourth is inferred:
  same                      origin has a fetch URL and every one names R (letter case aside; `.git` or not)
  other HOST/OWNER/REPO     every fetch URL reads as a repository and at least one is not R; the first such one is
                            printed, as host and name only (a URL can hold a credential and is never printed)
  unknown                   there is no origin, or a URL does not read as HOST/OWNER/REPO (a local path, a URL
                            with more path parts). The caller keeps what it did before. In a cloud session a URL of its git proxy
                            (127.0.0.1 or localhost, .../OWNER/REPO) reads as github.com (#779).
A bare OWNER/REPO has no host: then only the names are compared.

default-branch — stdout is the branch name, exit 0; exit 1 with nothing on stdout when it cannot be read (no
origin, the remote does not answer, HEAD is not a branch there, or the name is not a branch name).

Exit 2: a usage error. Under the test suite (IDD_CLOSE_STAGE_TEST=1) an absolute local path stands for a URL of
github.com, its last two names for OWNER/REPO, as in ghread.origin_mismatch.
"""
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "lib"))
import cloudsession  # noqa: E402
import gh_rest  # noqa: E402
import ghread   # noqa: E402


def git(cwd, *args):
    try:
        p = subprocess.run(["git", "-C", cwd, *args], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=60)
    except (OSError, subprocess.SubprocessError):
        return None
    return p.stdout.decode("utf-8", "replace") if p.returncode == 0 else None


def repo_of(url):
    """(host, 'OWNER/REPO') of one URL of a remote, or None."""
    if ghread.TEST and url.startswith("/"):
        m = re.search(r"([^/]+/[^/]+?)(?:\.git)?/?$", url)
        return ("github.com", m.group(1)) if m else None
    if cloudsession.is_cloud():   # the git proxy of a cloud session stands for github.com, as in idd_cloud_origin_check (#779)
        m = re.fullmatch(r"https?://(?:[^/@]*@)?(?:127\.0\.0\.1|localhost)(?::[0-9]+)?/(?:[^?#]*/)?([^/?#]+/[^/?#]+?)(?:\.git)?/?", url, re.I)
        if m:
            got = gh_rest.parse_repo_url("https://github.com/" + m.group(1))
            return got and got[:2]
    got = gh_rest.parse_repo_url(url)
    if not got:
        return None
    host, name, over_ssh = got
    return (gh_rest._ssh_host(host) if over_ssh else host), name


def compare(cwd, spec):
    want_host, want = gh_rest.split_repo(spec)
    out = git(cwd, "remote", "get-url", "--all", "origin")
    urls = [u.strip() for u in (out or "").splitlines() if u.strip()]
    if not urls:
        return "unknown"
    found = [repo_of(u) for u in urls]
    if any(f is None for f in found):
        return "unknown"
    for host, name in found:
        if name.lower() != want.lower() or (want_host and host.lower() != want_host.lower()):
            return f"other {host}/{name}"
    return "same"


def default_branch(cwd):
    out = git(cwd, "ls-remote", "--symref", "origin", "HEAD")
    for line in (out or "").splitlines():
        m = re.fullmatch(r"ref: refs/heads/(\S+)\tHEAD", line)
        if not m:
            continue
        name = m.group(1)
        ok = git(cwd, "check-ref-format", "--branch", name)
        if ok is not None and ok.strip() == name and not name.startswith("-"):
            return name
        return None
    return None


def usage(msg):
    print(f"origin-repo: {msg}\nusage: origin-repo.py --cwd DIR --repo R | origin-repo.py default-branch --cwd DIR",
          file=sys.stderr)
    return 2


def main(argv):
    sub = None
    if argv and argv[0] == "default-branch":
        sub, argv = argv[0], argv[1:]
    allowed = {"--cwd"} if sub else {"--cwd", "--repo"}
    opts, i = {}, 0
    while i < len(argv):
        key = argv[i]
        if key not in allowed:
            return usage(f"unknown argument {key!r}")
        if key in opts:
            return usage(f"{key} given twice")
        if i + 1 >= len(argv) or argv[i + 1] == "":
            return usage(f"{key} needs a value")
        opts[key] = argv[i + 1]
        i += 2
    missing = sorted(allowed - set(opts))
    if missing:
        return usage(f"missing {', '.join(missing)}")
    if not os.path.isdir(opts["--cwd"]):
        return usage(f"--cwd is not a directory")
    if sub:
        name = default_branch(opts["--cwd"])
        if name is None:
            return 1
        print(name)
        return 0
    try:
        print(compare(opts["--cwd"], opts["--repo"]))
    except gh_rest.UsageError as exc:
        return usage(str(exc))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
