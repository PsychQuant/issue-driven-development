## ADDED Requirements

### Requirement: The untracked IDD configuration does not stop the branch setup

The clean-tree check of the branch setup of a PR-path run SHALL NOT count a `.claude/.idd/local.json` that git does not track, at the top of the repository or in a folder of it: the CI gate asks the user to write that file and takes no tracked one. Neither SHALL it count files that git does not track below `.claude/.idd/attachments/issue-<n>/`, where IDD keeps what a diagnosis downloaded: a meeting run without a branch commits them nowhere. It SHALL count such a file when git tracks it and it was changed, or when it was added to the index, and SHALL count every other file as before. The run SHALL NOT change, move or ignore the configuration file.

The line after the unwind of a meeting run that says that the next PR-mode run will stop SHALL be printed only for what this check counts.

#### Scenario: The user has just configured the local CI gate

- **GIVEN** a repository that has no ignore rule for `.claude/.idd/`, on the default branch, where the user wrote `ci.command` into `.claude/.idd/local.json` as the CI gate said
- **WHEN** `/idd-all #7` runs there in PR mode
- **THEN** the branch of #7 is made, and the file is as it was and still untracked

##### Example: what the clean check of the branch setup counts

| In the working tree | The branch setup |
| --- | --- |
| an untracked `.claude/.idd/local.json` | makes the branch |
| an untracked `pkg é/.claude/.idd/local.json` | makes the branch |
| an untracked `.claude/.idd/local.json` and an untracked `note.txt` | stops, no branch |
| a tracked `.claude/.idd/local.json` that was changed | stops, no branch |
| a new `.claude/.idd/local.json` in the index | stops, no branch |
| an untracked `.claude/.idd/local.json.example` | stops, no branch |
| an untracked `x.claude/.idd/local.json` | stops, no branch |
| untracked `_manifest.json` and `a é.pdf` in `.claude/.idd/attachments/issue-7/` | makes the branch |
| that `_manifest.json` and an untracked `note.txt` | stops, no branch |
| that `_manifest.json`, tracked, that was changed | stops, no branch |
| an untracked `.claude/.idd/attachments/other/note.txt` | stops, no branch |
