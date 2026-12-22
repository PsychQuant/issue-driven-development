## MODIFIED Requirements

### Requirement: The routing outcome of a close is decided by a closed table

When `idd-route` is installed, `idd-close` Step 4.5 SHALL write one outcome record for the issue, decided by the rows below and by nothing else. No row SHALL be added by similarity. When a row says that nothing is written, the step SHALL print one line that begins with `routing outcome not recorded:` and gives the reason, and the close SHALL go on.

| the issue's pull request | what was read | outcome |
| --- | --- | --- |
| there is one | its state is `MERGED` | `merged` |
| there is one | its state is `OPEN` or `CLOSED` | `abandoned` |
| there is one | its state could not be read (gh fails, or prints another word) | nothing is written |
| there is none | a commit on the default branch of `origin` names the issue | `merged` |
| there is none | no commit on the default branch of `origin` names the issue | `abandoned` |
| there is none | the same, and `scripts/no-repo-change.py` answers `none` (requirement "Work that is done and left no change is not abandoned") | nothing is written |
| there is none | the default branch of `origin` could not be read | nothing is written |

The issue's pull request is the number the caller gave; without one, it is the merged pull request that declares the issue, as Step 1.5's existing-work lookup reported it (evidence `E3`; the newest when there are several). A pull request that only mentions the issue is not the issue's pull request. A value that is not a number SHALL NOT be handed to gh. The state SHALL be read with `gh pr view <number> --repo <the issue's repository> --json state`.

A commit names the issue when its message has `#N` not preceded by a repository-reference character and not followed by a digit, or the issue's own repository written in front (`owner/repo#N`). The default branch's name SHALL be the one `origin` answers for itself, and the commit read SHALL be the one a fetch of that branch returned. An issue reference that is not a number writes nothing.

The bash block of the step SHALL be marked in the skill and executed as written by a suite, under bash and zsh.

#### Scenario: an issue closed on the direct-commit path

- **WHEN** the issue has no pull request and a commit on the default branch of `origin` ends its subject with `(#42)`
- **THEN** the record for issue 42 says `merged`

#### Scenario: an issue closed without a change

- **WHEN** the issue has no pull request and no commit on the default branch of `origin` names it
- **THEN** the record says `abandoned`

##### Example: where the outcome comes from

| caller's number | Step 1.5 found | gh says | commits on origin's default branch | outcome |
| --- | --- | --- | --- | --- |
| 7 | — | `MERGED` | — | `merged` |
| 7 | — | `CLOSED` | — | `abandoned` |
| 7 | — | `OPEN` | — | `abandoned` |
| 7 | — | fails, prints nothing, or prints `true` | — | none; one line with the reason |
| none | `E3` with pull request 9 | `MERGED` | — | `merged`; gh was asked about 9 |
| none | `E3` whose number is not a number | — | — | gh is not asked |
| none | nothing | not asked | one names `#42` | `merged` for issue 42 |
| none | nothing | not asked | one names `owner/repo#43` | `merged` for issue 43 |
| none | nothing | not asked | `#42` and `#420` only | `abandoned` for issue 4 |
| none | nothing | not asked | one names `other/repo#44` | `abandoned` for issue 44 |
| none | nothing | not asked | `#45` only in a commit that was never pushed | `abandoned` for issue 45 |
| none | nothing | not asked | not in a git repository | none; one line with the reason |

## ADDED Requirements

### Requirement: Work that is done and left no change is not abandoned

An issue that was done without any change in the repository SHALL say so in its Implementation Complete, in the line `**Repository change**: none`. `scripts/no-repo-change.py --repo R --issue N --cwd DIR` SHALL answer `none` (exit 0) only when all of these hold, and the list is closed: (1) the newest Implementation Complete, the comment `spec-change.py ic` names, has exactly one such line outside a code fence; (2) it has a checklist and every item is ticked `[x]`; (3) no open or merged pull request declares the issue, in `R` and in the repository of `origin` when that is another one on github.com, and the lists were read whole; (4) no commit of any ref of the clone or of `origin`'s default branch, fetched now, cites the issue, and the clone is not shallow. Otherwise it SHALL exit 1 and print one of `not-declared`, `refuted` or `unread` with the reason; what could not be read is never taken for "no change".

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
| no checklist; an item `[ ]`, `[~]` or `[-]` | `refuted` | 1 |
| an open or a merged pull request declares the issue | `refuted` | 1 |
| a pull request only mentions it | `none` | 0 |
| a commit on a local branch, or one on origin that was not fetched yet, cites it | `refuted` | 1 |
| the comments or the pull requests cannot be read; a shallow clone; no `origin` | `unread` | 1 |
| a missing or malformed argument | nothing on stdout | 2 |
