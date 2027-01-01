#!/usr/bin/env python3
"""marketplace-pins.py — does every plugin of marketplace.json install a released version? (#998)

Usage: marketplace-pins.py check [--repo-root DIR] [--file-urls]

  --repo-root  the repository, by default the one this file is in
  --file-urls  accept file:// urls as well: only the suite marketplace-pins needs it

A plugin whose `source` is a path, or names neither a tag nor a commit, installs whatever the default branch holds at that
moment. An entry of .claude-plugin/marketplace.json is right when

  - its `source` is a git-subdir with an https url, the path of the plugin, and exactly one of `ref` and `sha`;
  - `ref` is the release tag `<name>-v<version>`, and no branch has that name (Claude Code would install the branch);
  - `sha`, for a version that was released without a tag, is the full id of the commit that set this version, and the
    repository has no release tag of it: none of its parents has the version. A later commit can hold the same version
    number and other files, and so can a merge of the default branch into a pull request;
  - the tag or the commit is in the history of the default branch, and plugin.json there has the name and version of the entry.

plugin.json on the branch itself is not read: it may already have the version that is released next.

All of it is asked of the url, as Claude Code does, not of the local clone: a tag that was not pushed is there for nobody
else. So this needs the network.

Prints one line for each entry, separated by tabs: `ok`, name, version, tag or commit; `wrong`, name, reason; `unknown`,
name, reason (the repository could not be read, so nothing is known about the entry).
Exit code: 0 every entry is ok; 1 an entry is wrong; 2 none is wrong, but one is unknown, or marketplace.json could not be
read, or the command was called with other arguments.
"""
import argparse
import json
import os
import posixpath
import re
import subprocess
import sys
import tempfile

TIMEOUT = 30   # seconds for one question to the server; an entry asks three or four
# A hook of git sets these. They would lead git to the repository of the hook.
ELSEWHERE = ('GIT_DIR', 'GIT_WORK_TREE', 'GIT_COMMON_DIR', 'GIT_OBJECT_DIRECTORY', 'GIT_NAMESPACE', 'GIT_INDEX_FILE')


class Wrong(Exception):
    """The entry does not install a released version."""


class Unknown(Exception):
    """The repository of the entry could not be read."""


def plain(text):
    """The text with everything that a terminal or a CI log would act on written out."""
    return ''.join(c if c.isprintable() else f'\\u{ord(c):04x}' for c in str(text))


def git(store, *args):
    env = {k: v for k, v in os.environ.items() if k not in ELSEWHERE}
    env.update(GIT_TERMINAL_PROMPT='0', LC_ALL='C')
    try:
        return subprocess.run(['git', '--git-dir', store, *args], env=env, stdin=subprocess.DEVNULL, capture_output=True,
                              encoding='utf-8', errors='replace', timeout=TIMEOUT)
    except subprocess.TimeoutExpired:
        raise Unknown(f'git {args[0]} did not finish in {TIMEOUT} s') from None


def asked(store, what, *args):
    """What git answers. Raises Unknown when it cannot."""
    run = git(store, *args)
    if run.returncode != 0:
        raise Unknown(f'{what}: {(run.stderr.strip().splitlines() or [f"git exit code {run.returncode}"])[-1]}')
    return run.stdout


def parts(entry, version, file_urls):
    """The url, the path, the release tag and the sha of an entry (None when it names the tag)."""
    source = entry.get('source')
    if isinstance(source, str):
        raise Wrong('source is a path, so it installs the default branch')
    if not isinstance(source, dict) or source.get('source') != 'git-subdir':
        raise Wrong('source is not a git-subdir')
    url, path, ref, sha = (source.get(k) for k in ('url', 'path', 'ref', 'sha'))
    if ('ref' in source) == ('sha' in source):   # a null counts: Claude Code refuses it
        raise Wrong('source needs exactly one of ref and sha')
    if not isinstance(url, str) or not re.match(r'(https|file)://[!-~]+\Z' if file_urls else r'https://[!-~]+\Z', url):
        raise Wrong('url is not an https url')
    path = path.rstrip('/') if isinstance(path, str) else '.'
    last, path = posixpath.basename(path), posixpath.normpath(path)   # plugins/p/ and ./plugins/p are plugins/p
    # Claude Code takes plugins/p/. and installs only the files directly in it, without the skills
    if last in ('', '.', '..') or path == '.' or path.startswith(('/', '..')) or not path.isprintable():
        raise Wrong('path is not a directory inside the repository')
    tag = f"{entry['name']}-v{version}"
    if 'ref' in source and ref != tag:
        raise Wrong(f'ref is {ref}, the release tag of {version} is {tag}')
    if 'sha' in source and not (isinstance(sha, str) and re.match(r'[0-9a-f]{40}\Z', sha)):
        raise Wrong('sha is not a full commit id')
    return url, path, tag, sha


