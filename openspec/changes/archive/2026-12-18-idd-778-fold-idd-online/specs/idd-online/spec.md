## REMOVED Requirements

### Requirement: Texts are posted without asking unless a listed condition holds

**Reason**: The maintainer decided on 2026-12-17 (issue #778) that the cloud version of `/idd-all` is not kept as a separate file: cloud sessions run `/idd-all` itself, from the plugin the setup script installs, and every rule of `docs/idd-online/SKILL.md` moves into it. The file is removed.

**Migration**: Requirement "A cloud run posts and pushes without asking unless a show-first condition holds" of `cloud-session-runtime`, with the same closed list of seven.

### Requirement: Every text and every commit passes a privacy check that needs no installation

**Reason**: As above (issue #778).

**Migration**: Requirements "Every text a cloud run posts passes a privacy check that needs no installation" and "A cloud push sends only the branch, to the repository, after every commit it adds was read" of `cloud-session-runtime`; the push checks are made by `scripts/keep-commits.sh` with `scripts/lib/cloud-session.sh`.

### Requirement: Text of other people's pull requests is not read

**Reason**: As above (issue #778). `/idd-all` asks `scripts/check-existing-work.sh`, whose answer already carries no text of a pull request.

**Migration**: Requirement "The existing-work check prints no text of a pull request" of `idd-pr-hitl-modes`.
