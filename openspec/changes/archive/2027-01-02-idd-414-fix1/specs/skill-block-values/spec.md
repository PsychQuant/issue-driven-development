## ADDED Requirements

### Requirement: A converted block stops before its first write when something it needs is missing

Each of the fourteen blocks of the requirement "A gate that was silent on an empty value stops, and prints what the next block reads" SHALL, besides what its gate refuses, end with a non-zero exit and say why, before it writes to GitHub or to a file, in exactly these three cases:

- a value it uses is empty, still a placeholder, or not in the form the block states for it;
- a configuration, or a JSON file that holds its values, cannot be read, does not hold exactly one JSON value, or lacks a field the block needs;
- the file it is to create is there already: it SHALL NOT be written over, and the message SHALL say that it is there.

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
| `idd-issue` Step 3.5 | `discussion_label` is `7`, or has an empty name | stops, no label is made |
| `idd-issue` Stage 4.5, the default | a word the detection does not print | stops |
| `idd-issue` Stage 4.5, `abort` | no run id, a fact missing, or two JSON values in the file of the facts | stops, no run log is written |
| `idd-issue` Stage 4.5, `abort` | the run log is there | stops, it is not written over |
| `idd-implement` Step 0.5 | the configuration is not valid JSON | stops, no path is printed |
| `idd-close` Step 3.6 | the list is empty, lacks a field, or the file holds two lists | stops, nothing is filed |
| `idd-close` Step 3.6 | the first of two items is refused | `Not filed:` with its title, the second one is filed |
| `idd-update` Step 4 | a file outside the working tree | refused with the reason, exit 0 |
| `idd-issue` Step 1 | a pasted image that is gone | a warning, exit 0 |
| `idd-issue` Step 1 | a pasted image that cannot be copied | a warning, exit 0, no file is left |

## MODIFIED Requirements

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

### Requirement: The scan sees functions, arguments and unlabelled fences, and exempts no skill

A fence labelled `bash`, `sh` or `shell`, in any case, and with or without attributes after the label, is a bash block. `scripts/tests/cross-block-vars` SHALL count, for every skill, what a bash block reads and did not set: a variable; a function that another block of the skill defines, and this block neither defines nor sources; and an argument of the script (`$@`, `$*`, `$#`, `$1` and the following) outside a function, until the block sets them itself. It SHALL fail when a skill reads more than its number in `limits.tsv`, or has no number there. No skill SHALL be exempt.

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
| no language, runs a script of the plugin with `"$NUMBER"` | 2: `NUMBER`, and the missing language |
| no language, `gh issue close "$NUMBER"` | 2 |
| no language, holds the output of a command | nothing |
| `bash`, a tool call with `$NUMBER`, and `$GITHUB_REPO` | 3 |
| `bash`, sets `EXTRA`, then `[ -n "$EXTRA" ] && AskUserQuestion(…)` | 1 |
| `bash`, a comment that names `AskUserQuestion(…)` | 0 |
| `text`, the same tool call | 0 |
