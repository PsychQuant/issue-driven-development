## MODIFIED Requirements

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
