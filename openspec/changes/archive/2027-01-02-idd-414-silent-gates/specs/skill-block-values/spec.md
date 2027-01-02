## MODIFIED Requirements

### Requirement: A block checks the values it carries

A bash block that carries its own values SHALL pass every value of a kind below to `scripts/block-values.py KIND=VALUE …` before it uses the value, and SHALL stop when the helper does not exit 0. A block that hands its literals to another helper that checks them (as the `idd-edit` blocks do) is outside this requirement.

The kinds are a closed list of twelve, and no other kind SHALL be accepted: `issue` (one issue number: digits, no leading zero, no `#`), `issues` (one or more issue numbers separated by blanks), `repo` (`owner/name`), `dir` (an absolute path of a directory that exists), `file` (an absolute path of a regular file that exists and is not empty), `scrub` (the privacy level a write is attested at: exactly `enforce`, `warn` or `light`), `pr` (one pull request number, in the shape of `issue`), `sha` (a commit: 40 lower-case hexadecimal digits), `branch` (a name that `git check-ref-format --branch` accepts, and not `@`; the word `none` stands for no branch), `axis` (exactly `PR` or `direct-commit`), `mode` (exactly `attended` or `unattended`), `yesno` (exactly `yes` or `no`).

The helper SHALL exit 1 when any value is empty, still holds a placeholder (it contains `<` or `>`), or does not have the shape of its kind, and SHALL print one line per refused value on stderr. It SHALL exit 2 on a usage error (no argument, an argument without `=`, a kind that is not in the list, `issues` given twice). Every other kind MAY be given more than once, and a refused value of such a kind SHALL be named by its place. For `issues` it SHALL print the numbers one per line, in the order given, a repeated number once; it SHALL print nothing when any value of the call is refused. A refused value SHALL be printed as printable ASCII and cut to a bounded length.

A value that may be missing SHALL be written as the word `none`, and the block SHALL turn that word into nothing itself: an empty value always stops. A value that only one block knows (a file type, a decision) SHALL be compared with its words in that block, and every other value SHALL stop it. Text that a model wrote SHALL reach the block as a file.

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
| `scrub=strict`, `axis=pr`, `sha=HEAD`, `branch=a..b` | 1 | empty |
| `number=42` | 2 | empty |
| `issues=1 issues=2` | 2 | empty |

## ADDED Requirements

### Requirement: A gate that was silent on an empty value stops, and prints what the next block reads

These blocks, a closed list of fourteen, SHALL carry every value they use inside the block, and SHALL NOT read a variable, a function or an argument from outside it:

- `idd-issue`: Step 0.6 (the privacy level); Step 1 (the pasted images); Step 1 (the plugin a source needs); Step 3.B (the checks of `--parent`, `--blocked-by` and `--bundle-mode`); Step 3.5 (a label that is made is read back); Stage 4.5 (the decision on the run log)
- `idd-update` Step 4 (the fence around `--tasks-file`)
- `idd-implement`: Step 0.5 (pull request or direct commit); Step 5.5 (push and open the pull request)
- `idd-close`: the block that reads the plan of a meeting; Step 3.6 (the follow-up issues of a residue)
- `idd-verify`: Step 0.5 (the issues under review); Step 0.5 (a tracker is not verified); Step 0.7 (the pull request names the issues)

Run as written in a new shell, each of them SHALL end with a non-zero exit, say that a value was not filled in, and not evaluate its gate, read from GitHub or write to it. Filled in, it SHALL evaluate its gate. A result that a later block reads SHALL be printed: a variable does not outlive its block. The block of `idd-issue` Stage 4.5 that looks at the repository SHALL print the run id, the path of the run log and its decision, or `ask` when a person has to decide.

A question to the user SHALL stand in the text after the block that found the reason to ask, and not as a command in it.

#### Scenario: A silent gate run without its values

- **GIVEN** one of the blocks above, cut out of its skill
- **WHEN** it is run in a new shell with the placeholders left as written
- **THEN** it ends with a non-zero exit, says that a value was not filled in, and has not called GitHub

##### Example: the silent gates in a new shell

| Block | Values | Result |
| --- | --- | --- |
| each of the fourteen | the placeholders | stops, says that a value was not filled in, no call to GitHub |
| `idd-issue` Step 3.B | a parent in another repository | stops and names that repository |
| `idd-issue` Step 3.B | `none` for every flag | passes |
| `idd-issue` Stage 4.5 | `abort`, the run id and the facts of the run | the run log holds one line, marked as aborted, and its path is printed |
| `idd-update` Step 4 | a file outside the working tree | refused with the reason, no path printed |
| `idd-implement` Step 0.5 | two issues, `no-pr` | `→ Path: PR` |
| `idd-implement` Step 5.5 | `direct-commit` | says that there is no push and no pull request |
| `idd-implement` Step 5.5 | `PR`, no branch | stops, nothing is pushed |
| `idd-close` Step 3.6 | a list of two items | two issues, both addresses printed |
| `idd-verify` Step 0.5 | a tracker among the issues | stops, no reviewer is started |
| `idd-verify` Step 0.7 | issue 42; the pull request names 42 and 7 | prints `REFD_ISSUES=42 7` and `EXTRA=7` |
| `idd-verify` Step 0.7 | a pull request that cannot be read | stops and says so, not that it names no issue |

### Requirement: The scan sees functions, arguments and unlabelled fences, and exempts no skill

`scripts/tests/cross-block-vars` SHALL count, for every skill, what a bash block reads and did not set: a variable; a function that another block of the skill defines, and this block neither defines nor sources; and an argument of the script (`$@`, `$*`, `$#`, `$1` and the following) outside a function, until the block sets them itself. It SHALL fail when a skill reads more than its number in `limits.tsv`, or has no number there. No skill SHALL be exempt.

A fence without a language that holds shell SHALL be listed, and its reads SHALL count like those of a `bash` block. A `bash` block that holds a tool call (`Skill(`, `AskUserQuestion(`) SHALL count one more than its reads, and the message SHALL say to label it `text`: Bash cannot run it. A block labelled `text` SHALL NOT be scanned.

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
| no language, runs a script of the plugin with `"$NUMBER"` | `NUMBER` |
| no language, holds the output of a command | nothing |
| `bash`, a tool call with `$NUMBER`, and `$GITHUB_REPO` | 3 |
| `text`, the same tool call | 0 |
