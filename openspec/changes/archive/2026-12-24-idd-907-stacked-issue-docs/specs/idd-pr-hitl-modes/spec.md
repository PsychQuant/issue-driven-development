## ADDED Requirements

### Requirement: The way to go on behind a pull request that waits is written down

`references/pr-flow.md` SHALL say how an issue #N is worked on when it builds on the verified pull request of another issue #M that cannot be merged yet: its branch starts at the branch of #M and the commit it starts at is kept; the work stops after the implementation; after the merge of #M the commits of #M are taken out with `git rebase --onto`, from the commit that was kept; and the work goes on from verify. It SHALL say that before that rebase there is no verify, no push, no pull request and no `/idd-all #N`, because each of them measures from the default branch, and that a Claude Code cloud session cannot do this.

`idd-all` SHALL point at that section where it says why a branch starts at the default branch. It SHALL NOT stack a branch on another one itself: the branch setup, the range of verify and the check that every commit cites the issue stay as they are.

#### Scenario: the next issue depends on a pull request that waits

- **GIVEN** the pull request of #5 is verified and waits, and #7 is implemented on a branch that starts at the branch of #5
- **WHEN** #5 gets one more commit and is merged as one commit, another pull request lands, and the commands of the section are run in order
- **THEN** the branch of #7 holds only the commits of #7 on top of the default branch, and nothing of #7 was pushed on the way

##### Example: the commands of the section, in order

| After | Commits of the branch of #7 that the default branch does not have | Files they change |
| --- | --- | --- |
| the merge of #5, before the rebase | `fix: first (#5)`, `fix: second (#7)`, `test: second (#7)` | `first`, `second` |
| the rebase | `fix: second (#7)`, `test: second (#7)` | `second` |
