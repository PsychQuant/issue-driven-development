## MODIFIED Requirements

### Requirement: Scripts read GitHub with one REST helper

`check-existing-work.sh`, `check-closed-without-summary.sh`, `process-attachments.sh` and `idd-worktree.sh` SHALL read issues, pull requests and repositories through `scripts/lib/gh-rest.sh`, and through `gh api` for what it does not offer. The close stage and rest mode keep `scripts/lib/ghread.py`, whose process runner the helper uses. The helper SHALL only read. It SHALL return the field names and shapes of `gh … --json`, SHALL read every page up to `--limit`, SHALL give every comment for `comments`, SHALL leave pull requests out of issue lists, SHALL refuse a pull request in `issue-view` unless `--allow-pr` is given, which `check-closed-without-summary.sh --issue` does so that a merged one keeps its answer (state `MERGED`, exit 2), SHALL name the repository's host to `gh` by the rule of the requirement "Issue writes pass the gates and leave over REST", SHALL read the comments of several issues side by side, at most eight at a time, and SHALL exit 2 for a wrong call, 1 when GitHub could not be read, with a `hint:` line when the cloud session has no access to the repository.

#### Scenario: a repository that is not attached to the session

- **WHEN** GitHub answers that access to the repository is not enabled for the session
- **THEN** the helper exits 1 and its stderr has a `hint:` line that says to attach the repository

##### Example: REST answers in the shape of gh --json

- **GIVEN** pull requests whose REST data has `head.ref` `idd/42-x`, `created_at` and a null `merged_at`, an issue with 150 comments, and two closed pull requests of which one was merged
- **WHEN** `pr-list`, `issue-view --json comments` and `pr-list --state merged` run
- **THEN** the first has `headRefName`, `createdAt` and `mergedAt`, the second 150 comments from two pages, the third only the merged pull request

##### Example: a pull request is not an issue

- **GIVEN** number 12, a merged pull request
- **WHEN** `issue-view 12` runs with `--json number,state` or with `--json comments`
- **THEN** it exits 1 and says that #12 is a pull request; with `--allow-pr` its state is `MERGED`

### Requirement: Nothing on the path of a cloud run needs GraphQL

Every GitHub call that `/idd-all #N` makes in a cloud session from its own bash blocks, from the spec wrapper's blocks and from the plugin's scripts SHALL be a REST call to a repository of the session. In the other skills of the path (`idd-issue`, `idd-diagnose`, `idd-plan`, `idd-implement`, `idd-verify`, `idd-update`, `idd-clarify`) and in `idd-list` the porcelain stays as it is: each SHALL carry one runtime note that points to `references/claude-code-remote-tools.md`, and that reference SHALL map every porcelain form, and every field, that their bash blocks use. The helpers of the close stage SHALL refuse a `gh` call that needs GraphQL in a cloud session before it is sent, with that reason.

`close-stage.py gate` SHALL read whether the verify report is hidden from the `minimized` field of the comment REST returns when it runs in a cloud session, and from GraphQL otherwise. An answer without that field SHALL make the result `unparseable`.

#### Scenario: a call that was not ported

- **WHEN** a bash block of `idd-all` that runs in a cloud session gains a `gh issue view` call
- **THEN** the cloud-session suite fails

##### Example: every script of the path answers over REST

- **GIVEN** a cloud session and a `gh` that answers REST and refuses porcelain, GraphQL and search with GitHub's 403
- **WHEN** the existing-work, attachment, summary, worktree and CI scripts, `gh-egress.sh` with `create`, `comment` and `edit`, and `close-stage.py` with `init`, `place`, `gate`, `next`, `rest-review` and `pr-check` run for an issue
- **THEN** each gives its usual answer, and none of their calls was refused

##### Example: a hidden verify report does not read clean

| `minimized` of the report | the gate |
| --- | --- |
| `null` | `clean` |
| `{"reason": "outdated"}` | `unparseable`, hidden on GitHub |
| the field is not there | `unparseable`, it could not tell |

- **GIVEN** a cloud session and a clean verify report
- **WHEN** `close-stage.py gate` reads it
- **THEN** it answers as the row says

##### Example: the skills and the reference agree

- **GIVEN** the skills, the spec wrapper, the reference, `gh_rest.py` and `gh_egress_rest.py`
- **WHEN** they are compared
- **THEN** no bash block of `idd-all` or of the spec wrapper that runs in a cloud session has porcelain; the reference maps every porcelain form and field of the other skills, and lists the fields and flags the code has; fourteen skills have the runtime note, `idd-close`, `idd-comment`, `idd-edit`, `idd-config` and `idd-reorganize` with their own blocks among them, and four the stop note
