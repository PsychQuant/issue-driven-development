## MODIFIED Requirements

### Requirement: A cloud run ends at verified

In a cloud session `/idd-all #N` SHALL behave as if `--review` was given: it pushes its branch, opens the pull request, stops at verified and says that it never merges or closes there. `close-stage.py init` SHALL record every cloud run with review on, whatever `--review` says. `close-stage.py run`, `confirm-close`, `delete-branch` and `push` SHALL exit 3 in a cloud session with the reason, before they read GitHub or write anything, and `settle-merge` SHALL do so when a result is there that may record a merge.

A cloud run that ends in any way before Phase 5 pushed SHALL keep its commits with one shared step, `scripts/keep-commits.sh`: it pushes the branch of the issue and opens no pull request itself. `scripts/deliver.py stop` calls it and then opens the draft pull request with the receipt (capability `idd-run-receipt`, #903); when that fails, the commits are on origin all the same. The step SHALL also run once when implement is done and before verify, with `--security unverified`, so that the commits outlive a container that is recycled meanwhile; a refusal there is printed and does not stop verify. It SHALL find that nothing has to be kept only when origin itself says that it has the branch at its present commit, or that the commit is in its default branch; a tracking ref is no proof, and when origin does not answer it pushes. This holds for an abort in Phase 2 or 3, a stop in Phase 4, a CI gate that did not pass in Phase 4.5, the meeting unwind with its manifest commit, and a stop of Phase 5 before its push. A run whose branch setup made no branch, because the issue was a meeting then, has no commits: the step SHALL say so, push nothing and exit 0, whatever branch is checked out or named, because that branch is the user's. When a finding it stops on is a security finding, or the step is not told whether one is, it SHALL NOT push and SHALL say that the commits exist only in the container: they may hold a secret. Before it pushes, it SHALL also pass the checks of requirement "A cloud push sends only the branch, to the repository, after every commit it adds was read"; a doubt there SHALL be withheld as a security finding is. After a security finding or such a doubt it SHALL record in the git configuration of the clone that the branch is withheld, and while that record is there it and Phase 5's own push SHALL refuse every push of the branch, whatever its history is by then. Only two things clear the record: the gate of the close stage answers `settled` for the present commit (clean, not degraded, nothing for a person to settle), or the person says that the commits may be published. Because a cloud verify is degraded, in a cloud session only the person clears it. Outside a cloud session the step does nothing and prints nothing.

In a cloud session the answer 3 of the local CI gate (no command configured) SHALL be treated like 10 (remote), attended or not: the run pushes and opens its pull request, the remote CI decides, and the report says so. A new container never holds the untracked file that names the command.

#### Scenario: the review flag was lost

- **WHEN** `close-stage.py init --review no` runs in a cloud session
- **THEN** the run state has review on, and stderr says so

##### Example: a cloud run is recorded with review and cannot merge

| `close-stage.py` in a cloud session | result |
| --- | --- |
| `init --review no` | exit 0; the run state has `review: true` |
| `run` | exit 3, `stopped`; no result is written |
| `confirm-close` | exit 3, `not_confirmed` |
| `delete-branch` | exit 3, `skipped` |
| `push` | exit 3 |
| `settle-merge`, no result there | exit 0, `none` |
| `settle-merge`, a result that records a merge | exit 3, `unsettled` |

- **GIVEN** a cloud session
- **WHEN** the command of the row runs
- **THEN** it ends as the row says, with the reason when it exits 3, and GitHub was not asked

##### Example: a cloud run ends with an open pull request at verified

- **GIVEN** an attended cloud session, `pr_policy: never`, issue #7 with a Simple diagnosis, and a `gh` that refuses GraphQL
- **WHEN** the bash blocks of `idd-all` run in their order from Step 0.2 to Phase 6, each in a shell of its own, with a commit in Phase 3 and a clean Claude-only report in Phase 4
- **THEN** the branch is on origin, one pull request from it onto the default branch is open and says that the run never merges or closes and that verify was Claude-only, the issue is open, the default branch did not move, and no call was refused

##### Example: a fresh container without a CI command still ends with a pull request

- **GIVEN** an unattended cloud session in a clone without `.claude/.idd/local.json`
- **WHEN** the bash blocks of `idd-all` run in their order, with a commit in Phase 3 and a clean report in Phase 4
- **THEN** Phase 4.5 says that no command is configured and that the remote CI decides, the commit is on origin, and one pull request is open

##### Example: every early stop of a cloud run keeps its commits

| the run ends | branch on origin, cloud | branch on origin, local |
| --- | --- | --- |
| implement is done, verify not started | yes | no |
| Phase 4, the issue became a meeting | yes | no |
| Phase 4.5, the command fails or the gate cannot run | yes | yes: both get a draft pull request |
| Phase 5, the issue became a meeting or its comments cannot be read | yes | no |
| the meeting unwind, with its manifest commit | yes | no |
| a security finding, or the step was not told | no; the line says where the commits are | no |
| the run made no branch, and the user has `idd/7-x` checked out | no; the line says that the run made no branch | no |

- **GIVEN** a branch `idd/7-x` with a commit that was not pushed
- **WHEN** the run ends as the row says
- **THEN** the branch is on origin or not as the row says, and the block opens no pull request except where the row names one

##### Example: a withheld branch stays withheld until a complete clean verify or the person clears it

| after the branch was withheld for a security finding | result |
| --- | --- |
| an early stop that says `no` or `unverified`, also after the commit was amended | not pushed |
| Phase 5 without a new report, with a clean but degraded one, or with a complete one of an older commit | not pushed, no pull request |
| Phase 5 with a complete clean report of the present commit | pushed, one pull request; the record is gone |
| the step, told that the person approved | pushed |

- **GIVEN** the state of the row in a cloud session
- **WHEN** the step or Phase 5 runs
- **THEN** it ends as the row says

---

### Requirement: A cloud push sends only the branch, to the repository, after every commit it adds was read

In a cloud session every push of the run's commits (Phase 5's, and that of `scripts/keep-commits.sh` after an early stop) SHALL be made by `scripts/publish-gate.sh`, and only its exit 0 SHALL be a push; any other code SHALL leave the commits local. The gate SHALL check, in this order, and stop at the first that fails: the session's hold (a `security` hold stops whatever is approved; a `show-first` hold stops an unattended run, and an attended one unless the commit and the pull request text were approved); the branch's withheld record (only an approval of that commit releases it); origin, through `idd_cloud_origin_check`, whose every fetch and push URL, as git will use it after `insteadOf`, SHALL go to `github.com` or the session's git proxy (`127.0.0.1`, `localhost`) and end in the repository (`.git` and case ignored), a local path SHALL be refused, and its reason SHALL NOT print the URL; the default branch, confirmed by GitHub and by origin, where anything that cannot be read stops (exit 2) and no tracking ref is guessed; every commit from the merge-base of that branch and the frozen commit, through `idd_cloud_commit_doubts`; the pull request title and body, through the privacy line. The commit check SHALL read each commit, and of a merge commit what differs from every parent (what one parent has is in a commit of the range or on origin already, so the default branch that a run merged is not read as its own; #903): the messages and the added lines through the privacy line (`doubt: secret:` for a credential), and as doubts a binary file, a Git LFS pointer, a submodule (mode 160000 in the raw difference, `--submodule=short --ignore-submodules=none` where diff text is read), a path below `.github/` (read separated by NUL, so that no quoted name slips past; a list that cannot be read is a doubt), and an author or committer whose address is not exactly the session's git identity, the session's own `<id>+<login>@users.noreply.github.com`, or `noreply@github.com`; the address `noreply@anthropic.com` in a `Co-Authored-By:` line of a message is no doubt, and the rest of that line is read; the repository's diff drivers SHALL NOT hide a line. A doubt SHALL record the branch as withheld and print its lines. `--person-approved` SHALL name the commit the person was shown, and SHALL release only that commit: a later tip is checked and shown again. A credential in the commits or in the pull request text SHALL NOT be released by any approval. `--shown` SHALL be `idd_cloud_shown_sum` of the title file and the body file, so that a doubt in the title is released only when the title was shown. In `keep-commits.sh` an approval SHALL count only when it names the present tip, and SHALL NOT lift `--security yes`. The gate SHALL push the frozen commit as `SHA:refs/heads/BRANCH`, never the moving branch, with no tag, whatever `push.followTags` says, and no submodule. Phase 5 SHALL run `pr-check` on the final title and body before the push; when it asks, the run SHALL push only after the person agreed to that reason and that text, and without an answer SHALL NOT push. Outside a cloud session the gate SHALL refuse (exit 64); Phase 5's local push SHALL keep `--no-follow-tags --recurse-submodules=no`.

