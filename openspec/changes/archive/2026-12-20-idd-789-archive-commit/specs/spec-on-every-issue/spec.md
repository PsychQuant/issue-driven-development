## ADDED Requirements

### Requirement: The archive commit holds only the archive

When `spec-change.py archive-settle` answers `ok` it SHALL first put back what `spectra archive` changed without being asked: `.gitignore`, when the copy at HEAD without its lines ending in `.vector-search.db*` is what the working tree holds (trailing newlines aside); and the newline at the end of a main spec of the change, when the file had one at HEAD. A `.gitignore` with any other difference SHALL be left alone. Its answer SHALL name under `restored` the `.gitignore` it put back, under `commit` the paths of this archive that git reports as changed (the directory of the open change, its directory under `changes/archive/`, the directories of its capabilities under `specs/`, and `specs/.gitkeep`), and under `outside` every other path git reports.

The contract SHALL commit only the paths under `commit`, SHALL print the paths under `outside`, and SHALL neither commit nor undo them.

#### Scenario: the archive changes .gitignore

- **GIVEN** a repository whose `.gitignore` holds `openspec/.vector-search.db*`, and another session's uncommitted files in the tree
- **WHEN** the close-out archives a change and commits
- **THEN** `.gitignore` is as it was, the commit holds the archived change and the main specs, and the other session's files are printed and still uncommitted

##### Example: what archive-settle does with files outside the change

| in the working tree after the archive | answer |
| --- | --- |
| `.gitignore` without the line of Spectra | put back, `restored` names it |
| `.gitignore` without that line and another one | left alone, `outside` names it |
| `.gitignore` with a new line of one's own | left alone, `outside` names it |
| a main spec without the newline it had at the end | the newline is put back |
| a main spec that had none at HEAD | left as it is |
| a changed script, an untracked file, a file of another change, another capability's spec | `outside` names the four; a commit of the `commit` paths leaves them out |
| a removed spec, the deleted files of the open change, a new `specs/.gitkeep` | `commit` names them |
