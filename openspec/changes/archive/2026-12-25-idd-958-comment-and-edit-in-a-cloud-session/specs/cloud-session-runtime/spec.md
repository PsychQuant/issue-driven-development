## ADDED Requirements

### Requirement: idd-comment and idd-edit run in a cloud session as typed

`/idd-comment` and `/idd-edit` SHALL run in a Claude Code cloud session, typed as in a local session and without any preparation by the person (#958). What they check before a text leaves SHALL be the same in both places, and nothing SHALL be loosened: what cannot be read SHALL count as the strict answer, and a check that cannot run SHALL stop the post.

`scripts/cloud-post-prep.sh` SHALL run before anything else, from Step 0.3 of `idd-comment` and from `run-start` of `scripts/idd-edit-helper.py`. Outside a cloud session it SHALL do nothing. In a cloud session it SHALL stop, with a last line `<skill> stopped: <reason>` and before anything is posted or changed, when the session has a `security` hold (#778), when the repository is not known or cannot be read, or when the versions pinned in `scripts/requirements-egress.txt` are missing and cannot be installed; `run-start` SHALL then exit 1. The install SHALL be the one of `/idd-close` (`scripts/lib/cloud-post.sh`). For `idd-edit` the first `python3` on `PATH`, which runs the helper, SHALL be one that loads the packages; for `idd-comment` any `python3` on `PATH` SHALL do, because `gh-egress.sh` looks for one (#580). When a script of this preparation, or of the one of `/idd-close`, cannot load `scripts/lib/cloud-session.sh`, it SHALL exit 2 and SHALL NOT read that as "not a cloud session". It SHALL end with the privacy level of the repository, read over REST with the fields `viewerPermission` and `isPrivate`; a permission that is absent or cannot be read SHALL be `enforce`. A session nobody attends SHALL NOT be stopped by it: whether to go on without a person is decided elsewhere (#918).

In a cloud session a mention SHALL be checked against `repos/R/assignees`, every page of it, because the collaborators, the organization members and `users/LOGIN` cannot be read there. A login that is not in it, and any mention when it cannot be read, SHALL stop the post. The list holds logins only: a name that matches no login SHALL NOT be resolved, and the person is asked for the login.

What does not last SHALL be said. `prepare` of a `--correct` SHALL print `ARCHIVE=container-only` before the write, and say that the text from before is afterwards in the edit history on GitHub; the correction itself SHALL be made in place, as in a local session. The backup of the other modes and the Spectra bookmark of `idd-comment` SHALL be named as gone with the container. The advice to switch to another GitHub account SHALL read, in a cloud session, to run from a local session of that account.

The reopen of `/idd-close` SHALL hand its comment to `/idd-comment` in a cloud session as in a local one, so that its Step 6 updates the Current Status. It SHALL make the session ready for that comment before it reopens the issue, so that an issue is not reopened without its reason.

#### Scenario: a person comments and corrects in a new cloud session

- **WHEN** a person runs `/idd-comment #7 --type note` and then `/idd-edit … --correct` in a new cloud session
- **THEN** the packages are installed, the comment is posted, the correction is made, and no call was refused for GraphQL

##### Example: a cloud session is made ready for a comment or an edit

| session | state | `cloud-post-prep.sh` |
| --- | --- | --- |
| cloud, attended | parser missing | installs the pinned versions once, exit 0, last line `SCRUB=…` |
| cloud, attended | parser there | only `SCRUB=…`, exit 0 |
| cloud, attended, for `idd-comment` | another `python3` on `PATH` has the parser, the first one not | installs nothing, exit 0 |
| cloud, attended, for `idd-edit` | another `python3` on `PATH` has the parser, the first one not | installs into the first one; exit 1 when that fails |
| any | `scripts/lib/cloud-session.sh` is missing | exit 2, and names the file |
| cloud, attended | the install fails | exit 1, `idd-comment stopped: …` |
| cloud, attended | a `security` hold | exit 1, `idd-comment stopped: …` |
| cloud, attended | a `show-first` hold | says that every text is shown first, exit 0 |
| cloud, attended | the repository is not attached | exit 1, with the hint to attach it |
| cloud, `CLAUDE_CODE_SESSION_ATTENDED` unset, `0` or `true` | any | says that a question nobody answers is a no, exit 0 |
| local | any | silent, exit 0 |

- **GIVEN** the state of the row
- **WHEN** the script runs
- **THEN** it ends as the row says

##### Example: the privacy level of a cloud session

| repository | write access | level |
| --- | --- | --- |
| public | yes | `warn` |
| private | yes | `light` |
| public or private | no | `enforce` |
| cannot be read | not known | `enforce` |

- **GIVEN** a cloud session and the repository of the row
- **WHEN** `cloud-post-prep.sh`, or `run-start` of the helper, runs
- **THEN** it prints the level of the row, and no call was refused

##### Example: a comment is posted from a new container

- **GIVEN** a container without the packages, and a `gh` that answers REST and refuses porcelain, GraphQL and search
- **WHEN** Step 4 of `idd-comment` runs, then Step 0.3 and Step 4 again, then Step 4 for each other type
- **THEN** the first posts nothing, the others post one comment each, and no call was refused; when the install fails nothing is written

##### Example: a mention is checked against the assignees

| the comment holds | result |
| --- | --- |
| the login of someone an issue can be assigned to | posted |
| another login | not posted, and it is named |
| a login, and the list cannot be read | not posted |

- **GIVEN** a cloud session
- **WHEN** Step 4 runs
- **THEN** it ends as the row says

##### Example: every mode of idd-edit runs to its end over REST

- **GIVEN** a new container and a `gh` that refuses GraphQL
- **WHEN** the step blocks of `idd-edit` run for `--append`, `--replace`, `--prepend-note` and `--correct` of a comment, and for `--append` and `--correct` of an issue body
- **THEN** each ends with `RESULT=edited`, `ARCHIVE=container-only` is printed before the write of a `--correct`, and no call was refused

##### Example: an errata of the person's own comment is a correction

- **GIVEN** a comment by the account of the session and one by someone else
- **WHEN** `validate-target … --correct` runs for each, and then the steps of `idd-edit` for the first
- **THEN** the first answers 0 and the comment is corrected, and the second answers 4 and does not advise to switch accounts there

##### Example: a reopen in a cloud session updates the Current Status

- **GIVEN** the closed issue #7 with a Current Status that says closed
- **WHEN** the reopen block of `idd-close`, Step 4 of `idd-comment` and the write of `idd-update` run
- **THEN** the issue is open, the reason is posted once, and the Current Status is the new one; when the session cannot be made ready for the comment, the issue stays closed

### Requirement: A comment or an edit of a cloud session leaves as the person saw it

`idd_cloud_may_post FILE [SHOWN]` of `scripts/lib/cloud-session.sh` SHALL answer, before a write, what `gh-egress.sh` would answer to that text: it may be sent (exit 0, always outside a cloud session), a person has to see all of it first (exit 3, with the digest `--shown` names), or it is refused (exit 1, with the reason). It SHALL refuse a `security` hold, a credential, a scan that could not run, and, when nobody attends, every text a person would have to see. It SHALL NOT print a line of the file. `gh-egress.sh` SHALL still decide on what it sends.

`idd-comment` SHALL send a text that was refused with exit 16 or 17 only after the person saw the whole of it, unchanged and with the digest that was printed. `prepare` of the helper SHALL print that digest as `SHOWN=` with the preview, and `apply` SHALL write such a text only with `--shown` and that value; without it, or with another one, `apply` SHALL exit 2, record nothing and write nothing, so that it can be run again. A text that is refused SHALL be refused before anything is archived. The text of a `--correct` holds the backup id where its preview says that it is assigned later: the helper SHALL send it only when nothing else differs from the preview. `correct-prepare` and `correct-apply`, the same two steps without a run, SHALL print and take the digest in the same way.

`restore`, and the recovery by hand that `skills/idd-edit/SKILL.md` documents, SHALL ask the same question before they write. They replace the whole text of today, what others wrote there included: in a cloud session nobody attends they SHALL write nothing, whatever the hold and the text say.

An edit that is written only after a question SHALL be refused by `prepare` with `REASON=unattended` in a cloud session nobody attends: `--append`, `--replace`, `--prepend-note`, and a `--correct` at `enforce` or of a reply that quotes user-pasted points (#272). A question that got no answer SHALL count as a no.

#### Scenario: a session that shows its texts first

- **WHEN** the session has a `show-first` hold and a person attends it
- **THEN** a comment, an edit and a restore are written only after the person saw or read that text and agreed

##### Example: a comment the person saw is the comment that is sent

- **GIVEN** an attended cloud session with a `show-first` hold
- **WHEN** Step 4 of `idd-comment` runs, then with the printed digest and another text, then with it and the same text
- **THEN** the first two post nothing and exit 17, and the third posts the comment; with a `security` hold nothing is posted

##### Example: an edit is applied after the person saw the whole preview

| mode | `apply` | result |
| --- | --- | --- |
| `--append`, `--correct` | without `--shown` | exit 2, nothing written, archived or recorded |
| `--append`, `--correct` | `--shown` of another text | exit 2, the same |
| `--append`, `--correct` | `--shown` with the printed value | edited |
| any | a `security` hold set after the preview | refused, `REASON=egress`, nothing archived |

- **GIVEN** an attended cloud session with a `show-first` hold and a prepared edit
- **WHEN** `apply` runs as in the row
- **THEN** it ends as the row says; without a hold, a text with an email address asks the same, and a credential is refused by `prepare`

##### Example: restore and the recovery by hand ask the hold

| hold | `--shown` | result |
| --- | --- | --- |
| `security` | any | exit 4, nothing sent |
| none or `show-first`, nobody attends | none | exit 4, nothing sent, no digest |
| `show-first` | none | exit 4, nothing sent, `SHOWN=` printed, no line of the archived text |
| `show-first` | the printed value | restored |
| none, the archived text holds an email address | none | as `show-first` |
| none | none | restored |

- **GIVEN** a cloud session and an archived version
- **WHEN** `restore <backup-id>` runs as in the row
- **THEN** it ends as the row says, and the recovery by hand from a backup writes and refuses in the same cases

##### Example: what has to be asked is not written when nobody attends

| edit | `prepare` |
| --- | --- |
| `--append`, `--replace`, `--prepend-note` | refused, `REASON=unattended` |
| `--correct` at `enforce` | refused, `REASON=unattended` |
| `--correct` of a reply that quotes user-pasted points | refused, `REASON=unattended` |
| `--correct` at `warn` | prepared |

- **GIVEN** a cloud session nobody attends
- **WHEN** `prepare` runs for the edit of the row
- **THEN** it answers as the row says

## MODIFIED Requirements

### Requirement: Nothing on the path of a cloud run needs GraphQL

Every GitHub call that `/idd-all #N` makes in a cloud session from its own bash blocks, from the spec wrapper's blocks and from the plugin's scripts SHALL be a REST call to a repository of the session. In the other skills of the path (`idd-issue`, `idd-diagnose`, `idd-plan`, `idd-implement`, `idd-verify`, `idd-update`, `idd-clarify`) and in `idd-list` the porcelain stays as it is: each SHALL carry one runtime note that points to `references/claude-code-remote-tools.md`, and that reference SHALL map every porcelain form, and every field, that their bash blocks use. The helpers of the close stage SHALL refuse a `gh` call that needs GraphQL in a cloud session before it is sent, with that reason.

`close-stage.py gate` SHALL read whether the verify report is hidden from the `minimized` field of the comment REST returns when it runs in a cloud session, and from GraphQL otherwise. An answer without that field SHALL make the result `unparseable`.

#### Scenario: a call that was not ported

- **WHEN** a bash block of `idd-all` that runs in a cloud session gains a `gh issue view` call
- **THEN** the cloud-session suite fails

##### Example: every script of the path answers over REST

- **GIVEN** a cloud session and a `gh` that answers REST and refuses porcelain, GraphQL and search with GitHub's 403
- **WHEN** the existing-work, readiness, attachment, summary, worktree and CI scripts, `gh-egress.sh` with `create`, `comment` and `edit`, and `close-stage.py` with `init`, `place`, `gate`, `next`, `rest-review` and `pr-check` run for an issue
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
- **THEN** no bash block of `idd-all` or of the spec wrapper that runs in a cloud session has porcelain; the reference maps every porcelain form and field of the other skills, and lists the fields and flags the code has; thirteen skills have the runtime note, `idd-close`, `idd-comment`, `idd-edit` and `idd-config` with their own blocks among them, and four the stop note
