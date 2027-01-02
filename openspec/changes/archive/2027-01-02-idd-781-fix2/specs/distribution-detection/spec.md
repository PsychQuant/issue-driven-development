## MODIFIED Requirements

### Requirement: Step 6.5 finds and records through one script

`idd-close` Step 6.5 SHALL take what it knows about the distribution from `scripts/distribution-sync.py detect` and SHALL write the `### Distribution Sync` audit with `scripts/distribution-sync.py record`. Neither the skill nor `references/distribution-detection.md` SHALL hold a copy of what the script does. The question to the person, the gate on remote CI and the call of the skills that publish stay in the skill.

`detect` SHALL judge the repository whose working tree the command runs in, or the one of `--repo-root`. `--cwd` SHALL NOT change which repository is judged; it decides which of several plugins comes first, and it names the clone that `scripts/no-repo-change.py` reads. `detect` SHALL print one JSON object with the type, the plugin, the candidates, the text of the `- **Detected**:` line, the further lines of the audit, and `ask`, and SHALL keep the same object in a file that `record` reads. `ask` SHALL be `true` only when there is something to sync and `IDD_DISTRIBUTION_SYNC_PROMPT` is not `false`; the object then also holds the labels of the three answers and the skills that publish, a binary before the plugin that points at it.

`record` SHALL compose the audit from that file, the answer and the notes, append it to the closing comment as it stands on GitHub, and send the whole comment through `scripts/gh-egress.sh`, with the names Step 4 had confirmed. `--choice` SHALL take one of the four words of the Example "the audit of each choice", or the answer of the person in their own words. Each `--note` SHALL be one more line of the audit, before its `- **At**:` line; when it is given more than once, all of them are written, in their order. The person's own words and a note can be any text of one line and SHALL be written as they are, with one exception: bytes that are not UTF-8 are written as U+FFFD, because `gh-egress.sh` sends nothing but UTF-8. Three texts are refused, and no others: one with a line break (LF or CR) in it, an empty one, and one with `<` or `>` in it, as in any other argument. The issue is closed by then: a comment that cannot be read or changed SHALL be a warning and exit 0. When the wrapper refuses because a person sees the text first (its exit 16 or 17), the text SHALL be kept in a file, and the command that sends that file SHALL be printed.

Each of the two SHALL stand in the skill as one command whose values are placeholders in single quotes, and the skill SHALL write every value of the two, also those that are added only when they apply, as `--name='value'`: after a blank, a value that begins with `-` is taken for an option. A value with `<` or `>` in it counts as a placeholder that was not filled in, whichever argument it belongs to, and SHALL end the command with exit 2, before GitHub is asked for anything. A `--cwd` that is relative, empty or not there, and an `--issue` that is no number, SHALL NOT stop `detect`. `record` SHALL end with exit 2, before GitHub is asked for anything, when a value cannot be used; the last row of the Example "a lost audit does not stop the close" lists them. Step 4 SHALL print the number of the closing comment, which `record` needs, together with the number of its issue.

When there is nothing to sync, or remote CI is not green, the skill SHALL go on with its next step, the cleanup of Step 6.7.

#### Scenario: a close in a repository that is not distributed

- **WHEN** the scan judged every entry it read and none of them is this repository, and no file in its `bin/` downloads a release
- **THEN** nobody is asked, and the closing comment gets `- **Detected**: not a distribution repo (skipped)`

##### Example: the script answers as the block did

- **GIVEN** the bash that stood in Step 6.5 until this script, kept beside the test, and repositories for every type: wrappers with and without an extension, a compiled binary, a file below a folder of `bin/`, a `bin/` with more file names than one command takes, plugins with and without a wrapper, a host whose issue touched none, one or both of its plugins, an entry that is not judged, and a folder that is no git repository
- **WHEN** the bash and the script run for the same repository and the same issue
- **THEN** the type, the plugin and the candidates are the same, and so are the arguments and the comment that reach `gh-egress.sh`
- **AND** the same holds when both commands run in a working directory that was deleted and `--cwd` names it, when `--cwd` is relative, empty or another folder that is not there, when a value of `detect` begins with `-`, when the issue is no number or the repository is not `OWNER/REPO`, when the scan is missing, when a candidate has no name, and when the question is switched off

