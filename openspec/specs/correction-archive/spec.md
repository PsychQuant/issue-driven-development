# correction-archive Specification

## Purpose

Defines where the prior version of a corrected comment or issue body is kept, how it is guaranteed never to enter git history or review diffs, how it is restored, and how Claude's own tools are prevented from reading it. The archive exists so that corrected errors remain recoverable by humans without being re-read by AI sessions.

## Requirements

### Requirement: Archive entries SHALL be written once under a fixed local path

The `idd-edit-helper.py archive <comment|issue> <id> --from-file <path>` subcommand SHALL write the full prior text of the target (the whole comment, or the whole issue body for a section correction) — for `--correct`, the copy `correct-prepare` fetched and `correct-apply` confirmed unchanged by fetching it again, written by `correct-apply` in-process — byte-for-byte to `<main-worktree>/.claude/.idd/archive/edits/<backup-id>.md`, where the main worktree is the answer of `scripts/lib/mainworktree.py` (requirement "The main working tree of a repository is found or the helper stops", capability `idd-worktree-isolation`), so that an archive written from a linked worktree survives `git worktree remove`, in a submodule too, together with a sidecar `<backup-id>.repo` holding the `owner/repo` the target belongs to. `--from-file` SHALL pass the same sensitive-path gate as `--body-file`. When the main worktree cannot be told, `archive` SHALL exit 7 with the reason and SHALL write nothing, and `--correct` SHALL change nothing (`REASON=archive`); it SHALL NOT keep the entry in the linked worktree, because the entry is the only copy of the replaced text and `git worktree remove` would delete it. Known limit: a submodule that is checked out inside a linked worktree of its superproject has a git directory of its own there, so that checkout is its main worktree and the entry is written in it. `git worktree remove` refuses to remove such a superproject worktree, and with `--force` it deletes the entries with it, without a word; the helper does not detect this. The backup id SHALL be `comment-<comment-id>-<UTC timestamp>` or `issue-<N>-body-<UTC timestamp>`, with the timestamp in `YYYYMMDDTHHMMSSZ` form. The file SHALL be created exclusively; when the name already exists the helper SHALL append `-2`, `-3`, and so on, and SHALL NOT overwrite or modify any existing archive file. The subcommand SHALL print only the backup id on stdout and SHALL NOT print archived content on stdout or stderr.

#### Scenario: Comment archived with a unique id

- **WHEN** the helper archives comment 5805214375 at 2026-10-09T10:00:00Z
- **THEN** it SHALL create `.claude/.idd/archive/edits/comment-5805214375-20261009T100000Z.md` and print `comment-5805214375-20261009T100000Z`

#### Scenario: Same-second collision

- **WHEN** an archive file with that id already exists and the helper archives the same comment within the same second
- **THEN** the helper SHALL create `comment-5805214375-20261009T100000Z-2.md` and the existing file SHALL be byte-identical to before

#### Scenario: A correction made in a linked worktree of a submodule

- **GIVEN** a repository with a submodule `sub`, whose git directory is `.git/modules/sub`, and a linked worktree of `sub`
- **WHEN** `archive` runs in the linked worktree, which is then removed with `git worktree remove`
- **THEN** the entry is in `sub/.claude/.idd/archive/edits/` and is still there

##### Example: where an entry is written

| `archive` runs in | Exit | The entry is in |
| --- | --- | --- |
| a submodule checkout `sub` | 0 | `sub` |
| a linked worktree of `sub` | 0 | `sub` |
| the main working tree of a repository with a separate git directory | 0 | that working tree |
| a linked worktree of that repository | 7 | nowhere |
| a linked worktree of a bare repository | 7 | nowhere |
| a submodule checkout inside a linked worktree of the superproject | 0 | that submodule checkout (the known limit) |


