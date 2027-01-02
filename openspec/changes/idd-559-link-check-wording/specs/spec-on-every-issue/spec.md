## MODIFIED Requirements

### Requirement: Added and modified requirements carry an executable check

`scripts/spec-change.py links --base <rev>` SHALL compare the files under `openspec/specs/` at `<rev>` and at `--head` (default `HEAD`). For every requirement that is new or whose text differs between the two, it SHALL require one of two things: at least one `##### Example:` under the requirement, where each such Example has a title that is unique within its capability and a tracked file at the head revision, outside `openspec/` and not ending in `.md`, that contains the marker `spec-example: <capability> / <Example title>` (a tracked file of a submodule counts, as the paragraph "Submodules" below describes), or one of the markers of requirement "The link check reads Spectra's own test markers"; or a line under the requirement that starts with `No executable check:` followed by a reason. A requirement that does not differ SHALL NOT be checked. A marker counts only when nothing but whitespace, or the comment closer `-->` or `*/`, follows the Example title on its line. Lines inside a code fence are not read as `##### Example:` or `No executable check:` lines; a fence opened by three or more backticks or tildes, at any indentation (as inside a list item), closes only on a line of the same character, at least as long, with nothing but whitespace after it; lines end only at `\n`, `\r\n` or `\r`. A requirement heading indented by up to three spaces SHALL be read as a requirement, as Spectra reads it. Paths SHALL be read as git stores them, never in git's quoted form, so a capability whose directory name is not ASCII is checked like any other. Two requirements with the same name in one capability SHALL make the command print `error`. So SHALL a code fence at the head revision that never closes, since the requirements after it would go unchecked. Outside code fences, a heading that starts with `### Requirement` but does not have the form `### Requirement: <name>` with a non-empty name SHALL make the command print `error`, and so SHALL a head revision at which the spec directory's `specs/` holds no tracked file, and a path under the spec directory's `specs/` that is not valid UTF-8, at `<rev>` or at the head revision (the reason says so, carries no text of an exception, and does not say at which of the two). Such a path elsewhere under the spec directory does not change the answer. The command SHALL print one JSON line with `status` (`ok`, `missing` or `error`) and a list naming each requirement or Example that lacks its check, and SHALL exit 0, 1 or 2 in that order. `--base` is required: the caller names the range, so that a run on the default branch is checked against the commit it started from. The marker ties an Example to a test by name only; whether the test exercises what the Example states is judged by the reviewers of `idd-verify`.

Submodules. The tracked files at the head revision include the tracked files of every submodule of the repository at the commit that the head revision records for it, and in the same way the files of a submodule of a submodule. The command SHALL read that recorded commit, not the commit the submodule's working tree is on. It SHALL find the submodules itself, from the entries of the head revision's tree that record a commit; it SHALL NOT rely on git's own recursion into submodules, which passes over a submodule that is not checked out without saying so; the answer SHALL be the same whether or not the git configuration turns that recursion on (`submodule.recurse`). A file of a submodule is named by the submodule's path followed by the file's path, and the two exclusions (under the spec directory, ending in `.md`) apply to that name. A submodule whose own path is under the spec directory SHALL NOT be searched and SHALL NOT count as one that could not be searched: none of its files could count. Nor SHALL a submodule be searched, or count as one that could not be searched, when its directory, after symbolic links are resolved, is the spec directory of the main repository or lies under it, whatever its path is named: a symbolic link, or another spelling of the name on a volume that does not distinguish letter case, can lead into the spec directory from a path that is not under it by name. This is decided after conditions 1 and 2 of the paragraph "Which submodules can be searched" below, and in the way of condition 2: the spec directory is one of the directories passed before the top directory is met, and directories are compared, not names. A spec directory that cannot be examined has nothing under it.

Order of the search. For each Example the command SHALL search the main repository first. When the marker is found there, the Example has its check and the command SHALL NOT run git in any submodule for it, so for a repository whose markers are all in its own files no entry that records a commit is listed and no submodule is examined, whatever its head revision records. Only when the marker is not found in the main repository are the submodules searched, and a marker found in one submodule settles the Example whatever the state of the others. When the marker of an Example is found, the Example has its check, whether or not every submodule could be searched. The submodules inside a submodule are read from a listing of every tree of its recorded commit, and that listing is made only when the outer one meets its own six conditions. Each of them is then searched whenever its own six conditions hold, also when the search of the outer one failed. When the listing fails, because a tree of the recorded commit cannot be read, the submodules inside it are unknown, even when the top tree shows them.

