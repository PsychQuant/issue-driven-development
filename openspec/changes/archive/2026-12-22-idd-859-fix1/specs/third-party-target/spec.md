## MODIFIED Requirements

### Requirement: The sweeps of the other skills write nothing into a repository the user cannot write to

When `access` for the repository of the issue is not `write`, these steps SHALL, by default, file no issue there and write no block of IDD's own bookkeeping there. The list is closed:

| step | not written | local record |
| --- | --- | --- |
| `idd-diagnose` Step 3.4 (`clarify now`) | `## Clarification (added during diagnose)` in the issue body | `clarification.md` |
| `idd-diagnose` Step 3.6 | sister issues; `### Sister Concerns Filed` in the Diagnosis comment | `sister-concerns.md` |
| `idd-plan` Step 2.5 | follow-up issues; `### Tangential Observations` in the plan comment | `tangential-observations.md` |
| `idd-implement` Step 5.7 | sister issues; `### Sister Bugs Filed` in the Implementation Complete | `sister-bugs.md` |
| `idd-verify` Step 5b | follow-up issues; the follow-up ledger comment | `follow-up-findings.md` |

What the maintainer is meant to read SHALL be posted as before: the Diagnosis, the Implementation Complete, the verify report and the pull request. The candidates SHALL be in the output of the skill. Filing one upstream needs what the requirement on the sister sweep of `idd-issue` needs: the user, in the same run, after seeing them; never in unattended mode.

Each step SHALL ask `target-place.py sweep --repo R --number N --name <record> [--cwd DIR]` before it files or writes, with the block it would write on standard input, redirected from a file that was written without a shell (`/dev/null` when there is none). The text of the block SHALL NOT stand in the command, in a here-document or otherwise: it can quote an issue or a comment, and a line equal to the end mark would end the data. The last line of its output SHALL be `sweep: write`, `sweep: third-party` or `sweep: unattended` (third-party, and the session of `DIR` is unattended). In the last two it SHALL have stored a block that is not empty in the local record; the five names above are added to the closed list of record names. A caller that gets no such line SHALL take it for `sweep: third-party`.

#### Scenario: an unattended run on someone else's issue

- **WHEN** `/idd-all` diagnoses, implements and verifies an issue of a repository the user can only read, and each step finds one sister concern
- **THEN** no issue is filed there, no bookkeeping block is posted, and the concerns are in the local record and in the output

##### Example: the sweeps of the other skills

- **GIVEN** the block of each of the five steps, cut out of its SKILL.md with its values filled in, in bash, `/bin/bash` 3.2 and zsh

| repository | session | last line | local record |
| --- | --- | --- | --- |
| read only | attended | `sweep: third-party` | the block as written |
| read only | unattended | `sweep: unattended` | the block as written |
| admin | attended | `sweep: write` | none |
| permissions unreadable, empty block | attended | `sweep: third-party` | none |

- **THEN** each prints and stores what the row says, and nothing is sent

##### Example: the audit text is no part of a command

- **GIVEN** an audit text with a line `IDD_SWEEP`, a line `EOF`, and lines that are shell commands
- **WHEN** the block of `idd-diagnose` Step 3.6 runs with it, in a repository the user can only read
- **THEN** none of the commands runs, and the local record holds the text as it is
- **AND** each of the five blocks takes the text from a file, and none has a here-document
