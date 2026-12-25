## ADDED Requirements

### Requirement: A head commit the clone does not have is fetched from refs/pull

Before `idd-close` Step 1.55 hands the head commit of a merged pull request to `scripts/check-merge-completeness.sh`, it SHALL look whether the clone has that commit, and when it does not, SHALL fetch `refs/pull/<number of the pull request>/head` from `origin`. It SHALL do so only for a pull request of the repository `origin` is: a candidate of the issue's repository is not fetched when `scripts/origin-repo.py` answers `other`, because the pull request of the same number in `origin` is another one. A candidate found in the repository `origin` names is always origin's own.

The fetch SHALL make no branch and no tag, SHALL NOT read the step's standard input (the list of candidates), and SHALL NOT be made for a commit the clone has. When it fails, or does not bring the commit, the step SHALL print the could-not-verify note as before and the close SHALL continue. `check-merge-completeness.sh` itself fetches nothing.

#### Scenario: the issue is closed in another clone

- **GIVEN** a pull request that was merged by squash and whose branch was deleted, and a clone that never had the branch
- **WHEN** Step 1.55 runs in that clone
- **THEN** the head commit is fetched from `refs/pull/<N>/head` and checked

##### Example: a head commit the clone does not have

| candidates, none of whose heads the clone has | origin | fetched | the step prints |
| --- | --- | --- | --- |
| #410, with a commit that never landed | has `refs/pull/410/head` | that ref | the warning naming PR #410; the refs of the clone are the same as before |
| #400 (landed) and #410 (never landed) | has both refs | both | the warning naming PR #410 only |
| the same two, a second time in the same clone | has both refs | nothing | the same warning |
| #411 | has no such ref | nothing arrives | `skipped for PR #411 … could not verify`, `close continues` |
| #400 of `x/issues`, and `o/r#410` | is `o/r`, not `x/issues` | `refs/pull/410/head` only | the warning naming PR o/r#410; `skipped for PR #400` |