Which submodules can be searched. A submodule SHALL be searched only when all six of these hold: (1) its path, as the tree records it, is relative and has no empty, `.` or `..` component; (2) its directory, after symbolic links are resolved, is the top directory of the main repository or lies under it, which means that the top directory is met when going from the resolved directory to its parent directory, to the parent of that one, and so on; and no directory passed before the top directory is met (the resolved directory itself, unless it is the top directory, and each directory between the two) is one of two directories, the one that `git rev-parse --absolute-git-dir` prints and the one that `git rev-parse --git-common-dir` prints when run at the top directory (in a linked worktree these are two different directories); (3) the directory itself is not a symbolic link; (4) the directory holds an entry named `.git` of its own; (5) git, run in the directory, reports that same directory as the top of its own working tree; (6) its object store holds the recorded commit. In conditions 2 and 5 directories are compared, not names: two paths name the same directory when the operating system reports the same device and the same inode for both, however each path is spelled (on a volume that does not distinguish letter case, for one, a path written in another letter case names the same directory). A directory on the way up that cannot be examined (one that does not exist, for one) is passed over: it is neither the top directory nor one of the two. The two directories of condition 2 are a closed list: no other directory is refused under that condition. No git directory of a submodule is added to the list: when the git directory of a submodule is itself one of the two, or lies under one of them, condition 2 applies to it as written, and otherwise a directory inside it is searched when the six conditions hold. The top directory is not compared with the two, so when the top directory is one of them, or lies inside one of them, neither it nor the directories under it are refused for that reason. A directory that resolves to the top directory itself meets condition 2. The command SHALL NOT run git in a directory that fails any of the first four: a directory of ordinary tracked files can be shaped like a git directory, and git would read, and act on, the configuration it holds. Nor SHALL it run git in the directory of any submodule when git is older than 2.45, the first version that honours `GIT_NO_LAZY_FETCH`, or when the version cannot be read: a submodule for which the first four hold then counts as one that could not be searched. In the directory of a submodule the command SHALL run git with `safe.bareRepository` set to `explicit`, with lazy fetching turned off (`GIT_NO_LAZY_FETCH=1`), and with the variables `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_OBJECT_DIRECTORY`, `GIT_ALTERNATE_OBJECT_DIRECTORIES` and `GIT_COMMON_DIR` removed from the environment it inherited. Before it searches a submodule the command SHALL ask git which objects of the recorded commit (its trees and the contents of its files) the object store lacks or cannot open, without fetching any: an object whose file is present but cannot be opened (for example an empty file) counts as lacking. So does an object that only a replace ref (`git replace`) supplies: git reads the replacement, but the object that the commit records is not there. A submodule is searched even when some are lacking, and a file that counts, found by a search that ran to its end (exit code 0 or 1), settles the Example. What a search printed before it ended with another exit code SHALL NOT be used, so that the answer for one state of the repository is the same on every run. When no file that counts is found in it, the submodule counts as one that could not be searched if its object store lacks an object of the recorded commit, if the search exits with a code other than 0 or 1, or if the trees of the recorded commit cannot all be listed. What git writes to its error stream SHALL NOT change whether a submodule counts as searched, nor the reason reported for it. In the main repository a search that exits with a code other than 0 or 1 is `error`, as before; its reason is `git grep failed: ` followed by the first 200 characters of what git wrote to its error stream, also as before.

What is reported. When the marker is not found and every submodule was searched, the Example is reported as lacking its check, as before. When it is not found and at least one submodule could not be searched, the command SHALL print `error` and name the first such Example it meets, the submodules that could not be searched and the reason for each: an Example whose candidate files were not all read is not reported as lacking its check. The submodules are named by path, in the order of their paths and joined by `; `; a submodule of a submodule is named by its path under the outer one; when more than five could not be searched, the first five are named and the number of the others is stated; a path longer than 200 characters is cut to its first 200 followed by `...`. The reason is one of six: the path leaves the repository (conditions 1 and 2); the submodule is not checked out (conditions 3 and 4, or git names another directory as the top); git is older than 2.45 (stated also when its version cannot be read); git refused to open it (the git command of condition 5 fails); the recorded commit is not in its object store (condition 6); the recorded commit could not be read (its object store lacks or cannot open an object of it, or the search or the listing of its trees failed). The reason given for a submodule SHALL NOT carry text from git's error stream. The path of a submodule that is not valid UTF-8 is handled like any other path, and the command still prints one JSON line. A repository whose head revision records no submodule is searched in its own tracked files only: none of the rules for submodules changes its answer.

