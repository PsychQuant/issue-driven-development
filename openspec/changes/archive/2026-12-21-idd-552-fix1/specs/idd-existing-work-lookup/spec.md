## MODIFIED Requirements

### Requirement: A clone without a remote is not fetched

When `git remote` lists no remote in `--cwd` and `--skip-branches` is not given, `check-existing-work.sh` SHALL NOT run `git fetch` and SHALL NOT add an error for it, nor for a default branch it cannot determine; it SHALL add a `notes` entry that says the clone has no remote. It SHALL still read the clone's own `idd/N` and `idd/N-*` branches, and SHALL compare them with the local branch that has the name of the default branch; when GitHub does not name it, with the local `main`, else `master`.

#### Scenario: a new issue in a repository without a remote

- **GIVEN** a code repository without a remote, and an issue nobody has worked on
- **WHEN** an unattended run asks whether work exists
- **THEN** the verdict is `clear`, and the final report has no Action item about the lookup

##### Example: a clone without a remote

| in the clone | verdict |
| --- | --- |
| nothing about the issue | `clear`, no error, `notes` says there is no remote |
| a branch `idd/62-x` with a commit that is not on the local `main` | `resume` |
| the same branch, merged into the local `main` | `clear` |
| the same, and GitHub does not name the default branch | not `resume`: `unknown`, because the lookup on GitHub failed |
