## MODIFIED Requirements

### Requirement: The current ledger is the newest marked comment by an account with write access

`followup-ledger.py read` SHALL treat a comment as a ledger only when its first non-empty line begins, at the first column and with no indentation, with `<!-- idd:followup-ledger v1 ` and its author can write to the repository. Write access SHALL be decided in two steps, both of which must pass: the `author_association` of the comment is `OWNER`, `MEMBER` or `COLLABORATOR`, a first filter that costs no call; and the permission GitHub reports for the author (`ghread.can_write`) is write access. The association alone SHALL NOT be taken as write access: a member of an organisation is `MEMBER` on a repository the member can only read. The permission SHALL be asked at most once for each login in a run, and only for the author of a comment that passes the first filter and is a candidate: a comment whose first non-empty line begins with the marker, or with the heading of a comment without the marker. A login that could not be a login of GitHub SHALL NOT be put into a request and is not trusted. When the permission of such an author cannot be read, the comment SHALL NOT be treated as absent: `read` SHALL print status `error`, no rows, `legacy` as `null` and a reason that names the account, and exit 3, so that nothing is filed for that verified issue in the round. Among those comments the one created last SHALL be the current ledger. With no such comment `read` SHALL print status `none` and exit 0. `read` SHALL print `writer`: `true` when the session account can write to the repository, `false` when it cannot, and `null` when its login or its permission cannot be read. `read` SHALL NOT need the login of the session to return the rows and `legacy`: when the login cannot be found it SHALL print them as usual, with `editable` as `null` and the cause in `reason`, and exit with the code the ledger alone decides. `apply`, which chooses between `create` and `edit`, SHALL print status `error` and exit 3 when the login cannot be found. When the JSON on the first line of the current ledger cannot be parsed or does not hold the `rounds` and `rows` lists, `read` SHALL print status `error` with a reason and exit 3, and SHALL NOT fall back to an older ledger.

#### Scenario: Marked comments from several authors

- **WHEN** an issue holds marked comments from accounts with and without write access
- **THEN** `read` returns the newest one whose author has write access and ignores the others

In the examples of this specification the accounts `alice`, `bob` and `carol` can write to the repository, the account `reader` can only read it, and the permission of the account `ghost` cannot be read.

##### Example: which comment is the current ledger

| Comments on the issue (oldest first) | status | comment_id |
| --- | --- | --- |
| marker on line 1, association `NONE` | none | null |
| marker quoted on line 5 of a comment by `OWNER` | none | null |
| id 10 marked by `OWNER`; id 20 marked by `COLLABORATOR` | found | 20 |
| id 10 marked by `OWNER`; id 20 marked by `CONTRIBUTOR` | found | 10 |
| id 10 marked by `OWNER` with valid JSON; id 20 marked by `OWNER` with `{not json` | error | 20 |

##### Example: an indented example is neither a ledger nor an unmarked comment

- **GIVEN** a ledger comment by `OWNER` (id 20) with row `F1`, a newer comment by `OWNER` whose two lines are indented by four spaces and hold a marker with empty lists and the heading, and a third comment by `OWNER` whose lines are indented by four spaces and hold the heading and `Filed: #42`
- **WHEN** `read` runs
- **THEN** `comment_id` is 20, the rows are `F1`, and `legacy` is `[]`

##### Example: an association is not write access

| Comments on the issue (oldest first) | `--me` | status | comment_id | legacy | writer |
| --- | --- | --- | --- | --- | --- |
| id 10 marked by `alice` (`OWNER`); id 20 marked by `reader` (`MEMBER`); id 21 by `reader` (`MEMBER`) without the marker, `Filed: #901` | `alice` | found | 10 | `[]` | true |
| id 20 marked by `reader` (`MEMBER`) | `alice` | none | null | `[]` | true |
| id 10 marked by `alice` (`OWNER`); id 20 marked by `ghost` (`MEMBER`) | `alice` | error, exit 3, the reason names `ghost` | null | null | null |
| id 10 marked by `alice` (`OWNER`); id 20 by `ghost` (`MEMBER`) without the marker, `Filed: #901` | `alice` | error, exit 3 | 10 | null | true |
| id 10 marked by `alice` (`OWNER`); id 20 marked by `carol` (`COLLABORATOR`) | `reader` | found | 20 | `[]` | false |
| the same two comments | `ghost` | found | 20 | `[]` | null |

