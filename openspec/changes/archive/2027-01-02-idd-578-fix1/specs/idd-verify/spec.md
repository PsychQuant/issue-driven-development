## MODIFIED Requirements

### Requirement: Independent-agent cross-verification ensemble

The `/idd-verify` capability SHALL verify an implementation through an ensemble of independent agents: distinct-lens reviewers (requirements, logic, security, regression), an adversarial devil's-advocate that attempts to refute the other lenses' pass judgments, and a cross-model blind verifier. This is a full round; the round after a small fix can have fewer of them, as "A round after a small fix has fewer seats" says. The reported result SHALL be the merged, deduplicated union of all sources, with each finding's severity taken as the highest reported. Ensemble agents (both workflow-backend and manual fan-out) SHALL be dispatched on an explicitly configured Claude model — defaulting to `opus` and overridable via the `IDD_AGENT_MODEL` environment variable — rather than inheriting the session's main-loop model; an invalid override value SHALL fail loudly at dispatch time. The cross-model verifier's non-Claude engine is exempt (it runs on a different model family by design), but the agent that drives it is dispatched like any other ensemble agent. The master report SHALL disclose the dispatch model. The workflow backend SHALL be resolved through a two-tier chain: (1) the installed parallel-ai-agents canonical ensemble engine when its version meets the minimum contract version (2.19.0, the start of the `codexModel` and `codexEffort` arguments; an older engine ignores them silently), configured via that contract's custom-profile surface so the IDD lenses of the round, devil's-advocate focus, untrusted-content guard, and dispatch model are preserved; (2) manual fan-out when the engine is absent, older, incomplete or cannot be loaded, or when no workflow primitive is available. The plugin SHALL NOT keep a copy of the engine. The resolved backend and, for the canonical tier, its version SHALL be disclosed in a notice line and in the master report's engine line.

#### Scenario: ensemble composition and merge

- **WHEN** `/idd-verify` runs a full round on a change
- **THEN** findings are produced from each distinct lens, the devil's-advocate has attempted to refute the other lenses' pass judgments, and the cross-model verifier has run independently
- **AND** the reported findings are the merged + deduplicated union, severity taken highest

#### Scenario: dispatch model defaults to opus

- **GIVEN** `IDD_AGENT_MODEL` is unset
- **WHEN** the ensemble dispatches its agents
- **THEN** every reviewer, the devil's-advocate, and the cross-model runner agent carry an explicit `opus` model designation
- **AND** the master report's engine line discloses the dispatch model

#### Scenario: explicit override is honored and validated

- **GIVEN** `IDD_AGENT_MODEL=sonnet`
- **WHEN** the ensemble dispatches
- **THEN** agents run on sonnet
- **AND** an invalid value (e.g. `gpt-4`) aborts dispatch with a usage error naming the accepted values

#### Scenario: canonical engine preferred when contract version is met

- **GIVEN** the parallel-ai-agents plugin is installed at version 2.19.0 or newer
- **WHEN** `/idd-verify` resolves its workflow backend
- **THEN** the installed canonical engine runs the ensemble via the custom-profile contract (the IDD lenses of the round, DA focus, guarded untrusted context, `agentModel` threaded)
- **AND** the notice and engine lines disclose `pai-ensemble <version>`

#### Scenario: graceful degrade below the contract version

- **GIVEN** the installed parallel-ai-agents version predates 2.19.0, or the plugin is absent
- **WHEN** `/idd-verify` resolves its workflow backend
- **THEN** the manual fan-out runs instead, and never the older engine
- **AND** the notice names the reason and the one-step install command

### Requirement: A round after a small fix has fewer seats

Small-fix rounds SHALL be off unless the user turned them on with `"verify_fix_rounds": "small"` in `.claude/.idd/local.json` at the top of the main working tree of the reviewed checkout, in a file that is the user's own untracked one (the conditions for `ci.command`). While they are off every round is a full one (the four lenses, the devil's advocate and the cross-model seat); `scripts/verify-round.py shape` SHALL say that they are off, and the round and its report SHALL be those of a round for which `shape` did not run.

While they are on, `shape` SHALL decide before the first prompt of a round is written whether it is a full round or a small-fix round, and SHALL print which, with the reason or the Claude seats. It is a small-fix round only when every condition of this closed list holds. A condition that cannot be read does not hold. When one does not hold the round is a full one, the first such condition is the reason, and the round SHALL NOT stop for it:

1. There is no `--full-round`.
2. The profile is `code`, and a range of commits is reviewed whose base and head differ.
3. The earlier reports were read.
4. One of them says `Review shape: full;`. Of several, the one about the latest commit is that of the last full round.
5. No report posted after that one is about the head under review, about a commit that is no earlier commit of the change, or without a range that reads, and none was replaced by another one about its commit.
6. The base is that of the last full round, and there is no merge commit since the head of that round.
7. Since that head at most 150 lines changed, in all files, and at most a third of the lines of the whole change, which are counted without `openspec/changes`.
8. The last report has a row to fix (Blocking or In-scope fix).
9. In the report of that round and of every later one there is no CRITICAL or P0 row, and the Source of every row above LOW, whatever its Action, names reviewers and nothing else, and not `security`.
10. The last report says `Convergence: first round` or `Convergence: no loop seen`.
11. The titles and bodies of the issues, without `## Current Status`, and the decisions are the text the last full round read.
12. What changed since that head is a diff of at most 50,000 bytes that is not empty and shows the content of every changed file: no file git calls binary, encoded patch, pointer of git-lfs, commit of a submodule or NUL byte.

The size SHALL be counted from the last full round and never from a small-fix round, so that small fixes add up, and every line of the change was read by a full round or is in what the round gives `fix-check`. Condition 9 reads who reported a row, not what it is about: a security problem below CRITICAL that another seat reports does not by itself make the next round a full one.

A small-fix round SHALL have the Claude seats `fix-check`, `requirements` and the devil's advocate, and the cross-model seat as a full round has it: sent, left out for its quota and counted among the reviewers, or left out and not counted. `fix-check` SHALL look whether what each row of the earlier reports claims to have fixed is right, what the changes since the last full round broke, and where else the same defect is; it gets these changes as a file of their own, beside the whole diff. Every other seat SHALL read the whole change as in a full round, and the range the report says was reviewed SHALL be the whole change.

`fix-check` SHALL get the rules a lens gets. A requirement of this capability that names the four lenses, one of them, or a number of seats describes a full round; in a small-fix round it holds for the seats which that round has. `verify-round.py save` SHALL refuse the report of a seat the round does not have, and the checks of the skill that name missing reports SHALL stop when the seats of the round cannot be read.

`verify-round.py check` SHALL write into the report, below the `Round check:` line, the shape of the round and a digest of the requirements and the decisions. It SHALL write `full` only for a round of the profile `code` whose report counts as many reviewers as the round has and says that all of them completed, whose cross-model seat completed or is not counted, and whose reviewers all returned `FINDING` lines or `NO FINDINGS`, no Claude seat in a report that says, or whose start reads as if, the coordinator wrote it (the list of the workflow engine does not name a lens without a finding, so there only the list has to read); else it SHALL write `full, incomplete`, and no later round is counted from that one. It SHALL refuse the report of a small-fix round that counts another number of reviewers.

The answer of `shape` SHALL NOT outlast a new run of `history` or `context`, and the steps named for a diff that has to be taken again SHALL name `shape`. A saved report of a seat which the round then no longer has SHALL be kept under another name. A round for which `shape` did not run, and every round of the engines `team` and `codex`, has the seats it has without this requirement, and its report holds no such line.

#### Scenario: A small fix after a full round

- **GIVEN** small-fix rounds turned on, a full round about a change of 600 lines, with a Blocking row of the logic lens, and a fix of 50 lines after it
- **WHEN** the next round of `/idd-verify` starts, and the cross-model seat can be sent
- **THEN** it is a small-fix round with `fix-check`, `requirements`, the devil's advocate and the cross-model seat, and its report says since which commit

##### Example: when a round is a small-fix round

| The round after a full one of a change of 600 lines | Shape |
| --- | --- |
| 50 or 150 changed lines | small-fix |
| 151 changed lines | full |
| 100 changed lines, 300 in the whole change | small-fix |
| 101 changed lines, 301 in the whole change | full |
| 50 changed lines, and 2000 below `openspec/changes/archive` | full |
| 50 changed lines, and one there | small-fix, and that one is in what `fix-check` gets too |
| an empty commit; a picture, also one that an attribute calls text; another commit of a submodule; a pointer of git-lfs; one line of 60,000 characters | full |
| `--full-round`; another profile; a review of files or of uncommitted changes | full |
| GitHub does not answer; no earlier report, or only one without the line about its shape, with two of them, of a full round that was incomplete, or of a small-fix round | full |
| a later report about the head under review, about a commit that was amended since, or without a range that reads | full |
| a later report with a CRITICAL row that another one about the same commit replaced | full |
| a report about an amended commit, posted before that of the full round | small-fix |
| the base is another commit, or there is a merge since then | full |
| the last report has no row to fix | full |
| a CRITICAL or a P0 row, whatever its Action | full |
| a row of the security lens above LOW, or of it and another, whatever its Action | full |
| a row above LOW whose Source is empty, `-` or `agents:all`, or names somebody who is no reviewer | full |
| rows of the security lens that are LOW or INFO | small-fix |
| the last report says `going round` or `not checked`, or nothing about it | full |
| another title or body of an issue; a decision the full round did not read, or one that was edited since; a digest that does not read | full |
| only `## Current Status` of the body changed, or a decision the full round read | small-fix |

