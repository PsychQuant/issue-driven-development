## ADDED Requirements

### Requirement: A plan and an Implementation Complete by the account running the pipeline count when the reader asks

`scripts/spec-change.py plan` and `scripts/spec-change.py ic` SHALL accept `--authors`, whose value is `writers` or `writers-or-operator`; any other value SHALL be a usage error (exit 64). Without the flag, and with `writers`, both commands SHALL choose among the comments whose `author_association` is `OWNER`, `MEMBER` or `COLLABORATOR`, as before. With `writers-or-operator` a comment SHALL count in exactly two cases, and no other property of a comment SHALL make it count: (1) its `author_association` is `OWNER`, `MEMBER` or `COLLABORATOR`; (2) its author's login equals, letter case aside, the login of the account running the command. This is the rule the latest Diagnosis is chosen by, and both SHALL take it from one definition, `scripts/lib/commentauthor.py`.

The login SHALL come from `gh api user`. The command SHALL ask `gh` at most once per run, and only when a comment that is a candidate (an Implementation Plan for `plan`, an Implementation Complete for `ic`) is by an author of another association. When the lookup fails or returns nothing, such comments SHALL stay out and the exit code SHALL be what it is without them.

The readers SHALL be divided as follows (a closed list; a reader that is not named reads writers only, and none is added by likeness):

| Reader | `--authors` |
| --- | --- |
| the plan lookup of `idd-implement` Step 2 and of `references/spec-wrapper.md` step 3 | `writers-or-operator` |
| `idd-verify` reading the Implementation Complete for its spec block | `writers-or-operator` |
| `idd-close` Step 1.57, the spec gate of a close | not given (writers) |
| `scripts/meeting-deliverable.py`, the meeting gate of a close | no such flag (writers) |

The two gates of a close read writers only because closing needs write access: the account that closes is a writer, so the second case would add nothing there.

When `idd-implement` Step 2 decides whether a `## Spec tasks` comment is already there, a comment by the account running the run SHALL count as one by an account with write access does.

#### Scenario: the operator cannot write to the repository

- **GIVEN** an issue whose only Implementation Plan and only Implementation Complete are by `me`, with `author_association` `NONE`, and `gh api user` answers `me`
- **WHEN** `spec-change.py plan --authors writers-or-operator` and `spec-change.py ic --authors writers-or-operator` read the comments
- **THEN** `plan` answers the form of that plan and `ic` prints that comment

#### Scenario: the close gate is unchanged

- **GIVEN** the same issue
- **WHEN** `spec-change.py ic` reads the comments without `--authors`
- **THEN** it prints nothing and exits 0

##### Example: whose plan and Implementation Complete count

| candidates, oldest first | `--authors` | `gh api user` | chosen | `gh` asked |
| --- | --- | --- | --- | --- |
| one by `me` (`NONE`) | not given | `me` | none | 0 times |
| one by `me` (`NONE`) | `writers` | `me` | none | 0 times |
| one by `me` (`NONE`) | `writers-or-operator` | `me` | that one | once |
| one by `Me` (`CONTRIBUTOR`) | `writers-or-operator` | `me` | that one | once |
| one by `stranger` (`NONE`) | `writers-or-operator` | `me` | none | once |
| one by `me` (`NONE`) | `writers-or-operator` | the lookup fails | none | once |
| one by `me` (`NONE`) | `writers-or-operator` | empty | none | once |
| one by an `OWNER`, then one by `me` (`NONE`) | `writers-or-operator` | `me` | the second | once |
| one by an `OWNER`, then one by `stranger` (`NONE`) | `writers-or-operator` | `me` | the first | once |
| one by an `OWNER`, then one by a `MEMBER` | `writers-or-operator` | `me` | the second | 0 times |
| three by accounts that cannot write | `writers-or-operator` | `me` | none | once |
| one by an `OWNER` | `everyone` | — | usage error, exit 64 | 0 times |