- **GIVEN** five comments: three by `alice` (`OWNER`), of which two are marked and one begins with the heading and has no marker; one marked by an account with association `NONE`; and one by `carol` (`COLLABORATOR`) that is an ordinary comment
- **WHEN** `read` runs with `--me bob`
- **THEN** the permission is asked exactly twice, once for `alice` and once for `bob`

### Requirement: Issues filed in comments without the marker are imported

On every `apply`, `followup-ledger.py` SHALL read the comments whose author can write to the repository, decided in the two steps that decide it for the current ledger, whose first non-empty line begins, at the first column and with no indentation, with `### Follow-up Findings Filed`, and in which no line begins, at the first column, with the marker. It SHALL read only the lines between that heading and the next heading line (up to three spaces, one to six `#`, then whitespace or the end of the line), and SHALL skip the lines inside a fenced code block: a block opened by three or more backticks or tildes, indented by up to three spaces, ends only at a line of the same character, at least as many of them, and nothing else. From a line that begins with `Filed: ` (after leading whitespace and a `- ` list marker) it SHALL take only the numbers of the list `#<number>, #<number>…` that follows directly, and SHALL NOT take a number that appears later on the line. From a line that begins with `Skipped: (b)` or `Skipped: (c)` it SHALL take the number after `filed as #`. Imported rows are added in ascending order of issue number, before the new rows of the round. For each number that is not the issue of a row it SHALL add one row with that issue, first and last round 0, and the title given for that number in the `--titles` file, or an empty title when the file is absent or does not hold the number. It SHALL list the added numbers in the result's `imported`. A row with first round 0 is shown in the table with `earlier` in the `First` and `Last` columns until a round matches it. `followup-ledger.py` SHALL NOT produce an edit of a comment without the marker.

An imported row gets its identifier during `apply`, so a finding that matches an issue listed in `legacy` cannot be named in `matched`. Its issue number is given in the list `legacy` of the decisions, once however many findings match it. `apply` SHALL then set the last round of the imported row to the current round, SHALL keep its first round 0 and its title, and SHALL NOT list it in `assigned`; it SHALL refuse a number in that list that is the issue of no row after the import. A number of `legacy` that `filed` gives to a row SHALL NOT be imported as a row of its own.

#### Scenario: The first round after upgrading

- **WHEN** an issue holds one comment without the marker that filed three issues, and no ledger
- **THEN** `apply` writes a ledger whose rows include those three issues, with action `create`

##### Example: an unmarked comment is imported once

- **GIVEN** a comment by `OWNER` whose lines are `### Follow-up Findings Filed`, `Filed: #778, #779` and `Skipped: (b) infeasible — filed as #790 with parking-lot label`, and a comment by an account with association `NONE` whose lines are `### Follow-up Findings Filed` and `Filed: #999`
- **WHEN** `apply` runs with a `--titles` file `{"778": "cache key"}` and then runs again for a second report on its own output
- **THEN** the first result's `imported` is `[778, 779, 790]`, row `F1` has the title `cache key`, rows `F2` and `F3` have an empty title, no row has issue 999, and the second result's `imported` is `[]`

##### Example: a finding that matches an imported issue

