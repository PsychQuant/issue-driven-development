## ADDED Requirements

### Requirement: A Diagnosis counts when its author can write or is the account running the pipeline

The latest Diagnosis SHALL be chosen among the Diagnosis comments whose author is trusted. An author is trusted in exactly two cases, and no other property of a comment SHALL make it trusted: (1) the comment's `author_association` is `OWNER`, `MEMBER` or `COLLABORATOR`; (2) the author's login equals, letter case aside, the login of the account running the pipeline.

`scripts/latest-diagnosis.py` SHALL take that login from `--operator`, else from `gh api user`. It SHALL ask `gh` at most once per run, and only when some Diagnosis comment is by an author of another association. When the lookup fails or returns nothing, such comments SHALL stay untrusted and the read SHALL still exit 0. An empty login SHALL match no comment.

#### Scenario: the operator has no write access to the repository

- **WHEN** the only Diagnosis comment has `author_association` `NONE` and its author's login is the login `gh api user` returns
- **THEN** that comment is the latest Diagnosis and the gate parses its Complexity

#### Scenario: an outside account posts a Diagnosis after the trusted one

- **WHEN** a Diagnosis by an `OWNER` is followed by a Diagnosis by another account with `author_association` `NONE`
- **THEN** the latest Diagnosis is the `OWNER`'s

##### Example: whose Diagnosis counts

| association | author's login | login of the account running | counts |
| --- | --- | --- | --- |
| `OWNER`, `MEMBER` or `COLLABORATOR` | anyone | not asked | yes |
| `NONE` | `me` | `me` | yes |
| `CONTRIBUTOR` | `Me` | `me` | yes |
| `NONE` | `stranger` | `me` | no |
| `NONE` | `me` | the lookup fails | no |
| `NONE` | `me` | empty | no |
| `NONE` | missing | empty | no |
