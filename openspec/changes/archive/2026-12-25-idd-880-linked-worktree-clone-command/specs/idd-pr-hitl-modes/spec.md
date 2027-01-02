## ADDED Requirements

### Requirement: A stop in a linked worktree says how to go on

When `scripts/spec-preflight-early.sh` stops on `linked-worktree` (exit 3), it SHALL print, after its `→ Spec preflight:` line, lines that begin with `→` and say:

1. the command that makes a standalone clone, ready to run: `python3 <path of idd-clone.py> create <N> --repo-root <the worktree>`, every path quoted for the shell where it needs it. `<N>` is the lowest of the issue numbers it was given, because one clone serves the whole call;
2. where that clone goes, and how to put it elsewhere: `--dir`, with a place inside the worktree as the example, and that such a clone goes with the worktree. When the issue has a clone already, the line SHALL name it and say that the command prints that one again; when its recorded clone is not there now, it SHALL say so. No other place is offered then;
3. how to run again: the same command, with the flags that were used and `--cwd <the folder the command prints>`.

Without an issue number (a run from scratch) the command SHALL carry `<N>` and a line before it SHALL say to file the issue first. Where no main working tree can be found, one line SHALL say so, and no command SHALL be printed.

The helper SHALL NOT make the clone, and neither SHALL an unattended run of `idd-all`: the usual place is in the main folder, and a run cannot see that it was told not to write there. `idd-all` and `idd-all-chain` SHALL pass all the lines on. No other stop, and no answer that goes on, prints these lines.

#### Scenario: An agent starts the run in its own worktree

- **GIVEN** an account that can write, a repository that keeps specs, and a linked worktree of it
- **WHEN** an unattended `/idd-all #5` starts in the worktree
- **THEN** it stops before anything is made and prints the command, the place and the way to run again
- **AND** the printed command makes a clone whose settings are the main folder's, and a run with `--cwd <that clone>` gets past the spec preflight

##### Example: what the stop in a linked worktree prints

| started in | issues | mode | lines after the first | the command names |
| --- | --- | --- | --- | --- |
| a linked worktree | 12 and 5 | unattended or attended | 3 | 5 |
| a linked worktree, and #5 has a clone | 5 | unattended | 3, the second names that clone | 5 |
| a linked worktree, and the recorded clone of #5 is not there now | 5 | unattended | 3, the second says so | 5 |
| a linked worktree | none | unattended | 4, the first says to file the issue | `<N>` |
| a linked worktree of a bare repository | 5 | unattended | 1 | no command |
| a linked worktree | none | rest mode, before its queue | 0, it goes on | no command |
| a folder without a spec directory that nothing can make | 5 | unattended | 0 | no command |
