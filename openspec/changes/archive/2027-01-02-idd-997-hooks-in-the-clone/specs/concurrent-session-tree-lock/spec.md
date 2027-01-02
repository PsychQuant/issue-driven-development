## ADDED Requirements

### Requirement: The git hooks of the main folder in the clone of an issue

`git clone` copies neither `core.hooksPath`, which is in the local configuration, nor the files in the git directory, and git prints nothing when there is no hook: a push from the clone looks the same as one whose `pre-push` passed. `scripts/idd-clone.py create` SHALL therefore set `core.hooksPath` in the clone where the clone can run the same hooks, and SHALL say in one line what holds in every case.

A hook is an executable file in the folder git reads hooks from (`core.hooksPath`, else `hooks` in the git directory) whose name is one of this closed list: `applypatch-msg`, `commit-msg`, `post-applypatch`, `post-checkout`, `post-commit`, `post-index-change`, `post-merge`, `post-rewrite`, `pre-applypatch`, `pre-auto-gc`, `pre-commit`, `pre-merge-commit`, `pre-push`, `pre-rebase`, `prepare-commit-msg`, `reference-transaction`, `sendemail-validate`. An empty `core.hooksPath` turns the hooks off. Hooks that a newer git reads from the configuration (`hook.<name>.command`) SHALL NOT be looked at. A hook of the main folder runs in another folder when git finds one of the same name there and either both folders have the same `core.hooksPath` or the two files have the same content.

In a clone that it makes, `create` SHALL set `core.hooksPath` to the value of the main folder, as it is written there, only when every one of these holds. The list is closed; otherwise it SHALL set nothing.

1. The main folder has a value, and git does not give the clone the same one already (a global setting does).
2. The value is the relative path of a folder inside the working tree: it does not begin with `/` or `~`, has no part `..` or `.git`, and is not the top of the working tree.
3. git lists no untracked file in that folder of the main folder, files it ignores included. A tracked hook can read such a file, and then every commit in the clone would fail.
4. In the clone git tracks a file in that folder, and no part of the path is a symbolic link.

It SHALL set the value after the submodules are checked out, and SHALL run none of the carried hooks itself. It SHALL copy no file of a git directory. A clone that is used again SHALL keep the setting it has, also none.

`create` SHALL print one line on stderr that begins `hooks:` (closed list): `hooks: carried`, with the value and the hooks, and with the hooks of the main folder that are not in the clone when there are any; `hooks: none` when the main folder runs no hook; `hooks: same` when a new clone runs the hooks of the main folder without a setting of its own; `hooks: not run in the clone`, with the hooks, where the main folder runs them from, and the reason; or `hooks: kept` when a clone that is used again runs the hooks of the main folder. The line SHALL hold no control character of a value or a file name.

`scripts/idd-clone.py hooks --cwd <dir>` SHALL print one line on stdout when the main folder that the working tree of `<dir>` was made from (a clone of `create`, a folder of rest mode, a linked worktree) runs a hook that does not run in `<dir>`, naming those hooks and where the main folder runs them from, and one line when that cannot be told. Otherwise it SHALL print nothing. It SHALL exit `0` in each of these cases, because it is a notice and a person may have left the hooks out, and `2` on a usage error.

`/idd-all` SHALL run that command in Phase 5 before the push of a pull-request run, rest mode included, and before the close stage of a direct-commit run; `idd-implement` SHALL run it before its own push, and `/idd-all-chain` before the push of the cluster branch. A printed line SHALL go into the report word for word, and the run SHALL NOT then report that the checks before the push passed. The folder of a rest run has no hooks (capability `idd-all-rest`), and the line says so there.

The git commands of `idd-clone.py cleanup` SHALL run no hook of the clone.

#### Scenario: A push from the clone runs the hook of the main folder

- **GIVEN** a main folder with `core.hooksPath=.githooks` and a tracked `.githooks/pre-push` that is on origin
- **WHEN** `idd-clone.py create 7` made the clone, and a commit is pushed from it
- **THEN** `pre-push` ran, and the push failed when the hook failed