#### Scenario: An Example without a test is reported

- **GIVEN** a range that adds a requirement with one Example titled `status by exit code` to the capability `local-ci-gate`
- **AND** no tracked file outside `openspec/` contains `spec-example: local-ci-gate / status by exit code`
- **WHEN** `spec-change.py links` runs on that range
- **THEN** it prints `status` `missing`, names that Example, and exits 1

##### Example: what the link check reports

| Requirement in the range | Examples | Marker at the head revision | `No executable check:` line | `status` |
| --- | --- | --- | --- | --- |
| added | one | in `scripts/tests/x/test.sh` | absent | `ok` |
| added | one | absent | absent | `missing` |
| added | one | only in a file under `openspec/` | absent | `missing` |
| added | one | only in a file ending in `.md` | absent | `missing` |
| added | none | not applicable | absent | `missing` |
| added | none | not applicable | present, with a reason | `ok` |
| added | none | not applicable | present, with nothing after the colon | `missing` |
| added | one, with no title | not applicable | absent | `missing` |
| added | two with the same title as an Example elsewhere in the capability | present | absent | `missing` |
| changed | two | present for one, absent for the other | absent | `missing` |
| unchanged, with no Example | none | not applicable | absent | `ok` |
| removed in the range | not applicable | not applicable | not applicable | `ok` |
| no file under `openspec/specs/` differs | not applicable | not applicable | not applicable | `ok` |
| added | one | only a marker naming a longer title that starts with this one | absent | `missing` |
| added, under the heading `### Requirement Missing colon` | not applicable | not applicable | not applicable | `error` |
| any; `openspec/specs/` holds no tracked file at the head revision | not applicable | not applicable | not applicable | `error` |
| added, its only `##### Example:` line inside a code fence | none outside fences | not applicable | absent | `missing` |
| added, its only `No executable check:` line inside a code fence | none | not applicable | only inside a fence | `missing` |
| added, after a fence of four backticks that a line of three backticks does not close | its Example inside that fence | not applicable | absent | `missing` |
| added, under the heading `  ### Requirement: Alpha` (two leading spaces) | none | not applicable | absent | `missing` |
| added, its only `No executable check:` line inside a fence indented four spaces in a list item | none | not applicable | only inside that fence | `missing` |
| added, in a capability whose directory name is not ASCII (`中文能力`) | none | not applicable | absent | `missing` |
| added, in a capability whose directory name holds a double quote (`quo"te`) | none | not applicable | absent | `missing` |
| added, in a capability whose directory name is not valid UTF-8 | not applicable | not applicable | not applicable | `error`, with a reason that says so |
| unchanged; a tracked path under the spec directory's `specs/` that is not valid UTF-8 exists only at the base | not applicable | not applicable | not applicable | `error`, with a reason that says so |
| added; a tracked path under the spec directory but outside `specs/` is not valid UTF-8 | one | in `scripts/tests/x/test.sh` | absent | `ok` |
| added; a tree of the head revision outside the spec directory cannot be read | one | absent | absent | `error`; the reason is `git grep failed: ` followed by the first 200 characters of what git wrote to its error stream |
| added twice with the same name in one capability | not applicable | not applicable | not applicable | `error` |
| any, after a code fence that never closes | not applicable | not applicable | not applicable | `error` |
| `--base` names a revision that does not exist | not applicable | not applicable | not applicable | `error` |
| `--base` is not given | not applicable | not applicable | not applicable | usage error, exit 64 |

##### Example: markers in submodules

