## ADDED Requirements

### Requirement: The type and priority labels of a follow-up issue are checked against the repository first

The filing command of the canonical reference (`references/ic-r011-checkpoint.md` section 1.2), which every IC_R011 filing site follows, and the command with which `idd-close` Step 3.6 files a residue item SHALL ask `scripts/issue-labels.py resolve` for the type of the issue, `confidence:confirmed` and `priority:P3` in the repository the issue goes to, and SHALL pass to the create only the labels that command prints. The type becomes a label by the table of the capability `idd-issue-labels`.

A label that does not exist, or whose lookup failed, SHALL NOT stop the filing: the issue is created without it, and stderr names it and says which of the two it was. When `issue-labels.py` cannot be run, the issue is created without labels and stderr says that the labels could not be checked. The skill SHALL NOT ask about a missing label and SHALL NOT create the label; what stderr said about the labels goes into the report of the run.

#### Scenario: a repository without the two follow-up labels

- **WHEN** a follow-up issue of type bug is filed in a repository that has GitHub's default labels
- **THEN** the issue is created with the label `bug`, and stderr names `confidence:confirmed` and `priority:P3` as missing

##### Example: the labels of a follow-up issue

| Labels of the repository | Issue created with | stderr |
| --- | --- | --- |
| `bug`, `enhancement` | `bug` | names `confidence:confirmed` and `priority:P3` as missing |
| `bug`, `confidence:confirmed`, `priority:P3` | all three | nothing about labels |
| none of them | no label | names all three as missing |
| all three, and the lookup of `priority:P3` fails | `bug`, `confidence:confirmed` | the lookup of `priority:P3` failed |
| all three, and `issue-labels.py` is not there | no label | the labels could not be checked |

- **GIVEN** each of the two commands cut out of its file, for an issue of type bug, and a create that refuses a label the repository does not have
- **WHEN** the command runs
- **THEN** the issue is created as the row says