#### Scenario: the person answers the question

- **WHEN** something can be synced and the person picks one of the three answers, or answers in their own words
- **THEN** the audit names the answer, and for one of the three the command that publishes

##### Example: the audit of each choice

| `--choice` | `- **Choice**:` | `- **Outcome**:` |
| --- | --- | --- |
| `chain` | `chain to <commands> now` | ``invoked `<commands>`, see chained skill output above`` |
| `skip` | `skip — I'll sync manually later` | ``pending — run `<commands>` when ready`` |
| `not-applicable` | `not applicable — this issue doesn't ship` | `this fix doesn't reach user-facing distribution surface` |
| `held` | no such line; `- **Detected**:` ends with `; held, remote CI not green` | no such line |
| any other text of one line, as the next Example says | the text as it is | that of the answer it begins like (`chain to `, `skip`, `not applicable`), else empty |

- **GIVEN** a repository of each type (`plugin`, `mcp`, `cli`, `plugin+mcp`, `plugin+cli`), where `<commands>` are the skills that publish it, in their order
- **WHEN** `record` runs with the choice of the row
- **THEN** the audit has the lines of the row, and for every row but `held` it is the one the old bash wrote
- **AND** with `--candidate 2` in a host with two plugins the command names the second one

##### Example: any one line is written as it is

| the text | in the audit |
| --- | --- |
| has a tab in it, or any other ASCII character but LF, CR, `<` and `>`, quotes and control characters among them | the text as it is |
| begins with `-`: `-none`, `--note`, `--`, `-have the binary only`, `- only the binary` | the text as it is |
| has characters beyond ASCII, such as `先發 binary → 再發 plugin` | the text as it is |
| has bytes that are not UTF-8 | the text, with U+FFFD in the place of those bytes |
| has a line break, also as its last character | none: exit 2, nothing was read and nothing was sent |
| is empty | none: the same |
| has `<` or `>` in it, such as `binary -> plugin` | none: the same |

- **GIVEN** the command that runs `record` as the skill writes it, with `--choice` and `--note` added as the skill writes them
- **WHEN** it runs in bash and in zsh with the text of the row as the answer of the person, and as the first of two notes
- **THEN** the audit holds both as the row says, and the second note behind the first
- **AND** apart from the notes, and from U+FFFD where the row names it, the comment is the one the old bash wrote

#### Scenario: the closing comment cannot be changed

- **WHEN** GitHub does not give the comment, or `gh-egress.sh` refuses it
- **THEN** the close is complete, and a warning says that the audit is missing

##### Example: a lost audit does not stop the close

| case | exit | what is left |
| --- | --- | --- |
| no `--comment-id` | 0 | a warning; nothing was read |
| the comment cannot be read | 0 | a warning; nothing was sent |
| `gh-egress.sh` ends with 1, 10 or 11 | 0 | a warning with that number |
| `gh-egress.sh` ends with 16 or 17 | 0 | a warning, the whole text in a file, and the command that sends it with `--shown`, the privacy level and the confirmed names, where a quote in a name or a path does not end the value |
| a question without `--choice`, a choice where nothing was asked, a candidate that is not in the list, a choice or a note that the Example "any one line is written as it is" refuses, a file that lacks what `record` reads from an answer of `detect` (a known type, `ask`, which is never `true` for `n/a`, the text of the `- **Detected**:` line, the candidates, at least one for a plugin, and the further lines, each text one line of UTF-8), a `--repo` that is not `OWNER/REPO`, a `--comment-id` that is no number, a `--scrub-attested` that is no privacy level | 2 | nothing was read and nothing was sent |

#### Scenario: a command of the skill is run as it is written

- **WHEN** an agent runs a command of Step 6.5 and leaves a placeholder in it
- **THEN** the command stops and names the value, and no audit is written for the wrong issue

##### Example: placeholders stop the two commands

- **GIVEN** the two bash blocks that name `distribution-sync.py` in `idd-close`, each of them one command
- **WHEN** they run as written in bash and in zsh
- **THEN** the exit status is 2, nothing is printed on stdout, GitHub is not asked, and stderr says that the value was not filled in
- **AND** the same holds when only one value is left, in any argument of the two that takes text
- **AND** with the values filled in, `detect` prints its answer and `record` sends the comment