| Where the marker of the Example is at the head revision | Submodules recorded at the head revision | `status` |
| --- | --- | --- |
| in a tracked file of a submodule, at the commit the head revision records | one, checked out | `ok` |
| in a tracked file of a submodule of a submodule | both checked out | `ok` |
| in a tracked file of a submodule whose path holds a space | one, checked out | `ok` |
| only in the recorded commit of a submodule whose working tree is on a later commit without it | one, checked out | `ok` |
| only in a later commit of a submodule, which its working tree is on, not in the recorded commit | one, checked out | `missing` |
| only in a file of a submodule that ends in `.md` | one, checked out | `missing` |
| nowhere | one, checked out | `missing` |
| nowhere in the main repository | one, not checked out | `error`, naming the Example and the submodule's path |
| in a tracked file of the main repository | one, not checked out | `ok` |
| nowhere in the main repository | one, checked out, whose object store lacks the recorded commit | `error`, naming the Example and the submodule's path |
| in a tracked file of the main repository | one, checked out, whose object store lacks the recorded commit; `submodule.recurse` is true in the repository's git configuration | `ok` |
| nowhere in the main repository | one, checked out, whose object store lacks the recorded commit; `submodule.recurse` is true in the repository's git configuration | `error`, naming the Example and the submodule's path |
| only in the recorded commits of two submodules | two, neither checked out | `error`, naming the Example and both paths, joined by `; ` |
| only in a submodule of a submodule | the outer one checked out, the inner one not | `error`, naming the Example and the inner submodule by its path under the outer one |
| only in a tracked file of a submodule that is mounted under `openspec/` | one, checked out | `missing` |
| in a tracked file of the main repository | one whose path is not valid UTF-8, not checked out | `ok` |
| nowhere | one whose path is not valid UTF-8, not checked out | `error` on one JSON line, exit 2 |
| in a tracked file of the main repository | one, checked out, holding the recorded commit but not the tree of that commit | `ok` |
| nowhere in the main repository | one, checked out, holding the recorded commit but not the tree of that commit | `error`, naming the Example and the submodule's path, with no text from git's error stream |
| nowhere | one, checked out, whose object store lacks the content of one file of the recorded commit | `error`, naming the Example and the submodule's path, with no text from git's error stream |
| nowhere | one, checked out, whose recorded commit records a second submodule; at that second path the working tree holds ordinary files shaped like a git directory (`HEAD`, `config`, `objects/`, `refs/`) and no `.git` entry, and that `config` names a command to run | `error`, naming the second path as not checked out; the command named in that `config` does not run |
| in a tracked file of the main repository | the same two, with the same files at the second path | `ok`; no git command runs in the directory of a submodule, and the command named in that `config` does not run |
| only in a repository outside the main repository, at a path with a `..` component that the head revision's tree records as a submodule | that one | `error`, naming the path as one that leaves the repository; the same answer when nothing is at that outside path |
| only in a repository outside the main repository, reached through a symbolic link in the working tree that is part of a recorded submodule path | that one | `error`, naming the path as one that leaves the repository |
| in a tracked file of a submodule whose path ends in a space | one, checked out | `ok` |
| nowhere | one, not checked out, mounted under `openspec/` | `missing` |
| only in a tracked file of a submodule | one, checked out elsewhere inside the working tree of the main repository, whose own directory is a symbolic link to that checkout | `error`, naming the Example and the submodule's path as not checked out |
| in a tracked file of a submodule | one, checked out; the variable `GIT_DIR` is set to the git directory of the main repository | `ok` |
| only in the recorded commits of seven submodules | seven, none checked out | `error`, naming the Example, the first five paths in order and the number of the other two |
| nowhere | one whose directory holds a `.git` entry that git cannot open | `error`, naming the Example and the submodule's path as one git refused to open |
| nowhere | one whose directory holds an empty `.git` directory and, beside it, ordinary files shaped like a git directory (`HEAD`, `config`, `objects/`, `refs/`) whose `config` names a command to run | `error`, naming the submodule's path as one git refused to open; the command named in that `config` does not run |
| in a tracked file of the main repository | one, checked out as a partial clone that never fetched the file contents of the recorded commit | `ok`; nothing is fetched into the submodule |
| nowhere | one, checked out as a partial clone that never fetched the file contents of the recorded commit | `error`, naming the Example and the submodule's path; nothing is fetched into the submodule |
| nowhere | one, not checked out, whose path is longer than 200 characters | `error`, naming the first 200 characters of the path followed by `...` |
| in a tracked file of one submodule | two; the one with the marker checked out, the other not | `ok` |
| only in a file ending in `.md` of a submodule | one, checked out, whose object store lacks the content of another file of the recorded commit | `error`, naming the Example and the submodule's path |
| only in a tracked file of a submodule | one whose `.git` entry git opens, with the working tree of that git directory set to the parent directory, so that git names the parent as the top | `error`, naming the Example and the submodule's path as not checked out |
| only in a submodule of a submodule | three recorded paths: `a`, checked out; its own submodule `a/inner`, not checked out; and `a-b`, not checked out | `error`, naming `a-b` before `a/inner` |
| nowhere | one, at a path with a `.` component that the head revision's tree records | `error`, naming the path as one that leaves the repository |
| in a tracked file of a submodule | one, checked out; the six variables named above are all set to the git directory, working tree, index and object store of the main repository | `ok` |
| only in the recorded commit of a submodule, which the checked-out submodule's own object store lacks | one, checked out; the variable `GIT_ALTERNATE_OBJECT_DIRECTORIES` names an object store that holds that commit | `error`, naming the Example and the submodule's path, with the recorded commit as not in its object store |
| only in a submodule of a submodule, checked out and complete | the outer one checked out, its object store lacking the content of one unrelated file of its recorded commit | `ok` |
| nowhere | the same two | `error`, naming the Example and the outer submodule's path only, with its recorded commit as one that could not be read |
| in a tracked file of one submodule | two; the other one is not checked out and comes first in the order of the paths | `ok` |
| in a tracked file that counts, of a submodule whose object store lacks the content of another file of the recorded commit | one, checked out | `ok` |
| nowhere | one, checked out, holding every object of the recorded commit; git writes to its error stream during the search (`GIT_TRACE=1`) | `missing` |
| only in a tracked file of a submodule | one, checked out; git reports a version older than 2.45, or one that cannot be read | `error`, naming the Example and the submodule's path with git as older than 2.45; no git command runs in the directory of the submodule |
| in a tracked file of the main repository | one, checked out; git reports a version older than 2.45 | `ok` |
| nowhere | one, checked out, whose object store holds a damaged copy of the content of one file of the recorded commit (the object file is present and is not a compressed object, so the search ends with a code other than 0 or 1) | `error`, naming the Example and the submodule's path, with its recorded commit as one that could not be read |
| only in a tracked file of a submodule; the object that holds the content of that file is present but empty (zero bytes); depending on its version, git either skips the file and ends the search with exit code 0 or 1, or ends the search with exit code 128 | one, checked out | `error`, naming the Example and the submodule's path, with its recorded commit as one that could not be read |
| nowhere | one, checked out, holding every object of the recorded commit; one of its tracked files has a name with a carriage return followed by `?` | `missing` |
| in a tracked file of a submodule | one, checked out, whose object store holds a damaged copy of the content of another file, so that the search ends with a code other than 0 or 1 | `error`, naming the Example and the submodule's path, with its recorded commit as one that could not be read; the same answer on each of three runs |
| only in a submodule of a submodule, checked out and complete | the outer one checked out, its object store lacking a tree below the top of its recorded commit | `error`, naming the Example and the outer submodule's path only, with its recorded commit as one that could not be read |
| nowhere | one, checked out; the object that holds the content of one file is damaged in its body, so that git lists it and opens it, and the search ends with a code other than 0 or 1 | `error`, naming the Example and the submodule's path, with its recorded commit as one that could not be read |
| only in a repository placed inside the git directory of the main repository, reached through a symbolic link in the working tree that is part of a recorded submodule path | that one | `error`, naming the path as one that leaves the repository; git is not run in that directory |
| only in a repository placed inside the git directory of the main repository; the command runs in a linked worktree whose top directory holds the main repository, and a symbolic link in that worktree that is part of a recorded submodule path leads into that git directory | that one | `error`, naming the path as one that leaves the repository; git is not run in that directory |
| only in a repository placed inside the git directory of a submodule whose `.git` entry is a directory, reached through a symbolic link in that submodule that is part of a submodule path its recorded commit records | the outer one, checked out, and that one | `ok` |
| in a tracked file of a submodule | one, checked out; the git directory of the main repository was made apart from its working tree and the top directory lies inside it | `ok` |
| only in an earlier commit of the main repository, which the head revision records as a submodule at a path that a symbolic link in the working tree leads back to the top directory | that one | `ok` |
| in a tracked file of a submodule that is checked out inside the working tree and reached through a symbolic link in the working tree that is part of its recorded path; the link's target names the top directory in another letter case, on a volume that does not distinguish letter case | that one | `ok` |
| in a tracked file of a submodule | one, checked out; the directory it is checked out in differs from the recorded path in letter case only, on a volume that does not distinguish letter case, and git, run there, names the directory as it is named on disk | `ok` |
| only in a repository outside the top directory, reached through a symbolic link in the working tree that is part of a recorded submodule path; the link's target names that outside directory in another letter case, on a volume that does not distinguish letter case | that one | `error`, naming the path as one that leaves the repository; git is not run in that directory |
| only in a repository placed inside the git directory of the main repository, reached through a symbolic link in the working tree that is part of a recorded submodule path; the link's target names the top directory in another letter case, on a volume that does not distinguish letter case | that one | `error`, naming the path as one that leaves the repository; git is not run in that directory |
| only in a tracked file of a submodule whose recorded path names the spec directory in another letter case, so that its directory lies under `openspec/`, on a volume that does not distinguish letter case | one, checked out | `missing`; git is not run in that directory |
| only in a tracked file of a submodule that is checked out under `openspec/` and reached through a symbolic link in the working tree that is part of its recorded path | that one | `missing`; git is not run in that directory |
| nowhere | one, checked out, whose object store lacks the content of one file of the recorded commit; a replace ref supplies another object for it, so git reads the file | `error`, naming the Example and the submodule's path, with its recorded commit as one that could not be read |

