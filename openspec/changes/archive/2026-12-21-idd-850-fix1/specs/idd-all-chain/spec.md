## MODIFIED Requirements

### Requirement: A chain that cannot use the main folder runs in a standalone clone

`idd-all-chain` Step 0.5 SHALL keep its floor: it stops when the working tree is not clean or not on the default branch, and it SHALL NOT stash or check out a shared tree to make room. For that case the skill SHALL name one way to isolate the cluster branch, a standalone clone made by `scripts/idd-clone.py create <lowest root> --repo-root <dir>`, and SHALL NOT recommend a git linked worktree: the spec preflight stops in a linked worktree of a repository that keeps specs. The text SHALL say where the clone is (`.claude/worktrees/clone-<lowest root>/` of the main folder), that the chain is started again with `--cwd` set to it, and that `idd-close` of that root, run from the main folder, removes it once everything in it is on origin; a close that runs inside the clone keeps it. The chain itself SHALL remove no folder.

`references/worktree-isolation.md` SHALL say the same, and SHALL say that a worktree made by hand with `git worktree add` is not removed by any step and is only listed by `idd-workdirs.py list`.

#### Scenario: the main folder holds another session's work

- **GIVEN** a main folder that is not clean
- **WHEN** a person follows Step 0.5 of `idd-all-chain` for roots #34 and #36
- **THEN** the chain runs in `.claude/worktrees/clone-34/`, and closing #34 from the main folder removes that folder once the cluster branch is on origin

##### Example: where the cluster branch is isolated

| Text | Says |
| --- | --- |
| `idd-all-chain` Step 0.5 | the `idd-clone.py create <lowest root>` command, `--cwd`, the place `.claude/worktrees/clone-<lowest root>/`, that `idd-close` of that root removes it when run from the main folder, and that a shared tree is never cleared by hand |
| `idd-all-chain` Step 0.5 | no recommendation of `git worktree add` |
| `references/worktree-isolation.md`, the section on the cluster branch | the place, `idd-clone.py cleanup` at the close of that root, and that a worktree made with `git worktree add` is only listed |
