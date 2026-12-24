## ADDED Requirements

### Requirement: A changelog entry that a merge put below a released version is named

After `scripts/catch-up.sh` merged the default branch, it SHALL look at each `CHANGELOG.md` of the repository, in any folder, that the merged tree and the merged commit both have. When the merged file has more lines than the file of the merged commit in one place, and a line with text there stands below a level-two heading that is a version number and that the merged commit already has, the helper SHALL print one more line after the one of the merge: `→ Changelog: <path> line <n> is below [<version>]`, with what to do. It SHALL print at most one such line for a file, with every such place in it, separated by commas. A place where the merged file only has lines more is named by its first line with text. A place where it also has other lines instead of those of the merged commit is named by all of its lines with text, `lines <n>-<m> are below [<version>]`, and the line SHALL say that a range can also hold text the branch only corrected: git does not tell the new entry from it. A git setting of the user that joins the hunks of a diff SHALL NOT change the line that is named. The line is advice: the helper SHALL NOT change a file, and the word of the merge and the exit code SHALL stay as they are. When git or awk fails here, nothing more SHALL be printed.

When that line is printed, `idd-all` SHALL move the entry back to `[Unreleased]` and commit it before it runs the CI gate and the verify round, unless the entry belongs to that version.

#### Scenario: the default branch was released during the run

- **GIVEN** the branch of #7 added an entry below `## [Unreleased]`, and the default branch then turned that section into `## [0.3.0]` below a new, empty `## [Unreleased]`
- **WHEN** `catch-up.sh` merges the default branch before the verify round
- **THEN** git reports no conflict, the entry stands below `## [0.3.0]`, and a line names the file, the line and the version

##### Example: an entry of the changelog after the merge

| The branch | What landed on the default branch | Line about the changelog |
| --- | --- | --- |
| added an entry to `CHANGELOG.md` | the release of 0.3.0 | `CHANGELOG.md line 10 is below [0.3.0]` |
| added an entry to `pkg/CHANGELOG.md` | the release of 0.3.0 | `pkg/CHANGELOG.md line 10 is below [0.3.0]` |
| added an empty line and an entry of two lines | the release of 0.3.0 | `CHANGELOG.md line 11 is below [0.3.0]` |
| corrected `old fix` and added an entry below `[0.2.0]`, with `diff.interHunkContext` set to 20 | the release of 0.3.0 | `CHANGELOG.md line 14 is below [0.2.0]` |
| corrected `old fix` and added an entry directly below it, or directly above it | the release of 0.3.0 | `CHANGELOG.md lines 9-10 are below [0.3.0]` |
| made `old fix` one line longer and added an empty line and an entry below `[0.2.0]` | the release of 0.3.0 | `CHANGELOG.md lines 9-10 are below [0.3.0], line 16 is below [0.2.0]` |
| added an entry to `CHANGELOG.md` | another file | none |
| did not touch `CHANGELOG.md` | the release of 0.3.0 | none |
| corrected a word below a released version | another file | none |
| added the heading of a version of its own | another file | none |
| is in a repository without a `CHANGELOG.md` | another file | none |
