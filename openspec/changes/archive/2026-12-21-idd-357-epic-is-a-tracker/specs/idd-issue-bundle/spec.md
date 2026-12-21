## ADDED Requirements

### Requirement: The Epic of a bundle is created as a tracker

The parent issue that `idd-issue --bundle-mode` creates SHALL be a tracker in every repository, with or without the `epic` label: its body SHALL be the output of `scripts/tracker-check.py epic-body --count <items> --mode <ordered|unordered>`, sent as a body file. That body SHALL start with the line `**Phase**: tracking`, SHALL say that the issue is not diagnosed, implemented or verified and is closed after every child is closed, SHALL say that a milestone is the tool for counting and a tracker the tool for reasoning and order, and SHALL end with the heading `## Children`. The `epic` label SHALL still be attached only when the repository has it. When the body cannot be produced, no issue SHALL be created. The skill SHALL point at `references/milestone-first-tracking.md` for the choice between a milestone and a tracker.

`epic-body` SHALL exit 2 and print nothing on stdout for fewer than two items or for a mode outside `ordered` and `unordered`.

#### Scenario: a repository without the epic label

- **WHEN** `idd-issue --bundle-mode ordered` creates the parent of three items in a repository that has no `epic` label
- **THEN** the parent is created without a label, its body starts with `**Phase**: tracking` and ends with `## Children`, and `tracker-check.py check` answers that it is a tracker

#### Scenario: the body holds real lines

- **WHEN** the parent of a bundle is created
- **THEN** its body holds no literal backslash followed by `n`, and the temporary body file is removed after the create

##### Example: epic-body

| Arguments | Exit | First line | Last line |
| --------- | ---- | ---------- | --------- |
| `--count 3 --mode ordered` | 0 | `**Phase**: tracking` | `## Children` |
| `--count 2 --mode unordered` | 0 | `**Phase**: tracking` | `## Children` |
| `--count 1 --mode ordered` | 2 | (nothing) | (nothing) |
| `--count 3 --mode sideways` | 2 | (nothing) | (nothing) |
