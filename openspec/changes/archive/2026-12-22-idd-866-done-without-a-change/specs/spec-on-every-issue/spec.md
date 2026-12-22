## MODIFIED Requirements

### Requirement: Every implemented issue leaves a spec change or a declared exemption

When an issue is implemented, the step that finishes the implementation SHALL post a `## Implementation Complete` comment that carries the marker `<!-- idd:comment type=implementation-complete -->` and exactly one line that starts with `**Spec**:`. The line SHALL take one of four forms: `**Spec**: change <name>` followed by further names separated by commas when the issue has more than one change (each name is a Spectra change the branch archives); `**Spec**: no behaviour change`; `**Spec**: third-party clone`; or `**Spec**: declined by the repository owner`, only as requirement "The owner of a repository can decline specs once" states. The tier of the Diagnosis (Simple, Plan, Spectra or SDD-warranted) SHALL NOT decide which form is used; it decides only which steps come before the implementation. An issue whose trusted Diagnosis records the type meeting is not implemented and has no such comment.

`no behaviour change` SHALL be declared only in one of four cases, and no other case SHALL be treated as one of them because it resembles it: (a) the change touches only documentation or narrative text that nothing executes; (b) the deliverable is a one-off analysis, a script with no caller together with its report; (c) the change touches only tests or CI configuration; (d) a refactor after which, for every skill, script, hook and rule in the repository, none of these differ: the text it prints or posts, its exit code, the files it writes or deletes, the remote calls it makes, the questions it asks, and the steps it runs. A skill file, a rule file and a reference that a skill executes are not documentation: rewording one is case (d) only when every step, question, command and output of the skill stays the same. An issue that is done and left no change in the repository at all (its work was elsewhere, such as a clean-up of one machine) is case (d), and its comment SHALL also carry the line `**Repository change**: none` (capability `idd-close-routing-outcome`). `third-party clone` SHALL be declared when the session account cannot write to the repository.

Which form applies to a deliverable:

| Diagnosis | Deliverable | `**Spec**:` line |
| --- | --- | --- |
| Simple | a script prints a different message | `change idd-<N>-<slug>` |
| Plan | a helper shared by four callers returns a different value | `change idd-<N>-<slug>` |
| Spectra | a new skill | `change <name>` |
| Simple | a step of a SKILL.md is reworded so that the skill asks one question fewer | `change idd-<N>-<slug>` |
| Simple | a typo in `README.md` | `no behaviour change` (a) |
| Simple | a one-off analysis script and its report | `no behaviour change` (b) |
| Simple | a new case in an existing test suite | `no behaviour change` (c) |
| Plan | a function is split in two and every output stays the same | `no behaviour change` (d) |
| any tier, in a clone the account cannot write to | any | `third-party clone` |

`scripts/spec-change.py declared --file <comment>` SHALL read the comment and print one JSON line with `form` (`change`, `no-behaviour-change`, `third-party-clone`, `declined`, `legacy` or `invalid`) and `changes` (the names, in order). A comment without the marker and without a `**Spec**:` line is `legacy`: it was posted before this capability and is not held to it. A line inside a code fence is not read; fences are judged as for the link check (three or more backticks or tildes at any indentation, closed only by a line of the same character at least as long with nothing after it), and lines end only at `\n`, `\r\n` or `\r`. The command SHALL exit 0 for the first five forms, 1 for `invalid` and 2 when the file cannot be read.

#### Scenario: A Simple-tier fix leaves a spec change

- **GIVEN** an issue whose Diagnosis records `Simple` and whose fix changes what a script prints
- **WHEN** `idd-implement` finishes
- **THEN** the branch changes a file under `openspec/specs/` and the Implementation Complete comment carries the marker and `**Spec**: change idd-<N>-<slug>`

#### Scenario: A typo fix declares the exemption

- **GIVEN** an issue whose only change corrects a typo in `README.md`
- **WHEN** `idd-implement` finishes
- **THEN** no file under `openspec/specs/` changes and the comment carries `**Spec**: no behaviour change`

##### Example: reading the Spec line

| Comment | `form` | `changes` | Exit |
| --- | --- | --- | --- |
| marker, `**Spec**: change idd-42-fix-timeout` | `change` | `idd-42-fix-timeout` | 0 |
| marker, `**Spec**: change idd-42-fix-timeout, idd-42-fix2` | `change` | both names, in that order | 0 |
| marker, `**Spec**: no behaviour change` | `no-behaviour-change` | empty | 0 |
| marker, `**Spec**: third-party clone` | `third-party-clone` | empty | 0 |
| no marker, no `**Spec**:` line | `legacy` | empty | 0 |
| no marker, `**Spec**: no behaviour change` | `no-behaviour-change` | empty | 0 |
| marker, no `**Spec**:` line | `invalid` | empty | 1 |
| marker, two `**Spec**:` lines | `invalid` | empty | 1 |
| marker, `**Spec**: change` with no name | `invalid` | empty | 1 |
| marker, `**Spec**: change ../x` | `invalid` | empty | 1 |
| marker, `**Spec**: nothing to see` | `invalid` | empty | 1 |
| marker, the only `**Spec**:` line is inside a code fence | `invalid` | empty | 1 |
| marker, the only `**Spec**:` line is inside a four-backtick fence that also holds a three-backtick line | `invalid` | empty | 1 |
| marker, `**Spec**: no behaviour change` follows other text on the same line after U+2028 | `invalid` | empty | 1 |
| the file does not exist | no JSON line | not applicable | 2 |
