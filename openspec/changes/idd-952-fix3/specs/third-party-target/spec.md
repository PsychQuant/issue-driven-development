## MODIFIED Requirements

### Requirement: Someone else's clone is recognised before the target is asked

Before they ask where issues go, Step 0.5.E of `idd-issue`, which runs when no configuration applies, and `idd-config init` SHALL find out what the repository of `origin` is to the user. The first match counts:

1. a fork: GitHub says that it is one, and its answer holds the `nameWithOwner` of the parent;
2. someone else's repository: the login of the user is known and is not the owner, and the permission of the user (`viewerPermission`) is none of `WRITE`, `MAINTAIN` and `ADMIN`;
3. the user's own: every other repository, so also one of an organization that the user may write to.

The permission SHALL come from the same `gh repo view` call as the answer about the fork. Outside a Claude Code cloud session, when the login is known and is not the owner, a permission that is empty or cannot be read SHALL count as none, and one line on stderr SHALL say so.

Three limits are known, outside a Claude Code cloud session:

- No fork is taken for one. `gh repo view --json parent` prints the `id`, the `name` and the `owner` of the parent and no `nameWithOwner`, so the login and the permission decide for a fork too.
- `idd-issue` writes down 2 and 3 only for a repository that GitHub says is no fork. For a fork, and when `gh repo view` fails, none of its three conditions holds, and which question comes is up to the model.
- An HTTP error is taken for a login. When `gh api user` prints nothing, because GitHub cannot be reached, the login is not known, so no repository counts as someone else's. When GitHub answers with an HTTP error, `gh` prints that answer where the login is read: it is not the owner, so the permission alone decides, also in the user's own repository.

In someone else's clone both skills SHALL ask, with the same three choices: that repository, with the warning that everybody can see the issue there; a repository of the user's own for tracking, which the user names and which neither skill makes; or no issues on GitHub, and then there is no target and the user is told that the skills which need GitHub cannot be used there. In the user's own repository `origin` SHALL be taken without a question.

The question itself is asked by the model, and no test runs it. What the two skills write down for it is compared as text: the order of the cases, that someone else's clone gets a question and the user's own repository none, the target of every choice and of the user's own repository, the warning, and what the user is told.

#### Scenario: The kind of clone decides which question comes

- **WHEN** Step 0.5.E of `idd-issue` or `idd-config init` runs in a clone of a repository that GitHub says is no fork and that the user can only read, and the login of the user is known
- **THEN** the three choices for someone else's clone are asked, and not the three choices for a fork

##### Example: whose clone it is

The login is `me`. "No case" says that none of the conditions that `idd-issue` writes down holds.

| `origin` | permission | `idd-config init` | `idd-issue` |
| --- | --- | --- | --- |
| `me/own` | `ADMIN` | the user's own | the user's own |
| `org/x` | `WRITE`, `MAINTAIN` or `ADMIN` | the user's own | the user's own |
| `them/up` | `READ` or `TRIAGE` | someone else's | someone else's |
| `org/up`, a fork of `them/up` | `READ` | someone else's | no case |
| `org/up`, a fork of `them/up` | `ADMIN` | the user's own | no case |
| `org/up`, a fork, and the answer names `them/up` as `scripts/lib/gh-rest.sh` does | `READ` or `ADMIN` | a fork | a fork |

- **GIVEN** the clone of the row, and the answers that `gh` gives there
- **WHEN** the detection of the skill and the conditions of its cases run, in bash and in `zsh -f`
- **THEN** the case is the one of the row, and nothing is on stderr

#### Scenario: A permission that cannot be read

- **WHEN** outside a Claude Code cloud session the login of the user is known, and GitHub does not say what the user may do in a repository of another owner
- **THEN** the user is told so, and the repository counts as someone else's, for `idd-issue` only when GitHub says that it is no fork

##### Example: the permission is missing

| `origin` | what is missing | `idd-config init` | `idd-issue` | line on stderr |
| --- | --- | --- | --- | --- |
| `them/up` | the permission is empty | someone else's | someone else's | yes |
| `them/up` | `gh repo view` fails | someone else's | no case | yes |
| `org/x` | `gh repo view` fails | someone else's | no case | yes |
| `me/own` | `gh repo view` fails | the user's own | no case | no |

#### Scenario: The login cannot be read

- **WHEN** `gh api user` fails
- **THEN** what `gh` printed decides: nothing leaves the login unknown, and the answer of an HTTP error counts as a login that is not the owner

##### Example: no answer and an HTTP error

| `origin` | `gh api user` | permission | `idd-config init` | `idd-issue` | line on stderr |
| --- | --- | --- | --- | --- | --- |
| `them/up` | no connection | `READ` | the user's own | the user's own | no |
| `them/up` | an HTTP error | `READ` | someone else's | someone else's | no |
| `me/own` | an HTTP error | `ADMIN` | the user's own | the user's own | no |
| `me/own` | an HTTP error | `gh repo view` fails too | someone else's | no case | yes |

### Requirement: The configuration of someone else's clone stays out of that repository

When the user picked a target in someone else's clone, the configuration SHALL go to `.claude/.idd/local.json` in the folder the skill runs in, and SHALL hold `"pr_policy": "never"`, because nothing shows that a branch could be pushed there. The folder `.claude/.idd/` and the older names `.claude/issue-driven-dev.local.json` and `.claude/issue-driven-dev.local.md` SHALL be written to the exclude file that `git rev-parse --git-path info/exclude` names, through `scripts/git-ignore-block.sh`; `idd-issue` and `idd-config` SHALL use the same marker, so that the file holds one block. No tracked file SHALL be changed, and so not `.gitignore` either: a change there is a change of someone else's repository. An exception is a configuration file that the repository already tracks, a known limit: it is changed, because the exclude file does not count for a tracked file.

This keeps the configuration out of sight at the top of the clone only, a known limit: the three patterns have a slash in the middle, so git reads them from the top of the work tree. They do not ignore a configuration that is written in a folder below the top, and `git status -uall` lists it unless another rule ignores it.

`idd-issue` SHALL do this only when `scripts/target-place.py remember` says `write` (requirement "A target is stored only in a clone or a fork of it").

`idd-issue` writes its configuration file from prose, which no test runs; the path and the `pr_policy` in that prose are compared as text.

#### Scenario: The configuration of someone else's clone

- **WHEN** the user picks a target in someone else's clone that tracks no configuration and ignores none by a rule of its own
- **THEN** the next run there finds the configuration; git sees no new or changed file when the skill ran at the top of the clone, and the configuration when it ran below the top

##### Example: git does not see the configuration

| Where the skill runs | What `git status -uall` lists afterwards |
| --- | --- |
| the top of the clone | nothing |
| the folder `pkg/a` of it | `pkg/a/.claude/.idd/local.json` |

- **GIVEN** a clone with a tracked `.gitignore`, and the target `me/track`
- **WHEN** the configuration of `idd-config` and the exclude call of `idd-config` or of `idd-issue` run there, in bash and in `zsh -f`
- **THEN** `git status -uall` lists what the row says
- **AND** at the top `.claude/.idd/local.json` holds `me/track` and `"pr_policy": "never"`, git ignores it and the two older names, and the exclude file holds the block once
