## ADDED Requirements

### Requirement: The close keyword scan reads emphasis and www addresses

The scan for a close keyword next to an issue reference, in commit messages, the squash message and the text `pr-check` reads, SHALL also find a keyword or a reference with emphasis marks (`*`, `_`) around it, and an issue or pull request address on `www.github.com`.

#### Scenario: A commit body with a bold keyword

- **GIVEN** a commit of the branch whose body has `**fixes** #5`
- **WHEN** the guardrails run
- **THEN** the close stage stops at guardrail 3

##### Example: forms of a close keyword

| Text | Found |
| --- | --- |
| `**fixes** #5` | yes |
| `__Closes__: #5` | yes |
| `*resolved* **#5**` | yes |
| `fixes https://www.github.com/o/r/issues/5` | yes |

### Requirement: The close stage says why there is no pull request

`pr-check` SHALL leave its answer in the run-state record of the issue when it is given the issue. When the close stage finds no open pull request and that answer is `ask`, its reason SHALL include the one `pr-check` gave. A later answer `open` replaces it. A record that cannot be written SHALL NOT change the answer of `pr-check`.

#### Scenario: A body that mentions an account

- **GIVEN** an unattended run that opened no pull request because the body mentions an account
- **WHEN** the close stage runs
- **THEN** its reason says that no pull request was found and that `pr-check` asked first, and why

##### Example: no pull request, and why

| Last `pr-check` | Reason |
| --- | --- |
| none | found 0 |
| `ask` | found 0, and why `pr-check` asked |
| `ask`, then `open` | found 0 |
