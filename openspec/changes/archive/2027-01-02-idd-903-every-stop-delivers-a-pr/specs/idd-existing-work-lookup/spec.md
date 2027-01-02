## ADDED Requirements

### Requirement: The branch of a stopped run without work

A branch of this repository for the issue (`idd/N` or `idd/N-…`) that only holds the receipt of a run that stopped (capability `idd-run-receipt`, #903), and a pull request of this account from it, SHALL stay in the evidence with `"receipt_only": true` and SHALL NOT decide the verdict; the reason SHALL name them. An empty commit without the receipt line is work as before: a person claims an issue that way.

#### Scenario: The branch of a stopped run without work

- **WHEN** the helper is asked about an issue in the state of a row
- **THEN** the verdict is the one of the row

##### Example: receipt or work

| The branch of the issue on origin | Verdict |
| --- | --- |
| one receipt commit, and its open draft | `clear`, and the reason names the pull request |
| one empty commit without the line | `resume` |
| a receipt commit and a commit that changes a file | `resume` |
