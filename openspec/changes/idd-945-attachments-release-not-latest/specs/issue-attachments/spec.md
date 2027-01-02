## ADDED Requirements

### Requirement: The release for attachments is kept out of releases/latest

The release for attachments holds files of issues and no version of a program, while download links and updaters read `/releases/latest` to find the newest version. When `scripts/attach-upload.py` creates the release, whatever its name, it SHALL create it as a prerelease and SHALL ask GitHub not to mark it as the latest (`gh release create` with `--prerelease` and `--latest=false`). The first is what keeps it out: GitHub answers `releases/latest` with the newest release that is neither a draft nor a prerelease, so with `--latest=false` alone the release for attachments is still the latest of a repository that has no other.

A release that is there already SHALL be used as it is: the script SHALL NOT edit it, also when it is the latest release of the repository. Somebody can have made it, or use it for more than attachments.

#### Scenario: the first attachment of a repository with a released program

- **GIVEN** a repository whose releases are versions of a program, with no release `attachments`
- **WHEN** `attach-upload.py` uploads a file of an issue to it
- **THEN** the release it creates for the file is a prerelease and is not marked as the latest
- **AND** `/releases/latest` leads to the newest version of the program, as before

##### Example: how the release for attachments is created

| the release | the repository | the call has | what `gh` is asked for |
| --- | --- | --- | --- |
| not there | one's own | nothing more | create `attachments` with `--prerelease` and `--latest=false` |
| not there | of another owner | `--create-release yes` | create `attachments` with `--prerelease` and `--latest=false` |
| not there | one's own | `--release files` | create `files` with `--prerelease` and `--latest=false` |
| there | one's own | nothing more | neither to create nor to edit a release |

- **GIVEN** write access to the repository, and one file for an issue
- **WHEN** `attach-upload.py` runs
- **THEN** `gh` is called as the row says, and the file is uploaded
