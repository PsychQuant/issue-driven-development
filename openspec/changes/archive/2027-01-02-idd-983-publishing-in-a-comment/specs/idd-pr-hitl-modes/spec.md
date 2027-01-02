## ADDED Requirements

### Requirement: A workflow publishes only by text that can run

Whether a merge, or a push to the default branch, publishes SHALL be decided by `scripts/lib/workflows.py` over two commits: the tip of the default branch and the commit that is to be merged or pushed. It SHALL look for the commands of its list in the workflows that run on such a push, and in the local workflows, actions and scripts they lead to. The close stage SHALL ask it on the PR path and on the direct-commit path, and rest mode SHALL ask it before it takes an open pull request over.

A comment SHALL NOT count, and a file that only a comment names SHALL NOT be followed. Text SHALL be taken for a comment only where that is certain; otherwise all text of the file counts. Which comments are certain is a closed list:

- in a shell script (`.sh`, `.bash`, `.zsh`, or no extension and a first line that names sh, bash, dash or zsh): the comments that `scripts/lib/shellcomments.py` finds. It SHALL answer that it is not sure about a script in which bash, dash or zsh could run something that it would call a comment
- in a Python script (`.py`, or no extension and a first line that names python): the comments of Python's own tokenizer
- in a YAML file: a line that begins with `#`, holds no quote, backtick, `$`, backslash, `&` or `|`, begins with neither `#!` nor `#>`, and does not follow a line that ends in a backslash

No comment is certain in a file of another kind, and in one whose first line begins with `#!` and names another program than its extension says, or a shell with another option than `-e`, `-u`, `-x` and `-o pipefail`. Text that a command only prints, and a script that is only named and not run, SHALL count.

The reason of a stop SHALL name each place: the file, the line, the text, and the files through which the workflow leads there. It SHALL name at most three places of a workflow and say how many more there are, SHALL name the same text of a file once, also when both commits have it, and SHALL say so of a place that only the tip of the default branch has.

`not_publishing` is an optional list of workflow files in the user's own untracked `.claude/.idd/local.json` of the main working tree (capability `local-ci-gate`, requirement "One check decides whether the config file may supply a command"). A place of a workflow that it names SHALL NOT stop the merge or the push as long as the change leaves the file that holds the text, and every file from which that one is reached, as they are. What the change does to a file SHALL be read from the commit where it left the default branch, which in rest mode can be older than the tip. The place SHALL count when the change gives one of these files another text, adds it or takes it away, and when it is something that cannot be read: an action that is not in the repository, or calls nested too deep. A file that is not accepted, and a value that is no such list, SHALL take nothing off, and the reason SHALL say why. What was taken off SHALL be in the result of the merge or the push as `not_publishing` and in the run report. `idd-all` SHALL NOT write the field itself.

#### Scenario: CI runs a script that names another one

- **GIVEN** a workflow that runs `scripts/tests/a-test.sh` on a push to the default branch, and that script names `scripts/build.sh`
- **WHEN** the close stage asks whether the merge publishes
- **THEN** it stops only for text that can run

##### Example: which text counts as publishing

| Where the text is | Counts |
| --- | --- |
| a comment of `scripts/build.sh` with `gh release create` | no |
| a comment of the workflow with `publish` | no |
| `gh release create` in `scripts/build.sh`, which only a comment of the test names | no |
| `gh release create` as a command of `scripts/build.sh` | yes |
| `echo "Now run: gh release create v1"` in `scripts/build.sh` | yes |
| `gh release create` as a command of `scripts/build.sh`, which the test only searches with `grep` | yes |
| a comment of a Python script with `twine upload` | no |
| a string of a Python script with `twine upload` | yes |
| a comment of a JavaScript file with `npm publish` | yes |
| a comment of a shell script in which a quote is left open | yes |

##### Example: lines of a workflow that look like a comment

| The line, or the lines | Counts |
| --- | --- |
| `# doesn't publish` | yes: it holds a quote |
| `# $(npm publish)` in a here-document | yes |
| `#!/usr/bin/env -S npx release-it` in a here-document that writes a script | yes |
| `#> npm publish` behind `<# note` | yes |
| `# build & npm publish`, which a step for `cmd` runs from the `&` on | yes |
| `# ; npm publish` behind a line that ends in a backslash, also with CR LF at the line ends | yes |
| `# x`, a lone carriage return and `npm publish` | yes |
| `jobs: {} # publish` | yes |
| `# uses: org/x/.github/workflows/release.yml@v1` | no |

#### Scenario: the reason says where the text is

- **GIVEN** a workflow that publishes on a push to the default branch
- **WHEN** the close stage stops for it
- **THEN** a person can go to the place without a search

##### Example: what the reason names

| The place | The reason has |
| --- | --- |
| `npm publish` on line 7 of the workflow | `line 7: npm publish` |
| `npm publish` on line 1 of `scripts/s2.sh`, which `s1.sh` names, which `s0.sh` names | `scripts/s2.sh:1: npm publish, reached through scripts/s0.sh, scripts/s1.sh` |
| four places | the first three, and `and 1 more` |
| a workflow of another repository | its line, and `calls org/x/.github/workflows/release.yml, a workflow in another repository` |
| an action that is not in the repository | its line, and `uses ./up, which cannot be read` |
| a script more than five calls deep | the line that names it, and `calls nested too deep to read` |
| a text that the change moves to another line | the new line, once |
| a text that the change takes away | the old line, and `only on main` |

#### Scenario: the user says that a workflow does not publish

- **GIVEN** `not_publishing` names the workflow, and its test only searches `scripts/build.sh`, which has `gh release create`
- **WHEN** the close stage asks whether the merge publishes
- **THEN** the merge goes on only when the change does not touch the way to the place

##### Example: when not_publishing lets the merge go on

| The change, or the place | The merge |
| --- | --- |
| touches no file on the way to the place | goes on, and the result names the place |
| makes the test run `scripts/build.sh`, whose line with `gh release` stays the same | stops, and names the test |
| edits `scripts/build.sh` | stops, and names it |
| makes another script lead to `scripts/build.sh`, or no longer lead there | stops, and names that script |
| edits the workflow | stops, and names it |
| touches none of these files, and the default branch got another text of the test since the change began | goes on, and the result names the place |
| the workflow uses an action that is not in the repository | stops |
| the workflow calls one of another repository | goes on, and the result names it |
| the list names another workflow | stops |
