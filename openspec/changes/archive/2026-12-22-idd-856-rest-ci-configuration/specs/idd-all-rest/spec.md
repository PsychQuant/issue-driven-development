## MODIFIED Requirements

### Requirement: Each issue of a rest run runs in a directory of its own

Rest mode SHALL NOT run an issue in the working tree it was started in. For every issue it hands out, `rest-queue.py next` SHALL make a clone of the repository in the directory `.claude/worktrees/rest-<N>` below `--cwd`, which is the top of its repository (requirement "Start prints the list and resumes an unfinished run"), and SHALL print that directory as `dir` together with the issue, and `--cwd` itself as `root`. The clone is a repository of its own, not a git linked worktree: the Spectra CLI, run in a linked worktree, writes into the main working tree. It SHALL be made from the URL of `origin` that the run stored when it started (requirement "Start prints the list and resumes an unfinished run"), may borrow objects from the repository at `--cwd` while it is made, and SHALL NOT depend on it afterwards. Before it marks the directory as made, `next` SHALL check that the fetch URLs git reports for `origin` in the clone are that URL alone. It SHALL be on the default branch the run stored, at the commit `origin` has for it.

In the clone `next` SHALL set `user.name` and `user.email` to the values git reports for them in the repository at `--cwd`, when it reports one. It SHALL also take along the user's `.claude/.idd/local.json` (requirement "The directory of an issue has the configuration of the run"). This list is closed: no other configuration and no hook of that repository is carried over. What git writes when it checks out the submodules is stated in the requirement "The directory of an issue holds its submodules". It SHALL add to the clone's own exclude file the lines `.claude/.idd/state/`, `.claude/worktrees/`, `.claude/.idd/tree-lock*` and `.claude/.idd/local.json`. It SHALL write those lines only when no symbolic link is on the way to the exclude file from the directory; otherwise it SHALL exit with code 3 and write nothing there. It SHALL write one more file into the clone's git directory, `idd-rest-mark`, which holds a value `next` chose at random for the issue and stored with it in the run state; and it SHALL store with the issue the fetch URLs and the push URLs that git reports for `origin` in the clone (`git remote get-url --all origin`, and the same with `--push`). These two files and the configuration are a closed list: `next` writes no other file into the clone. A directory belongs to the run of the working tree it is below: the directory `R/.claude/worktrees/rest-<N>` is the one of issue `N` of the run whose working tree is `R`, and the helpers find that run by this place. A directory is bound to its issue when all of these hold (closed list): its mark file, read without following a symbolic link and only when it is a regular file, holds the value stored with the issue; the fetch URLs and the push URLs that git reports for its `origin` are those stored with the issue; and git, asked in the directory as the pipeline of the issue asks it (`git -C <directory>`, naming neither a git directory nor a working tree, and with none named in the environment), takes the directory for the top of its working tree and its `.git` folder for its git directory and its common git directory. A clone put at the same place in its stead is not bound to the issue, nor is the directory once its `origin` or a push URL of it was changed, its configuration names another working tree (`core.worktree`), or a `commondir` file in its git directory names another one; a copy of the directory made with its git directory is.

Every path a run state names SHALL be a path of the run whose working tree holds the state (closed list): the directory of issue `N` and what was at its place are `X/.claude/worktrees/rest-<N>`, and a temporary folder of issue `N` is a folder `.rest-<N>-…` in `X/.claude/worktrees`, where `X` is the folder of that working tree, however its path is spelt (on a file system that does not tell letter case apart, a path in another case names the same folder). A state that names any other path is not a state either helper can use, and `scripts/lib/reststate.py` decides it for both: such a state was copied or moved from another working tree, and the directories it names are another run's.

