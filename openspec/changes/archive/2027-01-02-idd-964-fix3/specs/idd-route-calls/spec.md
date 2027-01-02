## MODIFIED Requirements

### Requirement: A backfill shows its counts before it writes

`/idd-route:backfill` SHALL run with `--dry-run` first, SHALL show the user the counts, and SHALL run without it only after the user has agreed to a question that names the repository and the stats file. Before it asks, it SHALL tell the user how the pinned version makes its records: the score of a record is the highest one unless the report used `P1` or `BLOCKING`, with five records of one agent the global records are not read any more for a small `Simple` issue, the records of codex do not count for a recommendation, the last comment of an issue that holds `Verify:`, `Verify Report` or `Verify (via PR` is taken for its report, and the author of that comment is not checked.

Its skill SHALL say that the pinned version does not end when the comments of one issue are longer than 64 KB, in a dry run either, that a run without output is not to be started again unchanged, how to find these issues, and that `--since` with a date after the day on which the last of them was closed goes around them. It SHALL say that an exit other than 0 and a run that was stopped are not a count of 0, and that such a run without `--dry-run` may have written a part of its records.

Of the `gh` commands that the session runs itself, its `allowed-tools` SHALL approve `gh issue list` in advance and no other one. `gh api`, which finds the issues with the long comments, can write to GitHub too, and the skill SHALL say that each call of it may need the consent of the user.

The Complexity, the round trips, the outcome and the changed lines of a backfilled record are fixed values. The skill of `/idd-route:stats` SHALL say so where it explains its tables, which average these records with the others, and the skill of `/idd-route:backfill` SHALL say that the tables do not show whether its records are right.

#### Scenario: the user has not seen the counts

- **WHEN** the block of `/idd-route:backfill` runs as the skill has it
- **THEN** nothing is written to the stats file

##### Example: when a record is written

| `DRY_RUN` in the block | The call |
| --- | --- |
| `yes`, as the skill has it | with `--dry-run` |
| `no`, after the user agreed | without it |
| anything else | none |

#### Scenario: the user is asked whether to write

- **WHEN** the counts of the dry run are there and `backfilled` is above 0
- **THEN** the user knows what the records are worth and where they go before the answer

##### Example: what the user reads before the answer

| Where | What |
| --- | --- |
| with the counts | the score of the records is the highest one, 1.0 |
| with the counts | with five records of one agent, a small `Simple` issue gets no recommendation from the global records |
| with the counts | the records of codex do not count |
| with the counts | a Closing Summary and the pointer of a round in a pull request are taken for reports too |
| with the counts | nobody checks who wrote the comment |
| in the question | the repository that was scanned, and the stats file |
