## MODIFIED Requirements

### Requirement: The spec preflight is asked before anything is made

`idd-all` SHALL run `scripts/spec-preflight-early.sh` after it printed the path and before it writes the unattended marker, takes the tree lock, or makes a branch. The helper SHALL ask `spec-change.py preflight`, the one `idd-implement` asks, and write nothing. Rest mode SHALL ask before the run starts, where every answer is one line and none stops the run, because the queue can hold issues that need no spec, and again for each issue it hands out, where a stop is the stop of that issue; a batch of named issues SHALL ask once, with every issue; `idd-all-chain` SHALL ask once, before its cluster branch, and its sub-runs SHALL NOT ask.

The helper SHALL stop (exit 3) only on an answer that is certain to stop code work later: `init-openspec` while `spec-change.py` has no `init` subcommand, `linked-worktree`, or `install-spectra` in an unattended run or when npm cannot install it. A message that begins with `update Spectra:` (the command is there and too old for the wrapper) SHALL stop the run only with `IDD_SKIP_SPECTRA_UPDATE=1`: otherwise the run updates the command before the implementation and asks again (requirement "Spectra is kept up to date at most once a day and never stops a run" of capability `spec-on-every-issue`). Whether that helps is not looked up in Phase 0, because only npm, GitHub and Homebrew know whether there is a newer version. So a run SHALL go on here as well when no update will help: the script leaves the copy alone, there is no newer version it takes, or the check of that day was made already. Such a run stops before the implementation, when its Diagnosis is posted and its branch is made. `init-openspec` with such a subcommand SHALL go on (the run makes the directory on the branch of the issue), and so SHALL `declined` (the configuration says the repository writes no spec). It SHALL go on (exit 0, with one line) in every other case, among them an answer or a permission that could not be read, and SHALL go on when one of the issues is a meeting, which writes no spec. An issue is a meeting when its latest trusted Diagnosis says so or, when it has none, when its own text gives the type meeting. A missing argument is exit 2 and SHALL NOT read as go on.

#### Scenario: a repository without a spec directory

- **WHEN** an unattended `/idd-all #5` starts in a repository you can write to that has no spec directory, with a `spec-change.py` that cannot make one
- **THEN** the run stops in Phase 0 with the message of the preflight
- **AND** no Diagnosis was posted, and no branch, marker or lock was made

##### Example: what the spec preflight of Phase 0 does

| repository | issue | interaction | exit |
| --- | --- | --- | --- |
| has a spec directory | any | any | 0 |
| no write access | any | any | 0 |
| the permission cannot be read | any | any | 0 |
| no spec directory, and `spec-change.py` cannot make it | code work, or none given | any | 3 |
| no spec directory, and `spec-change.py` has `init` | any | any | 0 |
| the configuration says no spec | any | any | 0 |
| no spec directory | its Diagnosis says meeting | any | 0 |
| no spec directory | no Diagnosis, its text says meeting | any | 0 |
| no spec directory | its text says meeting, its Diagnosis says bug | any | 3 |
| no Spectra | code work | unattended | 3 |
| no Spectra, npm can install it | code work | attended | 0 |
| Spectra missing, npm is no remedy | code work | attended | 3 |
| Spectra's command too old for the wrapper, whether an update can help or not | code work | any | 0 |
| the same, with `IDD_SKIP_SPECTRA_UPDATE=1` | code work | any | 3 |
| a linked worktree | code work | any | 3 |
| no spec directory | rest mode, before it knows its issues | unattended | 0 |