`next` SHALL make the clone in a temporary folder of its own next to the place of the directory, with a name that it chose at random and that is not the name of a directory (`.rest-<N>-…`). It SHALL record that name with the issue before it makes the folder. It SHALL open the folder of the directories without following a symbolic link before it makes the temporary folder, and SHALL make the temporary folder, the clone, the configuration, the exclude lines and the mark in the folders it holds open, so that a folder or a symbolic link put on the way before the clone starts receives nothing. git turns its folder into a path when it starts and writes by that path: a folder or a link put on the way while git runs is found by the checks before and after the move, and the issue is stopped, but what git wrote meanwhile is not undone. Whether rest mode has to prevent that (a process that replaces the folder of the directories while a clone is made, on purpose) is a question for the maintainer. Only then SHALL it move the clone to the place of the directory, in the folder of the directories it holds open, with a move that fails when anything is at the place, an empty folder included, and SHALL check afterwards that the folder it holds open is still the folder of the directories at that path. A clone that fails, and git's clean-up of it, touch only the temporary folder. When the move fails because something is at the place, or that check fails, something was put there or moved while the clone was made: `next` SHALL record the issue as stopped with a reason that names the place, leave the place and the temporary folder as they are, and go on to the following candidate. When the system offers no move that refuses to replace what is at the place, or the move fails for any other reason (a file system that does not support it), `next` SHALL exit with code 3 and make no directory: a move that replaces an empty folder removes it. Rest mode removes no directory, and no temporary folder either (requirement "The directory of an issue is left for a person").

`next` SHALL record the directory in the run state, marked as not yet made, before it makes it, and SHALL mark it as made and print it only after it has checked that the directory is the top of a repository of its own and bound to the issue. A directory below the working tree that holds no usable repository is answered for by the repository around it: git, asked in such a directory, finds the working tree the run was started in. `rest-queue.py` SHALL therefore name the git directory and the working tree in every git command it runs for a clone, so that git never looks further up, apart from the check of the binding, which asks git as the pipeline of the issue asks it; and it SHALL compare paths without dropping white space from their ends.

When `next` finds the issue in flight with a directory recorded as not yet made (an earlier `next` was ended part of the way), it SHALL make the directory again, in a new temporary folder, when nothing is at its place. When a repository of its own is there and bound to the issue, it is the directory that the earlier `next` moved there before it was ended: `next` SHALL mark it as made. When anything else is there, `next` SHALL NOT remove it: it SHALL record the issue as stopped, with a reason that names the place and says that a person is to look at it and delete it, and go on to the following candidate. Rest mode removes no directory (requirement "The directory of an issue is left for a person").

The token of the run is issued by `start` (requirement "Start prints the list and resumes an unfinished run"). `next`, `where` and `here` SHALL be given it and SHALL exit with code 4 for any other value (requirement "The commands of one rest run do not overlap"); `next` prints no token. The helper cannot tell a session that lost the token from another session; the skill keeps the token where it survives a context compaction.

`rest-queue.py where --cwd R --repo O/R --token K` SHALL print the directory of the issue in flight, when it was recorded as made, and nothing else, and exit 0. It SHALL exit with code 1 when no issue is in flight with a directory that was made, or when that directory is not there or is not bound to the issue, and say which; and with code 4 when `K` is not the token of the run. It reads the run state and takes no lock.

When the clone cannot be made (git fails, the temporary folder cannot be made, or the clone is not a repository of its own on the default branch), `next` SHALL exit with code 3, and the issue stays in flight with its directory recorded as not yet made.

`rest-queue.py here --cwd D --repo O/R --issue N --token K` SHALL exit with code 0 only when all of these hold (closed list): `D`, made absolute and not resolved, is `R/.claude/worktrees/rest-N` for a working tree `R` whose run has `N` in flight, recorded as made at `D`; `K` is the token of that run; no symbolic link is on the way to `D` from `R`, `D` included; `D` is the top of a repository of its own; `D` is bound to the issue; and the current directory of the process, which is the shell's directory when the skill runs it, is `D`. When the token does not hold, it SHALL exit with code 4 and say that another session has taken the run over; it SHALL compare the token before it looks at the issue in flight, so that a token that is not the run's gets code 4 also after the run has handed out another issue. Otherwise it SHALL exit with code 1 and say in its reason line what does not hold, and which directory the issue runs in when it knows one; a `D` that is not there is such a case, not a wrong call.

`idd-all` SHALL change the shell's directory to `D` in a command of its own, and SHALL then run `here` in a separate command that does not change the directory. A `cd` that fails SHALL end its command. When that `here` fails because the current directory is not `D`, the shell does not keep its directory from one command to the next, and `idd-all` SHALL stop the whole run: the single-issue pipeline runs programs that write by the shell's directory. `idd-all` SHALL run `here` the same way, in a command of its own that does not change the directory, before the step that diagnoses the issue, before the step that implements it, before the step that verifies it and before the step that pushes its branch and opens its pull request, and SHALL run the pipeline of the issue only after each of them exited with code 0.

