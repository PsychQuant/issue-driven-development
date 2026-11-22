## 1. Tests first

- [x] 1.1 rest-queue: origin stored at start and used by next; a copied state is not used; here refuses a push URL and `core.worktree`; the folder of the directories replaced during a clone; the existing-work check does not fetch at `--cwd`; report names an issue once and keeps the run when its output fails; the lock test writes its file while the first `next` holds the lock
- [x] 1.2 treecheck: the listing covers every file of the git directory and every ref; `same` is equality
- [x] 1.3 sweep: no point leaves the place taken; every temporary folder still there is recorded
- [x] 1.4 close-stage: a stopped run is not merged (at the start and before the merge); `init`, `reset` and `run` write nothing while another command holds the lock; a take-over waits for `init`
- [x] 1.5 skill: the step that records clears the marker only after `here` exited 0; the stop table row for the current directory; no `here` between the close stage and `/idd-close`

## 2. Implementation

- [x] 2.1 `scripts/lib/reststate.py`: `origins`, `bound` by what git reports, `belongs` and `usable(st, root)`, `rename_noreplace` with a folder descriptor, state version 7
- [x] 2.2 `scripts/rest-queue.py`: origin at start; `make_dir` in folders held open; `rest-check.git`; `report` flush and one entry per issue
- [x] 2.3 `scripts/close-stage.py`: writes under the lock; a stopped run stops the stage
- [x] 2.4 `skills/idd-all/SKILL.md`, `docs/workflows.md`, `CHANGELOG.md`, `references/working-tree-writers.md`

## 3. Checks

- [x] 3.1 the full suite, the three rest suites in the Linux container, the mutation run
- [x] 3.2 archive the change
