"""Safety regressions for #452. Every hostile path belongs to TemporaryDirectory.

Capture subprocess output; never print inherited Git configuration or variables.
The caller is built independently of the helper under test, so a broken helper
can only damage a disposable repository. Compare file bytes, not git status
(status can refresh the index or fail after core.bare has been corrupted).

IDD_ISOLATION_FULL=1 also runs the suites that have a `timeout` file (the long
ones) from end to end under the hostile caller. Without it they are run up to
their first repository only, and a SKIP line says so.
"""
from concurrent.futures import ThreadPoolExecutor
import inspect
import os
from pathlib import Path
import re
import shlex
import shutil
import signal
import site
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

SCRIPTS = Path(__file__).resolve().parents[2]
HELPER = SCRIPTS / "lib/git-fixture-helpers.sh"
DOC_SUITE = SCRIPTS / "tests/doc-sync-sweep/test.sh"


def snapshot(root):
    return {str(p.relative_to(root)): (p.lstat().st_mode,
            os.readlink(p) if p.is_symlink() else p.read_bytes() if p.is_file() else None)
            for p in root.rglob("*")}


# `git init` as a command, also with -C/-c/"${ARRAY[@]}" before the subcommand.
RAW_INIT = re.compile(r'''\bgit(?:\s+(?:-[cC]\s+(?:"[^"]*"|\S+)|"\$\{\w+\[@\]\}"|--?[\w-]+(?:=\S+)?))*\s+init\b''')
# The same in Python: the argument list of a process, over any number of lines, and a wrapper called git(…) or run(…).
ARGV = re.compile(r'''[\[(]\s*(["'])(?:[^"'\n]*/)?git\1\s*,([^\])]*)''')
ELEMENT = re.compile(r'''"[^"]*"|'[^']*'|[^,\s][^,]*''')
WRAPPED_INIT = re.compile(r'''\b(?:\w*git\w*|run)\(\s*(?:\w+\s*,\s*)?(["'])init\1''')
# Python that makes repositories without the helper, and why that is safe.
PYTHON_INITS = {
    "merge-completeness/bounded.py": "a search tool test.sh does not run",
    "merge-completeness/bounded_sync.py": "a search tool test.sh does not run",
    "merge-completeness/fuzzrename.py": "a search tool test.sh does not run",
    "merge-completeness/fuzzrename2.py": "a search tool test.sh does not run",
    "rest-queue/treecheck.py": "its self-test, started by test.sh inside the sandbox, uses a TemporaryDirectory",
}
# mktemp whose failure does not end the suite. `X="$(mktemp -d)/y"` is the worst of them: X becomes /y, and a later
# `rm -rf "$(dirname "$X")"` names the root of the file system.
UNCHECKED_MKTEMP = re.compile(r'''\$\((?:command\s+)?(?:git_fixture_)?mktemp\b[^()]*\)(?!"?\s*\|\|\s*(?:exit|return)\b)'''
                              # `export W=$(mktemp) || exit` tests the export, which never fails
                              r'''|\b(?:export|local|declare|typeset|readonly)\s[^;\n]*\$\((?:command\s+)?(?:git_fixture_)?mktemp\b''')
# Where a suite also runs git on the source checkout it lives in, under the user's own configuration and on purpose.
SCANS_CHECKOUT = {"plan-routing-consistency"}


def suite_code(directory, pattern):
    """The text of the files of a suite (test.sh, what it sources, what it runs), without comment lines."""
    text = "\n".join(p.read_text() for p in sorted(directory.glob(pattern)))
    # A suite can take its setup from the lib.sh of another one.
    for other in sorted(set(re.findall(r'\. "\$HERE/\.\./([\w-]+)/lib\.sh"', text))):
        text += "\n" + (directory.parent / other / "lib.sh").read_text()
    return suite_code_of(text)


def suite_code_of(text):
    code = "\n".join(line for line in text.splitlines() if not line.lstrip().startswith("#"))
    return code.replace("\\\n", " ")


def python_inits(code):
    """Where Python code starts `git init`: the matched text of each place."""
    found = [m.group(0) for m in WRAPPED_INIT.finditer(code)]
    for m in ARGV.finditer(code):
        words = iter(e.group(0).strip() for e in ELEMENT.finditer(m.group(2)))
        for word in words:
            if word[0] not in "\"'":   # *GUARD, a variable: options kept elsewhere
                continue
            if word[1:-1] in ("-C", "-c"):
                next(words, None)
            elif not word[1:-1].startswith("-"):
                if word[1:-1] == "init":
                    found.append(m.group(0))
                break
    return found


def summary_label(suite):
    """The label of the suite's own summary, read from its test.sh: the argument of its last top-level print_summary
    (`─── <label> ───`), or the name in front of `: $PASS passed, $FAIL failed` for a suite that prints its own line.
    None when the file shows neither."""
    label = None
    for line in suite.read_text().splitlines():
        m = re.match(r"print_summary(?:\s+(\"[^\"]*\"|'[^']*'|\S+))?\s*$", line)
        if m:
            label = (m.group(1) or "Summary").strip("\"'")
            continue
        m = re.match(r'echo "([\w -]+): \$PASS passed, \$FAIL failed"\s*$', line)
        if m:
            label = m.group(1)
    return label


def missing_end(suite, said):
    """What shows that a run did not get to its end, or None. An exit code of 0 is no proof: a suite that stops half
    way with `exit 0` has it too. The last lines must be a summary with checks in it and no failure, and it must be
    the summary of this suite (#784): a suite that runs another one and stops right after it ends with the summary
    of the other."""
    end = "\n".join([line for line in said.splitlines() if line.strip()][-4:])
    runner = suite.parent / "run_parallel.py"
    if runner.exists():
        m = re.search(r"^─── ([\w-]+) \((\d+) (?:scenarios|blocks)\b[^\n]*\nPASS: ([1-9]\d*)\nFAIL: 0$", end, re.M)
        want = block_count(suite)
        if not m:
            return "no summary of the runner at the end"
        if m.group(1) != suite.parent.name:
            return f"the summary at the end is the one of {m.group(1)}, not of {suite.parent.name}"
        return None if int(m.group(2)) == want else f"the runner ran {m.group(2)} of {want} blocks"
    label = summary_label(suite)
    if label is None:
        return "the suite's test.sh shows no summary of its own, so its end cannot be recognized"
    if re.search(r"^─── " + re.escape(label) + r" ───\nPASS: [1-9]\d*\nFAIL: 0$", end, re.M):
        return None
    if re.search(r"^" + re.escape(label) + r": [1-9]\d* passed, 0 failed$", end, re.M):   # a summary line of its own
        return None
    return f"no summary of {label!r} at the end"


