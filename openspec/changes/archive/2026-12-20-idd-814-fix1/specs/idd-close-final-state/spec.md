## ADDED Requirements

### Requirement: Step 1.6 counts what a merge commit of the issue changed

`CHANGED_FILES` of `idd-close` Step 1.6 SHALL hold the files a merge commit of the issue changed against its first parent, and both names of a renamed file, as `close-final-state.py` reads them.

#### Scenario: A file only the merge changed

- **WHEN** a checked item names a file that only a merge commit of the issue changed
- **THEN** Step 1.6 does not warn that the file is in no commit of the issue

##### Example: files only a merge commit changed

| File | Result |
| --- | --- |
| `tests/evil.sh`, added in the merge commit of 52 itself | in `CHANGED_FILES`, and a test file of the issue |
