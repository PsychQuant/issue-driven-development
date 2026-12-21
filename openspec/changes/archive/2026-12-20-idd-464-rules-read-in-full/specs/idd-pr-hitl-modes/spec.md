## MODIFIED Requirements

### Requirement: A direct push does not go past the rules of the default branch

Before it pushes on the direct-commit path, the close stage SHALL read the rules that apply to the default branch (`repos/<repo>/rules/branches/<branch>`) and, when GitHub says the branch is protected, its classic protection. It SHALL stop at verified, push nothing and name the rule when one is there that a push of reviewed commits can go past. Only the rule types `creation`, `deletion` and `non_fast_forward` do not stop it (a closed list); a type it does not know does. Of the classic protection, `required_status_checks`, `required_pull_request_reviews`, `restrictions`, `required_signatures`, `required_linear_history` and `lock_branch` stop it when they are on. Every page of the rules SHALL be read, and both SHALL be read again as the last check before the push. An answer it cannot read, a later page included, SHALL stop it, with two exceptions: GitHub's answer that the plan of the repository has no rules, and, for the classic protection, that the branch has none.

#### Scenario: An admin's run on a branch that requires pull requests

- **GIVEN** a direct-commit run by an admin, and a ruleset on the default branch that requires a pull request
- **WHEN** the close stage runs with every other check passing
- **THEN** nothing is pushed, and the report names the rule

##### Example: a direct push and the rules of the default branch

| Rules | Classic protection | Result |
| --- | --- | --- |
| none | not protected | pushed |
| `pull_request` | not protected | stopped |
| `deletion`, `required_status_checks` | not protected | stopped |
| a type not known | not protected | stopped |
| `deletion`, `non_fast_forward` | not protected | pushed |
| not a list, or GitHub gave an error | not protected | stopped: could not read |
| `pull_request` on the second page | not protected | stopped |
| the second page cannot be read | not protected | stopped: could not read |
| `pull_request`, set while local CI ran | not protected | stopped |
| the plan has no rules | not protected | pushed |
| none | `required_pull_request_reviews`, or `required_status_checks` | stopped |
| none | only `enforce_admins` | pushed |
| none | protected, and it cannot be read | stopped: could not read |
| none | protected, and GitHub says it has no classic protection | pushed |
