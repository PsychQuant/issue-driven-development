## ADDED Requirements

### Requirement: The existing-work check prints no text of a pull request

`scripts/check-existing-work.sh` reads the bodies of open and merged pull requests to tell whether one declares the issue, and anyone can open a pull request. Its answer SHALL carry the numbers, branch names, addresses and evidence kinds of the pull requests it found, and SHALL NOT carry a word of their titles or bodies, so that nothing another person wrote reaches the agent through it.

#### Scenario: a pull request declares the issue in its body

- **WHEN** an open pull request says `Refs #258` and another mentions #265 in a sentence
- **THEN** the answer names both pull requests by number and holds neither sentence

##### Example: the existing-work check prints no text of a pull request

| Pull request body | In the answer |
| --- | --- |
| `Refs #258` and more text | `PR #10`, kind `E1`; not the text |
| a sentence that mentions #265 | `PR #11`, kind `E2`; not the sentence |
