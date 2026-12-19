## ADDED Requirements

### Requirement: The branch setup starts over from the branch of the same issue

When the folder of a PR-path run is clean and on `idd/<N>` or `idd/<N>-…` of the issue the run is for, the branch setup SHALL return to the default branch by itself, without writing over a file git ignores, and go on; the branch SHALL keep its commits. On any other branch than the default one it SHALL stop, as before.

#### Scenario: the same issue is run again in its clone

- **WHEN** an earlier run of #19 stopped and left the folder on `idd/19-weekly-sync` with a commit, and `/idd-all #19` runs there again
- **THEN** the run goes on with that branch and its commit, and does not stop

##### Example: the folder is on a branch already

| the folder is on | after the branch setup |
| --- | --- |
| `idd/19-weekly-sync`, with a commit, for `/idd-all #19` | on `idd/19-weekly-sync`, with the commit |
| `idd/190-other`, for `/idd-all #19` | stopped, on `idd/190-other` |
