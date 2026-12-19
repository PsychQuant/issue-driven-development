## MODIFIED Requirements

### Requirement: A ledger that cannot be read does not block the verify round

`read` SHALL print the `legacy` list also when it prints status `error` because the current ledger cannot be read: the issues named in the comments without the marker do not depend on it. When the comments themselves cannot be read, or the write access of the author of a candidate comment cannot be read, `read` SHALL print `legacy` as `null`.

When `read` exits with a code other than 0 for a verified issue, whether it prints a `legacy` list or `null`, `idd-verify` SHALL file no follow-up issue for the findings that belong to that verified issue, SHALL NOT run `apply` for it, and SHALL post no comment for it. The findings stay in the verify report. It SHALL state in its output that the ledger was not updated, with the reason the script printed, how many findings were not filed, and that a person has to repair the ledger; the run SHALL go on. After the repair, Step 5b run again for the same report files them. There is no case in which an issue is filed without a row.

`apply` runs before the issues of a round are created and again after (requirement "A finding is recorded before its issue is filed"). When the run before exits with a code other than 0 and corrected decisions do not help, no issue has been created: `idd-verify` SHALL create none for that verified issue in the round. When the run after exits with a code other than 0, the issues of the round have already been filed and their rows are pending in the ledger that was posted: `idd-verify` SHALL NOT file any of them a second time and SHALL NOT return to the matching or the filing step. In neither case SHALL it post a comment without the marker, and in both it SHALL state in its output that the ledger of that issue was not updated, with the reason the script printed.

When `gh-egress.sh` refuses the output of `apply` because of a title, `idd-verify` SHALL correct that title and run `apply` again: in the decisions file for a row the round adds, in the `--titles` file for an imported row, and through `retitle` for a row the ledger already holds. When the ledger still cannot be posted before the issues of the round are created, it SHALL create none for that verified issue in the round; when it cannot be posted after they were created, it SHALL NOT file an issue a second time, and their pending rows stay in the ledger that was posted before. In both cases it SHALL state in its output that the ledger was not updated, and SHALL NOT post a comment without the marker. `apply` SHALL print status `error` and exit 3 when the comment it would write is longer than 60000 characters. A failure of the ledger SHALL NOT change the verdict of the verify report.

#### Scenario: The ledger's first line was damaged by hand

- **WHEN** `read` exits 3 because the JSON on the first line of the current ledger cannot be parsed
- **THEN** `idd-verify` files no follow-up issue and posts no comment for that verified issue, leaves the findings in the report, reports that the ledger was not updated and has to be repaired, and goes on

##### Example: a ledger past the size limit

- **GIVEN** a ledger with 300 rows whose titles are 120 characters long
- **WHEN** `apply` runs with one new finding
- **THEN** it prints status `error` with a reason that names the 60000-character limit, exits 3, and writes no output file

##### Example: Step 5b states the fallback

- **GIVEN** the text of Step 5b in `skills/idd-verify/SKILL.md` and section 4.2 of `references/ic-r011-checkpoint.md`
- **WHEN** they are searched for the fallback and for the literal `Already tracked:`
- **THEN** Step 5b says that after a non-zero exit of `read`, whatever `legacy` is, nothing is filed, nothing is posted, `apply` is not run, the findings stay in the report, the run goes on, and the step is run again for the same report after the repair, that a non-zero exit of `apply` before anything was created creates nothing and after the issues were created files nothing again and does not return to step 3, that both are reported in the output, says for a refused ledger which file or key corrects the title or the reason, of a new row and of an existing one, that `apply` is run again and that a ledger still refused before anything was created means nothing is created, no longer posts a comment without the marker, and names no case in which an issue is filed without a row, and section 4.2 lists `Already tracked: F<n> (#<issue>)` and `Judged not valid: F<n>`

##### Example: a damaged ledger still lists the issues of unmarked comments

- **GIVEN** a comment by `OWNER` without the marker whose lines are `### Follow-up Findings Filed` and `Filed: #778, #779`, and a newer marked comment by `OWNER` whose first line holds `{not json`
- **WHEN** `read` runs
- **THEN** it exits 3 with status `error` and `legacy` `[778, 779]`; `read` on a comments file that does not exist exits 3 with `legacy` `null`; and `read` without `--me`, when the login of the session cannot be read, on a readable ledger with row `F1` exits 0 with status `found`, row `F1` and `editable` `null`, while `apply` in the same situation exits 3 and writes no output file
