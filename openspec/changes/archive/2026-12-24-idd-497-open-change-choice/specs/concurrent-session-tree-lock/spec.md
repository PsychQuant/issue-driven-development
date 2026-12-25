## MODIFIED Requirements

### Requirement: The clone of an issue is removed only when nothing in it would be lost

`scripts/idd-clone.py cleanup <N> --repo-root <dir>` SHALL remove `<main folder>/.claude/worktrees/clone-<N>` only when every one of the following holds. The list is closed: a case that is not on it, and a value that cannot be read, SHALL keep the folder, and no case SHALL be added by likeness. The command SHALL have no option that removes a folder which fails one of them.

1. The place is reached through no symbolic link, is a folder with a git directory of its own, and that git directory holds the mark `create` wrote for issue `<N>` and for this main folder, with the origin of the main folder. Otherwise the command SHALL exit 4, print nothing on stdout and remove nothing.
2. Neither `<dir>` nor the directory the command runs in is inside the clone, and the command takes the tree lock of the clone (`scripts/idd-tree-lock.sh acquire`, with its own process as the holder) and holds it until it has removed the folder or decided to keep it, so that a session that starts in the clone meanwhile is refused. A lock of a live session, or a lock that cannot be taken, SHALL keep the folder; a lock whose holder is gone is reclaimed by the acquire.
3. HEAD names a branch; no merge, rebase, cherry-pick, revert or bisect is under way; `git stash list` is empty; the clone has no linked worktree of its own and no submodule that was checked out.
4. `git status`, asked for every untracked file, shows no change and no untracked file. A file git ignores SHALL NOT count, except under `.claude/`: there `.claude/worktrees` SHALL be empty, and `.claude/.idd` SHALL hold nothing but what this closed list names, because everything else IDD keeps there (the correction archive of `/idd-edit --correct`, attachments, run state, logs) exists only in that folder: `local.json` with the same bytes as the main folder's own; the tree lock files (`tree-lock*`); `verify-engine/`, the copy of the workflow engine that `verify-round.py engine-copy` makes again; and, in `state/`, CI gate results named `idd-ci-gate-<full commit id>.json`. The folder `idd-discarded-changes` in the git directory of the clone, where `scripts/leftover-change.py` keeps a change that `idd-plan` discarded, SHALL be absent or empty; otherwise the reason SHALL name what is in it. A symbolic link at `.claude`, `.claude/.idd` or `.claude/worktrees` SHALL keep the folder.
5. A fetch of origin's branches and tags into a namespace of this run (`refs/idd-clone-cleanup/<run>/`), with pruning, tag following and the remote-tracking refspec switched off, and `git ls-remote origin` both succeed, and every ref of the clone other than origin's remote-tracking refs is on origin: a ref of origin that is on this machine reaches its commit, or origin has a ref that names exactly that commit. The fetch SHALL NOT prune, move or overwrite a ref the clone had (`fetch.prune` and `fetch.pruneTags` of the clone do not apply), and the namespace SHALL be removed before step 6.
6. Read again after step 5, HEAD, every ref and the stash, the index, `git status` and what is under `.claude/.idd`, `.claude/worktrees` and the `idd-discarded-changes` of the git directory are what they were before step 3 (the lock files and the namespace of step 5 left out). Any difference SHALL keep the folder, with the reason that it changed while it was checked.

`<dir>` MAY be the main folder, a linked worktree of it, or a clone `create` made; from a clone the main folder SHALL be the one its mark names. When no folder is at the place the command SHALL print `absent <path>` and exit 0. When the clone is removed it SHALL print `removed <path>` and exit 0, and SHALL leave nothing else in `.claude/worktrees`. When the clone is kept it SHALL print `kept <path>`, exit 5, and print each reason on stderr.

#### Scenario: a clone whose commits are on origin

- **GIVEN** the clone of issue 7, clean, on a branch whose commits were pushed
- **WHEN** `idd-clone.py cleanup 7` runs from the main folder
- **THEN** the folder is gone, stdout is `removed` and its path, and the exit code is 0

#### Scenario: a clone with work that is nowhere else

- **GIVEN** the clone of issue 7 with a commit that was not pushed
- **WHEN** `idd-clone.py cleanup 7` runs from the main folder
- **THEN** the folder is still there, stdout is `kept` and its path, the exit code is 5, and stderr names the branch and the number of commits

##### Example: when cleanup removes the clone

