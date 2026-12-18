## ADDED Requirements

### Requirement: Step 1.55 checks every merged pull request that mentions the issue

When more than one merged pull request matches the lookup, `idd-close` Step 1.55 SHALL hand the head commit of every one of them to `scripts/check-merge-completeness.sh`. It SHALL NOT check the first one only, and it SHALL NOT pick one by its branch name or by a `Refs #N` line. With more than one candidate the step SHALL print one line that gives their number and names each pull request. Each warning about commits that did not land, and each could-not-verify note, SHALL name the pull request (or say that it is the local branch) it is about. Commits that did not land on any one candidate SHALL lead to the same question as before (an orchestrated close stops). A head that is not a commit id SHALL NOT be handed to git; the lookup then counts as failed.

#### Scenario: the first candidate is another issue's pull request

- **WHEN** two merged pull requests mention issue 777, the first only in a sentence and with a head that landed, the second with `Refs #777` and a head commit that never reached the default branch
- **THEN** the helper runs for both heads, and the warning names the second pull request

##### Example: every candidate is checked

| candidates for the issue, in the order gh returns them | helper runs | reported |
| --- | --- | --- |
| #520 (mention only, head landed), #530 (`Refs #777`, head has a commit that never landed) | 2 | one count line naming `#520 #530`; the warning names PR #530 |
| #530 (unlanded), #520 (landed) | 2 | the warning names PR #530 |
| #520 (landed), #400 (landed) | 2 | no warning |
| #400 only | 1 | no count line |
| one candidate whose head is `--baseline` | 0 | the could-not-look-up line |
