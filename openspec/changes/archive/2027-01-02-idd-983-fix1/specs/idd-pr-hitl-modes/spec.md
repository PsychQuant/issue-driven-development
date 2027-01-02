## REMOVED Requirements

### Requirement: A workflow publishes only by text that can run

**Reason**: Verify round 1 of #983 found commands that bash, dash, zsh, Ruby or a newer Python runs and that were taken for comments, in three readers and in ever new ways. The issue names the way out for this case: a repository states that a workflow does not publish, and the stop names the file and the line.

**Migration**: Requirement "Text that names a publishing command counts wherever it stands", added below. A repository that stops because of a comment names the workflow in `not_publishing`.

## ADDED Requirements

### Requirement: Text that names a publishing command counts wherever it stands

Whether a merge, or a push to the default branch, publishes SHALL be decided by `scripts/lib/workflows.py` over two commits: the tip of the default branch and the commit that is to be merged or pushed. It SHALL look for the commands of its list in the workflows that run on such a push, and on from there, up to five calls deep, in the local workflows and actions that such a file uses and in the local scripts (below `scripts/`, `bin/`, `tools/` or `.github/`) whose path it names. The close stage SHALL ask it on the PR path and on the direct-commit path, and rest mode SHALL ask it before it takes an open pull request over.

Such text SHALL count wherever it stands: also in a comment, in an `echo` that only prints it, and in a script that is named and not run. What a shell, YAML or Python takes for a comment differs between their versions, and a command that is taken for a comment would be published without anyone having looked.

The reason of a stop SHALL name every place: the file, all its lines that have the text, the text, and the files through which the workflow leads there. In a folder that is named, the place is the file whose name has the text, and no line. The reason SHALL say so of a place that only the tip of the default branch has. Rest mode SHALL keep the whole reason of a pull request that it leaves for a person, and SHALL print it whole in its report.

`not_publishing` is an optional list of workflow files in the user's own untracked `.claude/.idd/local.json` of the main working tree (capability `local-ci-gate`, requirement "One check decides whether the config file may supply a command"). A place of a workflow that it names SHALL NOT stop the merge or the push, except in these three cases, a closed list:

- it is something that cannot be read: an action that is not in the repository, or calls nested too deep
- the change adds or takes away the file that holds the text, or a file from which that one is reached, or gives it another text or another mode; of a folder that is reached, and of the folder of an action, this is any file in it
- the text is in another file than the workflow, and a file that the change touches has the name of that file in it; a Markdown file (`.md`) is passed over, because a changelog that once named the script would stop every change

What the change does to a file SHALL be read from the commit where it left the default branch, which in rest mode can be older than the tip. These cases are signs and no proof. A change can let the text run without one of them: through a third file that it does not touch, by a name that is put together from parts, by code in a Markdown file, or by something outside the repository. A file that the workflow reaches only through a loop, `make` or a path with a variable is not searched, for a named workflow as for any other.

The reason SHALL speak of `not_publishing` when naming a workflow would take at least one place off. It SHALL then say that a person who has looked there decides it, and SHALL give the full path of the file that is read. A file that is not accepted, and a value that is no such list, SHALL take nothing off, and the reason SHALL say why, before it names the places. What was taken off SHALL be in the result of the merge or the push as `not_publishing`, every place of it, and in the run report. `idd-all` SHALL NOT write the field itself.

#### Scenario: CI runs a script that names another one

- **GIVEN** a workflow that runs `scripts/tests/a-test.sh` on a push to the default branch, and that script names `scripts/build.sh`
- **WHEN** the close stage asks whether the merge publishes
- **THEN** it stops for each text of its list, whether the text can run or not

##### Example: which text counts as publishing

| Where the text is | Counts |
| --- | --- |
| `gh release create` as a command of `scripts/build.sh`, which the test only searches with `grep` | yes |
| a comment of `scripts/build.sh` with `gh release create` | yes |
| `echo "Now run: gh release create v1"` in `scripts/build.sh` | yes |
| `gh release create` in `scripts/build.sh`, which only a comment of the test names | yes |
| a comment of the workflow with `publish` | yes |
| `make` in a step, a comment line, and then a job named `release` | no: the text stands nowhere |

#### Scenario: the reason says where the text is

- **GIVEN** a workflow that publishes on a push to the default branch
- **WHEN** the close stage stops for it
- **THEN** a person can go to every place without a search

##### Example: what the reason names

| The place | The reason has |
| --- | --- |
| `npm publish` on line 7 of the workflow | `line 7: npm publish` |
| `npm publish` on line 1 of `scripts/s2.sh`, which `s1.sh` names, which `s0.sh` names | `scripts/s2.sh:1: npm publish, reached through scripts/s0.sh, scripts/s1.sh` |
| `gh release download` on line 2 of `scripts/build.sh`, and `gh release create` on line 4 | `scripts/build.sh:2, 4: gh release` |
| five places in one workflow | all five |
| `release.sh` in the folder `scripts/ci`, of which a step checks every script | `scripts/ci/release.sh: its name, reached through scripts/ci` |
| a workflow of another repository | its line, and `calls org/x/.github/workflows/release.yml, a workflow in another repository` |
| an action that is not in the repository | its line, and `uses ./up, which cannot be read` |
| a script more than five calls deep | the line that names it, and `calls nested too deep to read` |
| a text that the change moves to another line | the new line, once |
| a text that the change takes away | the old line, and `only on main` |
| a text that both commits have, of which the change takes one of two ways there away | its line, without `only on main` |

##### Example: the reason in rest mode

- **GIVEN** an open pull request of a repository with such a workflow, and a `not_publishing` that is no list of workflow files
- **WHEN** rest mode leaves it for a person, with a reason longer than 300 characters
- **THEN** the state of the run and its report have the reason to its end

#### Scenario: the user says that a workflow does not publish

- **GIVEN** `not_publishing` names the workflow, and its test only searches `scripts/build.sh`, which has `gh release create`
- **WHEN** the close stage asks whether the merge publishes
- **THEN** the merge goes on only when the change shows no sign that it lets the text run

##### Example: when not_publishing lets the merge go on

| The change, or the place | The merge |
| --- | --- |
| touches another file | goes on, and the result names the place |
| touches a changelog that names `scripts/build.sh` | goes on |
| makes the test run `scripts/build.sh`, whose line with `gh release` stays the same | stops, and names the test |
| edits `scripts/build.sh` | stops, and names it |
| makes another script lead to `scripts/build.sh`, or no longer lead there | stops, and names that script |
| edits the workflow | stops, and names it |
| makes a test run `build.sh` that the workflow runs in a loop, or the `Makefile` | stops, and names that file |
| touches none of these files, and the default branch got another text of the test since the change began | goes on, and the result names the place |
| edits `lint.sh` in the folder `scripts/ci`, where the place is `release.sh` | stops, and names `lint.sh` |
| takes away `up/action.yml`, so that `up/action.yaml` is used | stops, and names it |
| the workflow uses an action that is not in the repository | stops |
| the workflow calls one of another repository | goes on, and the result names it |
| the list names another workflow | stops |

##### Example: a change of the mode only

- **GIVEN** the change makes `scripts/build.sh` executable and edits nothing
- **WHEN** the close stage asks whether the merge publishes
- **THEN** it stops, and names `scripts/build.sh`

##### Example: when the reason speaks of not_publishing

| The stop | The reason |
| --- | --- |
| for a place that the change does not touch | says that a person who has looked can name the workflow, and in which file |
| for something that cannot be read | does not speak of it |
| for a place in a script that the change edits | does not speak of it |
| for a workflow that is named already | does not speak of it |
