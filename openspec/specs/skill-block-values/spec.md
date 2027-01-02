# skill-block-values Specification

## Purpose

A bash block of a SKILL.md runs in a new shell and cannot read a variable another block set. This capability covers the shape check a block runs on the values it carries (`scripts/block-values.py`) and the gates that carry their own values (#414).

## Requirements

### Requirement: A block checks the values it carries

What this requirement says of a block holds for the blocks of two closed lists: the one in the requirement "The gates that carry their own values stop when a value is missing", and the one in the requirement "A gate that was silent on an empty value stops, and prints what the next block reads". Every other block is outside it.

Each of them SHALL pass every value of a kind below to `scripts/block-values.py KIND=VALUE …` before it uses the value, and SHALL stop when the helper does not exit 0.

The kinds are a closed list of twelve, and no other kind SHALL be accepted: `issue` (one issue number: digits, no leading zero, no `#`), `issues` (one or more issue numbers separated by blanks), `repo` (`owner/name`), `dir` (an absolute path of a directory that exists), `file` (an absolute path of a regular file that exists and is not empty), `scrub` (the privacy level a write is attested at: exactly `enforce`, `warn` or `light`), `pr` (one pull request number, in the shape of `issue`), `sha` (a commit: 40 lower-case hexadecimal digits), `branch` (a name that `git check-ref-format --branch` accepts, and not `@`; the word `none` stands for no branch), `axis` (exactly `PR` or `direct-commit`), `mode` (exactly `attended` or `unattended`), `yesno` (exactly `yes` or `no`).

The helper SHALL exit 1 when any value is empty, still holds a placeholder (it contains `<` or `>`), or does not have the shape of its kind, and SHALL print one line per refused value on stderr. A path with a control character in it, such as a line break, SHALL be refused. It SHALL exit 2 on a usage error (no argument, an argument without `=`, a kind that is not in the list, `issues` given twice). Every other kind MAY be given more than once, and a refused value of such a kind SHALL be named by its place. For `issues` it SHALL print the numbers one per line, in the order given, a repeated number once; it SHALL print nothing when any value of the call is refused. A refused value SHALL be printed as printable ASCII and cut to a bounded length.

A value that may be missing SHALL be written as the word `none`, and the block SHALL turn that word into nothing itself: an empty value always stops. A value that only one block knows (a file type, a decision) SHALL be compared with its words in that block, and every other value SHALL stop it. Text that a model wrote SHALL reach such a block as a file.

#### Scenario: A placeholder that was not filled in

- **GIVEN** a block that sets `NUMBER='<N>'` and calls the helper with `issue="$NUMBER"`
- **WHEN** the block is run as written
- **THEN** the helper exits 1, names the value on stderr, and the block stops before its next command

##### Example: what the helper answers

| Call | Exit | Stdout |
| --- | --- | --- |
| `issue=42 repo=o/r` | 0 | empty |
| `issues='7 12 7 3'` | 0 | `7`, `12`, `3`, one per line |
| `scrub=warn` | 0 | empty |
| `pr=7`, `axis=PR`, `mode=unattended`, `yesno=no`, `branch=none` | 0 | empty |
| `dir=` a directory `dir=` another one | 0 | empty |
| `issue='<N>' repo=o/r` | 1 | empty |
| `issue= repo=o/r` | 1 | empty |
| `issues=` | 1 | empty |
| `issues='7 x 9'` | 1 | empty |
| `issue='#42'` | 1 | empty |
| `repo=a/b/c` | 1 | empty |
| `dir=relative/path` | 1 | empty |
| `dir=` a directory `dir=` | 1 | empty; stderr says `dir (2nd) is empty` |
| `file=` an empty file | 1 | empty |
| `dir=` a directory with a line break in its name | 1 | empty |
| `scrub=strict`, `axis=pr`, `sha=HEAD`, `branch=a..b` | 1 | empty |
| `number=42` | 2 | empty |
| `issues=1 issues=2` | 2 | empty |

<!-- @trace
source: idd-414-fix2
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/block-values.py
  - plugins/issue-driven-dev/references/self-contained-blocks.md
tests:
  - plugins/issue-driven-dev/scripts/tests/block-values/test.sh
-->

---
### Requirement: The gates that carry their own values stop when a value is missing

These blocks, a closed list of six, SHALL carry every value they use as a single-quoted placeholder inside the block and SHALL NOT read a variable that another block set: `idd-diagnose` Step 0.5 (the Clarity Surface gate); `idd-implement` Step 0.37 (the existing-work check); `idd-all-chain` Step 0.4.1 (the existing-work check); `idd-all-chain` Step 0.4.5 (the cap on the number of roots); `idd-comment` Step 2.5 (the collaborator list); `idd-comment` Step 4 (verify the mentions and post).

Run as written in a new shell, each of them SHALL end with a non-zero exit before it evaluates its gate, looks anything up, or posts. An empty list of issues SHALL stop the two existing-work checks and the cap: a loop that runs zero times is not a check that found nothing, and an empty count is not a count of zero.

`idd-implement` Step 0.37 SHALL NOT be run when the skill was called with `--existing-work-checked`.

#### Scenario: The cap on the number of roots

- **GIVEN** the `idd-all-chain` Step 0.4.5 block cut out of the skill
- **WHEN** it is run in a new shell with the placeholder left as written
- **THEN** it ends with a non-zero exit and says a value was not filled in

##### Example: the six blocks in a new shell

| Block | As written | Filled in |
| --- | --- | --- |
| `idd-diagnose` Step 0.5 | stops, no verdict of proceed | prints the reader's verdict for that issue |
| `idd-implement` Step 0.37 | stops, no verdict line | one verdict line per issue; an empty list stops |
| `idd-all-chain` Step 0.4.1 | stops, no verdict line | one verdict line per root |
| `idd-all-chain` Step 0.4.5 | stops | eleven roots are refused with the count and the roots; ten roots pass |
| `idd-comment` Step 2.5 | stops | prints the collaborators |
| `idd-comment` Step 4 | stops, nothing is posted | posts the body of the file |


<!-- @trace
source: idd-414-blocks-carry-values
updated: 2026-12-21
code:
  - CLAUDE.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/references/self-contained-blocks.md
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/block-values.py
tests:
  - plugins/issue-driven-dev/scripts/tests/cross-block-vars/limits.tsv
  - plugins/issue-driven-dev/scripts/tests/clarity-gate/test.sh
  - plugins/issue-driven-dev/scripts/tests/self-contained-gates/test.sh
  - plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh
  - plugins/issue-driven-dev/scripts/tests/block-values/test.sh
-->

---
### Requirement: idd-comment verifies the mentions and posts in one call

The `idd-comment` Step 4 block SHALL, in one Bash call, make its scratch directory, read the comment from the file the block names, refuse an empty comment, check every `@` mention against the collaborator list, and post through `gh-egress.sh`. It SHALL fetch the collaborator list in that same call, and only when the comment has a mention. It SHALL pass the verified logins as `--mention-attested` and SHALL omit that flag when the comment has no mention. It SHALL post nothing when a mention is not in the list, including when the list could not be fetched. The scratch directory SHALL be removed when the call ends.

#### Scenario: A mention of someone who is not a collaborator

- **GIVEN** a comment file that mentions a login the collaborator list does not hold
- **WHEN** the Step 4 block is run with its values filled in
- **THEN** the block ends with a non-zero exit and `gh-egress.sh` is not called

##### Example: what is posted

| Comment file | Collaborator list | Result |
| --- | --- | --- |
| mentions a collaborator | fetched | posted with `--mention-attested` naming that login |
| no mention | not fetched | posted without `--mention-attested` |
| mentions someone else | fetched | not posted |
| empty | not fetched | not posted |
| mentions a collaborator | cannot be fetched | not posted |
| any, with the privacy level left as the placeholder | not fetched | not posted |

<!-- @trace
source: idd-414-block-values-scope
updated: 2026-12-21
code:
  - plugins/issue-driven-dev/skills/idd-comment/SKILL.md
  - plugins/issue-driven-dev/scripts/block-values.py
  - plugins/issue-driven-dev/references/self-contained-blocks.md
tests:
  - plugins/issue-driven-dev/scripts/tests/cross-block-vars/scan.py
  - plugins/issue-driven-dev/scripts/tests/self-contained-gates/test.sh
  - plugins/issue-driven-dev/scripts/tests/cross-block-vars/test.sh
  - plugins/issue-driven-dev/scripts/tests/cross-block-vars/limits.tsv
  - plugins/issue-driven-dev/scripts/tests/block-values/test.sh
-->

---
### Requirement: A gate that was silent on an empty value stops, and prints what the next block reads

These blocks, a closed list of fourteen, SHALL carry every value they use inside the block, and SHALL NOT read a variable, a function or an argument from outside it:

- `idd-issue`: Step 0.6 (the privacy level); Step 1 (the pasted images); Step 1 (the plugin a source needs); Step 3.B (the checks of `--parent`, `--blocked-by` and `--bundle-mode`); Step 3.5 (a label that is made is read back); Stage 4.5 (the default when nobody is there to answer); Stage 4.5 (the decision on the run log)
- `idd-update` Step 4 (the fence around `--tasks-file`)
- `idd-implement` Step 0.5 (pull request or direct commit)
- `idd-close`: the block that reads the plan of a meeting; Step 3.6 (the follow-up issues of a residue)
- `idd-verify`: Step 0.5 (the issues under review); Step 0.5 (a tracker is not verified); Step 0.7 (the pull request names the issues)

Run as written in a new shell, each of them SHALL end with a non-zero exit, say that a value was not filled in, and not evaluate its gate, read from GitHub or write to it. Filled in, it SHALL evaluate its gate. A result that a later block reads SHALL be printed: a variable does not outlive its block. The block of `idd-issue` Stage 4.5 that looks at the repository SHALL print the run id, the path of the run log and its decision, or `ask` when a person has to decide. The block of Step 3.B SHALL print the three results the blocks of `--parent` and `--blocked-by` read, among them the list its targets were computed from.

Where nobody is there to answer, the block for the default of Stage 4.5 SHALL turn `ask` into `skip-commit`; every other decision, and `ask` while a person is there, SHALL stay as it is.

The block of `idd-issue` Step 3.5 SHALL read the name, the description and the color of the label from `discussion_label` of the configuration itself, with the defaults for what is not set there: text of a configuration is not typed into a shell line.

A review for which no issue was named SHALL pass both blocks of `idd-verify` Step 0.5, given the word `none`: there is no tracker to look for. In Step 0.7 it takes the issues the pull request names, and there is nothing to ask about the scope.

A question to the user SHALL stand in the text after the block that found the reason to ask, and not as a command in it.

#### Scenario: A silent gate run without its values

- **GIVEN** one of the blocks above, cut out of its skill
- **WHEN** it is run in a new shell with the placeholders left as written
- **THEN** it ends with a non-zero exit, says that a value was not filled in, and has not called GitHub

##### Example: the silent gates in a new shell

| Block | Values | Result |
| --- | --- | --- |
| each of the fourteen | the placeholders | stops, says that a value was not filled in, no call to GitHub |
| `idd-issue` Step 1 | the source type `pasted-text` | goes on, no plugin is looked for |
| `idd-issue` Step 3.B | a parent in another repository | stops and names that repository |
| `idd-issue` Step 3.B | `none` for every flag | passes |
| `idd-issue` Step 3.B | `--blocked-by` `50, 51,50` | passes; the block of `--blocked-by`, given the printed line as it is, writes both targets on the child |
| `idd-issue` Step 3.5 | a configuration whose description holds quotes and `$( )` | the label is made with exactly that text |
| `idd-issue` Step 3.5 | no configuration | the label `discussion` is made, with the default description and color |
| `idd-issue` Stage 4.5 | `ask`, and `CI` is set | prints `skip-commit` |
| `idd-issue` Stage 4.5 | `ask`, and a person is there | prints `ask` |
| `idd-issue` Stage 4.5 | `abort`, the run id and the facts of the run | the run log holds one line, marked as aborted, with the whole second it ended at, and its path is printed |
| `idd-update` Step 4 | a file outside the working tree | refused with the reason, no path printed |
| `idd-implement` Step 0.5 | two issues, `no-pr` | `→ Path: pr` |
| `idd-close` Step 3.6 | a list of two items | two issues, both addresses printed |
| `idd-verify` Step 0.5 | a tracker among the issues | stops, no reviewer is started |
| `idd-verify` Step 0.5 | `none`: no issue was named | goes on, no tracker is looked for |
| `idd-verify` Step 0.7 | issue 42; the pull request names 42 and 7 | prints `REFD_ISSUES=42 7` and `EXTRA=7` |
| `idd-verify` Step 0.7 | `none`; the pull request names 42 and 7 | prints `REFD_ISSUES=42 7` and an empty `EXTRA=`: nothing to ask |
| `idd-verify` Step 0.7 | a pull request that cannot be read | stops and says so, not that it names no issue |

<!-- @trace
source: idd-414-fix1
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/self-contained-gates/test.sh
  - plugins/issue-driven-dev/scripts/tests/self-contained-gates/idd-issue.sh
  - plugins/issue-driven-dev/scripts/tests/self-contained-gates/idd-update.sh
  - plugins/issue-driven-dev/scripts/tests/self-contained-gates/idd-implement.sh
  - plugins/issue-driven-dev/scripts/tests/self-contained-gates/idd-close.sh
  - plugins/issue-driven-dev/scripts/tests/self-contained-gates/idd-verify.sh
-->

---
### Requirement: The scan sees functions, arguments and unlabelled fences, and exempts no skill

A fence of backticks labelled `bash`, `sh` or `shell`, in any case, and with or without attributes after the label, is a bash block. A quote around a fence (`> ` before each of its lines) SHALL NOT change what is counted. A fence of `~~~`, and one that begins behind a list marker, are not read. `scripts/tests/cross-block-vars` SHALL count, for every skill, what a bash block reads and did not set: a variable; a function that another block of the skill defines, and this block neither defines nor sources; and an argument of the script (`$@`, `$*`, `$#`, `$1` and the following) outside a function, until the block sets them itself. It SHALL fail when a skill reads more than its number in `limits.tsv`, or has no number there. No skill SHALL be exempt.

A fence without a language that holds shell SHALL be listed, and SHALL count one more than its reads, until it gets a language. It holds shell when it runs a script of the plugin, when a line of it begins with an assignment, or when its first line of code begins with a command listed in `scripts/lib/skillblocks.py` (`gh`, `git`, `cd`, `if [`, `for … in` and the like). A bash block that holds a tool call (`Skill(`, `AskUserQuestion(`), anywhere in a line but in a comment, SHALL count one more than its reads, and the message SHALL say to label it `text`: Bash cannot run it. A block labelled `text` SHALL NOT be scanned.

#### Scenario: A block that Bash cannot run is labelled bash

- **GIVEN** a skill whose number in `limits.tsv` is 0
- **WHEN** it gets a `bash` block with a tool call and no variable
- **THEN** the check fails and says to label the block `text`

##### Example: what the scan counts

| Block | Counted |
| --- | --- |
| `bash`, calls a function that another block defines | that function |
| `bash`, calls a function of a file it sources | nothing |
| `bash`, reads `$@` outside a function | `$@` |
| `bash`, reads `$1` inside a function | nothing |
| `sh`, `shell` or `bash {.copy}`, reads `$NUMBER` | `NUMBER` |
| `bash` in a quote, reads `$NUMBER` | `NUMBER` |
| no language, runs a script of the plugin with `"$NUMBER"` | 2: `NUMBER`, and the missing language |
| no language, `gh issue close "$NUMBER"` | 2 |
| no language, holds the output of a command | nothing |
| `bash`, a tool call with `$NUMBER`, and `$GITHUB_REPO` | 3 |
| `bash`, sets `EXTRA`, then `[ -n "$EXTRA" ] && AskUserQuestion(…)` | 1 |
| `bash`, a comment that names `AskUserQuestion(…)` | 0 |
| `text`, the same tool call | 0 |

<!-- @trace
source: idd-414-fix2
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/lib/skillblocks.py
  - plugins/issue-driven-dev/references/self-contained-blocks.md
tests:
  - plugins/issue-driven-dev/scripts/tests/cross-block-vars/test.sh
  - plugins/issue-driven-dev/scripts/tests/cross-block-vars/limits.tsv
-->

---
### Requirement: A converted block stops before its first write when something it needs is missing

Each of the fourteen blocks of the requirement "A gate that was silent on an empty value stops, and prints what the next block reads" SHALL, besides what its gate refuses, end with a non-zero exit and say why, before it writes to GitHub or to a file, in exactly these four cases:

- a value it uses is empty, still a placeholder, or not in the form the block states for it; a path, a title or a field of a label with a control character in it is not in that form;
- a configuration, or a JSON file that holds its values, cannot be read, does not hold exactly one JSON value, or lacks a field the block needs;
- the file it is to create is there already: it SHALL NOT be written over, and the message SHALL say that it is there;
- the run log of an aborted run cannot be made: the message SHALL say that it was not written.

These three SHALL NOT stop a block: a `--tasks-file` path that the fence refuses (the reason is printed, and no path); a pasted image that is missing or cannot be copied (a warning that names it; it is not listed as staged, and no file is left for it); and an item of the list of `idd-close` Step 3.6 that `gh-egress.sh` refuses, for a body file that cannot be read among others (`Not filed:` with its title; the others are filed).

#### Scenario: A run log that is already there

- **GIVEN** the block of `idd-issue` Stage 4.5 with the decision `abort`, and a file under the name of the run log
- **WHEN** the block is run
- **THEN** it ends with a non-zero exit, says that the file is already there, and the file is as it was

##### Example: what stops a converted block

| Block | What is wrong | Result |
| --- | --- | --- |
| `idd-issue` Step 1 | a source type that is not in the list | stops, lists the words |
| `idd-issue` Step 3.B | a target that is neither `owner/name` nor `group:` with a name | stops |
| `idd-issue` Step 3.5 | the configuration holds two JSON values | stops, no label is made |
| `idd-issue` Step 3.5 | `discussion_label` is `7`, or has a name that is empty or holds a line break | stops, no label is made |
| `idd-issue` Stage 4.5, the default | a word the detection does not print | stops |
| `idd-issue` Stage 4.5, `abort` | no run id, a fact missing, or two JSON values in the file of the facts | stops, no run log is written |
| `idd-issue` Stage 4.5, `abort` | a fact that is blank or still a placeholder, or a count below 0 | stops, no run log is written |
| `idd-issue` Stage 4.5, `abort` | the run log is there | stops, it is not written over |
| `idd-issue` Stage 4.5, `abort` | `.claude` is a file, so the run log cannot be made | stops, says that it was not written |
| `idd-implement` Step 0.5 | the configuration is not valid JSON | stops, no path is printed |
| `idd-close` Step 3.6 | the list is empty, lacks a field, or the file holds two lists | stops, nothing is filed |
| `idd-close` Step 3.6 | an item whose title is blank, still `<description>` or not on one line, whose type is not one of the five, or whose `body_file` is no absolute path | stops, nothing is filed |
| `idd-close` Step 3.6 | the first of two items is refused | `Not filed:` with its title, the second one is filed |
| `idd-update` Step 4 | a file outside the working tree, or there is no working tree | refused with the reason, exit 0 |
| `idd-update` Step 4 | a path with a line break in it | refused with the reason, exit 0; no line of the output says that it is taken |
| `idd-issue` Step 1 | an entry with a line break in it, or one that is no absolute path | stops, no image is staged |
| `idd-issue` Step 1 | a pasted image that is gone | a warning, exit 0 |
| `idd-issue` Step 1 | a pasted image that cannot be copied | a warning, exit 0, no file is left |

<!-- @trace
source: idd-414-fix2
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/skills/idd-update/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/self-contained-gates/idd-issue.sh
  - plugins/issue-driven-dev/scripts/tests/self-contained-gates/idd-update.sh
  - plugins/issue-driven-dev/scripts/tests/self-contained-gates/idd-close.sh
-->
