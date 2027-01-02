## MODIFIED Requirements

### Requirement: The skills that start work do not run a tracker

A tracker SHALL NOT be diagnosed, implemented or verified. `/idd-all` (for an issue it is given, `--in-chain` included, and for every issue of rest mode), `/idd-diagnose` (for every issue it is given, also when called directly, before its Clarity gate), `/idd-implement` (for every issue it is given) and `/idd-verify` (for the issue the user names) SHALL ask `scripts/tracker-check.py check` before they create anything for the issue, and SHALL stop for that issue when the script does not exit 0. The skills SHALL NOT decide by themselves from a label or from the body. One case goes on: `/idd-all #N` on an epic in a run that may chain (`scripts/chain-queue.py epic`, capability `idd-all-chain`). The epic itself is still not diagnosed, implemented or verified; its open children are. A north-star roadmap SHALL stop every run.

`tracker-check.py check --repo <owner/repo> <N>...` SHALL print one line per issue and exit with one of these codes (closed list): 0 when none of the issues is a tracker; 3 when at least one is a tracker and every issue was read; 1 when an issue could not be read, a body that GitHub did not render included, unless a tracker label already decides; 2 for a usage error, in which case nothing is read from GitHub. Exit 1 takes precedence over exit 3.

The line of a tracker SHALL say that it is not diagnosed, implemented or verified. When the body of the tracker holds task-list entries that start with an issue number, outside code blocks and HTML comments (one that is not closed runs to the end of the body; `<!--` in a code span begins none), the line SHALL count how many of these children are closed and name the open ones; a child that could not be read SHALL be listed as unknown and SHALL NOT count as closed. When every child is closed and the tracker is open, the line SHALL say that the tracker can be closed with `/idd-close`. The line SHALL NOT name any other skill.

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

### Requirement: A tracker in the queue of a chain is not run and its open children are queued

When an issue in the queue of a chain (capability `idd-all-chain`) is an epic, that is a tracker as `scripts/tracker-check.py` decides it but not a north-star roadmap, the chain SHALL NOT run it and SHALL NOT count it as a failure. When the author or the last editor of the epic cannot write to the repository, its children SHALL NOT be queued, and the epic is listed with that reason (capability `idd-all-chain`, requirement "Only text of people who can write decides what a chain solves"). Otherwise it SHALL put the open children of the epic in front of the queue, in the order the body of the epic lists them, each one level below it. The same holds for the root, when the root is an epic. A child that already has a place in the chain SHALL NOT be queued a second time. A north-star roadmap in the queue SHALL be left out with that reason and its children SHALL NOT be queued. An issue that cannot be read SHALL be left out with that reason.

`tracker-check.py children --repo <owner/repo> <N>` SHALL print the open children of the tracker, one number per line, in the order of the body, by the same rule about code blocks and HTML comments. A closed child SHALL be left out; a child whose state cannot be read SHALL be left out and named on stderr. It SHALL exit 0, 1 when the tracker itself cannot be read, and 2 for a usage error, more than one issue number included.

An epic SHALL be left out of the `Refs` line of the pull request, and the report SHALL name it as an epic.

#### Scenario: the root of the chain is the Epic of an ordered bundle

- **WHEN** `/idd-all #4` runs, #4 is an epic, and its body lists #5 (open), #6 (closed) and #7 (open) in this order
- **THEN** no phase runs for #4 itself; #5 and then #7 are run with `--in-chain` on the branch of #4, and the `Refs` line is `#5 #7`