#### Scenario: a later commit removes what an earlier one added

- **WHEN** one commit adds a local path and a later commit of the same branch removes it
- **THEN** the check names the line, since the earlier commit would be pushed too

##### Example: what the commit check reads

| The range adds | Doubt |
| --- | --- |
| a plain commit by the session's identity | no; an `identity:` line names it |
| a line a later commit removes again | yes, the line |
| a line only a merge commit adds | yes |
| a file the default branch brought in with a merge | no |
| `<noreply@anthropic.com>` in a `Co-Authored-By:` line of a message | no |
| a message line that starts with a dash and holds a home path | yes |
| a binary file | yes: its content is not shown |
| a line hidden by a diff driver of the repository | yes: the driver is not used |
| a file below `.github/` | yes: it runs in CI once pushed |
| a gitlink (mode 160000) | yes: a submodule |
| a commit by another email address | yes |
| a commit by the session's own `<id>+<login>@users.noreply.github.com`, or by `noreply@github.com` | no |
| a commit by another account's noreply address, or an address that only contains `noreply` | yes |
| a file below `.github/` whose name git would quote | yes |
| a file `.githubx` | no |

##### Example: where a push may go

| origin URL | push URL | Result |
| --- | --- | --- |
| `https://github.com/o/r.git` | — | goes on |
| `https://github.com/O/R/` | — | goes on |
| the scp form on `github.com` | — | goes on |
| the session's proxy on `127.0.0.1`, or `localhost`, with the path `/git/o/r` | — | goes on |
| a local path or `file://` URL | — | stops |
| `https://gitlab.com/o/r` or `https://github.com.example/o/r` | — | stops |
| `https://github.com/o/other` | — | stops |
| `https://github.com/o/r` | another host, or a local path | stops |
| `:o/r` or `o/r` | — | stops |
| `https://github.com/o/r`, rewritten by `insteadOf` to another host | — | stops |

