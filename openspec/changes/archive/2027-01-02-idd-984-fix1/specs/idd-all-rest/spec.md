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

When the clone cannot be made (git fails, also after the tries that the requirement "A directory that cannot be made is tried again before the run stops" names, the temporary folder cannot be made, or the clone is not a repository of its own on the default branch), `next` SHALL exit with code 3, and the issue stays in flight with its directory recorded as not yet made.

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

### Requirement: The directory of an issue holds its submodules

`next` SHALL check out the submodules of the clone it makes for an issue, at any depth, without a password prompt and without running a hook, before the clone is moved to its place. When git cannot do it, also after the tries that the requirement "A directory that cannot be made is tried again before the run stops" names, `next` SHALL exit `3` with a reason that names the submodules and gives git's words, as it does when the clone itself fails, and SHALL hand out nothing. A file of a submodule that git cannot write is such a failure, in every try: git has then moved `HEAD` all the same, and `next` SHALL NOT take the submodule for checked out because a later git command finds nothing to do.

When the commit of the clone records a submodule whose repository is at `modules/<name>` below the common git directory of the repository at `--cwd`, `next` SHALL copy the objects from there into the clone and fetch only what is missing (#984), and the directory SHALL NOT depend on that repository afterwards. Which submodules of the commit that repository holds SHALL be decided by one implementation, `scripts/lib/submodules.py`, which the CI gate asks as well. The name of a submodule comes from the commit, so a name that leads to a folder outside `modules` SHALL NOT be used. Of the copies that are there `next` SHALL pass over a shallow one, because git refuses it.

This only saves time; it SHALL NOT decide whether the directory can be made. When git cannot use a copy, `next` SHALL fetch that submodule and the ones after it in the same try, without a wait and without a message. A commit that only the copy has, and that the submodule's own repository was never given, SHALL NOT be checked out. The submodules of a submodule are always fetched.

#### Scenario: a repository with a submodule

- **WHEN** `next` hands out an issue of a repository whose default branch has a submodule
- **THEN** the submodule has its content in the directory of the issue

##### Example: the directory of an issue holds its submodules

| the submodule of the default branch | `next` | the directory |
| --- | --- | --- |
| cannot be fetched | exits 3, prints nothing on stdout | not made |
| can be fetched, and has a submodule of its own | exits 0 and names the issue | holds the content of both, and `git status` is empty |
| can be fetched, and has a file that git cannot write; the repository at `--cwd` has the submodule checked out, or has not | exits 3 after three tries, prints nothing on stdout | not made |

#### Scenario: the repository the run was started in has the submodule

- **WHEN** `next` makes a directory, and the repository at `--cwd` holds the repository of a submodule
- **THEN** the objects of that submodule are not fetched, and the directory works without the repository at `--cwd`

##### Example: where the objects of a submodule come from

The default branch has the submodule `one`, and in the rows that name it `two` after it.

| the repository at `--cwd` | fetched from the network | the directory |
| --- | --- | --- |
| never had `one` checked out; `one` has the submodule `nest` | `one` and `nest` | holds the content |
| has `one` and `nest` checked out | `nest` | holds the content, and is whole when the submodule repositories of `--cwd` are gone |
| has `one` checked out, and `--cwd` is a linked worktree of it | nothing | made |
| has `one` as a shallow clone, and `two` | `one`, at the first try | the same |
| has `one` as a partial clone without all files, and `two` | `one` and `two`, at the first try | the same |
| has `one` and `two`; git is ended before it has copied the objects of `one` in | `one` and `two`; `two` is not borrowed any more | the same |
| has `one` with a commit that was not pushed, and the default branch records that commit | the commit is refused | not made: `next` exits 3 and names the submodules |

##### Example: which copies are used

- **GIVEN** a `modules` folder with the repository `in`, a folder `empty` that holds no objects, and a link `link` to a repository outside it; and a commit whose submodules are named `in`, `empty`, `link`, `../out`, `in/`, `./in` and `gone`, and one with the absolute path of the repository outside
- **WHEN** `scripts/lib/submodules.py` is asked which of them the folder holds
- **THEN** it names `in` and no other

### Requirement: A directory that cannot be made is tried again before the run stops

When `git clone`, or the checkout of the submodules, fails while `next` makes the directory of an issue, `next` SHALL try it again, up to three times in all: 10 seconds after the first failure and 60 seconds after the second. What git says SHALL NOT decide it: the words for a connection that breaks are too many to list (#984). Two failures SHALL NOT be tried again: a git command that a signal ended, or that exits with a code above 128, which is how git says that a signal ended a program below it; and a `git clone` that left something other than a repository in its folder, because a second one would only say that the folder is not empty.

Another try goes on in the same temporary folder. The repository, and a submodule whose commit is there, SHALL NOT be fetched again. When `git clone` got the repository and could not check out every file (a filter such as Git LFS fetches some of them), the next try SHALL check the files out in the repository that is there.

The files of the submodules SHALL be checked out anew, at any depth, in every further try, and in the same try after a copy that git could not use. To go on with the files that are there would hide that some are missing: git moves `HEAD` also when it could not write a file, and clones all submodules of a level before it checks the first one out, and a later `git submodule update` compares commits only and takes both for up to date.

Before each further try `next` SHALL print one line on stderr that begins with `→` and gives the step that failed, git's words, and the seconds until the next try. After the last one it SHALL exit `3`, with one line that begins with `rest-queue: `, says how many tries there were and gives git's words in the last of them. No line SHALL show the user or the password of a URL: what stands between `://` and the last `@` of the same word is left out. An account that `ssh` names in words of its own (`user@host: Permission denied`) is not part of a URL, and MAY be shown. Nothing is at the place of the directory, and the issue stays in flight, so a later `next` of the run makes its directory. `next` SHALL NOT go on to another issue: every directory is made from the same `origin`, and the next one would fail in the same place.

`idd-all` SHALL run `next` in the background and start no other command of the run before it has ended, because to make a directory can take longer than one foreground command may, and a `next` that is ended begins again from nothing. Where nothing can run in the background, it SHALL run `next` in the foreground with a limit of 600000 ms.

#### Scenario: the connection breaks while a directory is made

- **WHEN** a git command that reads the network fails while `next` makes the directory of an issue
- **THEN** `next` tries it again after a wait, and only the third failure ends the run

##### Example: a git command that fails while a directory is made

The run has the candidates #5 and #9, and `next` is about to make the directory of #5.

| what fails | tries | `next` |
| --- | --- | --- |
| `git clone`, once, with `early EOF` | 2, 10 seconds apart | hands out #5; one `→` line gives git's words |
| the checkout of the submodules, once, with `curl 56` | 2, 10 seconds apart | hands out #5 with the content of the submodule |
| a filter that fetches a file of the repository, once | 2, 10 seconds apart | hands out #5 with the file; the repository is cloned once |
| the same filter, every time | 3, 10 and 60 seconds apart | exits 3 with git's words; the repository is cloned once |
| either `git clone` or the submodules, every time, with a URL whose password holds a `/` | 3, 10 and 60 seconds apart | exits 3 with nothing on stdout; the last line is the reason with `in 3 tries` and git's words in the third try; no line has the password; #5 stays in flight and #9 is not tried |
| nothing any more, after that | 1 | hands out #5 |
| either of them, ended by a signal, or with exit code 137 because a signal ended a program below it | 1 | exits 3 |
| `git clone`, and a file is left in its folder | 1 | exits 3 with git's words |
| the last submodule of a level, in the first try; the last one a level below, in the second | 3 | hands out #5; every submodule has its files, `git status` is empty, and none was fetched twice |
| the last submodule of a level, in the first try; the commit also has a gitlink that `.gitmodules` does not name, and `submodule.active` is `.` | 2 | hands out #5; every submodule that `.gitmodules` names has its files |
| the checkout of the submodules, in the first try; the git directory of the clone is gone after it | 3 | exits 3; the submodule that is checked out at `--cwd` is on its branch, with its files, as before |

#### Scenario: the skill calls next

- **WHEN** `idd-all` takes the next issue of a rest run
- **THEN** it runs `next` in the background and waits for its end

##### Example: the skill runs next in the background

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the rest section is read
- **THEN** the step that calls `next` names `run_in_background`, says that no other command of the run begins before `next` has ended, and gives 600000 ms as the limit in the foreground; and the row about `next` exiting with code 3 says that the directory was tried three times, why no other issue is tried, and that the line which begins with `rest-queue: ` is the one to copy