<!-- @trace
source: idd-874-fix1
updated: 2026-12-23
code:
  - plugins/issue-driven-dev/scripts/test-claims.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/lib/reviewrules.py
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-test-file-pattern/test.sh
  - plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh
  - plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh
  - plugins/issue-driven-dev/scripts/tests/correction-archive/test.sh
-->

---
### Requirement: Archive entries SHALL never be tracked by git

Before writing, the helper SHALL ensure `.claude/.idd/archive/` is listed in the repository's `.git/info/exclude` by calling `scripts/git-ignore-block.sh` (idempotent), and SHALL then verify with `git check-ignore` that the exact archive path to be written — including any collision suffix — is ignored. When the current directory is not inside a git work tree, or the path is not ignored after this step, the helper SHALL exit 7, SHALL NOT write the archive, and the calling skill SHALL NOT PATCH the target.

#### Scenario: Re-include rule detected

- **WHEN** the repository's `.gitignore` contains `!.claude/.idd/archive/` so the archive path is not ignored after the exclude block is written
- **THEN** the `archive` subcommand SHALL exit 7 with a message naming the path, and `correct-prepare` SHALL refuse the target as `archive` before the preview, leaving the target unchanged

#### Scenario: Not a git work tree

- **WHEN** `/idd-edit --correct` runs from a directory that is not inside a git work tree
- **THEN** `correct-prepare` SHALL refuse the target as `archive` before the preview (the run exits 4), and the target SHALL be unchanged


<!-- @trace
source: idd-edit-in-place-correction
updated: 2026-10-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/README.md
-->

---
### Requirement: Archive files SHALL be unreadable at rest

After writing an archive file the helper SHALL set its permission bits to `0000`. Only the `restore` subcommand SHALL temporarily grant owner read permission, and it SHALL reset the bits to `0000` before exiting, including when the restore fails.

#### Scenario: Recursive grep does not surface archived content

- **WHEN** a command such as `grep -r "<a phrase from the archived text>" .` runs from the repository root after an archive was written
- **THEN** the archived file's content SHALL NOT appear in the output


<!-- @trace
source: idd-edit-in-place-correction
updated: 2026-10-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/README.md
-->

---
### Requirement: Restore SHALL return a target to its archived version without displaying the content

`idd-edit-helper.py restore <backup-id> --repo <owner/repo>` SHALL validate the backup id against the pattern `^(comment-[0-9]+|issue-[0-9]+-body)-[0-9]{8}T[0-9]{6}Z(-[0-9]+)?$`, refuse any other value with exit 2, derive the target from the id, and PATCH the target with the archived text passed on stdin. On success it SHALL print only the target URL and the number of bytes restored. The restore SHALL replace the whole target, and the skill SHALL ask for confirmation stating that changes made after the correction will be lost. `restore --target comment:<id>|issue:<N> --repo <owner/repo>` SHALL only look up: it SHALL list the archive entries this clone holds for that target whose sidecar names that repository, oldest first, in the order they were written (time, then the `-N` a same-second write got), print each id as a `BACKUP_ID=` line, say on stderr whether the target still carries that correction's marker, and write nothing; it SHALL refuse with exit 2, as `restore <backup-id>` does, when the archive path has a symlinked component or the repository tracks archive entries, and SHALL skip an entry whose file or sidecar is not a regular file; the archive is the source, because a `--replace` or a restore removes a marker from GitHub while the archived text stays restorable (exit 0; exit 2 when none remains, 1 when the target cannot be read, 7 outside the git work tree). The skill SHALL show those ids to the user and pass the one the user confirms to `restore <backup-id>`, even when only one remains, because which markers remain is GitHub text others can edit. The skill SHALL never copy a value from a marker into a command; it passes only the target, the repository and an id the helper printed after checking it.

