# Git fixture isolation (#452)

A suite that creates Git repositories sets up the test-only helper before its
first Git command. That protects a suite run on its own as well as one run by
`run-all-tests.sh`. The assertion library and the aggregate runner do not change
the Git configuration of suites that only inspect the source checkout.

```bash
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
REPO=$(git_fixture_mktemp) || exit 1
git_fixture_init "$REPO" -b main
git -C "$REPO" add . || exit 1
git -C "$REPO" commit --allow-empty -qm fixture || exit 1
```

- `git_fixture_setup` owns a private root and its EXIT cleanup. Compose further
  cleanup as `trap 'cleanup; git_fixture_cleanup' EXIT`. Exports such as
  `GIT_AUTHOR_NAME` go after it: it clears every `GIT_*` variable.
- `git_fixture_init <directory> [init options]` makes the directory when it is
  missing. It takes `-b <name>`, `--bare`, `--object-format=<sha1|sha256>` and
  `--separate-git-dir=<absolute directory>`, and refuses any other argument before Git
  runs: a second path would be the repository `git init` really makes. It
  refuses a path that is empty, outside the root, behind a link that leads out of
  it, or already a repository, and it refuses to run while `GIT_DIR` or a similar
  variable is set. It exits on failure; where a failure is an answer, put it in
  parentheses: `if (git_fixture_init "$R" --object-format=sha256) 2>/dev/null`.
- Every allocation in a command substitution, **and every wrapper around it**, needs
  `|| exit 1`: an `exit` in a substitution does not stop its parent shell, and these
  suites do not use `set -e`. An empty `$R` makes `git -C "$R"` act on the current
  directory. Split `export TMPDIR=$(...)` into a checked assignment and `export TMPDIR`.
- A suite whose scenarios run in parallel (`run_parallel.py`) calls the setup in the
  lines every block gets: `close-stage/scenarios.sh`, `rest-queue/lib.sh`.
- A program started with `env -i` gets none of this. Hand it the variables
  (`GITENV` in `spec-wrapper-contract`) or a `HOME` of its own.

## Isolation boundary

| Input | Treatment |
| --- | --- |
| Every inherited `GIT_*` variable: repository location, index, objects, config parameters and pairs, identity, namespace, trace output, future names | Cleared by name before any Git call. Malformed inherited config can make even `git rev-parse --local-env-vars` fail. |
| Global and system config | One private global file that holds an identity and turns background maintenance and auto gc off; no system config. The original files are not read or written. rest-queue empties the private file, because `rest-queue.py` copies an identity it finds. |
| Default ignore and attributes files | `XDG_CONFIG_HOME` is a private empty directory; system attributes are off. |
| Templates | A private one: an empty `hooks/`, an empty `info/exclude`, and a `config` with `maintenance.auto=false` and `gc.auto=0` that every repository made by `git init` or `git clone` starts with (#838). A commit otherwise can start `git maintenance run --auto` in the background, and its lock file under `.git/objects` can vanish while a suite copies the repository with `cp -R`. The template keeps that setting when a suite empties or replaces the global file. |
| `TMPDIR` inside the caller's worktree | A discovery ceiling at the root. A root that contains `:` is refused, because Git cannot name it as one ceiling. |
| Allocation or init failure | The suite ends before later operations; nothing falls back to the current directory. |
| Parent shell | Not changed. Run suites with `bash`; do not source them. |

The caller's files are **replaced**, not switched off. The helper sets no
`core.hooksPath`, `core.attributesFile`, `core.excludesFile` or `core.fsmonitor`:
with those at `/dev/null`, a test that installs a refusing hook or a user attributes
file would test nothing and still pass. Tests of one inherited variable set it for
the one call they are about (`GIT_CONFIG` in rest-queue and close-stage, `GIT_DIR`
in spec-change, `GIT_CONFIG_SYSTEM` with `GIT_CONFIG_NOSYSTEM=0` in
merge-completeness, `GIT_CEILING_DIRECTORIES` in git-ignore-block).

`plan-routing-consistency` also scans the checkout it lives in, where the user's own
ignore rules count. That scan runs under `as_user`, which clears the `GIT_*` names
and gives back the user's `XDG_CONFIG_HOME`.

Not covered: a hostile Git executable, `PATH` or shell startup file, tests that
override the settings on purpose, and the search tools of merge-completeness
(`bounded*.py`, `fuzzrename*.py`), which `test.sh` does not run.

A plain `mktemp -d` ignores `TMPDIR` on macOS and lands outside the root, where
`git_fixture_init` refuses it; on Linux it lands inside. Use `git_fixture_mktemp`.

## What the suite checks

```bash
bash plugins/issue-driven-dev/scripts/tests/git-fixture-isolation/test.sh
IDD_ISOLATION_FULL=1 bash plugins/issue-driven-dev/scripts/tests/git-fixture-isolation/test.sh
```

The harness builds disposable callers with a synthetic HOME and XDG directory, injects
hostile state, and compares file bytes, modes and link targets of the caller. It
covers direct runs, linked-worktree aliases, hooks and `rebase --exec`, each config
channel, ignore, attributes and templates, malformed environments, and unsafe init
targets. It never prints inherited values.

The inventory is not written down here: the suites are found by their use of the
helper or of `git init`/`git clone` in any `*.sh` or `*.py` of the suite. Each one
found must call the setup, must not call `git init` itself (in a shell file or as a
Python argument list; the few exceptions are listed with a reason), must check every
`mktemp` before its result is used, must stop before Git when
an allocation fails, and must stop with the caller unchanged when `git init` fails
under a hostile caller. Each suite without a `timeout` file is then run from end to
end under that caller, and has to reach its summary: an exit code of 0 alone does not
count. The long ones (those with a `timeout` file) would double the
time of the CI job, so they get the last step only with `IDD_ISOLATION_FULL=1`; a
`SKIP` line names each of them, and the summary of `run-all-tests.sh` repeats it.
