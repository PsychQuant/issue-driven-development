"""submodules.py — the submodules a commit records, and which of them another repository on this machine holds (#984).

Two places check a commit out again and would fetch every submodule each time: the CI gate's temporary worktree
(idd-ci-gate.sh, #820), and the directory rest-queue.py next makes for an issue. Both borrow the objects of the submodule
repositories that the user's own repository holds already; lent() is the one answer to which those are. What git is then
told to do with them, and what happens when that fails, stays with the caller.

Each function is given git as the caller runs it in the repository in question: git(*args) -> (exit code, stdout).
"""
import os


def gitlinks(git):
    """{path: commit} for every gitlink the HEAD of the repository records; None when git cannot say."""
    rc, out = git('ls-tree', '-r', '-z', 'HEAD')
    if rc != 0:
        return None
    links = {}
    for entry in out.split('\0'):
        meta, tab, path = entry.partition('\t')
        if tab and meta.startswith('160000 '):
            links[path] = meta.split()[2]
    return links


def module_paths(git):
    """[(name, path)] of the submodules that .gitmodules of the work tree names; [] when it cannot be read. git runs at
    the top of that work tree."""
    rc, out = git('config', '-f', '.gitmodules', '-z', '--get-regexp', r'^submodule\..*\.path$')
    found = []
    for entry in out.split('\0') if rc == 0 else []:
        key, newline, value = entry.partition('\n')
        if newline:
            found.append((key[len('submodule.'):-len('.path')], value))
    return found


def lent(holder, checkout):
    """[(name, path, commit, repository)] for each submodule the commit records, whose repository the holder has below
    its common git directory, at modules/<name>. A submodule of a submodule is not looked at."""
    rc, common = holder('rev-parse', '--path-format=absolute', '--git-common-dir')
    common = common.strip()
    links = gitlinks(checkout)
    if rc != 0 or not os.path.isabs(common) or not links:   # git before 2.31 prints the flag it does not know back
        return []
    held = os.path.realpath(os.path.join(common, 'modules'))
    found = [(name, path, links[path], os.path.realpath(os.path.join(held, name))) for name, path in module_paths(checkout)
             # The name comes from the commit: it must stay below the two modules directories.
             if path in links and not any(part in ('', '.', '..') for part in name.split('/'))]
    return [one for one in found if one[3].startswith(held + os.sep) and os.path.isdir(os.path.join(one[3], 'objects'))]
