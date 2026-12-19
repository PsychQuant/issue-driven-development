## MODIFIED Requirements

### Requirement: The phases after idd-implement run where it worked

`idd-implement` SHALL print, as the last line of its output, whether it finished or stopped, `→ worked in: <directory> (branch <name>)` with the directory and the branch it worked in. Before Phase 4, `idd-all` SHALL give that directory to `close-stage.py handover --cwd <C> --issue <N> --to <D>`, and every later step (verify, CI, push, pull request, merge, close and the clean-up) SHALL use the `cwd` and `branch` it prints.

When `D` is `C`, the helper SHALL change nothing. When `D` is the standalone clone `idd-clone.py` made for issue `N` from the main folder that holds `C`, the helper SHALL move the run state and the unattended marker from `C` to `D`. The moved run state SHALL keep its creation time, its `run_id` and its flags; only its branch becomes the branch `D` is on, and the place of the CI results becomes the state folder of `D`.

The helper SHALL refuse with exit `4`, print nothing on stdout, and change nothing in exactly these cases, and no other case is inferred by similarity:

1. `D` is neither `C` nor the standalone clone made for `N` from that main folder.
2. The issue belongs to a rest run.
3. The run is part of a chain.
4. The run commits directly and `D` is on another branch than the run recorded, or it is any other run and `D` is not on `idd/<N>` or `idd/<N>-…`.
5. The branch `C` is on has commits that are neither on origin's default branch nor in the branch of `D`: verify would not see them.
6. `D` holds a result of an earlier run that may record a merge.

`idd-all` SHALL then stop before verify, push nothing, and report the directory that holds the commits and the reason. Other exits: `0` done, `3` a file could not be written, `64` usage. `left_on` in the printed line names the branch the main folder is on; `idd-all` SHALL report it and SHALL NOT change that working tree, which another session holds.

#### Scenario: the run goes on in the clone

- **GIVEN** a run of #31 recorded in the main folder on `idd/31-a`, and `idd-implement` worked in `.claude/worktrees/clone-31` on `idd/31-b`
- **WHEN** `close-stage.py handover --cwd <main folder> --issue 31 --to <the clone>` runs
- **THEN** it exits `0` and prints the clone as `cwd` and `idd/31-b` as `branch`
- **AND** the run state is in the clone with the same `run_id` and creation time, and neither the run state nor the unattended marker is in the main folder

##### Example: where the phases after idd-implement run

| the run in the main folder | the directory given | result |
| --- | --- | --- |
| PR, on `idd/31-a` | the main folder | exit 0, `kept`, branch `idd/31-a` |
| PR, on `idd/31-a` | its clone, on `idd/31-b` | exit 0, `moved`, branch `idd/31-b` |
| PR | its clone, on `main` | exit 4 |
| PR, part of a chain | its clone, on `idd/31-b` | exit 4 |
| direct-commit on `main` | its clone, on `main` | exit 0, `moved` |
| direct-commit on `topic` | its clone, on `main` | exit 4 |
| PR, on `idd/31-a` with a commit that is not on origin | its clone, which does not hold that commit | exit 4 |
| PR | its clone, which holds a result with `merge_attempted` true and no merge confirmed | exit 4 |
| PR | the clone made for #31 from another main folder, or a directory that is no such clone | exit 4 |
