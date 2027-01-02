#!/bin/bash
# idd-ci-gate.sh — does a commit pass the CI command configured on this machine? (#465, spec local-ci-gate)
#
# Usage: idd-ci-gate.sh run --commit <sha> [--cwd <clone>] [--mode local]
#        idd-ci-gate.sh status [--cwd <clone>] [--mode local]     what a run would do; runs nothing and writes nothing (#588)
#        --mode local: ci.command decides although ci.mode is remote (#888: the remote checks of the commit never started)
# Stdout: RESULT=<...>; when the command starts PGID=<its process group>, and when it ran RECORD=<file> and LOG=<file>
# Exit (closed list):
#   0 pass · 1 fail · 2 timeout · 3 not-configured · 4 error · 10 remote
#   status: 0 configured (a run would start the command; prints COMMAND_SHA256=<hash of the command>) · 3 · 4 · 10
#   (10 prints REMOTE_WAIT_SECONDS=<ci.remote_wait_seconds>: how long the close stage waits for remote checks, #811)
#
# The command comes ONLY from ci.command in the repository's untracked .claude/.idd/local.json, which must be yours
# and reached through no link (a linked worktree reads the main worktree's, a submodule checkout its own); nothing in the
# repository is executed or inferred, so running this in someone else's clone runs only what you configured.
# It runs in a detached worktree of the commit, removed on every exit path. When the commit has a .gitmodules its
# submodules are initialized there first (git submodule update --init --recursive, which may use the network); the
# submodule.* entries that step writes into the clone's git config are put back when the run ends (#827). A submodule of
# the commit that is then not checked out, and is not in ci.optional_submodules, is error (#826). Anything the gate
# cannot decide is error (4), which never counts as passing.
set -u
# A relative PATH entry or BASH_ENV would resolve inside the clone, and a tracked bash could report a pass.
unset BASH_ENV ENV
CLEAN_PATH=""; IFS=:; for d in $PATH; do case "$d" in /*) CLEAN_PATH="${CLEAN_PATH:+$CLEAN_PATH:}$d" ;; esac; done; unset IFS
export PATH="$CLEAN_PATH"
# Where this script lives, for messages that name a sibling tool; taken out of the environment again before anything runs.
IDD_CI_GATE_SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)"; export IDD_CI_GATE_SELF_DIR
# -I: a script on stdin would otherwise import from the current directory, and a tracked json.py would run as code.
exec python3 -I - "$@" <<'PY'
import hashlib, json, os, re, shlex, shutil, signal, stat, subprocess, sys, tempfile, time

sys.dont_write_bytecode = True
from datetime import datetime

SELF_DIR = os.environ.pop('IDD_CI_GATE_SELF_DIR', '')

DEFAULT_TIMEOUT = 3600
DEFAULT_REMOTE_WAIT, MAX_REMOTE_WAIT = 3600, 86400   # ci.remote_wait_seconds (#811), read by the close stage through status
TAIL_LINES = 40
CONTROL = re.compile(r'\x1b\[[0-9;?]*[ -/]*[@-~]|[\x00-\x08\x0b-\x1f\x7f-\x9f]')
GRACE_SECONDS = 5
CONFIG_PARTS = ('.claude', '.idd', 'local.json')
TEMPLATE_PARTS = ('.claude', '.idd', 'local.json.example')
LEGACY_PARTS = ('.claude', 'issue-driven-dev.local.json')   # read for a hint only, never for a command to run (#635)
LEGACY_MAX_BYTES = 1 << 20
STATE_PARTS = ('.claude', '.idd', 'state')   # the close stage's run-state directory (close-stage.py state_dir)
EXIT = {'pass': 0, 'fail': 1, 'timeout': 2, 'not-configured': 3, 'error': 4, 'remote': 10, 'configured': 0}


def finish(result, reason=''):
    if reason:
        print(f'idd-ci-gate: {reason}', file=sys.stderr)
    print(f'RESULT={result}', flush=True)
    sys.exit(EXIT[result])


def clean_env():
    """The environment without git's repository-local variables: GIT_DIR, GIT_INDEX_FILE and the like would answer
    for a different repository."""
    names = subprocess.run(['git', 'rev-parse', '--local-env-vars'], capture_output=True, text=True, errors='surrogateescape')
    drop = set(names.stdout.split()) if names.returncode == 0 else set()
    return {k: v for k, v in os.environ.items() if k not in drop and not (k.startswith('GIT_') and names.returncode != 0)}


ENV = clean_env()
ENV['GIT_LFS_SKIP_SMUDGE'] = '1'   # .lfsconfig is tracked: it must not choose a server the checkout contacts
# safe.bareRepository: a tracked directory holding HEAD, objects and refs must not be discovered as a repository.
# hooksPath, fsmonitor: nothing the repository supplies runs during the gate's own git calls.
GIT_GUARD = ['-c', 'safe.bareRepository=explicit', '-c', 'core.hooksPath=/dev/null', '-c', 'core.fsmonitor=false']


def git(cwd, *args):
    return subprocess.run(['git', '-C', cwd, *GIT_GUARD, *args], capture_output=True, text=True, errors='surrogateescape', env=ENV)


def pointed_at(dotgit):
    """The directory a .git file names (its one "gitdir: <path>" line), resolved; None when it is anything else."""
    try:
        fd = os.open(dotgit, os.O_RDONLY | os.O_NOFOLLOW)
        with os.fdopen(fd, encoding='utf-8', errors='surrogateescape') as f:
            text = f.read(8192)
    except OSError:
        return None
    lines = text.splitlines()
    if len(lines) != 1 or not lines[0].startswith('gitdir: '):
        return None
    return os.path.realpath(os.path.join(os.path.dirname(dotgit), lines[0][len('gitdir: '):]))


def repo_roots(cwd):
    """The root the config is read from: the repository's own, the main worktree's for a linked worktree (which has
    no untracked config of its own), or a submodule checkout's own. Nothing above it is searched: a config in a
    parent directory, or in a superproject, is not this repository's."""
    top = git(cwd, 'rev-parse', '--show-toplevel')
    if top.returncode != 0 or not top.stdout.strip():
        finish('error', f'{cwd} has no work tree')
    root = top.stdout.strip()
    gitdir = git(cwd, 'rev-parse', '--path-format=absolute', '--git-dir')
    common = git(cwd, 'rev-parse', '--path-format=absolute', '--git-common-dir')
    if gitdir.returncode != 0 or common.returncode != 0:
        finish('error', f'{cwd}: cannot read the git directory')
    # git before 2.31 echoes the unknown --path-format flag with status 0
    if not all(len(o.stdout.splitlines()) == 1 and os.path.isabs(o.stdout.strip()) for o in (gitdir, common)):
        finish('error', 'git did not report absolute paths; this gate needs git 2.31 or newer')
    common_dir = os.path.realpath(common.stdout.strip())
    # The repository must be the ordinary shape: <root>/.git is what git reports, as a directory or, in a linked
    # worktree, the file that points at it. Anything else is a repository this gate does not trust to answer.
    dotgit = os.path.join(root, '.git')
    if os.path.isdir(dotgit) and not os.path.islink(dotgit):
        if os.path.realpath(dotgit) != os.path.realpath(gitdir.stdout.strip()):
            finish('error', f'{dotgit} is not the git directory git reports')
        return root
    if os.path.isfile(dotgit) and not os.path.islink(dotgit):
        git_dir = os.path.realpath(gitdir.stdout.strip())
        if git_dir != common_dir:
            if os.path.basename(common_dir) == '.git':
                return os.path.dirname(common_dir)      # linked worktree: the main worktree's config, and only that
        elif pointed_at(dotgit) == git_dir:
            # #535: a submodule checkout is its own repository. Its config is the untracked file in its own work tree,
            # which passes the same checks as any other; nothing of the superproject is read. All three must hold:
            # .git is a plain file, the git directory is the common one (not a linked worktree), and git names a
            # superproject.
            sup = git(cwd, 'rev-parse', '--show-superproject-working-tree')
            if sup.returncode == 0 and sup.stdout.strip():
                return root
    finish('error', f'{root} is a kind of working copy this gate does not support (a symlinked .git, --separate-git-dir, '
                    'a linked worktree of a submodule, or a worktree of a bare repository); use a separate clone of the '
                    'repository (git clone), set ci.command there, and run the gate in it')


def load_configsource():
    """lib/configsource.py, the check this gate shares with project-test.py and idd-clone.py (#841). The gate's
    Python comes from stdin under -I, which keeps the script's directory out of the import path, so the module is
    loaded by its file name beside this script. Without it nothing is checked, so nothing runs."""
    import importlib.util
    path = os.path.join(SELF_DIR, 'lib', 'configsource.py') if SELF_DIR else ''
    try:
        spec = importlib.util.spec_from_file_location('configsource', path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        return module
    except Exception as e:
        finish('error', f'cannot load the config check that belongs to this gate (lib/configsource.py beside the script): '
                        f'{type(e).__name__}')


def check_config(root):
    """Refuse the config unless it is this user's own, not reachable through a link, and untracked."""
    source = load_configsource()

    def run_git(where, *args):     # the gate's own git: its guards and its cleaned environment
        got = git(where, *args)
        return got.returncode, got.stdout, got.stderr
    try:
        current = source.check(root, os.getuid(), run_git)
    except source.Refused as no:
        where = os.path.join(root, *no.rel.split('/'))
        if no.code == 'tracked':
            finish('error', f'{where} is tracked by git; a command in a tracked file is not accepted. '
                            f'To repair it: `git rm --cached {no.rel}`, add {no.rel} to .gitignore, commit, and bring that commit '
                            'to the default branch. Set ci.command only after that, and keep a copy of it: a checkout that '
                            'crosses that commit writes the tracked version over the file, or removes it')
        if no.code == 'git-failed':
            finish('error', f'cannot tell whether the config is tracked: {no.detail}')
        finish('error', no.text(no.rel if no.code == 'submodule' else where))
    # Filter names come from the repository's .gitattributes, so they cannot be switched off by name: a filter
    # configured in this clone's own .git/config (a copied directory, a tarball) is refused before any checkout.
    # This guards the gate's checkout, not the config file, so it is the gate's own and not in the shared check.
    local = git(root, 'config', '--local', '--includes', '--name-only', '--get-regexp', r'^(filter\.|include\.|includeif\.)')
    if local.returncode == 0 and local.stdout.strip():
        finish('error', 'this clone configures git filters or includes in its own .git/config; refusing to check anything out')
    if local.returncode not in (0, 1):
        finish('error', 'cannot read the clone\'s git config')
    return current


def find_config(root):
    if os.path.lexists(os.path.join(root, *CONFIG_PARTS)) or os.path.islink(os.path.join(root, '.claude')):
        return check_config(root)
    return None


def plain_file(path):
    """A regular file that is not a link. Nothing is read from it."""
    try:
        return stat.S_ISREG(os.lstat(path).st_mode)
    except OSError:
        return False


def legacy_has_command(root):
    """Whether the old config path holds a ci.command. Any doubt is "no": a link, another kind of file, a file that
    does not parse. The command itself is never returned."""
    path = os.path.join(root, *LEGACY_PARTS)
    if not plain_file(path) or os.path.islink(os.path.join(root, LEGACY_PARTS[0])):
        return False
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
        with os.fdopen(fd, 'rb') as f:
            raw = f.read(LEGACY_MAX_BYTES + 1)
        if len(raw) > LEGACY_MAX_BYTES:
            return False
        cfg = json.loads(raw.decode('utf-8'))
    except (OSError, ValueError):
        return False
    ci = cfg.get('ci') if isinstance(cfg, dict) else None
    command = ci.get('command') if isinstance(ci, dict) else None
    return isinstance(command, str) and bool(command.strip())


def not_configured(root, asked):
    """Why the gate ran nothing, and what is at hand in this repository to set it up (a closed list of hints). A caller that
    asked for local mode has remote CI already, and it did not run (#888): that way out is not offered."""
    said = ['set ci.command in .claude/.idd/local.json' + ('' if asked else ', or ci.mode to "remote" to use remote CI')]
    # #570: a template is named by its fixed path only; it is never read as configuration
    if plain_file(os.path.join(root, *TEMPLATE_PARTS)):
        said.append(f'this repository has a template: copy {"/".join(TEMPLATE_PARTS)} to .claude/.idd/local.json and edit it')
    # #635: the gate reads one path only. A command left at the old path is named, with how to move it, and not run.
    if legacy_has_command(root):
        old = '/'.join(LEGACY_PARTS)
        if os.path.lexists(os.path.join(root, *CONFIG_PARTS)):
            said.append(f'the old config file {old} holds ci.command, and this gate does not read that file; '
                        'copy its ci object into .claude/.idd/local.json by hand')
        elif git(root, 'ls-files', '--error-unmatch', '--', old).returncode == 0:   # the tool leaves a tracked file (#960)
            said.append(f'the old config file {old} holds ci.command, and this gate does not read that file; git tracks it, '
                        'so copy the whole file to .claude/.idd/local.json by hand and keep that copy out of git')
        else:
            tool = os.path.join(SELF_DIR, 'migrate-idd-config.sh') if SELF_DIR else 'scripts/migrate-idd-config.sh'
            said.append(f'the old config file {old} holds ci.command, and this gate does not read that file; '
                        f'move it with: bash {shlex.quote(tool)} --apply {shlex.quote(root)}')
    return '; '.join(said)


def load_ci(path):
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)   # the file checked above, not a link swapped in since
        with os.fdopen(fd, encoding='utf-8') as f:
            cfg = json.load(f)
    except (OSError, ValueError) as e:
        finish('error', f'cannot read {path}: {e}')
    if not isinstance(cfg, dict):
        finish('error', f'{path} is not a JSON object')
    ci = cfg.get('ci', {})
    if not isinstance(ci, dict):
        finish('error', 'ci must be an object')
    return ci


def normalize(text, checkout):
    home = os.path.expanduser('~')
    # Longest first: the checkout may sit under the home directory.
    for path, name in sorted({(checkout, '<checkout>'), (os.path.realpath(checkout), '<checkout>'),
                              (home, '~'), (os.path.realpath(home), '~')}, key=lambda x: -len(x[0])):
        text = text.replace(path, name)
    return text


def now():
    return datetime.now().astimezone().isoformat(timespec='seconds')


def kill_group(pgid, sig):
    try:
        os.killpg(pgid, sig)
        return True
    except (ProcessLookupError, PermissionError):
        return False


# #545: SIGINT and SIGQUIT are ignored in a background job of a shell without job control, and under a parent that
# ignores them. An ignored signal stays ignored across exec and setsid, and bash cannot trap one that was ignored
# when it started, so a check that sends itself Ctrl-C would fail whatever the commit holds.
RESTORED = (signal.SIGINT, signal.SIGQUIT)
IGNORED_AT_START = [s.name for s in RESTORED if signal.getsignal(s) == signal.SIG_IGN]


def default_signals():
    """Runs in the child, before exec: the check starts with the default action for these signals."""
    for s in RESTORED:
        signal.signal(s, signal.SIG_DFL)


def run_group(argv, checkout, log_path, timeout, env, started=None, mode='wb'):
    """Returns the program's exit code, or None on timeout. Its process group is ended before this returns. What outlives
    it: a daemon that starts its own session (setsid); a program that cannot be stopped, which is said on stderr and waited
    for no longer than GRACE_SECONDS after the last signal (#884); and another process of the group that the signals do not
    end, such as one of another user, without a word: only the program itself is looked at. A probe of the group would also
    answer for processes that have ended and that nobody has collected."""
    with open(log_path, mode) as log:
        proc = subprocess.Popen(argv, cwd=checkout, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT,
                                start_new_session=True, env=env, preexec_fn=default_signals)
    code = None
    try:
        # Inside the block that stops the group: announcing can fail (the reader of stdout is gone), and the check
        # must not be left running because of it.
        if started:
            started(proc.pid)   # start_new_session: the child leads its own process group, so its pid is the group's id
        code = proc.wait(timeout=timeout)
    except subprocess.TimeoutExpired:
        pass
    finally:
        if kill_group(proc.pid, signal.SIGTERM):
            deadline = time.monotonic() + GRACE_SECONDS
            while time.monotonic() < deadline and kill_group(proc.pid, 0):
                proc.poll()
                time.sleep(0.1)
            kill_group(proc.pid, signal.SIGKILL)
        try:
            proc.wait(timeout=GRACE_SECONDS)
        except subprocess.TimeoutExpired:
            print(f'idd-ci-gate: process group {proc.pid} was not stopped and may still be running (the system refused the '
                  'signal, or the signal had no effect)', file=sys.stderr)
    return code


def run_command(command, checkout, log_path, timeout):
    def announce(pgid):
        """#541: which processes are this gate's. Two sessions that run the same command cannot tell their checks
        apart by command line, and the directory name is random. Printed when the check starts, not at the end."""
        try:
            with open(os.path.join(os.path.dirname(log_path), 'pgid'), 'w') as f:
                f.write(f'{pgid}\n')
        except OSError:
            pass
        print(f'PGID={pgid}', flush=True)
    return run_group(['bash', '-c', command], checkout, log_path, timeout, ENV, announce)


def exit_text(code):
    if code is None:
        return '(timed out)'
    if code >= 0:
        return str(code)
    try:
        name = signal.Signals(-code).name
    except ValueError:
        name = f'number {-code}'
    # #541: another process ended the check (another session, the system). That is not the commit failing a test.
    return f'{code} — the check was ended by signal {name}; it did not end by itself, so this is not the commit failing a test'


def gitlinks(top):
    """{path: commit} for every gitlink the HEAD of the repository at `top` records; None when git cannot say."""
    got = git(top, 'ls-tree', '-r', '-z', 'HEAD')
    if got.returncode != 0:
        return None
    links = {}
    for entry in got.stdout.split('\0'):
        meta, tab, path = entry.partition('\t')
        if tab and meta.startswith('160000 '):
            links[path] = meta.split()[2]
    return links


def module_paths(top):
    """[(name, path)] of the submodules that .gitmodules of the work tree at `top` names; [] when it cannot be read."""
    listed = git(top, 'config', '-f', '.gitmodules', '-z', '--get-regexp', r'^submodule\..*\.path$')
    found = []
    for entry in listed.stdout.split('\0') if listed.returncode == 0 else []:
        key, newline, value = entry.partition('\n')
        if newline:
            found.append((key[len('submodule.'):-len('.path')], value))
    return found


def borrow_submodules(cwd, checkout, log_path, deadline, env):
    """#820: a linked worktree keeps its submodule repositories apart from the clone's, so the step would fetch every
    submodule again on each run. A submodule of the checkout's top level whose repository the clone already holds
    (<git directory>/modules/<name>) is cloned with that repository as a reference: objects on disk are not fetched.
    The URL is still asked. Anything that goes wrong here is put back to "not tried", and the plain step that
    follows clones it as before; the result of the check never depends on this function."""
    common = git(cwd, 'rev-parse', '--path-format=absolute', '--git-common-dir')
    own = git(checkout, 'rev-parse', '--absolute-git-dir')
    links = gitlinks(checkout)
    if common.returncode != 0 or own.returncode != 0 or not links:
        return
    held = os.path.realpath(os.path.join(common.stdout.strip(), 'modules'))
    wanted = [(name, path, os.path.realpath(os.path.join(held, name))) for name, path in module_paths(checkout)
              # The name comes from the commit: it must stay below the two modules directories.
              if path in links and not any(part in ('', '.', '..') for part in name.split('/'))]
    wanted = [(name, path, reference) for name, path, reference in wanted
              if reference.startswith(held + os.sep) and os.path.isdir(os.path.join(reference, 'objects'))]
    # `git submodule init` without a path registers what `update --init` would: the update below, without --init,
    # then leaves out the submodules git would leave out (not active, update=none), as the plain step does.
    if not wanted or run_group(['git', *GIT_GUARD, 'submodule', 'init'], checkout, log_path,
                               max(deadline - time.monotonic(), 1), env, mode='ab') != 0:
        return
    for name, path, reference in wanted:
        left = deadline - time.monotonic()
        if left <= 0:
            return
        sub = os.path.join(checkout, path)
        code = run_group(['git', *GIT_GUARD, 'submodule', 'update', '--reference', reference, '--', path],
                         checkout, log_path, left, env, mode='ab')
        # With the clone's objects at hand git checks out a commit the URL never offered. Without them the step
        # fails on such a commit, so the commit must be reachable from what this clone got from the URL.
        offered = git(sub, 'rev-list', '--count', links[path], '--not', '--remotes', '--tags') \
            if code == 0 and os.path.lexists(os.path.join(sub, '.git')) else None
        if offered is None or offered.returncode != 0 or offered.stdout.strip() != '0':
            shutil.rmtree(os.path.join(own.stdout.strip(), 'modules', name), ignore_errors=True)
            shutil.rmtree(sub, ignore_errors=True)
            os.makedirs(sub, exist_ok=True)


def init_submodules(cwd, checkout, log_path, timeout):
    """#655: a detached worktree holds no submodule content, and a commit that needs its submodules cannot build
    without it. Only when the commit has a .gitmodules. Returns None when done, else why it could not be done: that
    is the environment's failure (network, an unreachable URL), never the commit's."""
    if not os.path.lexists(os.path.join(checkout, '.gitmodules')):
        return None
    env = dict(ENV, GIT_TERMINAL_PROMPT='0')    # a URL that asks for a password fails instead of waiting
    deadline = time.monotonic() + timeout       # one time limit for the whole step
    borrow_submodules(cwd, checkout, log_path, deadline, env)
    left = deadline - time.monotonic()
    if left <= 0:
        return 'timed out'
    code = run_group(['git', *GIT_GUARD, 'submodule', 'update', '--init', '--recursive'], checkout, log_path, left, env, mode='ab')
    if code == 0:
        return None
    return 'timed out' if code is None else f'git submodule update exited {code}'


def submodule_config(cwd):
    """The submodule.* entries of the clone's own git config as (key, value) pairs in file order; None when git
    cannot say."""
    got = git(cwd, 'config', '--local', '-z', '--get-regexp', r'^submodule\.')
    if got.returncode == 1:
        return []
    if got.returncode != 0:
        return None
    return [tuple(entry.partition('\n')[::2]) for entry in got.stdout.split('\0') if entry]


def restore_submodule_config(cwd, before, made=None):
    """#827: `git submodule update --init` in a linked worktree writes submodule.<name>.url, .active and .update
    into the config the worktree shares with the clone, and sets an existing .active to true. A key this run's step
    changed (its values went from `before` to `made`, read right after the step) is put back: one it added is
    removed, one it changed gets its old values. Only while the key still has the values this run gave it: a key
    another run of the gate on the same clone, or the user, changed since is left as it is, so that a run whose
    snapshot already held another run's entries does not write them back after that run removed them (review of
    PR #860). Without `made` (a signal during the step) what is there now counts as this run's. Returns the keys that
    could not be put back. Two runs at the same time can still meet in a way this cannot see (one removes an entry
    while the other's `git submodule update` is reading it); that run then fails its submodule step, and is error."""
    after = submodule_config(cwd)
    if after is None:
        return ['(the config could not be read)']
    was, now, mine = {}, {}, {}
    for into, entries in ((was, before), (now, after), (mine, after if made is None else made)):
        for key, value in entries:
            into.setdefault(key, []).append(value)
    left = []
    # The step adds keys and sets values; it removes none. A key of the snapshot that is gone from `made` was
    # removed by someone else (another run that put its own entries back), and is left as it is.
    for key in mine:
        if mine.get(key) == was.get(key) or now.get(key) != mine.get(key):
            continue
        done = key not in now or git(cwd, 'config', '--local', '--unset-all', key).returncode == 0
        for value in was.get(key, []) if done else []:
            done = git(cwd, 'config', '--local', '--add', key, value).returncode == 0 and done
        if not done:
            left.append(key)
    return left


def why_left_out(top, path, head, sha):
    """Why the submodule at `path` of the repository at `top` is not checked out at `sha`, as far as it can be read."""
    if head is not None and head.returncode == 0:
        return f'it is at {head.stdout.strip()[:12]}, and the commit records {sha[:12]}'

    def conf(*args):
        got = git(top, 'config', *args)
        return got.stdout.strip() if got.returncode == 0 else None
    names = [n for n, p in module_paths(top) if p == path] if os.path.lexists(os.path.join(top, '.gitmodules')) else []
    name = names[-1] if names else None
    if name is None:
        return 'it has no entry in .gitmodules'
    update = conf('--get', f'submodule.{name}.update')
    if update is None:
        update = conf('-f', '.gitmodules', '--get', f'submodule.{name}.update')
    if update == 'none':
        return 'update=none'
    active = conf('--type=bool', '--get', f'submodule.{name}.active')
    if active == 'false' or (active is None and (conf('--get-all', 'submodule.active') is not None
                                                 or conf('--get', f'submodule.{name}.url') is None)):
        return 'not active'
    return 'git submodule update left it out'


def left_out(top, prefix, optional, found):
    """#826: `git submodule update` exits 0 and leaves out a submodule whose update is none or that is not active.
    Appends (path from the checkout's root, reason) for every gitlink below `top`, at any depth, that is not
    checked out at the commit its repository records. A path in `optional` is not looked at, nor anything below it."""
    links = gitlinks(top)
    if links is None:
        found.append((prefix.rstrip('/') or '.', 'git could not list what the commit records'))
        return
    for path in sorted(links):
        shown = prefix + path
        if shown in optional:
            continue
        sub = os.path.join(top, path)
        # Without a .git entry of its own, git would answer for the repository above.
        head = git(sub, 'rev-parse', '--verify', '--quiet', 'HEAD^{commit}') if os.path.lexists(os.path.join(sub, '.git')) else None
        if head is not None and head.returncode == 0 and head.stdout.strip() == links[path]:
            left_out(sub, shown + '/', optional, found)
        else:
            found.append((shown, why_left_out(top, path, head, links[path])))


def write_record(path, result, sha, command, started, ended, code, checkout, log_path, post_tail):
    """What may reach an issue or PR. The command appears only as a hash, and output only on request (ci.post_output_tail),
    because both can hold secrets and this file is meant to be posted."""
    digest = hashlib.sha256(command.encode('utf-8')).hexdigest()[:12]
    lines = [f'## Local CI: {result}', '', f'- **Commit**: `{sha}`',
             f'- **Command**: sha256 `{digest}` (from local config)', f'- **Started**: {started}', f'- **Ended**: {ended}',
             f'- **Exit code**: {exit_text(code)}']
    if IGNORED_AT_START:
        lines.append(f'- **Signals**: {", ".join(IGNORED_AT_START)} ignored when the gate started; '
                     'the check ran with the default action for them')
    if result == 'pass':
        pass
    elif post_tail:
        with open(log_path, encoding='utf-8', errors='replace') as f:
            tail = f.read().splitlines()[-TAIL_LINES:]
        tail = [normalize(CONTROL.sub('', l), checkout) for l in tail]
        longest = max((len(run) for l in tail for run in re.findall(r'`+', l)), default=0)
        fence = '`' * max(5, longest + 1)
        lines += ['', f'Last {TAIL_LINES} lines of output:', '', fence, *tail, fence]
    else:
        lines += ['', 'Output is in the local log on the machine that ran this.']
    with open(path, 'w', encoding='utf-8') as f:
        f.write('\n'.join(lines) + '\n')


RUN_STATE = re.compile(r'^idd-all-run-[0-9]+\.json$')


def state_directory(cwd):
    """The close stage's run-state directory of this work tree, or None unless .claude, .claude/.idd and
    .claude/.idd/state are real directories of this user (no link on the way). Nothing is created."""
    top = git(cwd, 'rev-parse', '--show-toplevel')
    if top.returncode != 0 or not top.stdout.strip():
        return None, None
    current = os.path.realpath(top.stdout.strip())
    try:
        for part in STATE_PARTS:
            current = os.path.join(current, part)
            st = os.lstat(current)
            if not stat.S_ISDIR(st.st_mode) or st.st_uid != os.getuid():
                return None, None
    except OSError:
        return None, None
    return top.stdout.strip(), current


def runs_now(cwd):
    """The run ids of the run states that are in the state directory now. Read when the check starts: the result
    belongs to the runs that were there then, so a check that an earlier run started is not accepted by a run that
    began while it was still going. Anything unreadable is left out; an empty list is accepted by no run."""
    _, where = state_directory(cwd)
    ids = []
    if not where:
        return ids
    try:
        names = sorted(n for n in os.listdir(where) if RUN_STATE.match(n))
    except OSError:
        return ids
    for name in names:
        try:
            fd = os.open(os.path.join(where, name), os.O_RDONLY | os.O_NOFOLLOW | getattr(os, 'O_NONBLOCK', 0))
            with os.fdopen(fd, 'rb') as f:
                if not stat.S_ISREG(os.fstat(f.fileno()).st_mode):
                    continue
                data = json.loads(f.read(LEGACY_MAX_BYTES).decode('utf-8'))
        except (OSError, ValueError):
            continue
        run_id = data.get('run_id') if isinstance(data, dict) else None
        if isinstance(run_id, str) and run_id and run_id not in ids:
            ids.append(run_id)
    return ids


RESULT_NAME = re.compile(r'^idd-ci-gate-[0-9a-f]{40}(?:[0-9a-f]{24})?\.json$')   # a full sha1 or sha256 commit id
RESULT_TTL = 24 * 3600   # the age at which the close stage drops a run state (close-stage.py STATE_TTL)


def drop_old_results(where, keep):
    """#821: one result file is left per checked commit, and nothing else removes them. When a new one is stored,
    those last written more than a day ago go: regular files of this user whose name is the gate's own
    (idd-ci-gate-<full commit id>.json), and nothing else in the directory. A failure to remove one is not an error."""
    limit = time.time() - RESULT_TTL
    try:
        names = os.listdir(where)
    except OSError:
        return
    for name in names:
        if name == keep or not RESULT_NAME.match(name):
            continue
        path = os.path.join(where, name)
        try:
            st = os.lstat(path)
            if stat.S_ISREG(st.st_mode) and st.st_uid == os.getuid() and st.st_mtime < limit:
                os.unlink(path)
        except OSError:
            pass


def store_result(cwd, sha, command, result, started_utc, ended_utc, run_ids):
    """#659: the answer for this commit and command, left where the close stage keeps the run state of this clone
    (<work tree>/.claude/.idd/state), so that it need not run the same check on the same commit again. Written only
    into a directory that is already there, is a real directory of this user and is reached through no link (the
    close stage makes it), and only when git ignores the file. No path is taken from the caller. A failure to write is not an error
    of the gate: without the file the close stage runs the check itself."""
    top, current = state_directory(cwd)
    if not current:
        return
    try:
        # Only where git ignores the file: an untracked result would show in `git status` and stop the next run at
        # "the working tree must be clean". Nothing guarantees that a repository ignores this directory.
        target = os.path.join(current, f'idd-ci-gate-{sha}.json')
        if git(top, 'check-ignore', '-q', '--', target).returncode != 0:
            return
        body = json.dumps({'commit': sha, 'command_sha256': hashlib.sha256(command.encode('utf-8')).hexdigest(),
                           'result': result, 'started_utc': started_utc, 'ended_utc': ended_utc,
                           'run_ids': run_ids}) + '\n'
        fd, tmp = tempfile.mkstemp(prefix='.idd-ci-gate-', dir=current)
        try:
            with os.fdopen(fd, 'w', encoding='utf-8') as f:
                f.write(body)
            os.replace(tmp, target)
            drop_old_results(current, os.path.basename(target))
        except OSError:
            try:
                os.unlink(tmp)
            except OSError:
                pass
    except OSError:
        return


def utc():
    return time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())


def main(argv):
    if not argv or argv[0] not in ('run', 'status'):
        finish('error', 'usage: idd-ci-gate.sh run --commit <sha> [--cwd <clone>] [--mode local] | '
                        'idd-ci-gate.sh status [--cwd <clone>] [--mode local]')
    action, takes = argv[0], (('--commit', '--cwd', '--mode') if argv[0] == 'run' else ('--cwd', '--mode'))
    commit, cwd, asked, rest = None, os.getcwd(), None, argv[1:]
    while rest:
        if rest[0] in takes and len(rest) > 1:
            if rest[0] == '--commit':
                commit = rest[1]
            elif rest[0] == '--mode':
                asked = rest[1]
            else:
                cwd = rest[1]
            rest = rest[2:]
        else:
            finish('error', f'unknown or incomplete argument: {rest[0]}')
    if action == 'run' and (not commit or commit.startswith('-')):
        finish('error', '--commit must name a commit')
    if asked not in (None, 'local'):
        finish('error', f'--mode takes only local, got {asked!r}')
    if git(cwd, 'rev-parse', '--git-dir').returncode != 0:
        finish('error', f'{cwd} is not a git repository')

    root = repo_roots(cwd)
    config = find_config(root)
    ci = load_ci(config) if config else {}

    mode = ci.get('mode', 'local')
    if mode not in ('local', 'remote'):
        finish('error', f'ci.mode must be local or remote, got {mode!r}')
    timeout = ci.get('timeout_seconds', DEFAULT_TIMEOUT)
    if isinstance(timeout, bool) or not isinstance(timeout, int) or timeout <= 0:
        finish('error', f'ci.timeout_seconds must be a positive integer, got {timeout!r}')
    post_tail = ci.get('post_output_tail', False)
    if not isinstance(post_tail, bool):
        finish('error', f'ci.post_output_tail must be true or false, got {post_tail!r}')
    if 'command' in ci and (not isinstance(ci['command'], str) or not ci['command'].strip()):
        finish('error', 'ci.command must be a non-empty string')
    remote_wait = ci.get('remote_wait_seconds', DEFAULT_REMOTE_WAIT)
    if isinstance(remote_wait, bool) or not isinstance(remote_wait, int) or not 0 < remote_wait <= MAX_REMOTE_WAIT:
        finish('error', f'ci.remote_wait_seconds must be a whole number from 1 to {MAX_REMOTE_WAIT}, got {remote_wait!r}')
    optional = ci.get('optional_submodules', [])
    if not isinstance(optional, list) or not all(isinstance(p, str) and p for p in optional):
        finish('error', 'ci.optional_submodules must be a list of submodule paths (non-empty strings)')
    if mode == 'remote' and asked is None:   # --mode local (#888): the caller asks for ci.command itself; every check above holds
        if action == 'status':
            print(f'REMOTE_WAIT_SECONDS={remote_wait}')
        finish('remote')
    if 'command' not in ci:
        finish('not-configured', not_configured(root, asked))
    command = ci['command']
    if action == 'status':
        # #588: what a run would do, read by the same code a run uses, with nothing run and nothing written
        print(f'COMMAND_SHA256={hashlib.sha256(command.encode("utf-8")).hexdigest()}')
        finish('configured')
    with open(config, 'rb') as f:
        config_before = hashlib.sha256(f.read()).digest()

    resolved = git(cwd, 'rev-parse', '--verify', '--quiet', commit + '^{commit}')
    if resolved.returncode != 0:
        finish('error', f'commit not found: {commit}')
    sha = resolved.stdout.strip()

    work = tempfile.mkdtemp(prefix='idd-ci-gate-')
    checkout = os.path.join(work, 'checkout')
    log_path, record = os.path.join(work, 'output.log'), os.path.join(work, 'record.md')
    for s in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(s, lambda *_: sys.exit(EXIT['error']))
    added, submodules_before, submodules_made = False, None, None
    try:
        add = git(cwd, 'worktree', 'add', '--quiet', '--detach', checkout, sha)
        if add.returncode != 0:
            finish('error', f'checkout failed: {add.stderr.strip()}')
        added = True
        if os.path.lexists(os.path.join(checkout, '.gitmodules')):
            submodules_before = submodule_config(cwd)
            if submodules_before is None:
                finish('error', 'cannot read the submodule entries of the clone\'s git config; the submodule step was not started')
        why = init_submodules(cwd, checkout, log_path, timeout)
        if submodules_before is not None:
            submodules_made = submodule_config(cwd)   # what this run's step left: the only entries it puts back
        if why:
            print(f'LOG={log_path}')
            finish('error', f'the submodules of {sha[:12]} could not be initialized in the checkout ({why}); '
                            'this is the environment, not a failing commit — see the log')
        missing = []
        left_out(checkout, '', optional, missing)
        if missing:
            finish('error', f'the checkout of {sha[:12]} does not hold these submodules at the commit it records: '
                            + '; '.join(f'{path} ({why})' for path, why in missing)
                            + '. This is the configuration or the environment, not a failing commit. A submodule that is '
                              'left out on purpose is named in ci.optional_submodules of .claude/.idd/local.json')
        started, started_utc, run_ids = now(), utc(), runs_now(cwd)
        code = run_command(command, checkout, log_path, timeout)
        ended_utc = utc()
        result = 'timeout' if code is None else ('pass' if code == 0 else 'fail')
        write_record(record, result, sha, command, started, now(), code, checkout, log_path, post_tail)
        print(f'RECORD={record}\nLOG={log_path}')
    finally:
        for s in (signal.SIGTERM, signal.SIGHUP):      # a second signal must not cut the clean-up short
            signal.signal(s, signal.SIG_IGN)
        if submodules_before is not None:
            left = restore_submodule_config(cwd, submodules_before, submodules_made)
            if left:
                print('idd-ci-gate: the submodule step changed these entries of the clone\'s git config and they could '
                      f'not be put back: {", ".join(left)}', file=sys.stderr)
        if added:
            git(cwd, 'worktree', 'remove', '--force', checkout)
            shutil.rmtree(checkout, ignore_errors=True)
    # A command that rewrites its own config could make every later run pass; this run's verdict cannot be trusted.
    try:
        with open(config, 'rb') as f:
            changed = hashlib.sha256(f.read()).digest() != config_before
    except OSError:
        changed = True
    if changed:
        finish('error', f'{config} changed during the run; check it before trusting this or later results')
    store_result(cwd, sha, command, result, started_utc, ended_utc, run_ids)
    finish(result)


try:
    main(sys.argv[1:])
except SystemExit:
    raise
except Exception as e:      # anything unforeseen is "cannot decide", never a plain failure and never a pass
    finish('error', f'unexpected {type(e).__name__}: {e}')
PY
