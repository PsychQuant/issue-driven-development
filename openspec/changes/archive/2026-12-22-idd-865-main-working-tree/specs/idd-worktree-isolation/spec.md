## ADDED Requirements

### Requirement: The main working tree of a repository is found or the helper stops

`scripts/lib/mainworktree.py` SHALL be the one answer to "where is the main working tree of the repository that holds this folder" for `idd-worktree.sh`, `idd-workdirs.py`, `idd-clone.py` and `rest-queue.py`. The first entry of `git worktree list` SHALL NOT be taken for it: in a submodule checkout git prints the git directory there. The answer SHALL be the first of these that applies, and the list is closed: (1) the folder is in the main working tree itself (its git directory is the common one): the top of that working tree; (2) it is in a linked worktree and the common git directory is named `.git`: the folder that holds it; (3) it is in a linked worktree and the common git directory names a work tree (`core.worktree`, as git writes it for a submodule): that folder. An answer of (2) or (3) SHALL count only when git, asked in that folder, reports the same common git directory and a working tree.

Without an answer `idd-worktree.sh` (all three subcommands) and `idd-clone.py` SHALL exit 3, say so, and make or remove nothing. `idd-workdirs.py list` SHALL still list the linked worktrees then. A git directory SHALL NOT be used as a working tree.

#### Scenario: a submodule checkout

- **GIVEN** a repository `T/top` with a submodule at `T/top/sub`
- **WHEN** `idd-worktree.sh create 7 --repo-root T/top/sub` and then `cleanup 7` run
- **THEN** the worktree is made at `T/top/sub/.claude/worktrees/idd-7`, is removed again, and nothing is made below `T/top/.git/modules`

##### Example: the main working tree of each kind of repository

| asked from | `create` | `cleanup`, `list` |
| --- | --- | --- |
| a submodule checkout `sub` | below `sub/.claude/worktrees/`, nothing in the git directory, `git status` of `sub` empty | find it there |
| a linked worktree of `sub` | below `sub/.claude/worktrees/` | find it there |
| a linked worktree of a bare repository | exit 3, nothing made | exit 3 |
