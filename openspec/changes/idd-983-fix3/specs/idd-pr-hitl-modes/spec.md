## MODIFIED Requirements

### Requirement: Clean verify leads to merge and close

After verify, `idd-all` SHALL ask the verify gate whether the latest verify round is clean. When the gate reports `clean` (for a run with a stop mode: when requirement "A configured stop mode decides when the fix loop stops and whether the run merges" allows the merge), the path is `PR`, and every merge guardrail passes, `idd-all` SHALL squash-merge the PR, fetch the remote default branch, and invoke `/idd-close #<N>` with the orchestrated directive, without asking the user first. When the path is `direct-commit`, the push-then-close behaviour of the requirement "Direct-commit path stays on current branch and skips PR" applies. `idd-all` SHALL NOT merge or close when the run carries `--review`, when it runs with `--in-chain`, or when the issue type is `meeting`. Every check that guards the merge or the push SHALL run in the same process as the merge or the push, and the run's flags SHALL be read from a run-state record written when the mode is resolved, not from shell state or the model's memory. Every value in that record SHALL be given explicitly when it is written (a lost value is an error, never a default that allows merging); a missing or foreign record, or one more than 24 hours old, SHALL stop the close stage. The age is measured from the last verify round the record holds, or from the record's creation when it holds none, so that a long run is not stopped by its own length. A run without a stop mode, which has two rounds at most, SHALL also stop when its record was created more than 7 days ago. The age SHALL be checked when the close stage starts and again right before the merge or the push. What happened after the run began is read from the record's creation, whatever its age. The close stage SHALL also stop when the run was downgraded from the PR path (a missing ralph-loop), when the issue's author or the last editor of its body lacks write access to the repository, when the fetch or push URL of the clone's `origin` is not `github.com/<repo>`, and when a workflow publishes on a push to the default branch; requirement "Text that names a publishing command counts wherever it stands" decides that, and when the user's `not_publishing` takes a workflow off. Publishing detection is a named limit (maintainer decision after verify round 7): it reads the workflow files, and the local actions and scripts that they name, for a list of known publishing steps and treats a trigger it cannot read as publishing, so a release path that is not on the list (a `make` target with another name, `rsync`, a remote action, a script at the repository root) is not detected and the merge publishes. A repository whose merges publish in such a way SHALL be run with `--review`.

#### Scenario: Clean verify on the PR path

- **GIVEN** resolved path is `PR`
- **AND** the verify gate reports `clean` and all merge guardrails pass
- **WHEN** the close stage runs
- **THEN** `idd-all` runs `gh pr merge <P> --squash` with a subject and body it composed, runs `git fetch`, invokes `/idd-close #<N>` with the orchestrated directive, and the run report starts with `Done:`

#### Scenario: Only follow-up findings remain

- **GIVEN** the latest verify round says PASS and has 0 Blocking, 0 In-scope fix, and 2 Follow-up findings
- **WHEN** the verify gate runs
- **THEN** it reports `clean`, the two follow-up issues are filed as before, and the run proceeds to merge and close

#### Scenario: Review flag keeps the run at verified

- **GIVEN** the run carries `--review`
- **AND** the verify gate reports `clean`
- **WHEN** Phase 6 runs
- **THEN** `idd-all` neither merges nor closes, and the report uses the "awaiting human acceptance" wording

#### Scenario: Chain context never merges or closes

- **GIVEN** the run carries `--in-chain`
- **WHEN** verify completes clean
- **THEN** `idd-all` neither merges nor closes, leaving the cluster PR to `/idd-all-chain`

#### Scenario: A run without a stop mode that waited for a person

- **GIVEN** a run without a stop mode whose second verify round was recorded 30 hours after the run began
- **WHEN** the close stage runs 2 hours after that round
- **THEN** it does not stop for age

##### Example: the age of a run

| Stop mode | Created | Last verify round | Result |
| --- | --- | --- | --- |
| none | 30 hours ago | 2 hours ago | not stopped for age |
| none | 30 hours ago | 26 hours ago | stopped: older than 24 hours |
| none | 30 hours ago | none recorded | stopped: older than 24 hours |
| none | 170 hours ago | 2 hours ago | stopped: older than 7 days |
| none | 2 hours ago | reaches 24 hours during the CI wait | stopped: older than 24 hours |
| `exhaustive-all` | 30 hours ago | 2 hours ago | not stopped for age |
| `exhaustive-all` | 30 hours ago | 26 hours ago | stopped: older than 24 hours |

#### Scenario: A stop-mode run is not stopped by its own length

- **GIVEN** a run with stop mode `exhaustive-all` whose run-state record was created 30 hours ago
- **AND** the record's last verify round was written 2 hours ago and the gate reports `clean`
- **WHEN** the close stage reads the record
- **THEN** the record's age is 2 hours and the close stage does not stop for age


### Requirement: Text that names a publishing command counts wherever it stands

Whether a merge, or a push to the default branch, publishes SHALL be decided by `scripts/lib/workflows.py` over two commits: the tip of the default branch and the commit that is to be merged or pushed. It SHALL look for the commands of its list in the workflows that run on such a push, and on from there, up to five calls deep, in the local workflows and actions that such a file uses as `./<path>`, and in the local scripts (below `scripts/`, `bin/`, `tools/` or `.github/`) whose path from the top of the repository, in letters, digits, `_`, `.`, `-` and `/` only, stands in it at the beginning of a line or after a space, `;`, `&`, `|` or `(`, with or without `./`. What is reached in another way is not searched, for a workflow that `not_publishing` names as for any other: a script by a path in quotes, after `=` (`VAR=path`), with a variable, from another folder, through a symbolic link, or with `.`, `..` or an empty part in the path; a script that is not in the commit; one that a loop, `make` or an npm script calls; and the action at the top of the repository (`uses: ./`). Of a folder that is named, the names in it are searched, and no file in it is opened for that. The close stage SHALL ask it on the PR path and on the direct-commit path, and rest mode SHALL ask it before it takes an open pull request over.

