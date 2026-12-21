# spectra-archive-post-ic Specification

## Purpose

`.claude/scripts/spectra-archive-post-ic.sh`, the repository's own helper that posts an Implementation Complete for an archived Spectra change, so that `/idd-close` finds the issue's checklist.

## Requirements

### Requirement: A long task list is shortened, not refused

When the comment would be larger than 60000 bytes, the script SHALL keep every completed task on the list and shorten the longest ones: each line longer than the widest width that fits ends at that width with `…`, and a note says that the whole text is in the archived `tasks.md`. Lines that fit stay whole. When the list does not fit even with every line cut to 20 characters, the script SHALL post nothing and say so, as before. A list that fits is posted unchanged. The list SHALL reach the code that shortens it through a file, not through an argument or the environment, so that a list larger than a process may receive is shortened too.

#### Scenario: the tasks do not fit

- **GIVEN** an archived change whose `tasks.md` holds 40 completed tasks of 900 characters each
- **WHEN** the script composes the comment
- **THEN** the comment is at most 60000 bytes, lists all 40 tasks, and says that they were shortened
