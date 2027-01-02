#!/usr/bin/env python3
"""configsource.py — is this repository's own .claude/.idd/local.json the user's own untracked file? (#841)

Five readers ask this module before they act on that file, so a condition added here reaches every one of them:
idd-ci-gate.sh hands `ci.command` to a shell; project-test.py hands `project_tests.test_command` to one; verify-round.py
puts `verify_forbidden` into the rules of the reviewers (#893); close-stage.py merges although a workflow that
`not_publishing` names holds text that reads like a release (#983); and lib/configcopy.py copies the file into a clone
that idd-clone.py or rest-queue.py makes, where the others find it.

    check(root, uid, run_git) -> the path of <root>/.claude/.idd/local.json
        raises Refused when a condition below does not hold.
    untracked(root, run_git)
        the last three conditions alone (git-failed, tracked, submodule), for a root whose file is not there yet.
        run_git(root, *args) -> (exit code, stdout, stderr): how the caller runs git in `root`. Each reader keeps its
        own way (the gate adds guards and a cleaned environment), so nothing is lost by sharing the check.

The conditions (a closed list; a reader adds none of its own to "is this file the user's own untracked file"):

  code            what was found
  missing         `.claude`, `.claude/.idd` or the file is not there
  unreadable      one of the three cannot be examined
  symlink         one of the three is a symbolic link
  other-user      one of the three belongs to another user
  writable        one of the three is writable by group or others
  not-directory   `.claude` or `.claude/.idd` is not a directory
  not-regular     the file is not a regular file
  nested-git      `.claude` or `.claude/.idd` holds a `.git` entry
  git-failed      git could not list what is tracked
  tracked         the file is tracked by git, under any letter case or Unicode form of its name
  submodule       `.claude` or `.claude/.idd` is a submodule

The tracked check is asked from `root`, never from the config's directory: git discovers a repository upward from
where it runs, so a bare repository planted beside the file would answer "untracked". Names are compared casefolded
and normalized, because a case-insensitive filesystem serves LOCAL.JSON as local.json.

Which root is asked, and what the reader does with a refusal, stays with the reader: the gate exits 4; project-test.py
exits 6; verify-round.py exits 2 when the refused file holds `verify_forbidden`, and passes over one that does not;
close-stage.py takes no workflow off and says why; idd-clone.py copies nothing, and rest-queue.py hands out no issue.

As a program, for the suite: configsource.py check --root <dir> [--owner-uid <N>]
    prints `ok` (exit 0) or `<code> <where>` (exit 1); usage is exit 2. --owner-uid replaces the current user's id.
"""
import os
import stat
import subprocess
import sys
import unicodedata

CONFIG_PARTS = ('.claude', '.idd', 'local.json')
CONFIG_REL = '/'.join(CONFIG_PARTS)
FOLDERS = ('.claude', '.claude/.idd')
TEXT = {   # one sentence per code; {where} is the path as the reader wants it shown
    'missing': '{where} cannot be read',
    'unreadable': '{where} cannot be read',
    'symlink': '{where} is a symbolic link; the config must be a real file in this repository',
    'other-user': '{where} belongs to another user',
    'writable': '{where} is writable by group or others',
    'not-directory': '{where} is not a plain folder of this repository',
    'not-regular': '{where} is not a regular file',
    'nested-git': '{where} holds a .git entry; a command from a nested repository is not accepted',
    'git-failed': 'git could not say whether the config is tracked',
    'tracked': '{where} is tracked by git; a command in a tracked file is not accepted',
    'submodule': '{where} is a submodule; a command from a nested repository is not accepted',
}


class Refused(Exception):
    """`code` is one of TEXT; `rel` is the path below the root that the code is about; `detail` is git's own words
    for git-failed."""

    def __init__(self, code, rel, detail=''):
        super().__init__(TEXT[code].format(where=rel))
        self.code, self.rel, self.detail = code, rel, detail

    def text(self, where=None):
        """The sentence, with `where` in place of the path below the root."""
        return TEXT[self.code].format(where=self.rel if where is None else where)


def norm(path):
    return unicodedata.normalize('NFC', path).casefold()


def check(root, uid, run_git):
    current, rel = root, ''
    for i, part in enumerate(CONFIG_PARTS):
        current = os.path.join(current, part)
        rel = part if not rel else rel + '/' + part
        try:
            st = os.lstat(current)
        except FileNotFoundError:
            raise Refused('missing', rel)
        except OSError:
            raise Refused('unreadable', rel)
        if stat.S_ISLNK(st.st_mode):
            raise Refused('symlink', rel)
        if st.st_uid != uid:
            raise Refused('other-user', rel)
        if st.st_mode & 0o022:
            raise Refused('writable', rel)
        if i < len(CONFIG_PARTS) - 1:
            if not stat.S_ISDIR(st.st_mode):
                raise Refused('not-directory', rel)
        elif not stat.S_ISREG(st.st_mode):
            raise Refused('not-regular', rel)
    for folder in FOLDERS:
        if os.path.lexists(os.path.join(root, folder, '.git')):
            raise Refused('nested-git', folder)
    untracked(root, run_git)
    return current


def untracked(root, run_git):
    """Raises Refused (git-failed, tracked, submodule) unless git says that the repository at `root` does not track
    the config. Also for a root whose config is not there yet (idd-clone.py asks it of the clone before it writes).
    A submodule at .claude or .claude/.idd shows in the index only as a gitlink, never as the file inside it."""
    code, out, err = run_git(root, 'ls-files', '-s', '-z')
    if code != 0:
        raise Refused('git-failed', CONFIG_REL, (err or '').strip()[:200])
    target, links = norm(CONFIG_REL), {norm(f) for f in FOLDERS}
    for entry in out.split('\0'):
        if not entry:
            continue
        meta, _, name = entry.partition('\t')
        if norm(name) == target:
            raise Refused('tracked', CONFIG_REL)
        if meta.startswith('160000') and norm(name) in links:
            raise Refused('submodule', name)


def _plain_git(root, *args):
    try:
        p = subprocess.run(['git', '-C', root, *args], capture_output=True, text=True, errors='surrogateescape',
                           stdin=subprocess.DEVNULL, timeout=60)
    except (OSError, subprocess.SubprocessError) as exc:
        return 1, '', str(exc)
    return p.returncode, p.stdout, p.stderr


def main(argv):
    uid, root, rest = os.getuid(), None, argv[1:] if argv[:1] == ['check'] else None
    while rest:
        if rest[0] == '--root' and len(rest) > 1:
            root = rest[1]
        elif rest[0] == '--owner-uid' and len(rest) > 1 and rest[1].isdigit():
            uid = int(rest[1])
        else:
            root = None
            break
        rest = rest[2:]
    if rest is None or not root:
        print('usage: configsource.py check --root <dir> [--owner-uid <N>]', file=sys.stderr)
        return 2
    try:
        check(root, uid, _plain_git)
    except Refused as no:
        print(f'{no.code} {no.rel}')
        return 1
    print('ok')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
