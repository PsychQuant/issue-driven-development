## ADDED Requirements

### Requirement: The gate removes result files older than a day when it stores a new one

After the gate has written the result file of a run into `.claude/.idd/state`, it SHALL remove from that directory every other result file that was last written more than 24 hours ago. A file is removed only when all of these hold (a closed list; nothing else in the directory is removed by similarity): its name is `idd-ci-gate-<commit id>.json` with a full commit id of 40 or 64 lowercase hexadecimal digits; it is a regular file and not a symbolic link; it belongs to the current user; its modification time is more than 24 hours in the past. The file the run has just written is kept. A run that stores no result, and `status`, SHALL remove nothing. A failure to list the directory or to remove a file SHALL NOT change the gate's result or exit code.

#### Scenario: Yesterday's result is removed

- **GIVEN** a state directory that holds a result file written 25 hours ago for another commit
- **WHEN** the gate passes for a commit and stores its result
- **THEN** the old file is gone and the new result is there

##### Example: old result files are removed

| In `.claude/.idd/state`, last written 25 hours ago unless said | After a run that stores a result |
| -------------------------------------------------------------- | -------------------------------- |
| `idd-ci-gate-<40 hex>.json` of another commit | removed |
| `idd-ci-gate-<64 hex>.json` of another commit | removed |
| `idd-ci-gate-<40 hex>.json` of another commit, written 23 hours ago | kept |
| the result file of the commit being checked | replaced by the new result |
| `idd-ci-gate-notes.json`, `idd-ci-gate-<40 hex>.json.bak` | kept |
| `idd-all-run-7.json`, `idd-all-result-7.json` | kept |
| a directory named `idd-ci-gate-<40 hex>.json` | kept |
| a symbolic link named `idd-ci-gate-<40 hex>.json` to a file elsewhere | kept, and so is the file it names |
| any of the above, and the run is `status` or ends as `remote` | everything kept |
