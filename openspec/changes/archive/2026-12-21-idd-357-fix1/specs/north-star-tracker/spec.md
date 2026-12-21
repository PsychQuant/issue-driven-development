## ADDED Requirements

### Requirement: A tracker in the queue of a chain is not run and its open children are queued

When the issue `/idd-all-chain` takes from its queue is a tracker (`scripts/tracker-check.py check` exits 3), the chain SHALL NOT call `/idd-all` for it and SHALL NOT count it as a failure. It SHALL record the issue as a tracker and put the open children of the tracker in front of the queue, in the order the body of the tracker lists them, each under the root of the tracker and one level below it. A child that already has a place in the chain (a root of its own, or an issue already queued or run) SHALL NOT be queued a second time. An issue for which the script exits with another code SHALL go on as before.

`tracker-check.py children --repo <owner/repo> <N>` SHALL print the open children of the tracker, one number per line, in the order of the body. A closed child SHALL be left out; a child whose state cannot be read SHALL be left out and named on stderr. It SHALL exit 0, 1 when the tracker itself cannot be read, and 2 for a usage error, more than one issue number included.

A tracker root SHALL be left out of the `Refs` line of the cluster pull request, as a meeting is, and the reports of the chain SHALL label it as a tracker.

#### Scenario: the root of the chain is the Epic of an ordered bundle

- **WHEN** `/idd-all-chain #4` runs, #4 is a tracker, and its body lists #5 (open), #6 (closed) and #7 (open) in this order
- **THEN** `/idd-all` is not called for #4, and it is called for #5 and then for #7, both under root #4

##### Example: what the chain runs

| Queue at the start | Trackers | Issues run, in order (issue:root:depth) |
| ------------------ | -------- | --------------------------------------- |
| #4 (children #5 open, #6 closed, #7 open) | #4 | 5:4:1, 7:4:1 |
| #1, #4 | #4 | 1:1:0, 5:4:1, 7:4:1 |
| #5, #4 | #4 | 5:5:0, 7:4:1 |
| #12 (its only child is closed) | #12 | (none) |
| #2 (label `epic`, no task list) | #2 | (none) |
| #1 (a plain issue) | (none) | 1:1:0 |
| #99 (cannot be read) | (none) | 99:99:0 (left to `/idd-all`, which stops on it) |
