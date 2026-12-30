## ADDED Requirements

### Requirement: The short API key prefix starts outside an English word

In both cloud scans the `sk-` prefix SHALL match at the start of a line or after a character other than an ASCII letter. The existing minimum of eight key characters SHALL still apply. This boundary SHALL affect only this prefix. Both scans SHALL continue looking on the same line, including after ordinary words that contain the prefix.

#### Scenario: a template describes a risk

- **WHEN** a line includes `risk-sensitive` or `task-list-item`
- **THEN** neither scan treats that word as a credential

##### Example: a key prefix inside an English word

| Input | Both scans |
| --- | --- |
| The planning or diagnosis template about risk-sensitive changes | No match, exit 0 |
| The same prose on line one and an API key on line two, alone, after punctuation or after Chinese text | Only line two, exit 1 |
| The template and a separate API key or GitHub token on line two | Only line two, exit 1 |
| A file that cannot be read | Error, exit 2 |

#### Scenario: the gate scans both commits and pull requests

- **WHEN** the templates occur in a commit message, an added line, the pull request title and its body
- **THEN** the text alone does not hold the session
- **AND** a separate key in any one of those four places still stops publication

##### Example: a key and ordinary prose at the publish gate

| Input | Exit | Session hold | Branch |
| --- | --- | --- | --- |
| Ordinary prose in all four places | 0 | none | pushed to the fixture origin |
| One key mixed into any one place | 3 | security | withheld at the tip, no push |
