## MODIFIED Requirements

### Requirement: The skills that start work do not run a tracker

A tracker SHALL NOT be diagnosed, implemented or verified. `/idd-all` (for an issue it is given, `--in-chain` included, and for every issue of rest mode), `/idd-diagnose` (for every issue it is given, also when called directly, before its Clarity gate), `/idd-implement` (for every issue it is given) and `/idd-verify` (for every issue the user names) SHALL ask `scripts/tracker-check.py check` before they create anything for the issue, and SHALL stop for that issue when the script does not exit 0. The skills SHALL NOT decide by themselves from a label or from the body. `/idd-all-chain` Phase 0.4 SHALL NOT ask whether a tracker root has a Diagnosis (the loop queues its children instead); a root that `tracker-check.py` cannot read SHALL be asked about as before.

`tracker-check.py check --repo <owner/repo> <N>...` SHALL print one line per issue and exit with one of these codes (closed list): 0 when none of the issues is a tracker; 3 when at least one is a tracker and every issue was read; 1 when an issue could not be read, a body that GitHub did not render included, unless a tracker label already decides; 2 for a usage error, in which case nothing is read from GitHub. Exit 1 takes precedence over exit 3.

The line of a tracker SHALL say that it is not diagnosed, implemented or verified. When the body of the tracker holds task-list entries that start with an issue number, outside code blocks, the line SHALL count how many of these children are closed and name the open ones; a child that could not be read SHALL be listed as unknown and SHALL NOT count as closed. When every child is closed and the tracker is open, the line SHALL say that the tracker can be closed with `/idd-close`. The line SHALL NOT name any other skill.

#### Scenario: /idd-all is given the Epic of a bundle

- **WHEN** `/idd-all #12` runs and #12 is a tracker with children #13 (closed) and #14 (open)
- **THEN** the run stops before a branch, a marker or a record is made, and the user is told that #12 is a tracker and that 1 of 2 children is closed, with #14 named as open

#### Scenario: every child is closed

- **WHEN** `tracker-check.py check` reads an open tracker whose two children are closed
- **THEN** it exits 3 and its line says that the tracker can be closed with `/idd-close`

#### Scenario: the issue cannot be read

- **WHEN** `tracker-check.py check` cannot read one of the issues it is given
- **THEN** it exits 1, the reason is on stderr, and the calling skill stops as it does for a tracker

##### Example: exit codes

| Issues given | Exit |
| ------------ | ---- |
| a plain issue | 0 |
| a tracker by label | 3 |
| a tracker by Phase line | 3 |
| a plain issue, a tracker, a plain issue | 3 |
| an issue that cannot be read | 1 |
| a tracker and an issue that cannot be read | 1 |
| a body with text that GitHub did not render, no tracker label | 1 |
| a body with text that GitHub did not render, label `epic` | 3 |
| no issue, issue `0`, `1x`, a repository that is not `owner/name` | 2 |
