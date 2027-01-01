#!/usr/bin/env python3
"""marketplace-pins.py — does every plugin of marketplace.json install a released version? (#998)

Usage: marketplace-pins.py check [--repo-root DIR]      DIR: the repository, by default the one this file is in

A plugin whose `source` is a path, or names no tag, installs whatever the default branch holds at that moment. An entry
of DIR/.claude-plugin/marketplace.json is right when

  - its `source` is a git-subdir with an https url, the path of the plugin, and exactly one of `ref` and `sha`;
  - `ref` is the release tag `<name>-v<version>`, or `sha` is a full commit id (a version that was released without a tag);
  - that tag or commit is in the repository of the url, and plugin.json there has the name and the version of the entry.

plugin.json on the branch is not read: it may already have the version that is released next.

The last point is asked of the url itself, as Claude Code does, not of the local clone: a tag that was not pushed is not
there for anyone else. So this needs the network (a `file://` url does not; the suite marketplace-pins uses one).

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

TIMEOUT = 120
# A hook of git sets these. They would lead git to the repository of the hook.
ELSEWHERE = ('GIT_DIR', 'GIT_WORK_TREE', 'GIT_COMMON_DIR', 'GIT_OBJECT_DIRECTORY', 'GIT_NAMESPACE')


class Wrong(Exception):
    """The entry does not install a released version."""


class Unknown(Exception):
    """The repository of the entry could not be read."""


def git(store, *args):
    env = {k: v for k, v in os.environ.items() if k not in ELSEWHERE}
    env.update(GIT_TERMINAL_PROMPT='0', LC_ALL='C')
    try:
        return subprocess.run(['git', '-C', store, *args], env=env, stdin=subprocess.DEVNULL, capture_output=True,
                              encoding='utf-8', errors='replace', timeout=TIMEOUT)
    except subprocess.TimeoutExpired:
        raise Unknown(f'git {args[0]} did not finish in {TIMEOUT} s') from None


def last_line(run):
    return (run.stderr.strip().splitlines() or [f'git exit code {run.returncode}'])[-1]


def pin(entry, version):
    """The url, the path and the ref to fetch, as the entry names them."""
    source = entry.get('source')
    if isinstance(source, str):
        raise Wrong('source is a path, so it installs the default branch')
    if not isinstance(source, dict) or source.get('source') != 'git-subdir':
        raise Wrong('source is not a git-subdir')
    url, path, ref, sha = (source.get(k) for k in ('url', 'path', 'ref', 'sha'))
    if not isinstance(url, str) or not re.match(r'(https|file)://[^\s]+\Z', url):
        raise Wrong('url is not an https url')
    if not isinstance(path, str) or path in ('', '.') or posixpath.normpath(path) != path or path.startswith(('/', '..')):
        raise Wrong('path is not a directory inside the repository')
    if (ref is None) == (sha is None):
        raise Wrong('source needs exactly one of ref and sha')
    if sha is not None:
        if not isinstance(sha, str) or not re.match(r'[0-9a-f]{40}\Z', sha):
            raise Wrong('sha is not a full commit id')
        return url, path, sha
    tag = f"{entry['name']}-v{version}"
    if ref != tag:
        raise Wrong(f'ref is {ref}, the release tag of {version} is {tag}')
    return url, path, f'refs/tags/{tag}'


def check(entry, store):
    """The tag or commit the entry installs. Raises Wrong or Unknown."""
    version = entry.get('version')
    if not isinstance(version, str) or not version:
        raise Wrong('the entry has no version')
    url, path, want = pin(entry, version)
    refs = git(store, 'ls-remote', '--', url)
    if refs.returncode != 0:
        raise Unknown(f'{url} could not be read: {last_line(refs)}')
    short = want.removeprefix('refs/tags/')
    if short != want and want not in (line.split('\t')[-1] for line in refs.stdout.splitlines()):
        raise Wrong(f'the tag {short} is not in {url}')
    got = git(store, 'fetch', '--quiet', '--depth', '1', '--no-tags', '--', url, want)
    if got.returncode != 0:
        if 'not our ref' in got.stderr:
            raise Wrong(f'the commit {short} is not in {url}')
        raise Unknown(f'{short} could not be fetched: {last_line(got)}')
    manifest = git(store, 'show', f'FETCH_HEAD:{path}/.claude-plugin/plugin.json')
    if manifest.returncode != 0:
        raise Wrong(f'{short} has no {path}/.claude-plugin/plugin.json')
    try:
        plugin = json.loads(manifest.stdout)
        there = (plugin['name'], plugin['version'])
    except (ValueError, TypeError, KeyError):
        raise Wrong(f'{path}/.claude-plugin/plugin.json of {short} has no name and version') from None
    if there != (entry['name'], version):
        raise Wrong(f'{short} holds {there[0]} {there[1]}, the entry says {version}')
    return short


def main():
    parser = argparse.ArgumentParser(add_help=False)
    parser.add_argument('command', choices=['check'])
    parser.add_argument('--repo-root', default=os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
    root = parser.parse_args().repo_root
    manifest = os.path.join(root, '.claude-plugin', 'marketplace.json')
    try:
        with open(manifest, encoding='utf-8') as f:
            entries = json.load(f)['plugins']
        names = [entry['name'] for entry in entries]
        if not names or not all(isinstance(n, str) and re.match(r'[\w.-]+\Z', n) for n in names):
            raise ValueError('no plugin, or a plugin without a name')
    except (OSError, ValueError, TypeError, KeyError) as e:
        print(f'marketplace-pins: {manifest} could not be read: {e}', file=sys.stderr)
        return 2
    answers = set()
    with tempfile.TemporaryDirectory() as store:
        made = git(store, 'init', '--quiet', '--bare')
        if made.returncode != 0:
            print(f'marketplace-pins: {last_line(made)}', file=sys.stderr)
            return 2
        for entry in entries:
            try:
                row = ('ok', entry['name'], entry.get('version'), check(entry, store))
            except Wrong as e:
                row = ('wrong', entry['name'], str(e))
            except Unknown as e:
                row = ('unknown', entry['name'], str(e))
            answers.add(row[0])
            print('\t'.join(row))
    return 1 if 'wrong' in answers else 2 if 'unknown' in answers else 0


if __name__ == '__main__':
    sys.exit(main())
