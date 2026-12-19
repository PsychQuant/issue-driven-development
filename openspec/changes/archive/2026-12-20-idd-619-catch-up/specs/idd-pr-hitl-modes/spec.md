## ADDED Requirements

### Requirement: The branch holds the default branch before a verify round

Before each verify round of a PR-path run, `idd-all` SHALL run `scripts/catch-up.sh`. When the branch of the issue is behind origin's default branch, the helper SHALL merge the commit it just fetched for that branch (not the remote-tracking branch, which a narrower refspec leaves old) with a merge commit whose subject ends with `(#N)`; it SHALL NOT rewrite a commit. After a merge `idd-all` SHALL run the CI gate on the new head before the round, and SHALL repair a failure first. A `--in-chain` run and a direct-commit run SHALL NOT do this.

The helper SHALL leave the branch as it was, say why in one line, and exit 0 when the merge conflicts, when tracked files have uncommitted changes, when a file that is not tracked stands where the default branch tracks one or needs a folder for one, when the branch is not one of the issue, or when git could not fetch or merge. The round SHALL go on then. Only a failed merge that could not be taken back SHALL stop the run (exit 4).

#### Scenario: another pull request landed during the run

- **WHEN** a pull request is merged on GitHub between the implementation of #7 and its verify round
- **THEN** the round reviews a tree that holds both, and the close stage does not stop because the branch is behind

##### Example: the branch before a verify round

| origin's default branch | the working tree | word | the branch |
| --- | --- | --- | --- |
| nothing new | clean | `current` | as it was |
| a new file | clean | `merged` | holds both |
| a new file | an untracked file elsewhere | `merged` | holds both |
| changes the file the issue changed | clean | `conflict` | as it was |
| a new file | a tracked file is changed | `skipped` | as it was |
| a new file | an ignored file at that path | `skipped` | as it was, and so is the file |
| a new file `conf/y` | an ignored file `conf` | `skipped` | as it was, and so is the file |
| a new file, and the refspec of the clone leaves the branch out | clean | `merged` | holds both |
| cannot be fetched | clean | `skipped` | as it was |