The rest mark that `next` writes into the git directory of the directory of an issue SHALL name, besides its value, the working tree `R` of the run and the issue, so that the run of a clone is found wherever the clone is (requirement "One decision says who may write in the directory of an issue"); the run's state stays the authority, and the mark is only a pointer to it. Before it hands an issue out, `next` SHALL check every push URL that git gives the clone, by any configuration that applies to that folder (a `pushurl`, an `insteadOf`, an `includeIf`), against the repository of the run, by the check of origin both helpers use; when one does not name it, `next` SHALL exit with code 3, hand nothing out and say which URL: the pipeline of the issue would push elsewhere before the close stage checks origin. The push URL stored with the issue is then one that names the repository.

When the directory is at its place, `next` SHALL record its device and inode with the issue, and SHALL check the push URLs git gives it there (the check of the push URL is made at the place, where the pipeline of the issue will push from, so that a configuration that applies only to the place, an `includeIf` on `rest-<N>`, is checked), and store the URLs of origin as git gives them there. When one does not name the repository, `next` SHALL exit with code 3 and hand nothing out.

At its place, before it hands the directory out, `next` SHALL also check that the fetch URL git gives it there is the URL of `origin` the run stored, and that the directory is bound to the issue as `here` checks it; when either does not hold, `next` SHALL exit with code 3 and hand nothing out.

`next` SHALL record the device and inode of the temporary folder of the clone before it moves it to its place (a move keeps them). A `next` that finds at the place the folder it recorded, holding the mark it wrote, takes it up and checks it at the place as a folder it moved itself; the URLs read in the temporary folder are not asked of it. A reason line that names a fetch URL SHALL name it without its user part.

#### Scenario: an issue is handed out with its directory

- **WHEN** `next` hands out #5 in a run started at `T`
- **THEN** it prints `dir` as `T/.claude/worktrees/rest-5` and `root` as `T`, that directory is the top of a repository of its own on the default branch, and `here` exits 0 for it and issue 5

##### Example: the directory is a repository of its own

- **GIVEN** a repository at `T` whose `origin/main` is one commit ahead of the local `main`, whose local configuration sets `user.name` to `Local Name`, and which has a local `pre-commit` hook; and candidate #5
- **WHEN** `start` and `next` run at `T`
- **THEN** `T/.claude/worktrees/rest-5/.git` is a directory; the clone is on `main` at the commit of `origin/main`; `git worktree list` at `T` has one line; the clone's `origin` is the URL of `origin` at `T`; `user.name` in the clone is `Local Name`; the clone has no `pre-commit` hook; and the clone has no `objects/info/alternates` file

##### Example: the working tree the run was started in is not needed clean

| the working tree at `T` | `start` | `next` |
| --- | --- | --- |
| on `main`, clean | exits 0 | hands out #5 |
| on `wip`, with a changed `a.txt` and an untracked `b.txt` | exits 0 | hands out #5 |

- **GIVEN** a repository at `T` in the state of the row, and candidate #5
- **WHEN** `start --path PR --review no` and `next` run
- **THEN** they do what the row says; afterwards `T` is on the same branch with the same changed and untracked files, and the directory of #5 is on `main`

##### Example: a directory that was not finished

| at the place of the directory of #5 | the next `next` |
| --- | --- |
| nothing | prints #5 with `in_flight` true and the same `dir`, which is now the top of a repository of its own |
| a folder with the file `partial.txt` | records #5 as stopped with a reason that names the place; hands out #9; `partial.txt` is still there |
| the clone that the earlier `next` moved there | prints #5 with `in_flight` true and the same `dir`, and the clone is the one that was there |
| another clone of the same `origin`, without the mark | records #5 as stopped with a reason that names the place; hands out #9; that clone is as it was |

- **GIVEN** a run at `T` with candidates #5 and #9, and a `next` that was ended after it recorded the directory of #5 and before it marked it as made, and the place of that directory as the row says
- **WHEN** `next` runs again
- **THEN** it does what the row says

##### Example: the token belongs to the run