def manifest(store, commit, path):
    """The name and version in plugin.json of a commit; None when it has no such file."""
    row = asked(store, f'{commit} could not be read', 'ls-tree', commit, '--', f'{path}/.claude-plugin/plugin.json').split()
    if not row:
        return None
    text = asked(store, f'plugin.json of {commit} could not be read', 'cat-file', 'blob', row[2])
    try:
        plugin = json.loads(text)
        return plugin['name'], plugin['version']
    except (ValueError, TypeError, KeyError, RecursionError):
        return None, None


def check(entry, root, file_urls):
    """The tag or commit the entry installs. Raises Wrong or Unknown."""
    version = entry.get('version')
    if not isinstance(version, str) or not version:
        raise Wrong('the entry has no version')
    url, path, tag, sha = parts(entry, version, file_urls)
    with tempfile.TemporaryDirectory(dir=root) as store:
        asked(store, 'git init', 'init', '--quiet', '--bare', '--object-format=sha1')   # whatever the default is here
        asked(store, 'git remote', 'remote', 'add', 'origin', url)
        refs = {}
        for line in asked(store, f'{url} could not be read', 'ls-remote', 'origin').splitlines():
            refs.setdefault(*reversed(line.split('\t', 1)))
        commit = refs.get(f'refs/tags/{tag}^{{}}') or refs.get(f'refs/tags/{tag}')   # ^{}: the commit of an annotated tag
        if sha is None:
            if commit is None:
                raise Wrong(f'the tag {tag} is not in {url}')
            if f'refs/heads/{tag}' in refs:
                raise Wrong(f'{url} has a branch named {tag} beside the tag, and Claude Code installs the branch')
        elif commit is not None:
            raise Wrong(f'{version} has the release tag {tag}: name it as ref, not sha')
        name = tag if sha is None else sha
        # the commits and folders of the default branch; the two files that are read come when they are asked for
        asked(store, f'{url} could not be fetched', 'fetch', '--quiet', '--no-tags', '--filter=blob:none', 'origin',
              'HEAD:refs/heads/default')
        history = asked(store, 'the history could not be read', 'rev-list', '--parents', 'refs/heads/default')
        parents = {line.split()[0]: line.split()[1:] for line in history.splitlines()}
        commit = commit if sha is None else sha
        if commit not in parents:
            raise Wrong(f'{name} is not in the history of the default branch of {url}')
        there = manifest(store, commit, path)
        if there is None:
            raise Wrong(f'{name} has no {path}/.claude-plugin/plugin.json')
        if there != (entry['name'], version):
            raise Wrong(f'{name} holds {there[0]} {there[1]}, the entry says {entry["name"]} {version}')
        if sha is not None and any(manifest(store, parent, path) == there for parent in parents[sha]):
            raise Wrong(f'{sha} is not the commit that set {version}: the one before it has that version already')
        return name


def main():
    parser = argparse.ArgumentParser(add_help=False)
    parser.add_argument('command', choices=['check'])
    parser.add_argument('--repo-root', default=os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
    parser.add_argument('--file-urls', action='store_true')
    args = parser.parse_args()
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(errors='backslashreplace')   # a terminal without the letters of a name is no answer about it
    path = os.path.join(args.repo_root, '.claude-plugin', 'marketplace.json')
    try:
        with open(path, encoding='utf-8') as f:
            entries = json.load(f)['plugins']
        names = [entry['name'] for entry in entries]
        if not names or not all(isinstance(n, str) and re.match(r'[A-Za-z0-9_.-]+\Z', n) for n in names):
            raise ValueError('no plugin, or a plugin without a name')
    except (OSError, ValueError, TypeError, KeyError, RecursionError) as e:
        print(f'marketplace-pins: {plain(path)} could not be read: {plain(e)}', file=sys.stderr)
        return 2
    answers = set()
    with tempfile.TemporaryDirectory() as root:
        for entry in entries:
            try:
                row = ('ok', entry['name'], entry.get('version'), check(entry, root, args.file_urls))
            except Wrong as e:
                row = ('wrong', entry['name'], e)
            except (Unknown, OSError, ValueError) as e:   # the last two: git is not there, or an argument it cannot take
                row = ('unknown', entry['name'], e)
            answers.add(row[0])
            print('\t'.join(map(plain, row)), flush=True)
    return 1 if 'wrong' in answers else 2 if 'unknown' in answers else 0


if __name__ == '__main__':
    sys.exit(main())
