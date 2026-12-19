## ADDED Requirements

### Requirement: A submodule that is not checked out is handled, not guessed

When `spec-change.py links` ends in `error` because a submodule is not checked out, `idd-verify` SHALL, for a branch whose commits are trusted, check out, in the clone under review, the submodules the reason names and no others, and build the spec context again. For a pull request from outside it SHALL NOT check them out on its own, because that connects to addresses the branch chooses; it SHALL write the Blocking row and name the submodule as the reason. The result is never read as `ok`.

No executable check: whether a branch is trusted is the coordinator's judgement, and what it then does is prose of the skill; the `error` result itself is checked by the Examples of `spec-on-every-issue`.

#### Scenario: A fresh clone without the submodule

- **GIVEN** a trusted branch whose marker is in a submodule, reviewed in a clone where the submodule was not checked out
- **WHEN** `links` ends in `error` and names the submodule
- **THEN** the coordinator checks it out, builds the spec context again, and the result of that second check goes into the report