- **GIVEN** no ledger, and a comment by `OWNER` without the marker whose lines are `### Follow-up Findings Filed` and `Filed: #778, #779`
- **WHEN** `apply` runs with a `--titles` file `{"778": "cache key"}` and decisions `{"matched": [], "legacy": [778, 778], "new": [], "bypass": null}`
- **THEN** `imported` is `[778, 779]`, `assigned` is `[]`, the table holds the line `| F1 | — | cache key | #778 | earlier | R1 |  |`, and the audit lines are exactly `(none surfaced)` and `Already tracked: F1 (#778)`

##### Example: only the lines of the section are imported

- **GIVEN** three comments by `OWNER` that begin with `### Follow-up Findings Filed`: one with `Filed: #778`, then a heading `### Format example`, a fenced block holding `Filed: #999`, and `Filed: #998`; one with a fenced block holding `Filed: #997` followed by `Filed: #779`; and one whose second line begins with the marker, followed by `Filed: #996`
- **WHEN** `read` runs
- **THEN** `legacy` is `[778, 779]`

##### Example: a code block, an indented heading and a number in the text

- **GIVEN** a comment by `OWNER` that begins with `### Follow-up Findings Filed`, then a block opened by four backticks that holds a line of three backticks and `Filed: #995` and is closed by four backticks, then a block opened by three backticks that holds a line `~~~` and `Filed: #994`, then a line `  ### Indented heading` and `Filed: #993`; and a second comment with the lines `Filed: #801 — retry loop (see #42)`, `Filed: #802, #803 (via legacy 3-option ask)`, `Filed #804` and `Skipped: (b) infeasible — filed as #805 with parking-lot label, like #43`
- **WHEN** `read` runs on each
- **THEN** `legacy` is `[]` for the first and `[801, 802, 803, 805]` for the second

### Requirement: A ledger that cannot be read does not block the verify round

`read` SHALL print the `legacy` list also when it prints status `error` because the current ledger cannot be read: the issues named in the comments without the marker do not depend on it. When the comments themselves cannot be read, or the write access of the author of a candidate comment cannot be read, `read` SHALL print `legacy` as `null`; `idd-verify` SHALL then file no follow-up issue for the findings that belong to that verified issue, SHALL post no comment for it, and SHALL state in its output that the ledger was not updated.

When `read` exits with a code other than 0 and prints a `legacy` list for a verified issue, no issue has been filed yet. `idd-verify` SHALL compare the `Follow-up` findings assigned to that issue with the issues in `legacy`, SHALL NOT file a finding it matches to one of them or to a row of another verified issue's ledger, SHALL file through the IC_R011 checkpoint only the findings that matching against every readable ledger left over, and SHALL NOT run `apply` for that issue.

When `apply` exits with a code other than 0 for a verified issue, the issues of the round have already been filed. `idd-verify` SHALL NOT file any of them a second time and SHALL NOT return to the filing step.

In these two cases `idd-verify` SHALL post a comment that begins with `### Follow-up Findings Filed` without the marker, whose `Filed:` line opens with the issues the round filed, and SHALL state in its output that the ledger of that issue was not updated, with the reason the script printed. The text of Step 5b SHALL NOT say that a later round imports that comment into the ledger: while the newest marked comment cannot be read, or the ledger is over the size limit, every round ends the same way until a person repairs it.

When `gh-egress.sh` refuses the output of `apply` because of a title, `idd-verify` SHALL correct that title and run `apply` again: in the decisions file for a row the round adds, in the `--titles` file for an imported row, and through `retitle` for a row the ledger already holds. When the ledger still cannot be posted, it SHALL post the comment without the marker that lists the issues this round filed, and SHALL state in its output that the ledger was not updated. It SHALL NOT file an issue a second time for that reason. `apply` SHALL print status `error` and exit 3 when the comment it would write is longer than 60000 characters. A failure of the ledger SHALL NOT change the verdict of the verify report.

#### Scenario: The ledger's first line was damaged by hand