- **GIVEN** a run at `T` that `start` began, printing the token `K`, and in which `next` handed out #5
- **WHEN** `start --take-over` runs, which prints the token `L`, and then `here`, `where` and `record --issue 5` with `K`, `next` with `L`, and `here` and `where` with `L`
- **THEN** `here`, `where` and `record` with `K` exit 4 and their reason lines say that the token is not the one of this rest run and that the invocation is to end; the outcome of #5 is not recorded; `next` with `L` prints #5 with `in_flight` true and no token; `here` with `L` exits 0; and `where` with `L` prints the directory of #5

##### Example: here refuses an earlier token first

- **GIVEN** a run at `T` that `start` began, printing the token `K`, in which `next` handed out #5; then a `start --take-over`, a `record --issue 5` and a `next` that handed out #9, with the new token
- **WHEN** `here` runs in the directory of #5 for issue 5 with `K`
- **THEN** it exits 4 and its reason line says that the token is not the one of this rest run

##### Example: a clone that fails touches only its temporary folder

| the run | while `next` waits before the clone, the place of the directory of #5 gets | `next` | afterwards |
| --- | --- | --- | --- |
| its stored default branch is one `origin` does not have | a folder with `mine.txt` | exits 3 | `mine.txt` is there with its content |
| the usual one | a folder with `mine.txt` | records #5 as stopped with a reason that names the place, and hands out #9 | `mine.txt` is there with its content, and the temporary folder of #5 holds the clone |
| the usual one | an empty folder | records #5 as stopped with a reason that names the place, and hands out #9 | the folder is there and empty, and the temporary folder of #5 holds the clone |

- **GIVEN** a run at `T` with candidates #5 and #9, as the row says
- **WHEN** `next` runs, made to wait before the clone (test hook `IDD_REST_SLEEP_BEFORE_CLONE`), and the place of the directory of #5 gets what the row says while it waits
- **THEN** the outcome is that of the row

##### Example: the folder of the directories is replaced before a clone starts

- **GIVEN** a run at `T` with candidates #5 and #9, and a folder `X` outside `T`
- **WHEN** `next` runs, made to wait before the clone starts (test hook `IDD_REST_SLEEP_BEFORE_CLONE`), and while it waits `T/.claude/worktrees` is moved to `T/.claude/moved` and a symbolic link to `X` is put in its place
- **THEN** `next` exits 3; #5 is recorded as stopped with a reason that says the folder was moved or replaced and names the temporary folder of #5; `X` is empty; the temporary folder of #5 is in `T/.claude/moved`, holding the clone; and `report` names that temporary folder under #5

##### Example: where names a directory that is gone

- **GIVEN** a run at `T` in which `next` handed out #5, and then the directory of #5 removed
- **WHEN** `where` runs with the token of the run
- **THEN** it exits 1 and its reason line says that the directory of #5 is not there

##### Example: a directory is not removed because of its name

- **GIVEN** a repository at `T` that holds the directory `T/.claude/worktrees/rest-5` with the file `mine.txt`, no run state, and candidates #5 and #9
- **WHEN** `start` and `next` run
- **THEN** `next` hands out #9, the run state holds #5 as stopped with a reason that begins with `existing work: directory` and names that directory, and `mine.txt` is still there

##### Example: here names the directory an issue runs in

| `here` is asked about | exit | its reason line |
| --- | --- | --- |
| the directory of #5, issue 5, its token | 0 | — |
| `T`, issue 5 | 1 | says that `T` is not the directory of #5 |
| the directory of #5, issue 9 | 1 | says that it is not the directory of #9 |
| the directory of #5, issue 5, another token | 4 | says that the token is not the one of this rest run |
| the directory of #5 after it was moved away and another clone of the same `origin` was put at its place | 1 | says that the directory is not bound to #5 |
| the directory of #5 after its `origin` was set to another URL | 1 | says that the directory is not bound to #5 |
| the directory of #5 after its `origin` was given a push URL | 1 | says that the directory is not bound to #5 |
| the directory of #5 after its configuration was given `core.worktree` set to `T` | 1 | says that the directory is not bound to #5 |
| a directory that is not below a working tree with a run, issue 5 | 1 | says that no rest run has #5 in flight there |
| the directory of #5, issue 5, with the process in `T` | 1 | says that the current directory is not the directory of #5 |
| the directory of #5 after it was moved to `U` outside `T` and a symbolic link to `U` was put at its place, given as `U`, with the process in `U` | 1 | says that no rest run has #5 in flight there |
| the same, given as the place of the link, with the process there | 1 | says that a symbolic link is on the way |
| the directory of #5 after it was removed | 1 | says that the directory is not there |

