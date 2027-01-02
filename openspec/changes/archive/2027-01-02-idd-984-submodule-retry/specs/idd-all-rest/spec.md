## MODIFIED Requirements

### Requirement: The directory of an issue holds its submodules

`next` SHALL check out the submodules of the clone it makes for an issue, at any depth, without a password prompt and without running a hook, before the clone is moved to its place. When git cannot do it, also after the tries that the requirement "A directory that cannot be made is tried again before the run stops" names, `next` SHALL exit `3` with a reason that names the submodules and gives git's words, as it does when the clone itself fails, and SHALL hand out nothing.

When the commit of the clone records a submodule whose repository is at `modules/<name>` below the common git directory of the repository at `--cwd`, `next` SHALL copy the objects from there into the clone and fetch only what is missing (#984), and the directory SHALL NOT depend on that repository afterwards. Which copies may be used SHALL be decided by one implementation, `scripts/lib/submodules.py`, which the CI gate asks as well. The name of a submodule comes from the commit, so a name that leads to a folder outside `modules` SHALL NOT be used.

This only saves time; it SHALL NOT decide whether the directory can be made. A shallow copy SHALL be passed over, because git refuses it. When git cannot use a copy for another reason, `next` SHALL fetch that submodule and the ones after it in the same try, without a wait and without a message. A commit that only the copy has, and that the submodule's own repository was never given, SHALL NOT be checked out. The submodules of a submodule are always fetched.

#### Scenario: a repository with a submodule

- **WHEN** `next` hands out an issue of a repository whose default branch has a submodule
- **THEN** the submodule has its content in the directory of the issue

##### Example: the directory of an issue holds its submodules

| the submodule of the default branch | `next` | the directory |
| --- | --- | --- |
| cannot be fetched | exits 3, prints nothing on stdout | not made |
| can be fetched, and has a submodule of its own | exits 0 and names the issue | holds the content of both, and `git status` is empty |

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

## ADDED Requirements

### Requirement: A directory that cannot be made is tried again before the run stops

When `git clone`, or the checkout of the submodules, fails while `next` makes the directory of an issue, `next` SHALL try it again, up to three times in all: 10 seconds after the first failure and 60 seconds after the second. What git says SHALL NOT decide it: the words for a connection that breaks are too many to list (#984). Two failures SHALL NOT be tried again: a git command that a signal ended, and a `git clone` that left something in its folder, because a second one would only say that the folder is not empty.

Another try goes on in the same temporary folder. A submodule that is there SHALL NOT be fetched again. A submodule that an earlier try cloned and did not check out SHALL get its files: git clones all submodules of a level before it checks the first one out, and a later `git submodule update` takes such a submodule for up to date and leaves it empty.

Before each further try `next` SHALL print one line on stderr that begins with `→` and gives the step that failed, git's words, and the seconds until the next try. After the last one it SHALL exit `3`, with one line that begins with `rest-queue: `, says how many tries there were and gives git's words in the last of them. No line SHALL show the user or the password of a URL. Nothing is at the place of the directory, and the issue stays in flight, so a later `next` of the run makes its directory. `next` SHALL NOT go on to another issue: every directory is made from the same `origin`, and the next one would fail in the same place.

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
| either of them, every time, with a URL that has a password | 3, 10 and 60 seconds apart | exits 3 with nothing on stdout; the last line is the reason with `in 3 tries` and git's words in the third try; no line has the password; #5 stays in flight and #9 is not tried |
| nothing any more, after that | 1 | hands out #5 |
| either of them, ended by a signal | 1 | exits 3 |
| `git clone`, and a file is left in its folder | 1 | exits 3 with git's words |
| the last submodule of a level, in the first try; the last one a level below, in the second | 3 | hands out #5; every submodule has its files, `git status` is empty, and none was fetched twice |

#### Scenario: the skill calls next

- **WHEN** `idd-all` takes the next issue of a rest run
- **THEN** it runs `next` in the background and waits for its end

##### Example: the skill runs next in the background

- **GIVEN** the text of `skills/idd-all/SKILL.md`
- **WHEN** the rest section is read
- **THEN** the step that calls `next` names `run_in_background`, says that no other command of the run begins before `next` has ended, and gives 600000 ms as the limit in the foreground; and the row about `next` exiting with code 3 says that the directory was tried three times, why no other issue is tried, and that the line which begins with `rest-queue: ` is the one to copy