##### Example: what the report says of the round

| The round | The report |
| --- | --- |
| full, `6 / 6`, or `5 / 5` in a cloud session | `Review shape: full; requirements <64 hex digits>` below the `Round check:` line |
| full, and the coordinator wrote the report of the security lens, or that report has no `FINDING` line, or there is none | `Review shape: full, incomplete; requirements <64 hex digits>` |
| full, `1 / 1`; the cross-model seat failed and the report says `6 / 6`, or was left out for its quota; another profile | the same |
| small-fix, `4 / 4`, or `3 / 3` in a cloud session | `Review shape: small-fix since <commit> (<address of that report>); requirements <64 hex digits>`; the gate reads it as complete |
| small-fix of four reviewers, and the report says `6 / 6` or `3 / 3`; of three, and it says `4 / 4` | refused, with the number there has to be |
| small-fix, the cross-model seat left out for its quota, `3 / 4` | posted; that seat is the only gap |
| small-fix rounds are off, or `shape` did not run | no such line |
| any, checked twice | one such line |

##### Example: what the prompts of a small-fix round hold

| Seat | Its prompt |
| --- | --- |
| `fix-check` | its task and rules before the first marker, the path of the whole diff, and the path of what changed since the last full round, said to be data |
| `requirements` | as in a full round |
| the devil's advocate | the paths of the reports of the other Claude seats of the round, and that it reads the whole change; exit 2 while one of them is missing |
| the cross-model seat | the same text as in a full round |
| a lens the round does not have, or `fix-check` in a full round | refused, exit 64 |
| `fix-check` under another profile, or when the file with the changes is gone | none, exit 2 |

##### Example: what the gate makes of the report

| `R / T reviewers completed` of a small-fix round | The gate |
| --- | --- |
| `4 / 4` | clean, every reviewer completed |
| `3 / 4` | clean, and not every reviewer completed |

#### Scenario: Small fixes add up

- **GIVEN** a full round, a fix of 50 lines, and a small-fix round after it
- **WHEN** a second fix is reviewed
- **THEN** its size is counted from the full round, and `fix-check` gets both fixes

##### Example: from which round the size is counted

| After the full round | The next round |
| --- | --- |
| 50 lines, a small-fix round, 60 lines | small-fix, since the full round; the file holds both fixes |
| 50 lines, a small-fix round, 101 lines | full: 151 lines |
| 50 lines, a small-fix round with a Blocking row of the security lens, 60 lines | full |
| 50 lines, a full round, 101 lines | small-fix, since the second full round |

#### Scenario: No cross-model seat

- **GIVEN** a small fix after a full round, in a cloud session, where the cross-model seat is not sent
- **WHEN** the seats of the round are chosen
- **THEN** the Claude seats are those of any small-fix round, so the lens `requirements` still goes through every requirement

##### Example: which seats a small-fix round has

| The cross-model seat | Claude seats | T |
| --- | --- | --- |
| sent, or left out for its quota | `fix-check`, `requirements`, the devil's advocate | 4 |
| not sent (a cloud session, or the person agreed to go without it) | the same three | 3 |
| any, in a full round or in one for which `shape` did not run | the four lenses, the devil's advocate | as before |

#### Scenario: Nobody turned small-fix rounds on

- **GIVEN** a small fix after a full round, and no `verify_fix_rounds` in the configuration of the user
- **WHEN** the next round starts
- **THEN** it has the seats and the report it had before this requirement, and `shape` says how to turn small-fix rounds on

##### Example: what turns small-fix rounds on

| The configuration | Small-fix rounds |
| --- | --- |
| none; one without the field; the field with `"full"`, `true` or any other value; a file that is not one JSON object | off |
| `"verify_fix_rounds": "small"` in the user's own untracked file, also when a linked working tree is reviewed | on |
| the same in a file that git tracks or that others can write | off, and the reason names the file |
| the same only in the linked working tree, in a folder around the repository, or in a file of the old name | off |
