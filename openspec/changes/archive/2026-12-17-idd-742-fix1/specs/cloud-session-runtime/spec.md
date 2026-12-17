## MODIFIED Requirements

### Requirement: A lost answer stops a cloud run

A bash block of `idd-all` SHALL stop, and not go on with a guess, when the shell state it depends on was lost or GitHub did not answer: Step 0.5 without the path, the default branch or the issue title, Step 0.6 without the mode or without the default branch it would return to, Phase 3a without the mode, Step 5.5 of `idd-implement` without an answer to whether its caller opens the pull request, and Phase 5 without the path, a branch of the issue, the default branch or the login of the session. Step 0.5 SHALL print the branch it made or took. In a cloud session Phase 5 SHALL refuse the path `direct-commit`. Names that come from the repository SHALL enter a request encoded and a `jq` program as values. In a cloud session Step 0.6 SHALL NOT degrade an unattended run without the ralph-loop plugin to direct-commit: it removes the branch it made and stops, with the install command. Where Spectra's command (`spectra` or `spxa`) is missing, the spec preflight SHALL give its usual answer, `install-spectra`: an unattended run stops there, and an attended run may install `spxa` with npm as the spec contract states. In a cloud session with write access Step 0.35 SHALL say so beforehand, as a warning.

#### Scenario: GitHub answers with an error

- **WHEN** the request for the issue title fails and `gh api` prints the error body on stdout
- **THEN** Step 0.5 stops, and no branch is named after that text

##### Example: a step that lost its state or GitHub's answer stops

| block | what is missing | result |
| --- | --- | --- |
| Step 0.5 | the default branch, or the issue title | stops; no branch is made |
| Step 0.6, cloud | the ralph-loop plugin | stops; back on the default branch, the empty branch removed |
| Step 0.6, local | the ralph-loop plugin | degrades to `(direct-commit, attended)` |
| Step 0.6 | the ralph-loop plugin, and the default branch cannot be read | stops; does not degrade |
| Step 0.6 | the path | stops |
| Step 0.6 | the ralph-loop plugin, and the name of the issue's branch while it is checked out | stops; does not degrade |
| Step 0.5, making the branch | the path | stops; no branch is made and the block does not end with 0 |
| Phase 3a | the path or the interaction | stops; `idd-implement` is not called |
| Step 5.5 of `idd-implement` | whether the arguments hold `--pr-by-caller` | stops; nothing is pushed |
| Phase 5 | the path | stops; says that nothing was pushed |
| Phase 5 | the branch: empty, or the default branch with commits on it | stops; the default branch on origin did not move |
| Phase 5, cloud | nothing: the path is `direct-commit` | stops |
| Phase 5 | the login of the session (`GET user` fails) | stops; no second pull request |
| Phase 5 | the default branch cannot be read | stops; no pull request |

- **GIVEN** the state of the row
- **WHEN** the block runs
- **THEN** it ends as the row says

##### Example: without Spectra the run stops with the contract's message

- **GIVEN** a cloud session, write access to the repository, and no `spectra` on the PATH
- **WHEN** the preflight block of the spec wrapper and that of `idd-all` run
- **THEN** both print `install-spectra` and the contract's message, not that the permission could not be read

##### Example: a cloud run without Spectra says at Step 0 where it will stop

- **GIVEN** a cloud session without the `spectra` command
- **WHEN** Step 0.35 runs for a repository you can write to, and for one you cannot
- **THEN** the first prints that an unattended run will diagnose the issue and then stop at the spec stage and that an attended run with Node.js 22.14 or newer and npm can install the command, without naming `brew`, and goes on; the second prints nothing


<!-- @trace
source: idd-416-fix3
updated: 2026-12-17
code:
  - plugins/issue-driven-dev/references/claude-code-remote-tools.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/lib/gh_egress_rest.py
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/gh-rest.sh
  - plugins/issue-driven-dev/scripts/lib/gh_rest.py
  - plugins/issue-driven-dev/scripts/keep-commits.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh
  - plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-rest/test.sh
  - plugins/issue-driven-dev/scripts/tests/cloud-session/fake-gh.py
-->