- **GIVEN** a run at `T` in which #5 is in flight
- **WHEN** `here` runs as the row says, with the process in the directory it is asked about unless the row says otherwise, and with the token of the run unless the row says otherwise
- **THEN** the exit code and the reason line are those of the row



##### Example: a clone that would push elsewhere is not handed out

- **GIVEN** a rest run at `T` with candidate #5, and a git configuration that gives a folder below `T/.claude/worktrees/` a push URL of `origin` that does not name the repository of the run
- **WHEN** `next` runs
- **THEN** it exits 3, its reason line names the push URL, and it hands nothing out

##### Example: a clone that would push elsewhere only at its place is not handed out

- **GIVEN** a rest run at `T` with candidate #5, and a git configuration that gives only `T/.claude/worktrees/rest-5` (not the temporary folder of the clone) a push URL that does not name the repository
- **WHEN** `next` runs
- **THEN** it exits 3, its reason line names the push URL, and the issue is not marked as made

##### Example: a clone that would read elsewhere only at its place is not handed out

- **GIVEN** a rest run at `T` with candidate #5, and a git configuration that gives only `T/.claude/worktrees/rest-5` (not the temporary folder of the clone) a second fetch URL of origin, which names the repository, and a push URL that is the URL of origin the run stored
- **WHEN** `next` runs
- **THEN** it exits 3, its reason line says that the fetch URL is not the one the run cloned from, and the issue is not marked as made

##### Example: a next ended after the move takes up the folder it moved

- **GIVEN** a rest run at `T` with candidate #5, a git configuration that gives only `T/.claude/worktrees/rest-5` a push URL of its own that names the repository, and a `next` that was ended after it moved the clone to its place and before it marked the issue as made
- **WHEN** `next` runs again under that configuration
- **THEN** it exits 0, the issue is marked as made, and the push URL stored with it is the one at the place

### Requirement: The directories of issues can be listed for a person

`rest-queue.py dirs --cwd C --repo O/R` SHALL list what is at the places of the directories of issues below `<top>/.claude/worktrees/`, where `<top>` is the top of the repository that holds `C`, so that a person can decide which to delete. It is not a fifth entry for a person: `idd-all` runs it when the person asks what the directories hold. It SHALL take no token, read no run state and take no lock, so that it works after `report` has ended the run. It SHALL change nothing: it makes no folder, fetches in no repository, and writes no file, index or ref in the repository at `C` or in any directory it lists.

It lists the entries of that folder with one of two names, and this list is closed: `rest-<N>`, the place of the directory of issue N, and `.rest-<N>-…`, a temporary folder a `next` made for the clone of issue N. An entry with another name is counted and not named. An entry that is not a clone with a git directory of its own (a file, a symbolic link, a folder without a usable git directory) SHALL be listed with what it is; a symbolic link is not followed. When the folder of the directories is reached through a symbolic link, or cannot be listed, the command SHALL exit with code 3 and list nothing.

For a clone whose origin names `O/R` (the check `start` makes of an origin), it SHALL say what GitHub says now: the state of issue N (open or closed, or that number N is a pull request, or that GitHub has no such issue), and every pull request of `O/R` whose branch, in `O/R` itself, is `idd/N` or `idd/N-…`, each with its number, its branch and one of `open`, `merged`, `closed without a merge`. For a clone whose origin does not name `O/R` it SHALL say so and SHALL NOT show what GitHub says of number N, since that is about another repository. The pull requests and the tags of `O/R` are read once for the whole list.

For every clone it SHALL say what the clone holds, by this closed list of eight kinds, each with a count and, when the count is not 0, the names (at most ten, then how many more):

