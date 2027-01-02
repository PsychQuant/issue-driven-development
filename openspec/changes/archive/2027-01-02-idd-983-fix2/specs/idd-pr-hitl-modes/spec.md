## MODIFIED Requirements

### Requirement: Text that names a publishing command counts wherever it stands

Whether a merge, or a push to the default branch, publishes SHALL be decided by `scripts/lib/workflows.py` over two commits: the tip of the default branch and the commit that is to be merged or pushed. It SHALL look for the commands of its list in the workflows that run on such a push, and on from there, up to five calls deep, in the local workflows and actions that such a file uses as `./<path>`, and in the local scripts (below `scripts/`, `bin/`, `tools/` or `.github/`) whose path from the top of the repository, in letters, digits, `_`, `.`, `-` and `/` only, stands in it at the beginning of a line or after a space, `;`, `&`, `|` or `(`, with or without `./`. What is reached in another way is not searched, for a workflow that `not_publishing` names as for any other: a script by a path in quotes, after `=` (`VAR=path`), with a variable or from another folder, or by a loop, `make` or an npm script; and the action at the top of the repository (`uses: ./`). The close stage SHALL ask it on the PR path and on the direct-commit path, and rest mode SHALL ask it before it takes an open pull request over.

Such text SHALL count wherever it stands: also in a comment, in an `echo` that only prints it, and in a script that is named and not run. What a shell, YAML or Python takes for a comment differs between their versions, and a command that is taken for a comment would be published without anyone having looked.

The reason of a stop SHALL name every place: the file, every line of it where the text begins, the text, and the files through which the workflow leads there. In a folder that is named, the place is the file whose name has the text, and no line. The reason SHALL say so of a place that only the tip of the default branch has. Rest mode SHALL keep the whole reason, of a pull request that it leaves for a person and of an issue that stopped for it, and SHALL print it whole in its report.

`not_publishing` is an optional list of workflow files in the user's own untracked `.claude/.idd/local.json` of the main working tree (capability `local-ci-gate`, requirement "One check decides whether the config file may supply a command"). An entry is a person's statement that this workflow does not publish as it stands. A place of a workflow that the list names SHALL NOT stop the merge or the push, except in these three cases, a closed list:

- what was found cannot be read: an action that is not in the repository, or calls nested too deep
- the change touches the workflow file, a file on the way from it to the text that was found, or what defines the task that the text names: any `package.json` for a text that begins with `npm run`, `yarn` or `pnpm`, and any makefile (`Makefile`, `makefile`, `GNUmakefile`) for one that begins with `make`
- the change touches a file that names the workflow file or a file on the way, in its text before or after the change; a Markdown file (`.md`) is passed over, because a changelog that once named the script would stop every change

The change touches a file when it adds it, takes it away, or gives it another text or another mode. On the way are the file that holds the text, every file from which that one is reached, and a script or an action that the file with the text leads to and whose path has the text, as in `bash scripts/release.sh`. Of a folder that is reached, and of the folder of an action, every file in it is on the way. A file names another one when the name of that one, or of its folder on the way, stands in it as a whole word: `build.sh` does not stand in `rebuild.sh` or `build.sh.bak`, and a name without a dot counts only after a `/`.

What the change does to a file SHALL be read from the commit where it left the default branch, which in rest mode can be older than the tip. Nothing else is seen, and `references/config-protocol.md` SHALL say so to the user. For instance, these are not seen:

- a file that does not lead to the text and only decides whether it runs, or what a script on the way does: one that a script sources or reads, a check that runs before, another script that is called
- what a name stands for that was found, when it is none of the tasks above: a target of `just`, `task` or `rake`, or a task that an option separates from its tool (`make -C web publish`)
- a name that is put together from parts, code in a Markdown file, a third file that the change does not touch, and anything outside the repository

The reason SHALL advise a person who has looked there to name the workflow when that would take at least one place off; it SHALL then give the full path of the file that is read, and say that a run does not do it by itself. Where the main working tree cannot be told, where the file is not accepted, and where the value is no such list, nothing SHALL be taken off: the reason SHALL say why, before it names the places, and SHALL NOT advise to name a workflow. A file that is not there yet is none of these. For a place of a named workflow that counts all the same, the reason SHALL say that it cannot be read, or which file the change touches. What was taken off SHALL be in the result of the merge or the push as `not_publishing`, every place of it, and in the run report. `idd-all` SHALL NOT write the field itself.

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
| `npm publish` in a script that `scripts/ci.sh` names, whose text begins like the list of a folder that git prints | yes |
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

##### Example: the reason of an issue in rest mode

- **GIVEN** an issue of a rest run whose close stage stopped for such a workflow, with a reason longer than 300 characters
- **WHEN** `rest-queue.py record` is given that reason, and then `report` runs
- **THEN** the recorded reason and the report have it to its end

#### Scenario: the user says that a workflow does not publish

- **GIVEN** `not_publishing` names the workflow, and its test only searches `scripts/build.sh`, which has `gh release create`
- **WHEN** the close stage asks whether the merge publishes
- **THEN** the merge goes on only when the change touches none of the files of the closed list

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
| takes `build.sh` off the list of what such a loop leaves out, or takes that list away | stops, and names the list |
| makes the `Makefile` call the test, or another file name the workflow | stops, and names that file |
| touches a file with `rebuild.sh` and `build.sh.bak` in it | goes on |
| touches a file with the word `build` in it, where the script is `bin/build` | goes on; with `bin/build` in it, stops, and names it |
| edits `package.json`, where the place is `npm run release:check` | stops, and names it |
| edits the `Makefile`, where the place is `make release-check` | stops, and names it |
| edits `scripts/release.sh`, where the place is that name in the workflow | stops, and names it |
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

##### Example: when the reason advises to name the workflow

| The stop | The reason |
| --- | --- |
| for a place that the change does not touch | says that a person who has looked can name the workflow, and in which file |
| for something that cannot be read | does not advise it |
| for a place in a script that the change edits | does not advise it |
| for a workflow that is named already | does not advise it, and says which file the change touches, or that the place cannot be read |
| and the list is in a file that git tracks, or is no list of workflow files | does not advise it, and says why the list was not read |