| In the clone of #7 | Exit | stdout | Folder afterwards |
| --- | --- | --- | --- |
| nothing of its own | 0 | `removed …` | gone |
| only files git ignores (the copied `local.json`, build output) | 0 | `removed …` | gone |
| a branch whose commits are on a branch of origin | 0 | `removed …` | gone |
| a branch deleted on origin whose tip `refs/pull/3/head` of origin names | 0 | `removed …` | gone |
| a branch deleted on origin that no ref of origin names | 5 | `kept …` | there |
| an untracked file; a changed tracked file; a staged change | 5 | `kept …` | there |
| a commit on the default branch that was not pushed; another local branch with commits of its own; a pushed branch with one more commit | 5 | `kept …` | there |
| a tag on a commit origin does not have | 5 | `kept …` | there |
| a stash | 5 | `kept …` | there |
| a detached HEAD | 5 | `kept …` | there |
| a linked worktree of its own; a merge under way; a checked-out submodule | 5 | `kept …` | there |
| origin cannot be fetched | 5 | `kept …` | there |
| the tree lock of a live session | 5 | `kept …` | there |
| the tree lock of a session that is gone | 0 | `removed …` | gone |
| a session that asks for the tree lock while cleanup runs | 0 (that session's acquire exits 3) | `removed …` | gone |
| an untracked file, or a new branch, written while origin is asked | 5 | `kept …` | there |
| a tag on a commit origin does not have, with `fetch.prune` and `fetch.pruneTags` set; no ref of the clone changes | 5 | `kept …` | there |
| an ignored correction archive, attachments, or another file under `.claude/.idd/state/`; a `local.json` that differs from the main folder's | 5 | `kept …` | there |
| a discarded change in `idd-discarded-changes` of its git directory | 5 | `kept …` | there |
| under `.claude/.idd` only a CI gate result and `verify-engine/` | 0 | `removed …` | gone |
| `--repo-root` is the clone; or the command runs in a folder of the clone | 5 | `kept …` | there |
| no mark; a mark for another issue or another main folder; another origin | 4 | empty | there |
| the place is a symbolic link; `.claude/worktrees` is one; a plain folder is at the place | 4 | empty | untouched |
| no folder at the place (`cleanup 99`) | 0 | `absent …` | — |

### Requirement: A session recognizes its own lock whatever shell asks

`idd-implement` and `idd-close` SHALL name themselves to the lock helper with `--session-of "$PPID"`. The helper SHALL take the id from the first of these that is usable (closed list): `IDD_SESSION_ID`; `session-` followed by `CLAUDE_CODE_SESSION_ID`; `tree-` followed by the pid. It SHALL take the pid from `CLAUDE_PID` when that names a live process, and otherwise from the option's value when `ps` names that process `claude`, `node` or `bun`. Any other process may be a shell that ends with the command: the lock then SHALL record no pid, and its age decides whether it is stale, as for any lock whose pid cannot be verified. A caller with no such pid, no `IDD_SESSION_ID` and no `CLAUDE_CODE_SESSION_ID` SHALL take no lock: `acquire` returns 3 when a live session holds it and 4 otherwise, so that the caller is never stopped by its own earlier call.

With `--session-of`, a lock SHALL belong to the caller when its holder is the caller's id. When `IDD_SESSION_ID` is not set it SHALL also belong to the caller when it records the caller's pid and the caller's start time; a start time that is missing or cannot be read SHALL NOT count as equal. `acquire` SHALL return 0 for a lock that belongs to the caller, and `release` SHALL remove it. `mine` SHALL exit 0 for such a lock and 1 for any other or for none, whether or not its holder still lives, and SHALL change nothing. `--id` and `--pid` without `--session-of` SHALL behave as before.

#### Scenario: the second call of a session runs in a shell of its own

- **WHEN** a session that holds the lock runs the same `acquire` again from a script, where `$PPID` is another process
- **THEN** it returns 0 and the session stays on the shared tree

##### Example: who a lock belongs to

| the lock was written by | the caller | `acquire` returns |
| --- | --- | --- |
| process A, session s1 | process A, session s1, from another shell | 0 |
| process A, session s1 | process B, session s2 | 3 |
| process A, session s1 | process A, session s9 | 0 |
| process A as `tree-<A>` | process A, session s1 | 0 |
| process A, id `A` | process A with `IDD_SESSION_ID=B` | 3 |
| process A, without a start time | process A, session s1 | 3 |
| session s1 from a wrapper shell, no live `CLAUDE_PID` (no pid recorded) | process B, session s2 | 3 |
| the same | session s1 again | 0 |
| nobody | a caller that cannot be named | 4, and no lock is written |
| process B, session s2 | a caller that cannot be named | 3 |
