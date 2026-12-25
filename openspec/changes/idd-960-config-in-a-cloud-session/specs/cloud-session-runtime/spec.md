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
- **THEN** no bash block of `idd-all` or of the spec wrapper that runs in a cloud session has porcelain; the reference maps every porcelain form and field of the other skills, and lists the fields and flags the code has; eleven skills have the runtime note, `idd-close` and `idd-config` with their own blocks among them, and four the stop note

## ADDED Requirements

### Requirement: idd-config in a cloud session answers as locally or says that it cannot

The four subcommands of `/idd-config` SHALL run in a Claude Code cloud session, typed as in a local session (#960). Every bash block of the skill that calls `gh repo` SHALL source `scripts/lib/cloud-gh.sh`. Outside a cloud session what the blocks answer, and the bytes of the file `init` writes, SHALL be as before.

In a cloud session `init` SHALL read fork, parent and permission of `origin` over REST and SHALL decide with them as locally. When the repository cannot be read, or the answer names no permission of the account for a repository of another owner, it SHALL print `Init stopped: ` with the reason, SHALL exit 1, and SHALL write nothing, `.git/info/exclude` included; it SHALL NOT take the repository for someone else's, which stays the answer locally. When the login of the account cannot be read, the permission alone SHALL decide.

In a cloud session `init` SHALL, before it writes, print `write=no` or `write=yes` with what the person has to know. It SHALL print `write=no`, and no file SHALL be made, only when the target is what `find-idd-config.sh repo` answers, no configuration is in effect, and neither an upstream nor a pull request policy is to be stored. With `write=yes` it SHALL say that a file reaches the next container only when it is committed and pushed, that the skill does not commit it, that the file to commit is `.claude/issue-driven-dev.local.json` because `idd-ci-gate.sh` exits 4 when `.claude/.idd/local.json` is tracked, and that `ci` and `collaborators[].email` are not to be committed; for someone else's repository it SHALL say instead that the file stays in this container and is not to be committed.

`validate` SHALL print for a repository that is not attached to the session that it was not checked, and SHALL count that neither as a warning nor as a failure. `show` and `which` SHALL take the configuration and the target from `scripts/find-idd-config.sh`, and SHALL print the target also when there is no configuration.

#### Scenario: a first setup in a cloud session

- **WHEN** a person runs `/idd-config init` in a cloud session, in a repository of an organization they can write to, without a configuration
- **THEN** it is taken for a repository of theirs, no `"pr_policy": "never"` is written, and the person is told that no file is needed

##### Example: whose repository it is, read over REST

| `origin` | fork | parent | someone else's |
| --- | --- | --- | --- |
| the person's own repository | no | none | no |
| a repository of an organization the person can write to | no | none | no |
| a fork the person owns | yes | named | no |
| a repository the person can only read | no | none | yes |

- **GIVEN** a `gh` that answers REST and refuses porcelain, GraphQL and search
- **WHEN** the detection of `init` runs in a cloud session, and with a `gh` that answers porcelain in a local one
- **THEN** both say the same about fork and someone else's, as in the row; the cloud session names the parent, and no call of it was refused

##### Example: init stops where GitHub did not say

- **GIVEN** a cloud session, and an `origin` that is not attached to it, or one of another owner whose answer has no permission
- **WHEN** the detection of `init` runs
- **THEN** it exits 1 with a line `Init stopped: …`, and the files of the clone, `.git/info/exclude` included, are what they were

##### Example: what init says before it writes

| target | also set | configuration in effect | in a cloud session |
| --- | --- | --- | --- |
| `origin` | nothing | none | `write=no` |
| `origin`, at the git proxy | nothing | none | `write=no` |
| another repository | nothing | none | `write=yes`, commit the old path, keep `ci` and the email out |
| `origin` | an upstream | none | `write=yes` |
| `origin` | `"pr_policy": "never"` | none | `write=yes`, stays in the container |
| `origin` | nothing | names another repository, or cannot be read | `write=yes` |

- **GIVEN** the state of the row
- **WHEN** the block before the file is written runs
- **THEN** it prints what the row says; in a local session it prints `write=yes` and nothing else

##### Example: show and which with an origin at the git proxy

- **GIVEN** a cloud session and a clone without a configuration whose `origin` is `http://local_proxy@127.0.0.1:41729/git/org/team`
- **WHEN** the lookup block of `show` and `which` runs
- **THEN** it prints `config=none` and `target=org/team`

##### Example: validate and a repository that is not attached

- **GIVEN** a cloud session and a configuration that names two attached repositories and one that is not
- **WHEN** the block of `validate` that looks the repositories up runs
- **THEN** the attached ones are said to exist, the third not to have been checked, and the block exits 0
