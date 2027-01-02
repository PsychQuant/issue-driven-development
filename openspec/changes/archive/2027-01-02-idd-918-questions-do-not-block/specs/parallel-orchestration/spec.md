## MODIFIED Requirements

### Requirement: Issues started together that name the same files are suggested as one cluster PR

When several issues are started together, `/idd-all #A #B` and `idd-implement #A #B` SHALL run `scripts/issue-overlap.py` with all their numbers before work on any of them starts. The program SHALL read the newest Diagnosis by a trusted author of each issue, take the files named under `### Impact` and the class under `### Conflict Class`, and print the issues that name the same file as one group (a chain of shared files is one group) with every shared file, the issues that name it, and the command `idd-implement #A #B --pr`.

It SHALL only read. It reads only what is posted: an issue that was not diagnosed before is not compared, and neither skill SHALL diagnose one for this. It SHALL say which issue was not compared and why: no Diagnosis by a trusted author, comments that could not be read, no `### Impact`, no file named, or class `E_verified_close`. A class that is absent or not one of the five SHALL count as `D_diagnose_first` and be marked. A shortened path SHALL count as a tracked file of the clone only when exactly one fits; a name that several files fit, a pattern, and a bare name that no file has SHALL be printed as not used. A file that the Diagnosis itself lists as not changed, names under a label that is wholly about user flows, or strikes out SHALL NOT count and SHALL be printed as not used with that reason; such a label holds until the next label or heading, and a sentence that only contains such a word SHALL be read. A name that no tracked file fits (a file to be added, or one that is gone) SHALL be printed with the path it is compared as: the longer name when it is the end of exactly one longer such name in the batch, otherwise itself when it has a folder. `CHANGELOG`, `README`, `plugin.json` and `marketplace.json` in any folder SHALL NOT make a group. Text of an issue SHALL appear only between backticks on an indented line, without control characters.

`/idd-all` SHALL resolve the repository, the folder, the path and the interaction of the batch before it runs the program. A run on the PR path of an account that can push SHALL ask, as questions of the run (capability `run-questions`) and before the first issue starts, for each group whether its issues are run one at a time as they are, which is the default without an answer, or become one cluster PR, and SHALL say in the question that one member that `idd-implement` stops (a tracker, a parked, blocked or meeting issue) stops the whole cluster command; a group for which the user chose the cluster PR is left out of the batch and its command is listed when the batch ends. Any other run (direct-commit, no push access or an access that could not be read) SHALL report the groups, SHALL NOT ask, SHALL NOT change grouping or order, and SHALL go on. `idd-implement` SHALL print the result and go on with the list it was given, which it always makes one cluster PR. A program that did not answer SHALL be reported and SHALL NOT stop the run. Neither skill SHALL look for other open pull requests that change the same files, and a single issue, rest mode and `--in-chain` SHALL NOT ask.

#### Scenario: Two of three issues name the same file

- **GIVEN** three issues whose Diagnoses name files under `### Impact`
- **WHEN** `scripts/issue-overlap.py` is asked about them
- **THEN** the two that name the same file are one group with that file and the command, and the third is in no group

##### Example: the batch of three

| Issue | `### Impact` names | Result |
| --- | --- | --- |
| #1 | `p/skills/all/SKILL.md`, `p/scripts/route.py`, `p/CHANGELOG.md` | `overlap: #1 #2 -> idd-implement #1 #2 --pr` |
| #2 | `skills/all/SKILL.md:120-131`, `CHANGELOG.md` | the same group, `shared: p/skills/all/SKILL.md (#1 #2)` |
| #3 | `scripts/gate.sh`, `CHANGELOG.md` | no group |

#### Scenario: A Diagnosis that cannot be compared

- **WHEN** some of the issues have no Diagnosis that can be compared
- **THEN** each of them is named with its reason, the others are compared, and the exit code is 0

##### Example: what is said of each

| Issue | Printed |
| --- | --- |
| no `### Conflict Class` | compared, `class=D_diagnose_first (not given)` |
| a class that is none of the five | compared, `class=D_diagnose_first (not given: none of the five classes)` |
| `### Impact` without a file | `not compared: its Diagnosis names no file that can be compared` |
| no `### Impact` | `not compared: its Diagnosis has no ### Impact section` |
| class `E_verified_close` | `not compared: class E_verified_close: nothing left to implement` |
| a Diagnosis by an account that cannot write | `not compared: no Diagnosis by a trusted author (1 by others not read)` |
| comments that could not be read | `not compared: could not read the comments of #N: …` |

#### Scenario: What a Diagnosis says is not changed

- **WHEN** an `### Impact` section names a file as not changed, struck out, or under the user flows
- **THEN** the file makes no group and is printed as not used with that reason, while a sentence that only contains such a word is read

##### Example: a label, a remark and a sentence

| `### Impact` of #1, while #2 names `gate.sh` | Result |
| --- | --- |
| `- 不影響：` with `gate.sh` in its item, or `**不影響的檔案**` with a list below it | no group, `gate.sh` not used (listed as not changed) |
| `gate.sh` followed by `：不變` | no group, `gate.sh` not used (listed as not changed) |
| `gate.sh` struck out | no group, `gate.sh` not used (struck out) |
| `- 使用者流程：` with `gate.sh` in its item | no group, `gate.sh` not used (listed under the user flows) |
| `- Changes the merge flow in` and `gate.sh` | the group of #1 and #2 |

#### Scenario: Two issues add the same file

- **WHEN** two Diagnoses name one file that git does not track, one of them with a shorter path
- **THEN** they are one group, and each name is printed with the path it is compared as

##### Example: a new file in three spellings

| Issue | Names | Printed |
| --- | --- | --- |
| #1 | `p/scripts/new.py` | no tracked file fits, compared as written |
| #2 | `scripts/new.py` | no tracked file fits, read as `p/scripts/new.py` |
| #3 | `new.py`, `p/old/gone.sh` | no tracked file fits, read as `p/scripts/new.py`; no tracked file fits, compared as written |

The three are one group that shares `p/scripts/new.py`.

#### Scenario: A batch whose question nobody answers

- **GIVEN** `/idd-all #1 #2 #3` on the PR path and #1 and #2 name the same file
- **WHEN** the batch starts and nobody answers the question about the group
- **THEN** each issue is run with a pull request of its own, and the group and its command are listed again when the batch ends

No executable check: what the skill does with the answer is prose the model follows; the `issue-overlap` suite runs the block that asks.

#### Scenario: A direct-commit batch does not ask

- **GIVEN** the same batch on direct-commit
- **WHEN** the batch starts
- **THEN** the group is reported with the note that commits on one branch have no rebase cost, nothing is asked, and the three issues are run in this batch

No executable check: the same as above.

#### Scenario: The user moves a group to a cluster PR

- **GIVEN** the same batch on the PR path, by an account that can push
- **WHEN** the user chooses the cluster PR for the group of #1 and #2
- **THEN** only #3 is run in this batch, and `idd-implement #1 #2 --pr` is listed when it ends

No executable check: the same as above.
