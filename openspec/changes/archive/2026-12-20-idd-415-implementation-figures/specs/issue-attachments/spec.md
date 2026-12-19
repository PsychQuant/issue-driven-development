## ADDED Requirements

### Requirement: The figures of an implementation go through attach-upload.py

`idd-implement` Step 5b SHALL hand the figures it produced to `scripts/attach-upload.py` with `--public-policy skip`, `--create-release own` and `--record-file <file>`, and SHALL NOT upload them in another way: no asset that is already there is replaced, and the link names the host the file is on. The question of the requirement "Files that an external source brings along are downloaded and kept" applies: an attended run asks once, and the user's yes sets `--public-policy upload` or `--create-release yes`. In an unattended run the skill SHALL NOT ask, upload to a public repository, create a release on another account's repository, or stop. When the figures were not uploaded, the Implementation Complete comment SHALL carry the list from the record file; a failed upload SHALL be named there and SHALL NOT stop the implementation.

#### Scenario: an unattended implementation on a public repository draws a figure

- **WHEN** an unattended `idd-implement` produced a figure and the repository is public
- **THEN** nothing is uploaded, the Implementation Complete comment lists the figure with its size and SHA-256, and the run goes on

##### Example: figures of an implementation

| text of Step 5b | is |
| --- | --- |
| `gh release upload`, or a link that begins with `https://github.com/$GITHUB_REPO/releases/download` | absent |
| `scripts/attach-upload.py` with `--public-policy`, `--create-release` and `--record-file` | present |
| a pointer to the shared rule, and that an unattended run does not stop | present |