def block_count(suite):
    """How many blocks the file of a parallel suite marks, counted here and not taken from the runner's own word."""
    marked = [line for line in suite.read_text().splitlines() if line.startswith("# ── block: ")]
    if marked:
        return len(marked)
    starts = r"(?:pr_scenario|direct_scenario|wf_scenario|new_scenario|merged_run|for )\b"
    blocks, inside = 0, None   # inside: what ends the function, loop or here-document this line stands in
    for line in (suite.parent / "scenarios.sh").read_text().splitlines():
        if inside is not None:
            if line.startswith(inside) if inside == "done" else line.strip() == inside:
                inside = None
            continue
        doc = re.search(r"<<'?(\w+)'?\s*$", line)
        if re.match(r"\w+\(\) *\{", line):
            if not line.rstrip().endswith("}"):
                inside = "}"
            continue
        blocks += bool(re.match(starts, line))
        if doc:
            inside = doc.group(1)
        elif line.startswith("for ") and not re.search(r"\bdone\b", line):
            inside = "done"
    return blocks


def fixture_suites():
    # Deliberately broad discovery: includes git with -C/-c/arrays/multiline
    # options, lists in Python, plus helper consumers. False positives must
    # isolate too. This inventory is NOT the safety boundary; the behavioral
    # tests below are.
    for suite in sorted((SCRIPTS / "tests").glob("*/test.sh")):
        if suite.parent.name == "git-fixture-isolation":
            continue
        code = suite_code(suite.parent, "*.sh") + suite_code(suite.parent, "*.py")
        if "git_fixture_setup" in code or re.search(r"\bgit\b[^;\n]*\b(init|clone)\b", code) or python_inits(code):
            yield suite


LONG_RUN = 480   # seconds: a `timeout` file with this many or more marks a suite that takes minutes


def is_long(suite):
    """A suite whose `timeout` file gives it LONG_RUN seconds or more. A smaller limit is room for a busy machine, not
    a long run (spec-change has 420 s since #758), and such a suite still runs whole under the hostile caller."""
    try:
        return int("".join(c for c in (suite.parent / "timeout").read_text() if c.isdigit()) or 0) >= LONG_RUN
    except FileNotFoundError:
        return False


PROBE = '''
    set -eu
    . "$1"
    git_fixture_setup
    repo=$(git_fixture_mktemp) || exit 1
    git_fixture_init "$repo" -b main
    # Intentionally use descendant shells and a clone, not only helper calls.
    bash -c 'set -e; cd "$1"; printf content > unignored; git add unignored
             git commit -qm fixture; git tag -am fixture v1
             test "$(git ls-files)" = unignored
             git rev-parse -q --verify "HEAD^{commit}" > /dev/null
             test "$(git cat-file -t refs/tags/v1)" = tag
             test "$(git rev-parse "v1^{commit}")" = "$(git rev-parse HEAD)"' fixture "$repo"
    git clone -q "$repo" "$IDD_GIT_FIXTURE_ROOT/clone"
    git -C "$IDD_GIT_FIXTURE_ROOT/clone" status --porcelain >/dev/null
    printf 'updated\\n' > "$repo/unignored"
    test "$(git -C "$repo" diff --numstat)" = "$(printf '1\\t1\\tunignored')"
    test ! -e "$repo/.git/hooks/pre-commit"
    printf fixture-ok
'''


class IsolationTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="idd-452-regression-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name).resolve()
        self.env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        self.env.update(GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_SYSTEM="/dev/null",
                        GIT_CONFIG_NOSYSTEM="1", GIT_TERMINAL_PROMPT="0")
        # Synthetic HOME/XDG prevent even a regressed helper from reading real
        # user settings. HOME is changed only in the disposable child process.
        for name in ("home", "xdg", "tmp"):
            (self.root / name).mkdir()
        self.env.update(HOME=str(self.root / "home"),
                        XDG_CONFIG_HOME=str(self.root / "xdg"),
                        TMPDIR=str(self.root / "tmp"),
                        PYTHONUSERBASE=site.getuserbase())   # HOME moves: packages installed for the user stay found
        self.caller = self.root / "caller"
        self.caller.mkdir()
        self.git("init", "-q", "-b", "main", "--template=")
        self.git("config", "user.name", "Fixture Caller")
        self.git("config", "user.email", "caller@example.invalid")
        (self.caller / "tracked").write_text("committed\n")
        self.git("add", "tracked")
        self.git("commit", "-qm", "seed")
        (self.caller / "tracked").write_text("staged caller work\n")
        self.git("add", "tracked")
        (self.caller / "tracked").write_text("unstaged caller work\n")

    @staticmethod
    def end_group(process):
        try:   # macOS answers EPERM when all that is left of the group has ended and nobody has collected it
            os.killpg(process.pid, signal.SIGKILL)
        except (ProcessLookupError, PermissionError):
            pass

    def run_cmd(self, argv, *, env=None, cwd=None, seconds=120):
        # not `with`: its end waits for the command without a limit, also when the command could not be ended (#879)
        process = subprocess.Popen(argv, cwd=cwd or self.caller, env=env or self.env,
                                   stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                   start_new_session=True)
        try:
            stdout, stderr = process.communicate(timeout=seconds)
        except subprocess.TimeoutExpired:
            self.end_group(process)
            try:   # a child in a session of its own may hold the pipes: it is not waited for (#879)
                process.communicate(timeout=5)
            except subprocess.TimeoutExpired:
                process.stdout.close()
                process.stderr.close()
            self.fail("disposable fixture process timed out")
        self.end_group(process)   # what it left in the background must not change files while they are compared
        return subprocess.CompletedProcess(argv, process.returncode, stdout, stderr)

    def test_a_command_out_of_time_is_reported_as_that(self):
        # #879: the command has ended, and a child in a session of its own still holds the pipes of the output. macOS
        # refuses the signal to a group that holds only a process nobody has collected; `refused` does so everywhere.
        def refused(pgid, sig):
            raise PermissionError(1, "Operation not permitted")
        leave = ("import subprocess, sys; "
                 "print(subprocess.Popen(['sleep', '60'], start_new_session=True).pid, file=open(sys.argv[1], 'w'))")
        stay = "import os, sys, time; print(os.getpid(), file=open(sys.argv[1], 'w'), flush=True); time.sleep(60)"
        for name, killpg, code in (("sent", os.killpg, leave), ("refused", refused, leave), ("refused-and-running", refused, stay)):
            with self.subTest(signal=name):
                pid, began = self.root / name, time.monotonic()
                try:
                    with mock.patch("os.killpg", killpg), \
                            self.assertRaisesRegex(AssertionError, "disposable fixture process timed out"):
                        self.run_cmd([sys.executable, "-c", code, str(pid)], seconds=5)
                    self.assertLess(time.monotonic() - began, 40, "it waited for a process it could not end")
                finally:
                    os.kill(int(pid.read_text()), signal.SIGKILL)

    def git(self, *args, cwd=None):
        p = self.run_cmd(["git", "-c", "core.hooksPath=/dev/null",
                          "-c", "commit.gpgsign=false", *args], cwd=cwd)
        self.assertEqual(p.returncode, 0, "disposable caller setup failed")
        return p.stdout.decode().strip()

    def assert_unchanged(self, before):
        self.assertTrue(snapshot(self.caller) == before,
                        "suite modified disposable caller files/config/index/refs/objects")

    def probe(self, env, code=PROBE):
        return self.run_cmd(["bash", "-c", code, "fixture", str(HELPER)], env=env)

    def executable(self, path, content):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)
        path.chmod(0o755)
        return path

    def hostile_settings(self):
        canary = self.root / "external-program-ran"
        program = self.executable(self.root / "canary", "#!/bin/sh\n: > " + shlex.quote(str(canary)) + "\nexit 99\n")
        hooks = self.root / "hooks"
        self.executable(hooks / "pre-commit", program.read_text())
        self.executable(hooks / "post-checkout", program.read_text())
        template = self.root / "template"
        self.executable(template / "hooks/pre-commit", program.read_text())
        ignore = self.root / "ignore"
        ignore.write_text("*\n")
        return canary, {
            "core.hooksPath": str(hooks), "core.fsmonitor": str(program),
            "commit.gpgsign": "true", "tag.gpgsign": "true",
            "gpg.program": str(program), "init.templateDir": str(template),
            "core.excludesFile": str(ignore), "core.bare": "true",
        }

    def test_direct_suite_preserves_caller_with_repository_environment(self):
        before = snapshot(self.caller)
        env = dict(self.env, GIT_DIR=str(self.caller / ".git"),
                   GIT_WORK_TREE=str(self.caller),
                   GIT_INDEX_FILE=str(self.caller / ".git/index"),
                   GIT_COMMON_DIR=str(self.caller / ".git"),
                   GIT_OBJECT_DIRECTORY=str(self.caller / ".git/objects"))
        p = self.run_cmd(["bash", str(DOC_SUITE)], env=env)
        self.assert_unchanged(before)
        self.assertEqual(p.returncode, 0, "doc-sync fixture failed under inherited Git env")

    def test_linked_worktree_alias_preserves_shared_repository(self):
        linked = self.root / "linked"
        self.git("worktree", "add", "-qb", "linked", str(linked))
        before = snapshot(self.caller)
        linked_before = snapshot(linked)
        p = self.run_cmd(["git", "-c", "alias.fixture=!bash " + shlex.quote(str(DOC_SUITE)), "fixture"], cwd=linked)
        self.assert_unchanged(before)
        self.assertTrue(snapshot(linked) == linked_before, "suite modified linked worktree")
        self.assertEqual(p.returncode, 0, "linked alias fixture failed")

    def test_plain_fixture_under_caller_tmpdir_cannot_discover_caller(self):
        nested_tmp = self.caller / "temporary"
        nested_tmp.mkdir()
        before = snapshot(self.caller)
        p = self.run_cmd(["bash", "-c", '''
            . "$1"
            git_fixture_setup
            plain=$(git_fixture_mktemp) || exit 1
            if git -C "$plain" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
                exit 91
            fi
        ''', "fixture", str(HELPER)], env=dict(self.env, TMPDIR=str(nested_tmp)))
        self.assert_unchanged(before)
        self.assertEqual(p.returncode, 0, "plain fixture discovered its caller through TMPDIR")

    def test_probe_fails_when_a_step_of_it_fails(self):
        for step in ("add", "commit", "tag", "clone"):
            with self.subTest(step=step):
                shims = self.root / f"no-{step}"
                self.executable(shims / "git", f'''#!/bin/sh
[ "$1" != {step} ] || exit 1
exec {shlex.quote(shutil.which("git"))} "$@"
''')
                p = self.probe(dict(self.env, PATH=str(shims) + os.pathsep + self.env["PATH"]))
                self.assertNotEqual(p.returncode, 0, "the probe hid a failed step")
                self.assertNotIn(b"fixture-ok", p.stdout)

    def test_global_system_and_command_scope_config_are_isolated(self):
        canary, settings = self.hostile_settings()
        config = self.root / "hostile-config"
        for key, value in settings.items():
            self.git("config", "--file", str(config), key, value)
        original = config.read_bytes()
        channels = {
            "global": dict(self.env, GIT_CONFIG_GLOBAL=str(config)),
            "system": dict(self.env, GIT_CONFIG_SYSTEM=str(config), GIT_CONFIG_NOSYSTEM="0"),
            # git quotes the key and the value apart, also where a shell needs no quotes: 'key'='value'
            "parameters": dict(self.env, GIT_CONFIG_PARAMETERS=" ".join(
                "=".join("'" + part.replace("'", "'\\''") + "'" for part in pair) for pair in settings.items())),
        }
        pairs = dict(self.env, GIT_CONFIG_COUNT=str(len(settings)))
        for n, (key, value) in enumerate(settings.items()):
            pairs[f"GIT_CONFIG_KEY_{n}"] = key
            pairs[f"GIT_CONFIG_VALUE_{n}"] = value
        channels["pairs"] = pairs
        for name, env in channels.items():
            with self.subTest(channel=name):
                for key, value in settings.items():   # without the sandbox this channel does reach git
                    p = self.run_cmd(["git", "config", "--get-all", key], env=env)
                    self.assertEqual(p.stdout.decode().splitlines()[-1:], ["false" if key == "core.bare" and name in
                                     ("global", "system") else value], f"{key} does not reach git through this channel")
                before = snapshot(self.caller)
                p = self.probe(env)
                self.assertEqual(p.returncode, 0, "fixture could not commit/tag/clone under hostile config")
                self.assertEqual(p.stdout, b"fixture-ok")
                self.assertFalse(canary.exists(), "inherited program executed")
                self.assertTrue(config.read_bytes() == original, "caller config file changed")
                self.assert_unchanged(before)

    def test_default_xdg_ignore_and_template_environment_are_isolated(self):
        canary, settings = self.hostile_settings()
        ignore = self.root / "xdg/git/ignore"
        ignore.parent.mkdir()
        ignore.write_text("*\n")
        p = self.probe(dict(self.env, GIT_TEMPLATE_DIR=settings["init.templateDir"]))
        self.assertEqual(p.returncode, 0, "default XDG ignore or template leaked into fixture")
        self.assertFalse(canary.exists(), "template hook executed")

    def test_default_xdg_attributes_cannot_turn_text_diffs_into_binary(self):
        attributes = self.root / "xdg/git/attributes"
        attributes.parent.mkdir()
        attributes.write_text("* binary\n")
        p = self.probe(self.env)
        self.assertEqual(p.returncode, 0, "default XDG attributes changed text diff semantics")

    def test_hook_and_attributes_a_test_puts_in_place_still_work(self):
        # The sandbox replaces the caller's files; it does not switch the features
        # off. With core.hooksPath or core.attributesFile set to /dev/null, a test
        # of a refusing hook or of a user attributes file would test nothing.
        p = self.probe(self.env, '''
            . "$1"; git_fixture_setup
            repo=$(git_fixture_mktemp) || exit 1
            git_fixture_init "$repo"
            test -z "$(git -C "$repo" config --local --get-regexp 'hooks|attributes|excludes|fsmonitor|gpgsign')" || exit 81
            printf 'text\n' > "$repo/f"; git -C "$repo" add f || exit 82
            printf '#!/bin/sh\nexit 1\n' > "$repo/.git/hooks/pre-commit"; chmod +x "$repo/.git/hooks/pre-commit"
            if git -C "$repo" commit -qm refused; then exit 83; fi
            mkdir -p "$TMPDIR/mine/git"; printf 'f binary\n' > "$TMPDIR/mine/git/attributes"
            test "$(XDG_CONFIG_HOME="$TMPDIR/mine" git -C "$repo" check-attr binary f)" = 'f: binary: set' || exit 84
            test "$(git -C "$repo" check-attr binary f)" = 'f: binary: unspecified' || exit 85
        ''')
        self.assertEqual(p.returncode, 0, "the sandbox switched off what a test put in place")

    def test_tmpdir_with_ceiling_separator_fails_closed(self):
        nested_tmp = self.caller / "temporary:colon"
        nested_tmp.mkdir()
        before = snapshot(self.caller)
        p = self.probe(dict(self.env, TMPDIR=str(nested_tmp)))
        self.assertNotEqual(p.returncode, 0, "unrepresentable Git discovery boundary accepted")
        self.assert_unchanged(before)

    def test_malformed_config_and_trace_destinations_are_cleared_before_git(self):
        trace = self.caller / "trace-must-not-exist"
        config = self.caller / "invalid-config"
        config.write_text("invalid config syntax\n")
        before = snapshot(self.caller)
        env = dict(self.env, GIT_CONFIG=str(config), GIT_CONFIG_COUNT="invalid",
                   GIT_CONFIG_PARAMETERS="malformed", GIT_TRACE=str(trace),
                   GIT_TRACE2_EVENT=str(trace), GIT_NAMESPACE="foreign",
                   GIT_ALTERNATE_OBJECT_DIRECTORIES=str(self.caller / ".git/objects"),
                   GIT_SHALLOW_FILE=str(self.caller / ".git/shallow"))
        p = self.probe(env)
        self.assertEqual(p.returncode, 0, "helper consulted Git before clearing inherited variables")
        self.assert_unchanged(before)

    def test_init_rejects_empty_outside_existing_and_symlink_paths(self):
        for target in ("empty", "outside", "outside-new", "existing", "symlink", "below-symlink", "parent",
                       "separate-outside", "git-dir-set", "objects-link"):
            with self.subTest(target=target):
                before = snapshot(self.caller)
                env = dict(self.env, FIXTURE_CALLER=str(self.caller), FIXTURE_TARGET=target)
                p = self.probe(env, '''
                    . "$1"; git_fixture_setup; set --
                    case "$FIXTURE_TARGET" in
                      empty) target="" ;;
                      outside) target="$FIXTURE_CALLER" ;;
                      outside-new) target="$FIXTURE_CALLER/new" ;;
                      below-symlink) ln -s "$FIXTURE_CALLER" "$IDD_GIT_FIXTURE_ROOT/link"
                                     target="$IDD_GIT_FIXTURE_ROOT/link/new" ;;
                      parent) target="$IDD_GIT_FIXTURE_ROOT/../new" ;;
                      separate-outside) target="$IDD_GIT_FIXTURE_ROOT/new"; set -- "--separate-git-dir=$FIXTURE_CALLER/gd" ;;
                      git-dir-set) target="$IDD_GIT_FIXTURE_ROOT/new"; export GIT_DIR="$FIXTURE_CALLER/.git" ;;
                      objects-link) target=$(git_fixture_mktemp) || exit 1; set -- --bare
                                    ln -s "$FIXTURE_CALLER/.git/objects" "$target/objects" ;;
                      existing) target=$(git_fixture_mktemp) || exit 1
                                git_fixture_init "$target" ;;
                      symlink) target="$IDD_GIT_FIXTURE_ROOT/link"
                               ln -s "$FIXTURE_CALLER" "$target" ;;
                    esac
                    git_fixture_init "$target" "$@"
                    printf should-not-continue
                ''')
                self.assertNotEqual(p.returncode, 0, "unsafe init target accepted")
                self.assertNotIn(b"should-not-continue", p.stdout)
                self.assert_unchanged(before)

    def test_init_refuses_arguments_it_does_not_know_before_git_runs(self):
        marker = self.root / "git-ran"
        shims = self.root / "git-marks"
        self.executable(shims / "git", "#!/bin/sh\n: > " + shlex.quote(str(marker)) + "\nexit 0\n")
        env = dict(self.env, PATH=str(shims) + os.pathsep + self.env["PATH"])
        caller = str(self.caller)
        for args in ([caller], ["-b", "main", caller], ["--", caller], ["-b"], ["-b", ""], ["-b", "--bare"], ["-bmain"],
                     ["--separate-git-dir", caller], ["--separate-git-dir=gd"], ["--separate-git-dir=" + caller],
                     ["--template=" + caller], ["--shared"], ["-q"], ["--initial-branch=main"], [""],
                     ["--object-format=other"]):
            with self.subTest(args=[a.replace(caller, "<caller>") for a in args]):
                before = snapshot(self.caller)
                p = self.run_cmd(["bash", "-c", '''. "$1"; shift; git_fixture_setup
                                  git_fixture_init "$IDD_GIT_FIXTURE_ROOT/new" "$@"; printf should-not-continue''',
                                  "fixture", str(HELPER), *args], env=env)
                self.assertNotEqual(p.returncode, 0, "unknown init argument accepted")
                self.assertIn(b"FATAL: Git fixture", p.stderr)
                self.assertNotIn(b"should-not-continue", p.stdout)
                self.assertFalse(marker.exists(), "git ran")
                self.assert_unchanged(before)

    def test_init_makes_the_shapes_the_suites_use(self):
        p = self.probe(self.env, '''
            set -eu
            . "$1"; git_fixture_setup
            cd "$TMPDIR"
            git_fixture_init "$TMPDIR/made/on the way "          # missing directories, a name that ends in a space
            test -d "$TMPDIR/made/on the way /.git/info"
            git_fixture_init . -b trunk
            test "$(git symbolic-ref --short HEAD)" = trunk
            git_fixture_init "$TMPDIR/o/r.git" --bare
            test "$(git -C "$TMPDIR/o/r.git" rev-parse --is-bare-repository)" = true
            git_fixture_init "$TMPDIR/both" --bare -b main --object-format=sha1
            test "$(git -C "$TMPDIR/both" symbolic-ref --short HEAD)" = main
            git_fixture_init "$TMPDIR/gd/top" --separate-git-dir="$TMPDIR/gd"
            test "$(cd "$TMPDIR/gd/top" && git rev-parse --absolute-git-dir)" = "$TMPDIR/gd"
        ''')
        self.assertEqual(p.returncode, 0, p.stderr.decode(errors="replace")[-400:])

    def test_fixture_repositories_start_no_background_maintenance(self):
        # #838: `git commit` can start `git maintenance run --auto` in the background, which holds a lock file under
        # .git/objects for a moment; a suite that copies the repository just then fails in `cp -R`. Every repository a
        # suite makes (git_fixture_init, plain git init, git clone, bare) starts with maintenance and auto gc off,
        # also when the suite has emptied the private global config (rest-queue does) or points it at a file of its own.
        p = self.probe(self.env, '''
            set -eu
            . "$1"; git_fixture_setup
            : > "$GIT_CONFIG_GLOBAL"
            check() { test "$(git -C "$1" config --get maintenance.auto)" = false; test "$(git -C "$1" config --get gc.auto)" = 0; }
            git_fixture_init "$TMPDIR/a" -b main
            git -C "$TMPDIR/a" -c user.name=t -c user.email=t@e commit -q --allow-empty -m one
            check "$TMPDIR/a"
            git init -q "$TMPDIR/plain"; check "$TMPDIR/plain"
            git_fixture_init "$TMPDIR/o/r.git" --bare; check "$TMPDIR/o/r.git"
            git clone -q "$TMPDIR/a" "$TMPDIR/c"; check "$TMPDIR/c"
            GIT_CONFIG_GLOBAL="$TMPDIR/own" git clone -q "$TMPDIR/a" "$TMPDIR/d"; GIT_CONFIG_GLOBAL="$TMPDIR/own" check "$TMPDIR/d"
            printf ok
        ''')
        self.assertEqual(p.returncode, 0, p.stderr.decode(errors="replace")[-400:])
        self.assertEqual(p.stdout, b"ok")

    def test_setup_preserves_parent_environment_and_cleans_owned_root(self):
        p = self.probe(self.env, '''
            . "$1"
            export GIT_DIR=parent-sentinel GIT_CONFIG_COUNT=invalid
            ( git_fixture_setup; printf '%s\n' "$IDD_GIT_FIXTURE_ROOT" )
            test "$GIT_DIR" = parent-sentinel && test "$GIT_CONFIG_COUNT" = invalid
        ''')
        self.assertEqual(p.returncode, 0, "setup changed invoking shell environment")
        self.assertFalse(Path(p.stdout.decode().strip()).exists(), "sandbox was not cleaned")

    def integrity_driver(self):
        # Used from real Git hook/rebase processes. Compare within the callback,
        # so the intentional outer commit/rebase is not mistaken for corruption.
        driver = self.root / "integrity-driver.py"
        driver.write_text('''import os, pathlib, runpy, subprocess, sys
snap = runpy.run_path(sys.argv[1])["snapshot"]
roots = [pathlib.Path(p) for p in sys.argv[3:]]
before = [snap(p) for p in roots]
r = subprocess.run(["bash", sys.argv[2]], capture_output=True)
if r.returncode or before != [snap(p) for p in roots]:
    sys.exit(92)
''')
        return " ".join(shlex.quote(str(x)) for x in
                        [shutil.which("python3"), driver, Path(__file__), DOC_SUITE])

    def test_actual_precommit_hook_in_linked_worktree(self):
        linked = self.root / "linked"
        self.git("worktree", "add", "-qb", "linked", str(linked))
        (linked / "hook-change").write_text("intentional caller change\n")
        self.git("add", "hook-change", cwd=linked)
        hooks = self.root / "entry-hooks"
        command = self.integrity_driver() + " " + shlex.quote(str(self.caller)) + " " + shlex.quote(str(linked))
        self.executable(hooks / "pre-commit", '''#!/bin/sh
# A regression must fail, not recursively launch hooks until timeout.
[ "${IDD_452_HOOK_ACTIVE:-}" != 1 ] || exit 93
export IDD_452_HOOK_ACTIVE=1
''' + command + "\n")
        p = self.run_cmd(["git", "-c", f"core.hooksPath={hooks}",
                          "commit", "-qm", "intentional outer commit"], cwd=linked)
        self.assertEqual(p.returncode, 0, "hook fixture changed caller state or failed")
        self.assertEqual(self.git("show", "HEAD:hook-change", cwd=linked), "intentional caller change")
        self.assertEqual(self.git("rev-list", "--count", "HEAD", cwd=linked), "2")

    def test_actual_rebase_exec_in_linked_worktree(self):
        linked = self.root / "linked"
        self.git("worktree", "add", "-qb", "linked", str(linked))
        (linked / "change").write_text("intentional change\n")
        self.git("add", "change", cwd=linked)
        self.git("commit", "-qm", "intentional change", cwd=linked)
        config_before = (self.caller / ".git/config").read_bytes()
        index_before = (self.caller / ".git/index").read_bytes()
        command = self.integrity_driver() + " " + shlex.quote(str(self.caller)) + " " + shlex.quote(str(linked))
        p = self.run_cmd(["git", "rebase", "--force-rebase", "--exec", command, "main"], cwd=linked)
        self.assertEqual(p.returncode, 0, "rebase exec fixture changed caller state or failed")
        self.assertTrue((self.caller / ".git/config").read_bytes() == config_before)
        self.assertTrue((self.caller / ".git/index").read_bytes() == index_before)

    def test_mktemp_success_with_empty_or_relative_output_is_rejected(self):
        shimdir = self.root / "empty-bin"
        for output in ("", "."):
            with self.subTest(output=output):
                self.executable(shimdir / "mktemp", "#!/bin/sh\nprintf '%s' " + shlex.quote(output) + "\n")
                p = self.probe(dict(self.env, PATH=str(shimdir) + os.pathsep + self.env["PATH"]))
                self.assertNotEqual(p.returncode, 0)
                self.assertIn(b"invalid directory", p.stderr)

    def test_drift_guard_all_git_fixture_suites_use_common_setup(self):
        suites = list(fixture_suites())
        names = {s.parent.name for s in suites}
        # One of each shape discovery has to see: test.sh itself, a suite whose
        # test.sh only starts a runner, and one that takes another suite's lib.sh.
        self.assertLessEqual({"doc-sync-sweep", "close-stage", "rest-queue", "rest-queue-sweep"}, names,
                             "fixture discovery lost existing consumers")
        self.assertGreaterEqual(len(suites), 30, "fixture discovery lost existing consumers")
        for suite in suites:
            with self.subTest(suite=suite.parent.name):
                code = suite_code(suite.parent, "*.sh")
                self.assertIn("git_fixture_setup", code, "new Git fixture suite bypasses common isolation")
                self.assertIn("git_fixture_init", code, "new Git fixture suite bypasses checked initialization")
                self.assertEqual([], RAW_INIT.findall(code), "git init outside git_fixture_init")
                self.assertEqual([], python_inits(code), "git init in Python inside a shell file of the suite")
                self.assertEqual([], UNCHECKED_MKTEMP.findall(code), "an allocation whose failure does not end the suite")
                for tool in sorted(suite.parent.glob("*.py")):
                    name = f"{suite.parent.name}/{tool.name}"
                    inits = python_inits(suite_code_of(tool.read_text()))
                    if name not in PYTHON_INITS:
                        self.assertEqual([], inits, f"{name} runs git init outside git_fixture_init")
                        continue
                    self.assertTrue(inits, f"{name} has no git init: take it off the list")
                    if "does not run" in PYTHON_INITS[name]:
                        self.assertNotIn(tool.name, code, f"{name} is run by the suite")

    def test_raw_init_is_recognized(self):
        for line in ('git init -q x', 'git -C "$a b" init', 'git "${GIT[@]}" init -q', "git -C $R -c a.b=c init",
                     'git --git-dir=x init'):
            self.assertTrue(RAW_INIT.search(line), line)
        for line in ("git commit -q -m init", "git_fixture_init x", "git -C x submodule update --init",
                     'git -C "$R" commit -qm "init"'):
            self.assertFalse(RAW_INIT.search(line), line)

    def test_a_suite_whose_only_init_is_in_python_is_in_the_inventory(self):
        self.assertTrue(python_inits('subprocess.run([\n    "git",\n    "init",\n    path])'))
        self.assertIn("or python_inits(code)", inspect.getsource(fixture_suites))

    def test_python_init_is_recognized(self):
        for code in ('subprocess.run(["git", "init", "-q", d])', "run(['git', 'init'])", 'x = ("git", "init", d)',
                     'subprocess.run([\n    "git",\n    "-C", d,\n    "-c", "a.b=c",\n    "init",\n    "-q",\n])',
                     'run(["/usr/bin/git", "--bare", *GUARD, "init"])', 'git(d, "init", "-q")', 'run("init", "-q")'):
            self.assertEqual(1, len(python_inits(code)), code)
        for code in ('run(["git", "commit", "-m", "init"])', 'run(["git", "-C", "init", "status"])', 'git(d, "commit", "-m", "init")',
                     'run(["git", "submodule", "update", "--init"])', 'run(["git-lfs", "init"])', 'x = ["init"]'):
            self.assertEqual([], python_inits(code), code)

    def test_unchecked_allocation_is_recognized(self):
        for line in ('S="$(mktemp -d)/ran"', 'S="$(git_fixture_mktemp)/ran" || exit 1', 'W=$(mktemp -d "${TMPDIR:-/tmp}/a.XXX")',
                     'W="$(git_fixture_mktemp)"; cd "$W"', 'W="$(command mktemp)"',
                     'export W="$(git_fixture_mktemp)" || exit 1', 'local d=$(mktemp -d) || return 1'):
            self.assertTrue(UNCHECKED_MKTEMP.search(line), line)
        for line in ('W="$(git_fixture_mktemp)" || exit 1; S="$W/ran"', 'd=$(mktemp -d "$T/a.XXX") || return 1', 'I="$(mktemp)" || exit 1'):
            self.assertFalse(UNCHECKED_MKTEMP.search(line), line)

    def test_a_run_that_stops_half_way_is_recognized(self):
        tests = SCRIPTS / "tests"
        plain, parallel = tests / "doc-sync-sweep/test.sh", [tests / "close-stage/test.sh", tests / "rest-queue/test.sh"]
        whole = "  ✓ a\n\n─── doc-sync-sweep ───\nPASS: 25\nFAIL: 0\n"
        self.assertIsNone(missing_end(plain, whole))
        self.assertIsNone(missing_end(tests / "idd-worktree/test.sh", "x\nResults: 50 passed, 0 failed\nALL GREEN\n"))
        self.assertIsNone(missing_end(tests / "idd-ci-gate/test.sh", "idd-ci-gate: 83 passed, 0 failed\n"))
        for said in ("", "  ✓ a\n", whole.replace("25", "0"), whole.replace("FAIL: 0", "FAIL: 1"),
                     whole + "  ✓ b\n  ✓ c\n  ✓ d\n  ✓ e\n", "Results: 0 passed, 0 failed\n"):
            self.assertIsNotNone(missing_end(plain, said), said)
        # #784: the summary at the end must be this suite's. A suite that runs another one and stops right after it
        # ends with the other suite's summary, and that is not its own end.
        for said in ("─── edit-run ───\nPASS: 25\nFAIL: 0\n", "─── Summary ───\nPASS: 25\nFAIL: 0\n",
                     "Results: 50 passed, 0 failed\nALL GREEN\n", "idd-ci-gate: 83 passed, 0 failed\n"):
            self.assertIsNotNone(missing_end(plain, said), said)
        self.assertIsNotNone(missing_end(tests / "idd-ci-gate/test.sh", "x: 83 passed, 0 failed\n"))
        for suite in parallel:
            blocks = block_count(suite)
            self.assertGreater(blocks, 20)
            end = "─── {} ({} blocks in 9 processes, 4 at a time) ───\nPASS: 9\nFAIL: 0\n"
            self.assertIsNone(missing_end(suite, end.format(suite.parent.name, blocks)))
            self.assertIsNotNone(missing_end(suite, end.format(suite.parent.name, blocks - 1)))
            self.assertIsNotNone(missing_end(suite, "─── block ───\nPASS: 9\nFAIL: 0\n"))
            other = "rest-queue" if suite.parent.name == "close-stage" else "close-stage"
            self.assertIsNotNone(missing_end(suite, end.format(other, blocks)))

    def test_every_fixture_suite_has_a_summary_of_its_own(self):
        """missing_end needs each suite's summary to be its own: a label no other fixture suite ends with, and not the
        generic one that print_summary uses without an argument (#784)."""
        labels = {}
        for suite in fixture_suites():
            if (suite.parent / "run_parallel.py").exists():
                continue
            label = summary_label(suite)
            with self.subTest(suite=suite.parent.name):
                self.assertIsNotNone(label, "no print_summary and no summary line of its own")
                self.assertNotIn(label, ("Summary", "block"), "the generic label of print_summary")
            labels.setdefault(label, []).append(suite.parent.name)
        self.assertEqual({}, {k: v for k, v in labels.items() if len(v) > 1}, "suites that end with the same summary")

    # ── every suite, each under a disposable caller of its own ──

    def suite_caller(self):
        # A path without the suite's name: idd-ci-gate looks for its own in a list of worktree paths.
        base = Path(tempfile.mkdtemp(prefix="run-", dir=self.root))
        shutil.copytree(self.caller, base / "caller", symlinks=True)
        (base / "caller/temporary").mkdir()
        return base, base / "caller"

    def run_suite(self, suite, env, caller, seconds=1500):
        p = self.run_cmd(["bash", str(suite)], env=env, cwd=caller, seconds=seconds)
        return p, (p.stdout + p.stderr).decode(errors="replace")   # run_parallel.py passes a block's stderr on as output

    def failed_allocation(self, suite):
        """mktemp fails: at once, and on the second call. The suite must end before git runs."""
        problems = []
        parallel = (suite.parent / "run_parallel.py").exists()   # its blocks allocate at the same time: no second call to name
        for allocation in (1,) if parallel else (1, 2):
            base, caller = self.suite_caller()
            count, git_called, shims = base / "count", base / "git-called", base / "bin"
            count.write_text("0")
            self.executable(shims / "git", "#!/bin/sh\n: > " + shlex.quote(str(git_called)) + "\nexit 98\n")
            fails = "true" if parallel else f'[ "$n" -eq {allocation} ]'
            self.executable(shims / "mktemp", f'''#!/bin/sh
n=$(cat {shlex.quote(str(count))}); n=$((n + 1)); echo "$n" > {shlex.quote(str(count))}
if {fails}; then exit 73; fi
exec {shlex.quote(shutil.which("mktemp"))} "$@"
''')
            before = snapshot(caller)
            p, said = self.run_suite(suite, dict(self.env, PATH=str(shims) + os.pathsep + self.env["PATH"]), caller)
            where = f"mktemp call {allocation} fails: "
            if p.returncode == 0:
                problems.append(where + "the suite passed")
            if "Git fixture mktemp -d failed" not in said:
                problems.append(where + "the suite did not use the checked allocation")
            if git_called.exists() and not (allocation == 2 and suite.parent.name in SCANS_CHECKOUT):
                problems.append(where + "git ran")
            if snapshot(caller) != before:
                problems.append(where + "the caller changed")
        return problems

    def hostile_caller(self, suite):
        """→ base, caller, environment: every channel through which a caller's git state reaches a suite"""
        base, caller = self.suite_caller()
        git_dir = str(caller / ".git")
        home = base / "home"
        home.mkdir()
        if suite.parent.name not in SCANS_CHECKOUT:
            shutil.copy(self.hostile_config, home / ".gitconfig")
        config = str(self.hostile_config)
        return base, caller, dict(
            self.env, HOME=str(home), XDG_CONFIG_HOME=str(self.root / "xdg"), TMPDIR=str(caller / "temporary"),
            GIT_CONFIG_GLOBAL=config, GIT_CONFIG_SYSTEM=config, GIT_CONFIG_NOSYSTEM="0", GIT_CONFIG=config,
            GIT_DIR=git_dir, GIT_WORK_TREE=str(caller), GIT_COMMON_DIR=git_dir, GIT_INDEX_FILE=git_dir + "/index",
            GIT_OBJECT_DIRECTORY=git_dir + "/objects", GIT_TEMPLATE_DIR=self.hostile_template,
            GIT_CONFIG_COUNT="1", GIT_CONFIG_KEY_0="core.bare", GIT_CONFIG_VALUE_0="true")

    def failed_init(self, suite):
        """git init fails, under the hostile caller: the suite must stop, with the caller as it was."""
        base, caller, env = self.hostile_caller(suite)
        marker = base / "init-called"
        self.executable(base / "bin/git", f'''#!/bin/sh
for arg do
    if [ "$arg" = init ]; then : > {shlex.quote(str(marker))}; exit 73; fi
done
exec {shlex.quote(shutil.which("git"))} "$@"
''')
        before = snapshot(caller)
        p, said = self.run_suite(suite, dict(env, PATH=str(base / "bin") + os.pathsep + env["PATH"]), caller)
        checks = ((marker.exists(), "git init fails: no init was reached"),
                  (p.returncode != 0, "git init fails: the suite passed"),
                  ("Git fixture init failed" in said, "git init fails: the suite did not say so"),
                  (snapshot(caller) == before, "git init fails: the caller changed"))
        return [what for ok, what in checks if not ok]

    def whole_run(self, suite):
        """The whole suite under the hostile caller: it passes, and the caller is as it was."""
        _, caller, env = self.hostile_caller(suite)
        before = snapshot(caller)
        p, said = self.run_suite(suite, env, caller, seconds=7200)
        problems = [] if snapshot(caller) == before else ["hostile caller: the caller's files, config, index, refs or objects changed"]
        if p.returncode != 0:
            lines = [l for l in said.splitlines() if l.lstrip().startswith(("✗", "FAIL", "Failed:"))]
            problems.append(f"hostile caller: the suite exited {p.returncode}\n" + "\n".join(lines[:20] or said.splitlines()[-10:]))
        elif missing_end(suite, p.stdout.decode(errors="replace")):
            problems.append("hostile caller: the suite exited 0 but did not get to its end: "
                            + missing_end(suite, p.stdout.decode(errors="replace")))
        return problems

    @staticmethod
    def problems_of(job):
        suite, check = job
        try:
            return check(suite)
        except Exception as error:   # one that ends early must not hide what the others found
            return [f"{type(error).__name__}: {error}"]

    def test_every_fixture_suite(self):
        canary, settings = self.hostile_settings()
        self.hostile_config = self.root / "hostile-config"
        self.hostile_template = settings["init.templateDir"]
        for key, value in settings.items():
            self.git("config", "--file", str(self.hostile_config), key, value)
        (self.root / "xdg/git").mkdir()
        (self.root / "xdg/git/ignore").write_text("*\n")
        (self.root / "xdg/git/attributes").write_text("* binary\n")
        full = bool(os.environ.get("IDD_ISOLATION_FULL"))
        jobs = []
        print(flush=True)   # unittest left its line open, and run-all-tests.sh reads a SKIP at the start of a line
        # Long suites first, so that none of them starts when the rest is done.
        for suite in sorted(fixture_suites(), key=lambda s: not is_long(s)):
            if is_long(suite) and not full:
                print(f"SKIP the whole of {suite.parent.name} under a hostile caller: only up to its first repository "
                      "(IDD_ISOLATION_FULL=1 runs it all)", flush=True)
            else:
                jobs.append((suite, self.whole_run))
            jobs += [(suite, self.failed_allocation), (suite, self.failed_init)]
        with ThreadPoolExecutor(min(8, os.cpu_count() or 2)) as pool:
            results = list(pool.map(self.problems_of, jobs))
        for (suite, check), problems in zip(jobs, results):
            with self.subTest(suite=suite.parent.name, check=check.__name__):
                self.assertEqual([], problems, "\n".join(problems))
        self.assertFalse(canary.exists(), "a suite ran an inherited program")


if __name__ == "__main__":
    # Started in the background or under nohup, this process ignores them, and
    # so would the suites; plan-routing-consistency checks what they do on a signal.
    signal.signal(signal.SIGINT, signal.default_int_handler)
    signal.signal(signal.SIGHUP, signal.SIG_DFL)
    unittest.main(verbosity=2)