1. files that are changed or untracked, as `git status` lists them;
2. files and folders git ignores, apart from the `.claude/.idd/local.json` that `next` took along, while it holds the same bytes as the main folder's;
3. tracked files git is told not to compare (assume-unchanged, skip-worktree), whose changes do not show under kind 1;
4. local branches, and a checked-out commit on no branch, with the number of commits that no remote-tracking ref of the clone holds;
5. stash entries;
6. tags that GitHub does not have or has at another object, when the origin of the clone names `O/R` and the tags of `O/R` could be read; otherwise the number of tags and that they were not compared;
7. refs that are neither branches, remote-tracking refs, tags nor the stash (git notes among them);
8. linked working trees elsewhere that use the git directory of the clone.

Kind 4 goes by the remote-tracking refs of the clone as its last fetch left them, and the list SHALL say so. The list SHALL also say what was not looked at in any directory, and this list is closed too: commits and stashes that no ref names any more; the files of the git directory other than its refs (its configuration, its hooks, a change Spectra parked there); the repository of a submodule beyond what `git status` says of the submodule; whether origin still has a branch; hard links to files elsewhere.

What cannot be read SHALL be said to be unread, with the reason, and SHALL NOT read as nothing found: a read of GitHub that fails leaves the lines of what the clone holds in place, and a kind git cannot read in one clone leaves the other kinds in place. The command exits 0 in these cases.

