## MODIFIED Requirements

### Requirement: Work that is done and left no change is not abandoned

An issue that was done without any change in the repository SHALL say so in its Implementation Complete, in the line `**Repository change**: none`. `scripts/no-repo-change.py --repo R --issue N --cwd DIR` SHALL answer `none` (exit 0) only when all of these hold, and the list is closed: (1) the newest Implementation Complete, the comment `spec-change.py ic` names, has exactly one such line outside a code fence; (2) it has a checklist and every item, bulleted or numbered, is ticked `[x]`; (3) no open or merged pull request declares the issue, in `R` and in the repository of `origin` when that is another one on github.com, and the lists were read whole; (4) no commit of any ref of the clone or of `origin`'s default branch, fetched now, cites the issue, and the clone is not shallow. Otherwise it SHALL exit 1 and print one of `not-declared`, `refuted` or `unread` with the reason; what could not be read is never taken for "no change".

On `none`, Step 4.5 SHALL write no outcome and print one `routing outcome not recorded:` line, where it would have written `abandoned`. On every other answer the step SHALL do what it did without the helper: that no commit was found is not evidence that nothing was changed.

#### Scenario: the worktrees of one machine were cleaned up

- **WHEN** an issue has no pull request and no commit, and its Implementation Complete has the line and a checklist with every item ticked
- **THEN** no outcome is written, and one line says that the issue was done without a change in the repository

##### Example: work that is done and left no change

| Implementation Complete | commits on origin's default branch | outcome |
| --- | --- | --- |
| has the line, every item ticked | none names the issue | none; one line with the reason |
| has the line, every item ticked | one names the issue | `merged` |
| cannot be read, or has no such line | none names the issue | `abandoned` |

##### Example: when no change in the repository is believed

| case | answer | exit |
| --- | --- | --- |
| the line, every item ticked, no commit, no pull request | `none` | 0 |
| no such line; the line twice; another value; the line in a code fence; a comment of an account without a role; no Implementation Complete | `not-declared` | 1 |
| no checklist; an item `[ ]`, `[~]` or `[-]`, also a numbered one (`1. [ ]`, `2) [ ]`) or one in a quote | `refuted` | 1 |
| an open or a merged pull request declares the issue | `refuted` | 1 |
| a pull request only mentions it | `none` | 0 |
| a commit on a local branch, or one on origin that was not fetched yet, cites it | `refuted` | 1 |
| the comments or the pull requests cannot be read; a shallow clone; no `origin` | `unread` | 1 |
| a missing or malformed argument | nothing on stdout | 2 |