Such text SHALL count wherever it stands: also in a comment, in an `echo` that only prints it, and in a script that is named and not run. What a shell, YAML or Python takes for a comment differs between their versions, and a command that is taken for a comment would be published without anyone having looked. To tell a comment or a printed string from a command needs a parser for each language, and `not_publishing` is the way out; that is a choice of Claude, made for #983 under the maintainer's general consent of 2027-01-02, and it can be changed.

The reason of a stop SHALL name every place: the file, every line of it where the text begins, the text, and the files through which the workflow leads there. In a folder that is named, the place is the file whose name has the text, and no line. The reason SHALL say so of a place that only the tip of the default branch has. Rest mode SHALL keep the whole reason, of a pull request that it leaves for a person and of an issue that stopped for it, and SHALL print it whole in its report.

`not_publishing` is an optional list in the user's own untracked `.claude/.idd/local.json` of the main working tree (capability `local-ci-gate`, requirement "One check decides whether the config file may supply a command"). An entry is a file below `.github/workflows`, as the reason of a stop names it, and it is a person's statement that this workflow does not publish as it stands. A place of a workflow that the list names SHALL NOT stop the merge or the push, except in these three cases, a closed list:

- what was found cannot be read: an action that is not in the repository, or calls nested too deep
- the change touches the workflow file, or another file that the search opened on its way from it in one of the two commits; to touch is to add the file, to take it away, or to give it another text or another mode
- the change adds a line with text of the list, in any file but a Markdown file (`.md`): a changelog that names a command would stop every change

What the change does SHALL be read as `git diff` shows it from the commit where it left the default branch, which in rest mode can be older than the tip; a renamed file is one taken away and one added. Nothing else SHALL be looked at, and `references/config-protocol.md` SHALL say so to the user: a change goes on that publishes in a way that is not on the list, or that only makes a command run that is there already, through a file that the search did not open, for instance with a call of a script that published before.

The reason SHALL advise a person who has looked there to name the workflow when that would take at least one place off; it SHALL then give the full path of the file that is read, and say that a run does not do it by itself. When that file is the copy in a clone that IDD made below `.claude/worktrees/`, the reason SHALL name the file of the main working tree as well, because the clone of the next issue gets its copy from there. Where the main working tree cannot be told, where the file is not accepted, and where the value is no such list, nothing SHALL be taken off: the reason SHALL say why, before it names the places, and SHALL NOT advise to name a workflow. A file that is not there yet is none of these. For a place of a named workflow that counts all the same, the reason SHALL say that it cannot be read, which file the change touches, or which text it adds to which file. What was taken off SHALL be in the result of the merge or the push as `not_publishing`, every place of it, and in the run report. `idd-all` SHALL NOT write the field itself.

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
- **THEN** the merge goes on only when none of the three cases of the closed list holds

##### Example: when not_publishing lets the merge go on

| The change, or the place | The merge |
| --- | --- |
| touches a file that the search did not open, and adds no such text | goes on, and the result names the place |
| edits the workflow, or `scripts/build.sh` | stops, and names the file |
| makes the test run `scripts/build.sh`, whose line with `gh release` stays the same | stops, and names the test |
| edits a script that the workflow calls and that has no such text | stops, and names it |
| brings a script that the workflow names and that was not there | stops, and names it |
| takes away `up/action.yml`, so that `up/action.yaml` is used | stops, and names it |
| adds `npm publish` to the script of the step `./release.sh --check`, `bash ci/release.sh --check` or `bash './scripts/release.sh' --check` | stops, and names the script |
| adds it to `package.json`, and the step is `npm run release:check`, `npm run-script deploy`, `yarn run deploy --dry-run` or `yarn workspace web deploy` | stops, and names `package.json` |
| adds it to the makefile, and the step is `make release-check`, `make build deploy` or `make -C web publish` | stops, and names the makefile |
| adds it to a test that the workflow runs in a loop, to another script in the folder `scripts/ci` whose scripts a step runs, or to `run.js` of an action | stops, and names that file |
| adds it in a comment of a file that the search did not open | stops, and names that file |
| adds it to a changelog (`CHANGELOG.md`) | goes on |
| takes a line with it away from a file that the search did not open | goes on |
| adds `bash scripts/build.sh` to a test that the workflow runs in a loop, or takes `build.sh` off the list of what such a loop leaves out | goes on: this is not seen |
| touches none of these files, and the default branch got another text of the test since the change began | goes on, and the result names the place |
| the workflow uses an action that is not in the repository | stops |
| the workflow calls one of another repository | goes on, and the result names it |
| the list names another workflow | stops |
| the list names the workflow and `.github/workflows/README.md`, which has the word `publish` | goes on, and the result names both |

##### Example: a change of the mode only

- **GIVEN** the change makes `scripts/build.sh` executable and edits nothing
- **WHEN** the close stage asks whether the merge publishes
- **THEN** it stops, and names `scripts/build.sh`

##### Example: when the reason advises to name the workflow

| The stop | The reason |
| --- | --- |
| of a change that touches no file the search opened, and adds no such text | says that a person who has looked can name the workflow, and in which file |
| for something that cannot be read | does not advise it |
| of a change that edits a file the search opened, or adds such text | does not advise it |
| for a workflow that is named already | does not advise it, and says which file the change touches, which text it adds to which file, or that the place cannot be read |
| in a clone below `.claude/worktrees/` of the main working tree | names the file of the clone, and that of the main working tree |
| and the list is in a file that git tracks, or is no list of workflow files | does not advise it, and says why the list was not read |