- **WHEN** `read` exits 3 because the JSON on the first line of the current ledger cannot be parsed
- **THEN** `idd-verify` files the round's follow-up findings that match no issue in `legacy`, posts the unmarked comment, and reports that the ledger was not updated

##### Example: a ledger past the size limit

- **GIVEN** a ledger with 300 rows whose titles are 120 characters long
- **WHEN** `apply` runs with one new finding
- **THEN** it prints status `error` with a reason that names the 60000-character limit, exits 3, and writes no output file

##### Example: Step 5b states the fallback

- **GIVEN** the text of Step 5b in `skills/idd-verify/SKILL.md` and section 4.2 of `references/ic-r011-checkpoint.md`
- **WHEN** they are searched for the fallback and for the literal `Already tracked:`
- **THEN** Step 5b says that a non-zero exit of `read` is followed by matching against `legacy` and no `apply`, that a non-zero exit of `apply` files nothing again and does not return to step 3, that these two fall back to the comment without the marker, that a `legacy` of `null` files nothing and posts nothing, that all three are reported in the output, says for a refused ledger which file or key corrects the title or the reason, of a new row and of an existing one, and that `apply` is run again, says that the fallback takes only what matching left over, does not say that a later round imports the fallback comment, and section 4.2 lists `Already tracked: F<n> (#<issue>)` and `Judged not valid: F<n>`

##### Example: a damaged ledger still lists the issues of unmarked comments

- **GIVEN** a comment by `OWNER` without the marker whose lines are `### Follow-up Findings Filed` and `Filed: #778, #779`, and a newer marked comment by `OWNER` whose first line holds `{not json`
- **WHEN** `read` runs
- **THEN** it exits 3 with status `error` and `legacy` `[778, 779]`; `read` on a comments file that does not exist exits 3 with `legacy` `null`; and `read` without `--me`, when the login of the session cannot be read, on a readable ledger with row `F1` exits 0 with status `found`, row `F1` and `editable` `null`, while `apply` in the same situation exits 3 and writes no output file

## ADDED Requirements

### Requirement: An account without write access neither files follow-up issues nor posts a ledger

A ledger posted by an account that cannot write to the repository is not read back by the next round, so every finding it recorded would be filed a second time. `apply` SHALL print status `error` with a reason that says the session account has no write access, exit 3 and write no output file when the session account cannot write to the repository or its permission cannot be read. In Step 5b `idd-verify` SHALL look at `writer` in the answer of `read` before it files anything: unless it is `true`, `idd-verify` SHALL file no follow-up issue for the findings that belong to that verified issue, SHALL post no ledger and no comment without the marker for it, and SHALL state in its output that the follow-up findings of that issue were not filed and stay in the verify report, with the account and the cause. This SHALL NOT change the verdict of the verify report.

The two steps that decide write access apply to the follow-up ledger only. The other places that read `author_association` (the Diagnosis the close stage routes on, the recognition of an Implementation Complete and of a plan, the deliverables of a meeting) are unchanged.

#### Scenario: A contributor without write access runs idd-verify on a public repository

- **WHEN** `read` answers `writer` `false` for the verified issue
- **THEN** `idd-verify` files no follow-up issue and posts no ledger for it, and its output says that the follow-up findings stay in the verify report

##### Example: a session account without write access

| `--me` | `apply` on a readable ledger with empty decisions | output file |
| --- | --- | --- |
| `alice` | status `ok`, exit 0 | written |
| `reader` | status `error`, the reason holds `write access`, exit 3 | not written |
| `ghost` | status `error`, the reason holds `write access`, exit 3 | not written |

##### Example: Step 5b stops for an account that cannot write

- **GIVEN** the text of Step 5b in `skills/idd-verify/SKILL.md`
- **WHEN** it is searched for the rule on `writer`
- **THEN** one line says that unless `writer` is `true` no follow-up issue is filed and no ledger is posted for that verified issue, that the findings stay in the report, and that the output says so; the line comes before the matching step