In a Claude Code cloud session nobody attends, `restore <backup-id>` SHALL send nothing and exit 4, with or without a hold: no person agreed to the loss of what was written since. In one that is attended it SHALL ask the hold of the session and the privacy line before it sends (requirement "A comment or an edit of a cloud session leaves as the person saw it" of `cloud-session-runtime`, #958). When they hold the text back it SHALL send nothing and exit 4, print `SHOWN=<digest>` when a person can release it with `--shown <digest>` after they read that version on GitHub, and print no line of the archived text. A lookup that finds no entry there SHALL say that an archive made in another container is gone with it. Outside a cloud session nothing of this SHALL be asked.

#### Scenario: Path traversal refused

- **WHEN** the helper is called as `restore ../../etc/passwd --repo owner/repo`
- **THEN** it SHALL exit 2 without reading any file

#### Scenario: Successful restore output

- **WHEN** a valid backup id is restored
- **THEN** stdout SHALL contain the target URL and a byte count, and SHALL NOT contain any line of the archived text

#### Scenario: Restore by target looks up only

- **WHEN** a comment corrected once is given as `restore --target comment:5 --repo owner/repo`
- **THEN** the helper SHALL print that correction's id as a `BACKUP_ID=` line, exit 0 and leave the comment unchanged, and the comment SHALL be restored only by a later `restore <that id> --repo owner/repo`

#### Scenario: Restore in a cloud session that holds its posts

- **WHEN** a valid backup id is restored in a cloud session with a `security` hold
- **THEN** the helper SHALL exit 4, send nothing, and print no line of the archived text

#### Scenario: Restore in a cloud session nobody attends

- **WHEN** a valid backup id is restored in a cloud session nobody attends and without a hold
- **THEN** the helper SHALL exit 4 and send nothing, and the target SHALL keep the text it has


<!-- @trace
source: idd-edit-in-place-correction
updated: 2026-10-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/README.md
-->

---
### Requirement: A PreToolUse hook SHALL deny Claude tool access to the archive

The issue-driven-dev plugin SHALL register a PreToolUse hook for the tools `Read`, `Grep`, `Glob`, `Edit`, `Write`, `NotebookEdit`, `Bash`, `PowerShell` and `Monitor`. The hook SHALL return a deny decision when any of these `tool_input` fields, compared case-insensitively and, for path fields, after POSIX `normpath` normalization (including the join of `path` with Glob's `pattern` or Grep's `glob`), contains `.claude/.idd/archive` as a path segment (followed by `/` or the end): `file_path`, `path`, `notebook_path`, `pattern` (Glob only), `glob` (Grep only), or `command` (Bash, PowerShell and Monitor). The deny reason SHALL state that the directory holds the prior versions of corrected errors, that reading it would reintroduce those errors, and that `/idd-edit` restore is the supported recovery path. When the hook input cannot be parsed, the hook SHALL allow the call. Skill instructions SHALL NOT place the literal archive path in any Bash command they execute; the helper computes the path internally.

#### Scenario: Read denied

- **WHEN** Claude calls `Read` with `file_path` ending in `.claude/.idd/archive/edits/comment-5805214375-20261009T100000Z.md`
- **THEN** the hook SHALL return `permissionDecision: "deny"` with the reason described above

#### Scenario: Helper invocation allowed

- **WHEN** Claude runs `python3 "$CLAUDE_PLUGIN_ROOT/scripts/idd-edit-helper.py" archive comment 5805214375 --from-file "$BACKUP_FILE"`
- **THEN** the hook SHALL allow the call, because the command string does not contain the archive path

#### Scenario: Glob pattern into the archive denied

- **WHEN** Claude calls `Glob` with `pattern` set to `.claude/.idd/archive/**/*.md`
- **THEN** the hook SHALL return `permissionDecision: "deny"`

#### Scenario: Case and dot-segment variants denied

- **WHEN** Claude calls `Read` with `file_path` `.Claude/./.IDD/Archive/edits/x.md`
- **THEN** the hook SHALL return `permissionDecision: "deny"`

#### Scenario: Unrelated tool call allowed

- **WHEN** Claude calls `Read` on `plugins/issue-driven-dev/skills/idd-edit/SKILL.md`
- **THEN** the hook SHALL allow the call


<!-- @trace
source: idd-edit-in-place-correction
updated: 2026-10-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/README.md
-->

---
### Requirement: Restore SHALL refuse entries it did not write

`restore` SHALL refuse with exit 2 when the archive entry is a symbolic link or not a regular file, when any directory between the work tree and the entry (`.claude`, `.claude/.idd`, `.claude/.idd/archive`, `.claude/.idd/archive/edits`) is a symbolic link or holds a nested git repository, when it is tracked by git, when the repository tracks any path under the archive directory in any letter case, or when its sidecar `owner/repo` differs from `--repo`. `archive` SHALL refuse with exit 7, writing nothing, when any of those directories is a symbolic link or holds a nested git repository, or when the repository tracks any path under the archive directory in any letter case. `archive` SHALL create both the entry and its `.repo` sidecar exclusively, moving to the next suffix when either name exists, so an existing or symlinked sidecar is never written through.

#### Scenario: Orphan sidecar

- **WHEN** a `.repo` sidecar for the base id already exists without its `.md` entry
- **THEN** `archive` SHALL write the entry under the `-2` suffix and SHALL leave the existing sidecar unchanged

#### Scenario: Symlinked archive directory

- **WHEN** a cloned repository ships `.claude/.idd/archive/edits` as a symbolic link to a directory holding an entry and a sidecar that names the repository
- **THEN** `restore` SHALL exit 2 without reading the entry or calling `gh`

#### Scenario: Tracked symlink in a cloned repository

- **WHEN** a repository tracks `.claude/.idd/archive/edits/comment-1-20261009T100000Z.md` as a symlink and the user runs `restore comment-1-20261009T100000Z --repo o/r`
- **THEN** the helper SHALL exit 2, read nothing, and change no file mode

#### Scenario: Wrong repository

- **WHEN** the sidecar records `a/b` and the user runs `restore <id> --repo c/d`
- **THEN** the helper SHALL exit 2 without calling `gh`


<!-- @trace
source: idd-edit-in-place-correction
updated: 2026-10-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/README.md
-->

---
### Requirement: The read guard SHALL match path tokens and honour an unlock flag

For Bash, PowerShell and Monitor commands the hook SHALL read the command as flat text — quotes removed and escapes resolved, as the shell joins its words, in two readings (line continuations joined, and read as line breaks; PowerShell backslashes count as path separators and its backtick is the escape) — cut it into path-like pieces, and deny when any piece, after POSIX `normpath`, contains `.claude/.idd/archive` as a path segment (followed by `/` or the end of the piece). The hook SHALL also deny a call with a relative path that goes below `.claude/.idd/archive/` — each piece POSIX-normalized first — joined to the working directory, or written as `archive/…` or `.idd/archive/…` (after any leading `./` and `../`), each piece matched both as written and POSIX-normalized, the working directory read both as given and — once a relative piece mentions `archive` — with symlinks resolved, while the working directory is or is inside a `.claude/.idd` directory, or is a `.claude` directory, or a word of the command names one; it SHALL deny only when the working directory is near the archive (as defined below for permission changes) or a named `.claude` directory holds an archive. The bare word `archive` SHALL NOT count, and a working directory merely under a `.claude` directory (such as `.claude/worktrees/x`) SHALL NOT turn the rule on. The hook SHALL NOT stat the words of a command; it MAY stat a named `.claude` directory after the text has matched. No part of the command is exempt: a commit message, an issue body, a `--reason`, a comment or a heredoc body that only mentions the path is denied too, and the denial SHALL say to pass such text from a file (`-F`, `--body-file`). Verify #351 rounds 3–16 exempted message values, which required a model of shell word splitting; every rewrite of that model opened a new way past the guard, so the guard fails closed (user decision 2026-10-18). A command is a recursive permission change when it holds, anywhere and without attributing words to commands, a permission command (`chmod`, `chown`, `chgrp`, `chflags`, `setfacl`, or GNU-prefixed `gchmod`, `gchown`, `gchgrp`, compared without regard to letter case) and a recursive marker (a short-flag cluster containing a capital `R`, `--recursive` or an abbreviation `--rec…`, a tree walker `find`, `xargs`, `fd`, `gfind`, `gxargs`, `fdfind`, `bfs`; for PowerShell also `-Recurse` in any case or abbreviation down to `-r`, `-Depth`, and `ForEach-Object`, `foreach`, `%`). The hook SHALL deny every recursive permission change when the call's working directory is inside a repository that holds the archive (an archive at or above the working directory), is the folder directly above such a repository, or cannot be listed — checked for the working directory as given and with symlinks resolved, a stat error other than "not found" counting as an archive — whatever the command's target. From any other working directory the hook SHALL NOT check recursive permission changes; this is a documented limit (user decision 2026-10-18), since checking there required resolving targets and denied ordinary scripts in repositories without an archive. This denial SHALL have its own text, naming both words and the unlistable-directory case, and saying to change the intended files without `-R`, to run unrelated parts as separate calls, to write file contents with the Write tool, to pass message text from a file (`-F`, `--body-file`) and to search with the Grep tool. Near the archive, or when a word of the command names a `.claude/.idd` that holds one, the hook SHALL deny a command that holds a permission command together with any change-of-directory word (`cd`, `chdir`, `pushd`, `popd`, `Set-Location`, `sl`, `Push-Location`, `Pop-Location`), in either reading, and SHALL deny any permission command run from a working directory inside `.claude/.idd` near the archive — the working directory checked as given and with symlinks resolved — (user decision 2026-10-19), with its own denial text saying to spell the path from the working directory instead, to leave `.claude/.idd` in a separate call, and to pass message text from a file. Change-of-directory words SHALL match as whole words, and in PowerShell — the PowerShell tool, or `pwsh`/`powershell` named in the command — also as the cmdlet of a module-qualified name (`Microsoft.PowerShell.Management\Set-Location`, a dotted module prefix only, so `tools/cd` does not count). A permission command written with zsh's `=` expansion (`=chmod`), or as a zsh/files builtin (`zf_chmod`, `zf_chown`, `zf_chgrp`), SHALL count as that command. When `pwsh` or `powershell` appears in a Bash command in any spelling (quoted or escaped), the hook SHALL also read the command as PowerShell for the literal path check, the relative-path rule and both permission rules; PowerShell's recursive markers (`-r`, `-Depth`, `%`, `foreach`) SHALL apply to a Bash command only when it names the program exactly (`pwsh`, `powershell`, with `-preview`, `-lts` or `.exe`). Documented limits — the complete list; the docstring, design Risks and CHANGELOG repeat it: (1) paths or flags assembled from variables, globs, brace expansion, `$'…'` escapes, eval, command substitution or tilde prefixes such as `~+`; (2) another program that changes modes (a `python -c` one-liner, for example); (3) recursive permission changes run from a directory that is not near the archive (user decision 2026-10-18); (4) a program option that changes directory before the permission command — `env -C`/`--chdir`, `sudo -D`, `make -C`, `git -C`, `uv --directory`, `pwsh -WorkingDirectory`, … (user decision 2026-10-19); (5) a `.claude` named after an earlier `cd`, or split by a character outside `[\w./~+@%-]`, from a directory not near the archive; (6) a working directory under `.claude/` that is neither `.claude` nor inside `.claude/.idd` (a worktree), followed by a `cd`; (7) other ways to change directory: the zsh two-argument `cd`, an alias of `cd`, zsh `AUTO_CD` and bash `shopt -s autocd`, a `cd` inside a sourced file or a shell function, PowerShell's `SessionState.Path.SetLocation`; (8) a symlink named in the command; (9) a read without a permission change after a `cd` into the archive — it fails on mode 0000, except as root, which ignores the mode, and on Windows, where mode 0000 does not apply; (10) PowerShell's `.ForEach()` and comma arrays, and a pwsh run from Bash through a path the guard does not read as a program name (a quoted Windows path to `pwsh.exe`). The hook SHALL be registered with a 10-second timeout and SHALL deny a call whose check has not finished within 5 seconds. An error while checking a well-formed call SHALL deny that call, and its text SHALL NOT tell the agent to turn the guard off. The hook SHALL allow every call while the file `~/.cache/idd/archive-read-guard.disabled` exists.

#### Scenario: Commit message that mentions the path

- **WHEN** Claude runs `git commit -m "keep .claude/.idd/archive/ out of git"`
- **THEN** the hook SHALL deny the call, and the denial SHALL say to pass the message from a file (`git commit -F <file>`)

#### Scenario: A reason that mentions the path

- **WHEN** Claude runs the idd-edit helper with `--reason 'the backups live in .claude/.idd/archive/edits, not in git'`
- **THEN** the hook SHALL deny the call, as it denies `--reason "$(cat .claude/.idd/archive/edits/a.md)"`

#### Scenario: A comment line hides nothing

- **WHEN** Claude runs a multi-line command whose second line is `# Let's fix perms` and whose third line is `chmod -R u+r .claude`, from a repository that holds the archive
- **THEN** the hook SHALL deny the call

#### Scenario: Any recursive permission change inside the repository

- **WHEN** Claude runs `cd .claude && chmod -R u+rw .idd`, or `grep -R chmod .`, with a working directory inside a repository that holds the archive
- **THEN** the hook SHALL deny the call with the permission denial text, while `chmod u+x scripts/run.sh` and `ls -lrt` stay allowed

#### Scenario: Recursive permission changes near and away from the archive

- **WHEN** the working directory is the folder that directly holds a repository with the archive, and Claude runs `chmod -R u+r .`
- **THEN** the hook SHALL deny the call
- **WHEN** the working directory is a sibling repository without an archive, and Claude runs `chmod -R u+r ..`, `chmod -R u+x scripts`, or a heredoc that writes a script containing `chmod -R u+x "$DIR"`
- **THEN** the hook SHALL allow each call (the first is the documented limit)

#### Scenario: A relative path from inside .claude/.idd

- **WHEN** the working directory is `.claude/.idd` of a repository that holds the archive, and Claude runs `cat archive/edits/a.md`; or the working directory is the repository root and Claude runs `cd .claude/.idd && head archive/edits/a.md`, `cd "<repository path with a space>/.claude/.idd" && cat archive/edits/a.md` or `cd "$(git rev-parse --show-toplevel)/.claude/.idd" && cat archive/edits/a.md`
- **THEN** the hook SHALL deny the call, and so it SHALL for `archive//edits/a.md`, `.claude//.idd`, `attachments/../archive/…`, `cd archive/. && chmod u+r edits/a.md`, `cd -P archive && chmod u+r edits/a.md`, `cd scripts && chmod +x run.sh` in a repository that holds the archive, and `cd ../repo/.claude/.idd && cat archive/edits/a.md` from a sibling directory, while `cat archive/notes/a.md` from `.claude/worktrees/wt`, `cd .claude/.idd && ls attachments`, `ls .claude/.idd && spectra archive my-change` and `git log --oneline | grep archive` stay allowed, and so does `ls -la .claude/.idd/ && sed -n 1p archive/README.md` in a repository that has `.claude/.idd` but no archive

#### Scenario: A permission command near the archive after a change of directory

- **WHEN** the working directory is the repository root of a repository that holds the archive and Claude runs `cd .claude/.idd && cd -P archive && chmod u+r edits/a.md`, or the working directory is `.claude/.idd/attachments` (or a symlink into `.claude/.idd/archive`) and Claude runs `chmod u+r edits/a.md`, or the working directory is a sibling directory and Claude runs `cd ../repo/.claude/.idd && cd -P archive && chmod u+r edits/a.md`
- **THEN** the hook SHALL deny each call with the relocated-permission text, while `chmod +x tools/cd` and `cd scripts && ls -la` from the repository root stay allowed

#### Scenario: Read through sh -c

- **WHEN** Claude runs `sh -c "cat .claude/.idd/archive/edits/a.md"`
- **THEN** the hook SHALL deny the call

#### Scenario: Dot-dot variant

- **WHEN** Claude runs `cat .claude/x/../.idd/archive/edits/a.md`
- **THEN** the hook SHALL deny the call

<!-- @trace
source: idd-edit-in-place-correction
updated: 2026-10-20
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/README.md
-->

---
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

<!-- @trace
source: idd-805-fix1
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/hooks/archive-read-guard.py
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/correction-archive/test.sh
-->

---
### Requirement: Restore SHALL find entries an earlier version kept in a linked worktree

Before #875 the helper kept entries in the linked worktree itself when the common git directory was not named `.git`. `restore <backup-id>` and `restore --target` SHALL therefore look in the main worktree and in every linked worktree that `git worktree list` names and that has an archive directory of its own, from whichever of them they are called, and SHALL work when the main worktree cannot be told. They SHALL write no entry there and move none.

Every entry SHALL pass the checks of the requirement "Restore SHALL refuse entries it did not write", wherever it is, and one judgement SHALL serve both commands: `restore --target` offers an id only when `restore <backup-id>` finds an entry of it that passes. A linked worktree whose archive directory fails the checks (a symbolic link, a tracked archive path), and an entry in a linked worktree that fails them (not a regular file, a sidecar that names another repository), SHALL be left out and SHALL NOT keep the entries of the other places from being restored. When the entry in the main worktree fails them, or no entry passes, the restore SHALL exit 2 and name the folder; an entry of a linked worktree SHALL NOT stand in for a bad one of the main worktree. When one backup id is in more than one place with the same text it is one version; with different texts `restore <backup-id>` SHALL exit 2, name the places and send nothing. When nothing is found and the main worktree cannot be told, the message SHALL say that only the linked worktrees were searched.

#### Scenario: Entries an earlier version wrote in a linked worktree

- **GIVEN** an entry in the archive directory of a linked worktree of a submodule
- **WHEN** `restore --target` and then `restore <backup-id>` run in the submodule's own working tree
- **THEN** the id is printed once and the archived text is sent

##### Example: where restore looks

| The entry is in | `restore <backup-id>` | `restore --target` |
| --- | --- | --- |
| a linked worktree, asked from there or from the main worktree | restored | offered |
| a linked worktree of a bare repository, asked from there | restored | offered |
| the main worktree and a linked worktree, the same text | restored | offered once |
| the main worktree and a linked worktree, different texts | exit 2, nothing sent | offered once |
| a linked worktree whose archive directory is a symbolic link | exit 2, nothing read | exit 2 |
| the main worktree, and a linked worktree whose branch tracks a file of that name | the main one is restored | offered once |
| the main worktree, and a linked worktree whose entry names another repository or is a symbolic link | the main one is restored, the other one is named | offered once |
| the main worktree with a sidecar of another repository, and a good one in a linked worktree | exit 2, the folder is named | not offered |
| two linked worktrees, one of them bad | the good one is restored | offered once |

<!-- @trace
source: idd-874-fix1
updated: 2026-12-23
code:
  - plugins/issue-driven-dev/scripts/test-claims.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/lib/reviewrules.py
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/close-test-file-pattern/test.sh
  - plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh
  - plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh
  - plugins/issue-driven-dev/scripts/tests/correction-archive/test.sh
-->