##### Example: what create does with the hooks of the main folder

| the main folder | `core.hooksPath` the clone gets | the line |
| --- | --- | --- |
| `.githooks`, tracked and on origin, with `pre-commit` and `pre-push` | `.githooks` | `hooks: carried …` with both; a commit and a push from the clone run them |
| the same, written `./.githooks/` | `./.githooks/` | `hooks: carried …` |
| `.githooks` that holds only a tracked README | `.githooks` | `hooks: carried … (no hook in it)` |
| `.githooks` with `pre-push` on origin and a `pre-commit` origin does not have | `.githooks` | `hooks: carried … (pre-push); not in the clone: pre-commit` |
| `.githooks` with `post-checkout`, and a submodule | `.githooks` | `hooks: carried …`; `create` ran no hook |
| an absolute path; `../hooks`; `~/hooks`; `.`; `.git/hooks` | none | `hooks: not run in the clone …`, not a folder inside the working tree |
| `.githooks`, not tracked | none | `hooks: not run in the clone …` with the file |
| `.husky`, tracked, whose hook reads the ignored `.husky/_/husky.sh` | none | `hooks: not run in the clone …` with that file; a commit and a push from the clone go through |
| `.githooks` is a symbolic link; `tools/hooks` with `tools` one | none | `hooks: not run in the clone …` with the link |
| `.githooks`, tracked only in a commit origin does not have | none | `hooks: not run in the clone …` |
| no value, `pre-push` in the git directory | none | `hooks: not run in the clone …` |
| a global `.githooks`, tracked and on origin | none of its own | `hooks: same …`; a push from the clone runs the hook |
| `pre-push` that a git template puts into both | none | `hooks: same …` |
| an absolute path, and a git template that puts another `pre-push` into the clone | none | `hooks: not run in the clone …` |
| only `pre-push.sample`; a folder named `pre-commit`; a file that is not executable; an empty value | none | `hooks: none …` |
| `.githooks`, and a clone of an earlier call whose value the person changed or removed | as the person left it | `hooks: not run in the clone …: the clone was there before …` |
| `.githooks`, and a clone of an earlier call that has it | unchanged | `hooks: kept …` |

#### Scenario: A folder that does not run the hooks is told before the push

- **GIVEN** a main folder whose `pre-push` is its quality gate, and a clone of it in which that hook does not run
- **WHEN** a run is about to push from the clone
- **THEN** one line names `pre-push` before the push, the push is made, and the report holds the line

##### Example: what hooks says about a folder

| `--cwd` | stdout | exit |
| --- | --- | --- |
| a clone with the setting; the main folder; a linked worktree | empty | 0 |
| a clone without the setting, or a folder below its top | `hooks: not run here …` with `pre-push` and `core.hooksPath=.githooks` | 0 |
| a clone with the setting, or a linked worktree, on a branch without the folder | the same line | 0 |
| a clone in which two hooks do not run | one line with both | 0 |
| a folder of a rest run | the same line | 0 |
| a clone with the hook of a git template that the main folder has too | empty | 0 |
| a clone whose main folder is not there | `hooks: it cannot be told …` | 0 |
| outside every repository | empty | 0 |
| no `--cwd`, no value, or something more | empty | 2 |

#### Scenario: Cleanup runs no hook of the clone

- **GIVEN** the clone of issue 7 with the hooks of the main folder, clean, with everything on origin
- **WHEN** `idd-clone.py cleanup 7` runs from the main folder
- **THEN** the clone is removed, and none of its hooks ran

##### Example: cleanup of a clone with hooks

| a hook in the carried folder | `cleanup 7` | the hook |
| --- | --- | --- |
| `reference-transaction`, which runs when a ref changes | exit 0, removed | did not run |
| `post-index-change`, which `git status` can run | exit 0, removed | did not run |
