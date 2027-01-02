## ADDED Requirements

### Requirement: The reviewers can be given a copy the configuration prepares

When the user's configuration for the reviewed checkout has the field `verify_copy`, a shell command of at most 2000 characters, `verify-round.py rules` SHALL clone the repository into the directory of the round, check out the head under review there without running a hook, take the remote out and run the command in that clone. It SHALL commit what the command left on top of the head, in the copy only, so that a checkout of the files or a clone of the copy does not bring back what was taken out. The rules of the five seats that can run commands, and the prompts of `lens-prompt`, SHALL then name this copy as the checkout, SHALL say to run commands only there or in a copy of it, and SHALL say that `git show <head>:<path>` counts where a file differs from the head, and that no older commit is to be checked out there. The checkout of the user SHALL NOT be changed, and the copy SHALL go with the directory of the round.

The configuration counts under the conditions of the requirement "Reviewers are told what they must not run": the command of a file the commit under review brings SHALL NOT run. When the value is no such command, the command fails or does not end within 8 minutes, the change under review is not committed or its commits are not known, the head has a symbolic link that leads out of the copy or into its `.git` (the command would delete or write there), or what the command left does not hold the head or cannot be committed, `rules` SHALL exit 2 with the reason and leave no rules file, so that no reviewer is dispatched. Whatever stops `rules` once its options are read, no rules file, copy or record of a copy of an earlier call SHALL be left. `lens-prompt` SHALL exit 2 when the copy was made for another head than the one under review, or is gone. A review of files, which has no commits, SHALL go on without a copy, and one line SHALL say so. Without the field nothing changes.

#### Scenario: A test target that reaches real data is taken out

- **GIVEN** a configuration whose `verify_copy` removes a test target
- **WHEN** a round of `idd-verify` writes the rules
- **THEN** the reviewers are given a copy without that target, and the checkout still has it

##### Example: the copy the reviewers work in

| `verify_copy` | `rules` |
| --- | --- |
| a command that removes a file | exit 0; the copy has no such file, the checkout does, and rules and prompt name the copy |
| `exit 3`; a list; an empty text; a command that removes `.git`; one that does not end | exit 2, no rules file |
| a command, and a change that is not committed, or commits that are not known | exit 2, no rules file |
| a command, and a head with a symbolic link that leads out of the copy | exit 2, no rules file, and nothing outside is deleted |
| a command, and a checkout without the whole history | exit 0; the copy holds the head |
| a command, for a review of files | exit 0, no copy, one line says so |
| a command in a file git tracks | exit 2, and the command does not run |
| taken out again | exit 0; the prompt names the checkout |
