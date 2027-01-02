## MODIFIED Requirements

### Requirement: Per-issue PR convergence

Parallel IDD pipelines SHALL converge as N independent feature branches producing N pull requests — one branch and one PR per issue. The worktree-isolation convention SHALL NOT merge multiple worktree branches into a single shared cluster branch. Work that must land as a single clustered PR SHALL be done one issue after the other on one branch: by the chain of `/idd-all`, or by cluster-PR mode of `idd-implement`.

#### Scenario: Two parallel issues yield two PRs

- **GIVEN** issue 12 runs in `.claude/worktrees/idd-12/` and issue 34 runs in `.claude/worktrees/idd-34/`
- **WHEN** each pipeline reaches its PR step
- **THEN** two independent PRs are opened, one per issue, with no merge-back into a shared branch

No executable check: a convention for the sessions that run the pipelines; no program sees both of them.

### Requirement: A linked worktree is offered only for work the spec preflight does not stop

`scripts/spec-change.py preflight` answers `linked-worktree` and stops in a git linked worktree, after it has answered `third-party` for an account that cannot write to the repository and `declined` for a repository whose configuration says `"spec": "none"`. The texts of the plugin SHALL therefore offer a linked worktree from `idd-worktree.sh` for exactly three kinds of work, and SHALL NOT add a fourth by likeness: (1) a repository the account cannot write to; (2) a repository whose owner keeps no specs; (3) work that runs none of `idd-implement`, `idd-plan` and `idd-all`. `references/worktree-isolation.md` SHALL hold this list in one section, and SHALL point at it before its description of the `idd-worktree.sh` helper and in its multi-window usage pattern.

For every other case a text that tells a session to work in a folder of its own SHALL name the standalone clone of `scripts/idd-clone.py create`. This applies to (a closed list): the concurrent-session isolation rules of `references/pr-flow.md`; the batch steps and the taxonomy of `references/parallel-orchestration.md`; the parallel pattern of `references/cross-repo-cwd.md`; the isolation note of `idd-implement` Step 0.5. The note on worktree-branch acceptance in `idd-implement` Step 0.5 SHALL say that taking up the branch does not mean the run goes on in a linked worktree, and SHALL point at the section. The acceptance of a branch `idd/<N>-…` itself is unchanged.

`idd-worktree.sh` and the worktree cleanup of `idd-close` are unchanged.

#### Scenario: a second session in a repository that keeps specs

- **GIVEN** a repository with a spec directory that the account can write to, and a reader who follows the concurrent-session isolation rules of `references/pr-flow.md`
- **WHEN** the reader makes the folder the rules name and runs `idd-implement` with `--cwd` set to it
- **THEN** the folder is a standalone clone and the spec preflight does not answer `linked-worktree`

##### Example: what the spec preflight answers in a linked worktree

| Folder | Account can write | Configuration | `status` |
| --- | --- | --- | --- |
| a linked worktree | yes | none | `linked-worktree` |
| a linked worktree | no | none | `third-party` |
| a linked worktree | yes | `"spec": "none"` in the main folder | `declined` |
| the main folder | yes | none | not `linked-worktree` |

##### Example: where the texts send a session that needs a folder of its own

| Text | Names | Does not say |
| --- | --- | --- |
| `references/worktree-isolation.md`, the section on what a linked worktree is still for | the three kinds of work as a closed list, and `idd-clone.py create` for the rest | — |
| `references/worktree-isolation.md`, before the helper and in the multi-window pattern | that section | — |
| `references/pr-flow.md`, concurrent-session isolation | `idd-clone.py create "$N" --repo-root "$CWD"`, that section, and that a shared tree is never cleared by hand | a linked worktree as the default |
| `references/parallel-orchestration.md` | `idd-clone.py create` for an `A_parallel_safe` issue; one working folder each | that such an issue may acquire an `idd-worktree.sh` worktree |
| `references/cross-repo-cwd.md`, the parallel pattern | `idd-clone.py create 43`, that section | `idd-worktree.sh create 43` |
| `idd-implement` Step 0.5, the isolation note | `idd-clone.py` | a preference for a git worktree |
| `idd-implement` Step 0.5, the acceptance note | that section and `linked-worktree` | — |
