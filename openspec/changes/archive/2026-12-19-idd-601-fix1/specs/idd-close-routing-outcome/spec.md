## ADDED Requirements

### Requirement: Step 4.5 writes abandoned only on what it read whole

When neither the caller nor Step 1.5 handed a pull request to the block of Step 4.5, the block SHALL look the issue's merged pull request up itself: it SHALL ask for the merged pull requests with an explicit limit of 1000, and a pull request counts when a line of its body outside a code fence begins with `Refs`, `Closes`, `Fixes` or `Resolves` (in any letter case) and has `#N` not preceded by a repository-reference character and not followed by a digit; with several, the highest number is taken. A shell variable of an earlier step SHALL NOT be the only source.

The outcome `abandoned` on the path without a pull request SHALL be written only when both of these hold, and in every other case nothing is written and one `routing outcome not recorded:` line gives the reason:

1. the lookup of the merged pull requests succeeded and was read whole (a list that fills the limit without a match was not read whole);
2. `git log` over the fetched tip of the default branch exited with status 0 and the clone is not shallow.

A commit that names the issue and is seen SHALL still give `merged`, whichever of the two does not hold.

#### Scenario: the block runs in a Bash call of its own

- **WHEN** no pull request number is given, `$EW_JSON` is empty, and a merged pull request's body has the line `Refs #99`
- **THEN** gh is asked for that pull request's state and the record for issue 99 says `merged`

#### Scenario: a shallow clone

- **WHEN** the clone holds only the newest commit of the default branch and that commit does not name the issue
- **THEN** nothing is written, and one line says that the history could not be searched whole

##### Example: the block finds the pull request and the history itself

| merged pull requests the lookup returns for the issue | commits on the default branch | clone | outcome |
| --- | --- | --- | --- |
| one whose body has the line `Refs #99`, one that only mentions `#99` | none names it | full | `merged`; gh was asked about the declaring one |
| only mentions, `Refs other/repo#99`, `Refs #990` | none names it | full | `abandoned`; no pull request is asked about |
| one whose only `Refs #99` is inside a code fence | none names it | full | `abandoned` |
| 34 that only mention it, then one with `closes #99` | — | full | the 35th is found |
| the lookup fails | none names it | full | none; one line with the reason |
| the lookup fails | one names `#42` | full | `merged` |
| none | the one that names `#42` is below the cut | shallow | none; one line with the reason |
| none | the newest commit names `#46` | shallow | `merged` |
| none | `git log` fails | full | none; one line with the reason |