### Requirement: spec-change.py reads the repository that holds --cwd

Every subcommand of `scripts/spec-change.py` that takes `--cwd` (`archived`, `links`, `preflight`, `archive-ref`, `link-base`) SHALL read the repository whose top level `git rev-parse --show-toplevel` reports for `--cwd`, and SHALL take that path exactly as git prints it, removing only the one line ending git appends (the name of the directory can itself end in a space or a newline). A top level whose name ends in whitespace is that directory, never a sibling directory whose name lacks the whitespace.

#### Scenario: A top level whose name ends in whitespace

- **GIVEN** two repositories side by side, `odd ` (with a trailing space) and `odd`
- **WHEN** a subcommand runs with `--cwd` inside `odd `
- **THEN** it reads `odd `

##### Example: a top level whose name ends in whitespace

| Repositories | Command | Result |
| --- | --- | --- |
| `odd ` has the change archived, the sibling `odd` does not | `archived --cwd 'odd ' --ref HEAD` | `pass` |
| `odd ` alone, with the change archived | `archived --cwd 'odd ' --ref HEAD` | `pass` |
| `odd ` has a spec added on a branch without an Example, the sibling `odd` has none | `links --base <its base> --cwd 'odd '` | `missing` |
| `pf ` has an `openspec/` directory, the sibling `pf` does not | `preflight --cwd 'pf ' --can-write yes` | `ready` |
| `pf ` alone, with an `openspec/` directory | `preflight --cwd 'pf ' --can-write yes` | `ready` |
| `nl` followed by a newline has the change archived, the sibling `nl` does not | `archived` with `--cwd` that directory, `--ref HEAD` | `pass` |
| `sp ` (its name ends in a space) holds an added requirement with its marker in a tracked test file, and has the declared change archived; `copy` is the same repository under a name that does not end in a space | `links` with `--cwd` at each | `ok` for both, with the same JSON line and exit code |
| the same two repositories | `archived` with `--cwd` at each, `--ref HEAD` | `pass` for both, with the same JSON line and exit code |
| the same two repositories | `preflight` with `--cwd` at each, `--can-write yes` | `ready` for both, with the same exit code |
| the same repository under a name that ends in a line feed, and `copy` | `links` with `--cwd` at each | `ok` for both, with the same JSON line and exit code |
| the same two repositories | `archived` with `--cwd` at each, `--ref HEAD` | `pass` for both, with the same JSON line and exit code |
| the same two repositories | `preflight` with `--cwd` at each, `--can-write yes` | the same `status` and exit code for both |

#### Scenario: A top level whose name is not valid UTF-8

- **GIVEN** an ordinary clone, not a linked worktree, whose directory name holds the byte 0xFF, on a file system that takes such a name
- **WHEN** `links`, `archived` or `preflight` runs with `--cwd` at it
- **THEN** it prints its one JSON line, with the status and the exit code that the same repository has under a plain name

##### Example: a top level whose name is not valid UTF-8

The directory is named `l-top-` followed by the byte 0xFF. It holds an added requirement with its marker in a tracked test file and the declared change archived, and Spectra's command is on PATH.

| Command | Result |
| --- | --- |
| `links` with `--cwd` at it, also under `LC_ALL=C` | `ok`, exit 0 |
| `archived` with `--cwd` at it, `--ref HEAD` | `pass`, exit 0 |
| `preflight` with `--cwd` at it, `--can-write yes` | `ready`, exit 0 |
