## ADDED Requirements

### Requirement: Someone else's clone is recognised before the target is asked

Before they ask where issues go, Step 0.5.E of `idd-issue`, which runs when no configuration applies, and `idd-config init` SHALL find out what the repository of `origin` is to the user. The first match counts:

1. a fork: GitHub says that it is one, and names its parent;
2. someone else's repository: the login of the user is known and is not the owner, and the permission of the user (`viewerPermission`) is none of `WRITE`, `MAINTAIN` and `ADMIN`;
3. the user's own: every other repository, so also one of an organization that the user may write to.

The permission SHALL come from the same `gh repo view` call as the answer about the fork. Outside a Claude Code cloud session, a permission that is empty or cannot be read SHALL count as none, and one line on stderr SHALL say so. When the login cannot be read, nothing says that the repository is someone else's, and it counts as the user's own; this is a known limit.

In someone else's clone both skills SHALL ask, with the same three choices: that repository, with the warning that everybody can see the issue there; a repository of the user's own for tracking, which the user names and which neither skill makes; or no issues on GitHub, and then no repository is written down and the user is told that the skills which need GitHub cannot be used there. In the user's own repository `origin` SHALL be taken without a question.

No executable check: the question is asked by the model. The suite compares only the three choices that the two skills name.

#### Scenario: The kind of clone decides which question comes

- **WHEN** `idd-issue` runs without a configuration, or `idd-config init` runs, in a clone of a repository that the user can only read
- **THEN** the three choices for someone else's clone are asked, and not the three choices for a fork

##### Example: whose clone it is

The login is `me`.

| `origin` | permission | what it is |
| --- | --- | --- |
| `me/own` | `ADMIN` | the user's own |
| `org/x` | `WRITE`, `MAINTAIN` or `ADMIN` | the user's own |
| `them/up` | `READ` or `TRIAGE` | someone else's |
| `org/up`, a fork of `them/up` | `READ` | a fork |

- **GIVEN** the clone of the row
- **WHEN** the detection of `idd-issue` and that of `idd-config` run, in bash and in `zsh -f`
- **THEN** both give the answer of the row, and nothing is on stderr

#### Scenario: A permission that cannot be read

- **WHEN** GitHub does not say what the user may do in a repository of another owner
- **THEN** it is treated as someone else's, and the user is told why

##### Example: the permission is missing

| `origin` | what is missing | what it counts as | line on stderr |
| --- | --- | --- | --- |
| `them/up` | the permission is empty | someone else's | yes |
| `them/up` | `gh repo view` fails | someone else's | yes |
| `org/x` | `gh repo view` fails | someone else's | yes |
| `me/own` | `gh repo view` fails | the user's own | no |
| `them/up` | `gh api user` fails | the user's own | no |

---
### Requirement: The configuration of someone else's clone stays out of that repository

When the user picked a target in someone else's clone, the configuration SHALL go to `.claude/.idd/local.json` and SHALL hold `"pr_policy": "never"`, because a branch cannot be pushed there. The folder `.claude/.idd/` and the older names `.claude/issue-driven-dev.local.json` and `.claude/issue-driven-dev.local.md` SHALL be written to the exclude file that `git rev-parse --git-path info/exclude` names, through `scripts/git-ignore-block.sh`; `idd-issue` and `idd-config` SHALL use the same marker, so that the file holds one block. No tracked file SHALL be changed, and so not `.gitignore` either: a change there is a change of someone else's repository.

`idd-issue` SHALL do this only when `scripts/target-place.py remember` says `write` (requirement "A target is stored only in a clone or a fork of it").

No executable check: `idd-issue` writes its configuration file from prose. The suite runs the file and the exclude call of `idd-config`, and the exclude call of `idd-issue`.

#### Scenario: The configuration of someone else's clone

- **WHEN** the user picks a target in a clone of a repository that the user can only read
- **THEN** the next run finds the configuration, and git sees no new or changed file

##### Example: git does not see the configuration

- **GIVEN** a clone with a tracked `.gitignore`, and the target `me/track`
- **WHEN** the configuration of `idd-config` and the exclude call of `idd-config` or of `idd-issue` run, in bash and in `zsh -f`
- **THEN** `.claude/.idd/local.json` holds `me/track` and `"pr_policy": "never"`, git ignores it and the older name, `git status` is empty, and the exclude file holds the block once
