## MODIFIED Requirements

### Requirement: The read guard SHALL deny a git clean that would delete the archive

The archive is an ignored directory tree and the only local copy of the content from before a correction. `git clean` deletes it in three cases, and only these three (measured with git 2.55); the list is closed and SHALL NOT be extended by analogy: (1) `-x` or `-X` together with `-d`; (2) `-x` or `-X` together with a path argument (`git clean -fx .`), with or without `-d`; (3) `-x` or `-X` alone, without `-d` and without a path argument, when a file in the archive's own directory is tracked, because git then enters that directory. Cases (1) and (2) hold in three layouts: `.claude` partly tracked, wholly untracked, and ignored through `.gitignore`. In those three layouts the bare `git clean -fx` and `git clean -fX` keep the archive, from every working directory of the repository, because git does not enter an untracked or ignored directory; whether case (3) applies cannot be read from the command. `git clean -fd` and `git clean -f` keep the archive in every layout because they do not remove ignored files, and a dry run deletes nothing.

For Bash, PowerShell and Monitor commands, read as the words of the flat text in both readings (as defined for the read guard; when `pwsh` or `powershell` appears in a Bash command, the words of the PowerShell reading are checked as a separate list), the hook SHALL deny a command when the working directory is near the archive — inside a repository that holds the archive, the folder directly above such a repository, or a directory that cannot be listed, as defined for recursive permission changes — and one list of words holds (a) and (b). No spelling that holds both is let through. These conditions are a closed list and SHALL NOT be extended by analogy:

- (a) a git clean, in one of two forms: a word whose base name, after a leading `=` is removed and compared without regard to letter case, is `git` or `git.exe`, together with the word `clean` compared without regard to letter case; or a word whose base name, read the same way, is `git-clean` or `git-clean.exe`;
- (b) a short-flag cluster — a word that starts with one `-` and not with `--` — that contains `x` or `X`;