##### Example: a doubt in the commits withholds the push

| State | Result |
| --- | --- |
| a commit adds a home path | `keep-commits.sh` exit 3, not pushed, the line printed |
| the same, the step again with `unverified` | exit 3, still withheld |
| the same, Phase 5 | exit 1, not pushed, no pull request |
| `--person-approved yes` | exit 3: an approval names a commit |
| `--security yes` with an approval of the tip | exit 3, not pushed, the hold is `security` |
| no security answer, an approval of another commit | exit 3, not pushed: the approval does not count |
| the person approved this tip | pushed |
| then Phase 5 without the approval | not pushed again: the gate asks |
| then Phase 5 with the approval of this commit | pushed, one pull request |
| then a commit that adds another home path, Phase 5 with the old approval | not pushed |
| locally, `--check` | exit 0, nothing read |
| origin names another repository | exit 3, says so; Phase 5 stops too |
| origin cannot be read | exit 3, nothing pushed |
| `push.followTags` set and an annotated tag on the commit | the branch is pushed, the tag is not, by the step and by Phase 5 |

##### Example: what the publish gate lets out

| State | Result |
| --- | --- |
| two commits, the gate given the first | the first is on origin, not the later tip |
| outside a cloud session | exit 64 |
| an orphan branch (no merge-base) holding a token | exit 2, nothing pushed; through Phase 5 too, with no pull request |
| a token in a commit, approved | exit 3, nothing pushed |
| the default branch cannot be confirmed | exit 2, nothing pushed |
| a security hold, approved | exit 3, nothing pushed |
| a show-first hold, unattended | exit 3 |
| a show-first hold, attended, not approved | exit 3 |
| a show-first hold, attended, this commit approved | pushed |
| a privacy doubt in the pull request text | exit 3; `--shown` of the body alone: exit 3; `--shown` of the title and the body: allowed |
| a privacy line in the title, `--shown` of the body alone | exit 3 |
| `pr-check` asks (an owner in CODEOWNERS for a changed path), unattended, Phase 5 | nothing pushed, no pull request |

---
