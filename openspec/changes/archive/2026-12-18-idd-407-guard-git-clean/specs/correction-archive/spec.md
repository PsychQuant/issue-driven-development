## ADDED Requirements

### Requirement: The read guard SHALL deny a git clean that would delete the archive

The archive is an ignored directory tree and the only local copy of the content from before a correction. `git clean` deletes it in two cases, and only these two (measured with git 2.55 in three layouts: `.claude` partly tracked, wholly untracked, and ignored through `.gitignore`); the list is closed and SHALL NOT be extended by analogy: (1) `-x` or `-X` together with `-d`; (2) `-x` or `-X` together with a path argument (`git clean -fx .`), with or without `-d`. Without `-d` and without a path argument, `git clean -fx` and `git clean -fX` keep the archive, because git does not enter an untracked or ignored directory; `git clean -fd` and `git clean -f` keep it because they do not remove ignored files.

For Bash, PowerShell and Monitor commands, read as the words of the flat text in both readings (as defined for the read guard; when `pwsh` or `powershell` appears in a Bash command, the words of the PowerShell reading are checked as a separate list), the hook SHALL deny a command when the working directory is near the archive — inside a repository that holds the archive, the folder directly above such a repository, or a directory that cannot be listed, as defined for recursive permission changes — and one list of words holds all of (a), (b), (c) and one of (d1), (d2). These conditions are a closed list and SHALL NOT be extended by analogy:

- (a) a word whose base name, after a leading `=` is removed and compared without regard to letter case, is `git` or `git.exe`;
- (b) the word `clean`, compared without regard to letter case;
- (c) a short-flag cluster — a word that starts with one `-` and not with `--` — that contains `x` or `X`;
- (d1) a short-flag cluster that contains a lowercase `d`;
- (d2) a word after the first `clean` that does not start with `-`.

The words SHALL NOT be attributed to commands, and no word SHALL exempt a command: a dry run (`-n`, `--dry-run`) and an interactive run (`-i`) are denied like any other, because `--no-dry-run` undoes `-n` and telling which flag belongs to which command needs a model of the shell. Consequently a pipe, a redirection target or a second command after `git clean -fx` counts as a word after `clean` and is denied. `-d`, `-x` and `-X` have no long forms, so a word that starts with `--` is never read as a cluster. The hook SHALL NOT resolve or stat the target of `git -C`, `--git-dir`, `--work-tree` or a `cd`; the working directory alone sets the scope.

The hook SHALL NOT deny, under this rule: a `git clean` with a cluster containing `x` or `X`, no cluster containing `d`, and no word after `clean` that does not start with `-` (`git clean -fx`, `git clean -fX`, `git clean -f -x -q`, `git status && git clean -fX`); a command with no cluster containing `x` or `X` (`git clean -fd`, `git clean -fd build`, `git clean -n`); a command without a `git` name or without the word `clean`; and any command from a working directory that is not near the archive.

The denial SHALL have its own text. It SHALL say that the command would delete the only local copy of the corrected content, which combinations are denied, that the words are not attributed to commands, that `git clean -fx` or `git clean -fX` as its own call with nothing after the flags keeps the archive, that `git clean -fd` goes in a separate call, that a full `git clean -fdx` is for the user to run in their own terminal, and that message text goes in a file (`-F`, `--body-file`).

Limits of this rule — the complete list; the hook's docstring and the CHANGELOG repeat it: (a) a `git clean` that acts on a repository the working directory is not near — after a `cd`, or through `git -C`, `--git-dir`, `--work-tree`, `GIT_DIR`, `GIT_WORK_TREE`; (b) `git`, `clean` or a flag that is not written out — a git alias, a shell alias or function, a script, a Makefile target, and limit (1) of the read guard (variables, globs, brace expansion, `$'…'` escapes, eval, command substitution); (c) any other command that deletes files (`rm -rf`, `git stash --all`, deleting the clone); (d) a person running `git clean` in their own terminal, which no hook sees (accepted by maintainer decision 2026-12-17).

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

- **WHEN** the working directory is inside a repository that holds the archive and a `git clean` with `x` or `X` and without `d` is followed by a word that does not start with `-`
- **THEN** the hook SHALL deny the call

##### Example: git clean with -x or -X and a path is denied

- **GIVEN** a working directory inside a repository that holds the archive
- **WHEN** Claude runs `git clean -fx .`, `git clean -fX .claude`, `git clean -fx -- .claude/.idd`, `git clean -fx :/`, `git clean . -fx`, `git clean -fx && git status` or `git clean -fx 2>&1 | tail -3`
- **THEN** the hook denies each call

#### Scenario: Where the rule applies

- **WHEN** the working directory is near the archive
- **THEN** the hook SHALL apply the rule, for the Bash, PowerShell and Monitor tools
- **WHEN** the working directory is not near the archive
- **THEN** the hook SHALL allow every `git clean`

##### Example: the git clean rule applies only near the archive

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

- **WHEN** the working directory is inside a repository that holds the archive and the command lacks one of the conditions (a), (b), (c), or both (d1) and (d2)
- **THEN** the hook SHALL allow the call

##### Example: git clean forms that keep the archive are allowed

- **GIVEN** a working directory inside a repository that holds the archive
- **WHEN** Claude runs `git clean -fx`, `git clean -fX`, `git clean -f -x`, `git clean -fx -q`, `git status && git clean -fX`, `git clean -fd`, `git clean -fd build`, `git clean -f`, `git clean -n`, `git status -x -d`, `make clean -d -x` or `git log -d -x --grep cleanup`
- **THEN** the hook allows each call

#### Scenario: What git itself deletes

- **WHEN** a repository holds an archive entry of mode 0000 under an ignored `.claude/.idd/archive/` and a person runs `git clean`
- **THEN** the entry is deleted exactly in the two cases this requirement names

##### Example: what git clean deletes

Each row holds in all three layouts: `.claude` partly tracked, wholly untracked, and ignored through `.gitignore`.

| `git clean` arguments | archive entry |
| --- | --- |
| `-fdx` | deleted |
| `-fdX` | deleted |
| `-f -d -x` | deleted |
| `-dfX` | deleted |
| `-ffdx` | deleted |
| `-fx .` | deleted |
| `-fX .` | deleted |
| `-fx .claude` | deleted |
| `-fX -- .claude/.idd` | deleted |
| `-fx :/` | deleted |
| `-fx` | kept |
| `-fX` | kept |
| `-fd` | kept |
| `-f` | kept |
| `-ndx` | kept |
| `-fd -e nothing` | kept |