The words SHALL NOT be attributed to commands. The hook SHALL NOT let a command through because no path follows the word `clean`: a word anywhere else in the command may be a wrapper that adds the path (`xargs`, `find -exec`, `env -S`), and the bare `git clean -fx` deletes the archive in case (3). So the hook SHALL NOT let a spelling through because it is bare either: `git clean -fx`, `git clean -fX`, `git clean -f -x` and the dry run `git clean -nx` are denied like every other command that holds (a) and (b) (round 2, coordinator decision 2026-12-18: the first round denied only when a cluster held `d` or a word after `clean` did not start with `-`; review of PR #799: round 2 still let the bare spelling pass as the whole command). When in doubt the hook denies. The hook SHALL NOT resolve or stat the target of `git -C`, `--git-dir`, `--work-tree` or a `cd`.

Away from the archive — a working directory that is not near it — the hook SHALL deny a command when one command of the line holds (a) and (b), and one list of words of the whole line holds (c) (#805). A command of the line is a stretch of the flat text between `;`, `&`, `|`, `(`, `)`, `{`, `}`, a backtick and a line break; inside it the words SHALL NOT be attributed (`git log -x --grep clean` holds (a) and (b)). This rule applies in every repository, so it asks for more than the rule near the archive, which reads (a) and (b) over the whole line: without the cut, `cd app && git pull && ./gradlew clean build -x test` was denied for every user (review of this change, 2026-12-21). An agent usually writes a clean of another repository as `cd <repository> && git clean -fdx` or `git -C <repository> clean -fdx`, and from such a directory the rule above does not see it. The hook SHALL NOT read where the word of (c) leads and SHALL NOT stat it or any other word: it denies from every working directory, also where no repository holds an archive. That cost is accepted (coordinator decision 2026-12-21): resolving targets was tried in rounds 18–20 of the permission rule and beaten each time, and a clean run with the repository as its working directory is still decided by the rule above. Condition (c) is a closed list and SHALL NOT be extended by analogy:

- (c) a word that can send the command to another directory: a change-of-directory word as defined for permission changes (`cd`, `chdir`, `pushd`, `popd`, `Set-Location`, `sl`, `Push-Location`, `Pop-Location`, as whole words without regard to letter case, and in a PowerShell reading the cmdlet of a module-qualified name); the word `-C`, with a capital C, whichever program it belongs to; a word that starts with `--git-dir` or `--work-tree`; a word that starts with `GIT_DIR=` or `GIT_WORK_TREE=`.

The hook SHALL NOT deny, under this rule — a closed list that SHALL NOT be extended by analogy: a command with no cluster containing `x` or `X` (`git clean -fd`, `git clean -fd build`, `git clean -n`, `git-clean -fd`); a command without a git clean as defined in (a); and a command from a working directory that is not near the archive that holds no word of (c).

The denial SHALL have its own text. It SHALL say that the command could delete the only local copy of the corrected content, that every command holding a git clean and a flag with `x` or `X` is denied near the archive, that the words are not attributed to commands, that no spelling with `-x` or `-X` passes, a dry run included, that `git clean -fd` removes what is untracked and not ignored, that removing ignored files is for the user to do in their own terminal, and that message text goes in a file (`-F`, `--body-file`). The denial away from the archive SHALL have a text of its own: it SHALL name the words of (c), SHALL say that the guard does not look at where the command would go and does not check whether a repository there holds an archive, that git, clean and the flag stand in one command of the line and are not attributed inside it, that a word of (c) counts wherever it stands, that the clean can be run with the repository as its working directory and without those words, where the guard checks that directory, that otherwise the user runs it in their own terminal, and that `git clean -fd` is not denied.

Limits of this rule — the complete list; the hook's docstring and the CHANGELOG repeat it: (a) a `git clean` that reaches a repository the working directory is not near without a word of (c): `env --chdir`, `sudo -D`, `uv --directory`, `pwsh -WorkingDirectory`, a `GIT_DIR` or `GIT_WORK_TREE` exported in an earlier call or set in PowerShell syntax, a `core.worktree` setting, limit (7) of the read guard (an alias of `cd`, `AUTO_CD`, a `cd` inside a function or a sourced file), and a flag that reaches the clean from another command of the line (`echo -fdx | xargs git clean`); (b) `git`, `clean` or a flag that is not written out — a git alias, a shell alias or function, a script, a Makefile target, and limit (1) of the read guard (variables, globs, brace expansion, `$'…'` escapes, eval, command substitution); (c) any other command that deletes files (`rm -rf`, deleting the clone). `git stash --all` (`-a`) is not denied: measured with git 2.55, it reads every ignored file before it removes any, an archive entry is mode 0000, so the stash fails and nothing leaves the work tree. Where the mode does not hold — root, Windows, an entry somebody made readable — the archive moves into the stash: it is gone from the work tree, `git stash show` prints it, and `git stash drop` loses it; (d) a person running `git clean` in their own terminal, which no hook sees (accepted by maintainer decision 2026-12-17).

#### Scenario: git clean with -d and -x or -X

- **WHEN** the working directory is inside a repository that holds the archive and Claude runs a `git clean` whose flags hold `d` and `x` or `X`
- **THEN** the hook SHALL deny the call with the git clean denial text

##### Example: git clean with -d and -x or -X is denied near the archive

- **GIVEN** a working directory inside a repository that holds the archive
- **WHEN** Claude runs `git clean -fdx`, `git clean -fdX`, `git clean -dfX`, `git clean -xdf`, `git clean -ffdx`, `git clean -d -x`, `git clean -f -d -X`, `git clean -x -f -d`, `git clean --force -d -x`, `git clean -dx`, `git clean "-fdx"`, `git clean -f\dx` or `git clean -fdx -e '*.log'`
- **THEN** the hook denies each call, and the denial says that the only local copy would be lost, names `git clean -fx` as the form that keeps the archive, and says to ask the user for a full clean

#### Scenario: A dry run is denied

- **WHEN** the working directory is inside a repository that holds the archive and the command also holds `-n`, `--dry-run` or `-i`
- **THEN** the hook SHALL deny the call

##### Example: a dry run of git clean is denied

- **GIVEN** a working directory inside a repository that holds the archive
- **WHEN** Claude runs `git clean -ndx`, `git clean --dry-run -d -x`, `git clean -n --no-dry-run -fdx` or `git clean -idx`
- **THEN** the hook denies each call

#### Scenario: Options, prefixes and several commands

- **WHEN** the working directory is inside a repository that holds the archive and the `git clean` comes with options between `git` and `clean`, another spelling of the program, a prefix, or other commands on the same line
- **THEN** the hook SHALL deny the call

##### Example: git clean is found among options, prefixes and other commands

- **GIVEN** a working directory inside a repository that holds the archive
- **WHEN** Claude runs `git -C . clean -fdx`, `git --git-dir=.git --work-tree=. clean -fdx`, `git -c clean.requireForce=false clean -dx`, `/usr/bin/git clean -fdx`, `=git clean -fdx`, `GIT_TRACE=1 git clean -fdx`, `env A=1 git clean -fdx`, `command git clean -fdx`, `sudo git clean -fdx`, `git status && git clean -fdx`, `git reset --hard; git clean -fdx; git status`, `git status&&git clean -fdx`, `git clean -fdx | tail -3`, `(git clean -fdx)`, `echo "$(git clean -fdx)"`, `sh -c "git clean -fdx"`, `cd sub && git clean -fdx`, `git clean -fd && git clean -fx`, or a command that puts `git clean -fdx` on a second line or splits it with a line continuation
- **THEN** the hook denies each call

#### Scenario: git clean with -x or -X and a path

- **WHEN** the working directory is inside a repository that holds the archive and a `git clean` with `x` or `X` and without `d` is followed by a path, a pipe, a redirection or another command
- **THEN** the hook SHALL deny the call

##### Example: git clean with -x or -X and a path is denied

- **GIVEN** a working directory inside a repository that holds the archive
- **WHEN** Claude runs `git clean -fx .`, `git clean -fX .claude`, `git clean -fx -- .claude/.idd`, `git clean -fx :/`, `git clean . -fx`, `git clean -fx && git status` or `git clean -fx 2>&1 | tail -3`
- **THEN** the hook denies each call

#### Scenario: Words around a git clean with -x or -X

- **WHEN** the working directory is inside a repository that holds the archive and a `git clean` with `x` or `X`, without `d` and without a path after `clean`, is written in any way: alone as the whole command, or with a word before `git`, between `git` and `clean`, or after the flags
- **THEN** the hook SHALL deny the call

##### Example: git clean with -x or -X is denied whatever else it holds

- **GIVEN** a working directory inside a repository that holds the archive
- **WHEN** Claude runs `echo . | xargs git clean -fx`, `printf %s .claude | xargs -0 git clean -fX`, `find . -maxdepth 1 -name .claude -exec git clean -fx`, `env -S "git clean -fx"`, `cd sub && git clean -fx`, `git status && git clean -fX`, `GIT_TRACE=1 git clean -fx`, `sudo git clean -fx`, `git -C . clean -fx`, `/usr/bin/git clean -fx`, `git clean -fx --exclude=keep`, `git clean -fxe`, or the bare `git clean -fx`, `git clean -fX`, `git clean -f -x`, `git clean -fx -q`, `git clean --force -x --quiet`, `git clean -nx` or `git clean -x`
- **THEN** the hook denies each call

#### Scenario: git-clean as a program name

- **WHEN** the command names the program `git-clean`, with or without a path or `.exe`, and holds a cluster with `x` or `X`
- **THEN** the hook SHALL deny the call near the archive, SHALL allow it without such a cluster, and away from the archive SHALL allow it unless the line also holds a word of (c)

##### Example: git-clean as a program name

| working directory | command | result |
| --- | --- | --- |
| a repository that holds the archive | `git-clean -fdx` | denied |
| a repository that holds the archive | `/usr/libexec/git-core/git-clean -fdX` | denied |
| a repository that holds the archive | `git-clean.exe -fdx` | denied |
| a repository that holds the archive | `git-clean -fx` | denied |
| a repository that holds the archive | `echo . \| xargs git-clean -fx` | denied |
| a repository that holds the archive | `git-clean -fd` | allowed |
| a repository without an archive, not directly above one | `git-clean -fdx` | allowed |

#### Scenario: Where the rule applies

- **WHEN** the working directory is near the archive
- **THEN** the hook SHALL apply the rule, for the Bash, PowerShell and Monitor tools
- **WHEN** the working directory is not near the archive and the command holds no word of (c)
- **THEN** the hook SHALL allow every `git clean`

##### Example: where the git clean rule applies

| working directory | tool | command | result |
| --- | --- | --- | --- |
| a subdirectory of a repository that holds the archive | Bash | `git clean -fdx` | denied |
| the folder directly above that repository | Bash | `git -C repo clean -fdx` | denied |
| the repository that holds the archive | PowerShell | `git clean -fdx` | denied |
| the repository that holds the archive | Monitor | `git clean -fdx` | denied |
| a repository without an archive, not directly above one | Bash | `git clean -fdx` | allowed |
| a repository without an archive, not directly above one | Bash | `git clean -fx .` | allowed |
| a repository without an archive, not directly above one | PowerShell | `git clean -fdx` | allowed |

#### Scenario: Forms that keep the archive are allowed

- **WHEN** the working directory is inside a repository that holds the archive and the command lacks condition (a) or (b)
- **THEN** the hook SHALL allow the call

##### Example: git clean forms that keep the archive are allowed

- **GIVEN** a working directory inside a repository that holds the archive
- **WHEN** Claude runs `git clean -fd`, `git clean -fd build`, `git clean -f`, `git clean -n`, `git status -x -d`, `make clean -d -x` or `git log -d -x --grep cleanup`
- **THEN** the hook allows each call

#### Scenario: What git itself deletes

- **WHEN** a repository holds an archive entry of mode 0000 under an ignored `.claude/.idd/archive/` and a person runs `git clean`
- **THEN** the entry is deleted exactly in the three cases this requirement names

##### Example: what git clean deletes

Each row holds in all three layouts: `.claude` partly tracked, wholly untracked, and ignored through `.gitignore`.

| run from | `git clean` arguments | archive entry |
| --- | --- | --- |
| the repository root | `-fdx` | deleted |
| the repository root | `-fdX` | deleted |
| the repository root | `-f -d -x` | deleted |
| the repository root | `-dfX` | deleted |
| the repository root | `-ffdx` | deleted |
| the repository root | `-fx .` | deleted |
| the repository root | `-fX .` | deleted |
| the repository root | `-fx .claude` | deleted |
| the repository root | `-fX -- .claude/.idd` | deleted |
| the repository root | `-fx :/` | deleted |
| the repository root | `-fx` | kept |
| the repository root | `-fX` | kept |
| the repository root | `-fd` | kept |
| the repository root | `-f` | kept |
| the repository root | `-ndx` | kept |
| the repository root | `-fd -e nothing` | kept |
| `.claude` | `-fx` | kept |
| `.claude` | `-fX` | kept |
| `.claude/.idd` | `-fx` | kept |
| `.claude/.idd` | `-fX` | kept |
| `.claude/.idd/archive` | `-fx` | kept |
| `.claude/.idd/archive` | `-fX` | kept |
| `.claude/.idd/archive/edits` | `-fx` | kept |
| `.claude/.idd/archive/edits` | `-fX` | kept |
| `.claude/.idd` | `-fx .` | deleted |

##### Example: a tracked file in the archive directory

A fourth layout: one file in the directory that holds the archive entries is tracked (added with `git add -f`). Run from the repository root.

| `git clean` arguments | archive entry |
| --- | --- |
| `-fx` | deleted |
| `-fX` | deleted |
| `-f -x` | deleted |
| `-nx` | kept |
| `-fd` | kept |
| `-f` | kept |

#### Scenario: A git clean sent to another directory

- **WHEN** the working directory is not near the archive, one command of the line holds a git clean and a cluster with `x` or `X`, and the line holds a word of (c)
- **THEN** the hook SHALL deny the call with the text for another directory, whether or not a repository there holds an archive
- **WHEN** the working directory is near the archive
- **THEN** the hook SHALL deny with the first text, with or without a word of (c)

##### Example: a git clean sent to another directory

The working directory is a repository without an archive, not directly above one. `../repo` holds an archive; `build` does not exist.

| tool | command | result |
| --- | --- | --- |
| Bash | `cd ../repo && git clean -fdx` | denied, the text for another directory |
| Bash | `cd build && git clean -fdx` | denied, the text for another directory |
| Bash | `cd "<path of the repository>" && git clean -fdX` | denied |
| Bash | `cd ../repo && git clean -fx` | denied |
| Bash | `git clean -fdx; cd ..` | denied |
| Bash | `pushd ../repo; git clean -fdx; popd` | denied |
| Bash | `git -C ../repo clean -fdx` | denied |
| Bash | `git -C <path of the repository> clean -fx .` | denied |
| Bash | `make -C ../repo all && git clean -fdx` | denied |
| Bash | `env -C ../repo git clean -fdx` | denied |
| Bash | `git --work-tree=../repo --git-dir=../repo/.git clean -fdx` | denied |
| Bash | `git --work-tree ../repo clean -fdx` | denied |
| Bash | `git --git-dir ../repo/.git clean -fdx` | denied |
| Bash | `GIT_WORK_TREE=../repo git clean -fdx` | denied |
| Bash | `GIT_DIR=../repo/.git git clean -fdx` | denied |
| Bash | `cd ../repo && git-clean -fdx` | denied |
| Bash | `(cd ../repo && git clean -fdx)` | denied |
| PowerShell | `Set-Location ..\repo; git clean -fdx` | denied |
| Bash | `pwsh -c "Set-Location ../repo; git clean -fdx"` | denied |
| Bash | `cd ../repo && git clean -fd` | allowed |
| Bash | `git -C ../repo clean -fd` | allowed |
| Bash | `cd ../repo && git status -x` | allowed |
| Bash | `git -c clean.requireForce=false clean -fdx` | allowed |
| Bash | `git clean -fdx` | allowed |
| Bash | `git clean -fx .` | allowed |
| Bash | `git clean -fdx tools/cd` | allowed |

From the repository that holds the archive, `cd sub && git clean -fdx` is denied with the first text.

#### Scenario: What git stash does to the archive

- **WHEN** a repository holds an archive written by the helper (each entry mode 0000, its sidecar readable) and a person runs `git stash` with `--all` or `-a`
- **THEN** git exits non-zero, makes no stash, and leaves the archive and the tracked changes in the work tree
- **WHEN** the entry is readable
- **THEN** the archive moves into the stash, from which git can print it

##### Example: what git stash does to the archive

Measured with git 2.55 on an archive the helper wrote, with one modified tracked file. The rows with a mode 0000 entry are not run as root.

| archive entry | `git stash` arguments | archive | stash made |
| --- | --- | --- | --- |
| mode 0000 | `--all` | kept; git exits non-zero | no |
| mode 0000 | `-a` | kept; git exits non-zero | no |
| mode 0000 | `push -a` | kept; git exits non-zero | no |
| mode 0000 | `push --all -m wip` | kept; git exits non-zero | no |
| readable | `--all` | moved into the stash | yes |
| readable | `-a` | moved into the stash | yes |
| readable | `push -a` | moved into the stash | yes |
| mode 0000 | `-u` | kept | yes |
| readable | `--include-untracked` | kept | yes |
| readable | `push` | kept | yes |

##### Example: git, clean and the flag stand in one command away from the archive

The working directory is a repository without an archive, not directly above one.

| command | result |
| --- | --- |
| `cd app && git pull && ./gradlew clean build -x test` | allowed |
| `cd app && git status && make clean && curl -X POST https://example.test/hook` | allowed |
| `git -C ../repo status; echo clean; tar -xzf a.tgz` | allowed |
| four lines: `cd app`, `git fetch`, `npm run clean`, `[ -x bin/run ] && bin/run` | allowed |
| `cd ../repo; sh -c "git clean -fdx"` | denied |
| `cd ../repo && echo . \| xargs git clean -fx` | denied |
| `cd ../repo && git clean`, a line continuation, `-fdx` | denied |
| `cd ../repo && git log -x --grep clean` | denied: the words of one command are not attributed |
| `cd ../repo && echo -fdx \| xargs git clean` | allowed: a limit, the flag stands in another command |

From the repository that holds the archive, `git status && make clean -x` is denied: there the words are read over the whole line.
