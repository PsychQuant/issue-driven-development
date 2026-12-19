## ADDED Requirements

### Requirement: The spec preflight is asked before anything is made

`idd-all` SHALL run `scripts/spec-preflight-early.sh` after it printed the path and before it writes the unattended marker, takes the tree lock, or makes a branch. The helper SHALL ask `spec-change.py preflight`, the one `idd-implement` asks, and write nothing. Rest mode SHALL ask once, before the run starts; a batch of named issues SHALL ask once, with every issue; `idd-all-chain` SHALL ask once, before its cluster branch, and its sub-runs SHALL NOT ask.

The helper SHALL stop (exit 3) only on an answer that is certain to stop code work later: `init-openspec`, `linked-worktree`, or `install-spectra` in an unattended run. It SHALL go on (exit 0, with one line) in every other case, among them an answer or a permission that could not be read, and SHALL go on when one of the issues is a meeting, which writes no spec. An issue is a meeting when its latest trusted Diagnosis says so or, when it has none, when its own text gives the type meeting. A missing argument is exit 2 and SHALL NOT read as go on.

#### Scenario: a repository without a spec directory

- **WHEN** an unattended `/idd-all #5` starts in a repository you can write to that has no spec directory
- **THEN** the run stops in Phase 0 with the message of the preflight
- **AND** no Diagnosis was posted, and no branch, marker or lock was made

##### Example: what the spec preflight of Phase 0 does

| repository | issue | interaction | exit |
| --- | --- | --- | --- |
| has a spec directory | any | any | 0 |
| no write access | any | any | 0 |
| the permission cannot be read | any | any | 0 |
| no spec directory | code work, or none given | any | 3 |
| no spec directory | its Diagnosis says meeting | any | 0 |
| no spec directory | no Diagnosis, its text says meeting | any | 0 |
| no spec directory | its text says meeting, its Diagnosis says bug | any | 3 |
| no Spectra | code work | unattended | 3 |
| no Spectra | code work | attended | 0 |
| a linked worktree | code work | any | 3 |