The list states what was read and draws no conclusion. No line of it SHALL say that a directory can be deleted, is safe, or holds nothing worth keeping; it SHALL end by saying that it does not say whether a directory can be deleted and that a person decides that for each directory. Earlier rounds of this capability tried to decide it by program and each found another way a clone holds work that exists nowhere else (a fetch that prunes tags under the person's configuration, a narrowed refspec, git notes, hard links): that is why the decision is the person's. `idd-all` SHALL pass the list on as it is, and SHALL NOT delete a directory on the strength of it without the person saying which.

#### Scenario: the list works after the run has ended

- **WHEN** `report` has ended a run that left the directories of #5 and #9, and `dirs` runs without a token
- **THEN** it exits 0 and lists both directories, and no run state exists afterwards

#### Scenario: the list changes nothing

- **WHEN** `dirs` runs
- **THEN** every file below the top of the repository, the directories of the issues and the git directories included, is the same as before

#### Scenario: a read of GitHub that fails is said, not hidden

- **WHEN** GitHub does not answer for the pull requests
- **THEN** the list says that the pull requests could not be read, and still says what each clone holds

##### Example: the list of the directories

- **GIVEN** a run at `T` that `report` ended. The directory of #5 is on `idd/5-x`, which was pushed, with one further commit that was not pushed, a stash, a changed `a.txt`, an untracked `notes.txt`, an ignored folder `build/`, a tag `idd-5-verified` that origin does not have, a tag `on-origin` that it has, and a git note. The directory of #9 is as `next` made it. Below `T/.claude/worktrees/` there are also a file `rest-12`, an empty folder `.rest-12-0123456789abcdef`, a symbolic link `rest-13`, a clone `rest-14` whose origin is another repository, and a folder `agent-xyz`. GitHub says: #5 is closed, #9 is open, and the pull requests are #77 from `idd/5-x` (merged), #80 from `idd/5-y` (closed, not merged), #83 from `idd/5` (open), #81 from `idd/50-z` and #82 from `idd/5-f` of a fork
- **WHEN** `rest-queue.py dirs --cwd T --repo o/r` runs
- **THEN** it exits 0 and says that six entries are listed and one other entry is not
- **AND** under the directory of #5: the issue is closed; three pull requests, #77 merged, #80 closed without a merge and #83 open, and neither #81 nor #82; the branch and the commit checked out; two files changed or untracked; one ignored folder; one branch with one commit that no remote-tracking ref holds; one stash entry, named `stash@{0}`; one tag GitHub does not have, of two; one other ref, `refs/notes/commits`; no linked working tree
- **AND** under the directory of #9: the issue is open, no pull request, and 0 for each of the eight kinds
- **AND** `rest-12` is not a folder, the temporary folder is said to be one and to hold no clone, `rest-13` is a symbolic link that is not followed, and for `rest-14` the list says that its origin is not `o/r`, shows nothing GitHub says of #14, and GitHub was not asked about #14
- **AND** no line under a directory holds the words safe, clean, delete or remove; the list says what was not looked at and that a person decides; every file below `T` is as before, and no run state exists
- **AND** when GitHub answers neither for the pull requests, nor for the tags, nor for #5: the list says each of the three could not be read and still says that the directory of #5 holds one stash entry
- **AND** when `T/.claude/worktrees` is a symbolic link: it exits 3 and says that the directories are not read through it
- **AND** when `T/.claude/worktrees` is a file: it exits 3, lists nothing, and says that `.claude/worktrees/` could not be listed

##### Example: the list leaves every directory as it was

| the directory of #5 | the list says |
| --- | --- |
| a branch with one commit that was not pushed | one branch with one commit that no remote-tracking ref holds |
| a commit on no branch | the checked-out commit, one commit that no remote-tracking ref holds |
| a branch that was pushed and then deleted on origin | 0 such commits (its remote-tracking ref is as old as its last fetch) |
| a changed `a.txt` | one file changed or untracked |
| an untracked `notes.txt` | one file changed or untracked |
| an ignored `build/` | one ignored folder |
| `a.txt` changed and marked assume-unchanged, or skip-worktree | one tracked file git is told not to compare |
| a stash | one stash entry |
| a tag origin does not have, or has at another commit | one tag GitHub does not have or has at another object |
| a tag origin has at the same commit | 0 such tags |
| a linked working tree elsewhere | one linked working tree |
| an index git cannot read | that the files could not be read |
| a routing log `.claude/.idd/routing-stats.jsonl` | that file, among the files changed or untracked or the ignored ones |

- **GIVEN** a run at `T` in which #5 is in flight, and the directory of #5 in the state of the row; GitHub's tags are the tags of origin
- **WHEN** `rest-queue.py dirs --cwd T --repo o/r` runs
- **THEN** it exits 0, the lines under the directory of #5 say what the row says, and a listing of every file below `T`, the directory of #5 and both git directories included, is the same as before

## ADDED Requirements

### Requirement: The directory of an issue has the configuration of the run

`rest-queue.py start` SHALL ask `idd-ci-gate.sh status` about the repository at `--cwd` before it prints the list and before it writes the run state. When the answer is not that a command is configured (exit 0) or that remote CI decides (exit 10), it SHALL begin no run and resume none: it SHALL exit with code 3, and its reason line SHALL hold what the gate says, which names how to set it. The gate's command SHALL NOT be run. `next` SHALL ask the same before it hands out an issue it has not handed out yet, and SHALL exit with code 3 and hand out nothing when the answer has changed.

Into the clone of every issue `next` SHALL write the main folder's `.claude/.idd/local.json`, the whole file byte for byte. The main folder is the main working tree of the repository at `--cwd`, the one whose file the gate reads. The conditions are those of the clone of a second session (capability `concurrent-session-tree-lock`, requirement "The standalone clone of an escalating session", conditions 1 to 4), decided by the same module `scripts/lib/configcopy.py`: a file git tracks, a symbolic link, a file of another user or one that others can write is never taken along. When the file cannot be taken along, `next` SHALL exit with code 3 and SHALL NOT hand the issue out. The clone's own exclude file SHALL hold the path, so that `git status` in the clone does not list it.

#### Scenario: a run in a repository with a local CI command

- **GIVEN** a repository whose untracked `.claude/.idd/local.json` sets `ci.command`
- **WHEN** `start` and `next` run
- **THEN** the directory of the issue holds the same file, its `git status` is empty, and `idd-ci-gate.sh status` asked there exits 0

##### Example: a run without a configured CI gate does not begin

| `.claude/.idd/local.json` at the main folder | `start` |
| --- | --- |
| absent | exits 3, says the CI gate is not configured; no list, no run state |
| sets `github_repo` only | exits 3, the same |
| tracked by git | exits 3, says it is tracked by git |
| writable by the group | exits 3, says so |
| `ci.mode` is `remote` | exits 0 |
| `ci.command` is set | exits 0, and the command was not run |

##### Example: the directory of an issue has the configuration of the run

- **GIVEN** a file that sets `ci.command` and `pr_policy`
- **WHEN** `start` and `next` run
- **THEN** the file in the directory of the issue has the same bytes, `git status --untracked-files=all` there is empty, and the gate asked there is configured
- **AND** started in a linked worktree, the directory holds the file of the main working tree
- **AND** when the file was removed after `start`, `next` exits 3, prints no issue and makes no directory; once it is back, `next` hands the issue out
