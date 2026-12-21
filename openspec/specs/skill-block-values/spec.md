# skill-block-values Specification

## Purpose

A bash block of a SKILL.md runs in a new shell and cannot read a variable another block set. This capability covers the shape check a block runs on the values it carries (`scripts/block-values.py`) and the gates that carry their own values (#414).

## Requirements

### Requirement: A block checks the values it carries

Each of the six blocks that requirement "The gates that carry their own values stop when a value is missing" lists SHALL pass every value it carries to `scripts/block-values.py KIND=VALUE …` before it uses the value, and SHALL stop when the helper does not exit 0. A block that hands its literals to another helper that checks them (as the `idd-edit` blocks do) is outside this requirement.

The kinds are a closed list of six, and no other kind SHALL be accepted: `issue` (one issue number: digits, no leading zero, no `#`), `issues` (one or more issue numbers separated by blanks), `repo` (`owner/name`), `dir` (an absolute path of a directory that exists), `file` (an absolute path of a regular file that exists and is not empty), `scrub` (the privacy level a write is attested at: exactly `enforce`, `warn` or `light`).

The helper SHALL exit 1 when any value is empty, still holds a placeholder (it contains `<` or `>`), or does not have the shape of its kind, and SHALL print one line per refused value on stderr. It SHALL exit 2 on a usage error (no argument, an argument without `=`, a kind that is not in the list, a kind given twice). For `issues` it SHALL print the numbers one per line, in the order given, a repeated number once; it SHALL print nothing when any value of the call is refused. A refused value SHALL be printed as printable ASCII and cut to a bounded length.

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
| `issue='<N>' repo=o/r` | 1 | empty |
| `issue= repo=o/r` | 1 | empty |
| `issues=` | 1 | empty |
| `issues='7 x 9'` | 1 | empty |
| `issue='#42'` | 1 | empty |
| `repo=a/b/c` | 1 | empty |
| `dir=relative/path` | 1 | empty |
| `file=` an empty file | 1 | empty |
| `scrub=strict` | 1 | empty |
| `number=42` | 2 | empty |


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