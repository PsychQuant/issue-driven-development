## MODIFIED Requirements

### Requirement: idd-issue SHALL preserve all source-type adapters in multi-finding mode

The Step 1 source-type adapters (docx via che-word-mcp, pdf via che-pdf-mcp, Telegram, Apple Mail, Apple Notes, pasted text, markdown) SHALL all be supported as input sources for multi-finding mode. The mode SHALL apply uniformly regardless of source type.

For sources containing attachments (e.g., docx with images, Telegram with photos), the existing attachment-preservation rule SHALL still apply: every attachment SHALL be handed to idd-issue Step 4 for the most-relevant dispatched issue (typically the one containing the finding that references the attachment in its quote), and Step 4 SHALL upload it to the attachments release of the issue's repository. There are five exceptions and no other SHALL be inferred from similarity: (1) the user has no write access to that repository (the resolved scrub level is `enforce`, or no level reached the step); (2) the repository is public, or could not be read, and the user did not say that the files are to be uploaded there; (3) the repository is not under the account that runs the skill, holds no such release, and the user did not agree to one being created; (4) no upload is wanted: the configuration says `"attachments_mode": "local"`, or the user gave `--no-upload`; (5) it is not known whether an upload is wanted, because the skill runs in no clone of that repository and the configuration there does not name it, and the user did not say that the files are to be uploaded (capability `issue-attachments` for all five). In all five Step 4 SHALL NOT create or upload to a release there, SHALL list each attachment in the issue body by asset name and SHA-256, and SHALL NOT end as a failure. In the first three, in the fifth, and in the fourth when the working tree is of another repository, the list SHALL give the size and no local path; otherwise Step 4 SHALL keep the attachment in `.claude/.idd/attachments/issue-<N>/` of the working tree and the list SHALL give that path, relative to the repository. When there is no attachment, Step 4 SHALL NOT call GitHub at all.

#### Scenario: Docx source with images dispatches attachments to relevant issue

- **WHEN** Stage 1 extracts 3 findings from a docx, one of which references an embedded image
- **AND** Stage 2 routes that finding to a NEW issue
- **THEN** Stage 4 creates the new issue
- **AND** uploads the image to the attachments release when the repository is private, or the user said so for a public one
- **AND** embeds the image link in the new issue body

#### Scenario: The issue is on a repository the user cannot write to

- **WHEN** the new issue is on a repository where the scrub level is `enforce` and the source has one image
- **THEN** no `gh release` command names that repository
- **AND** the issue body lists the image by asset name, size and SHA-256
- **AND** the step exits 0 and one line on stderr says why the image was not uploaded

#### Scenario: A source without attachments

- **WHEN** the source has no attachment
- **THEN** Step 4 makes no GitHub call and no `attachments` release is created

##### Example: attachments by target and attachment count

| scrub level handed to Step 4 | attachments | release calls on the issue's repository | issue body | exit |
| --- | --- | --- | --- | --- |
| `enforce` | 1 | none | gains a list with asset name, size, SHA-256 | 0 |
| empty | 1 | none | gains the list | 0 |
| an unknown value | 1 | none | gains the list | 0 |
| `enforce` | 0 | none | untouched | 0 |
| `warn` | 0 | none | untouched | 0 |
| `warn`, release missing | 2 | create, then two uploads under ASCII names | left to the skill, which adds the links | 0 |
| `light`, release present | 1 | one upload, no create | left to the skill | 0 |
| `warn` with `--public-policy skip`, public repository | 1 | none | gains the list | 0 |
| `warn`, release missing, repository of another account | 1 | only a look whether the release is there | gains the list | 0 |
| `warn`, `attachments_mode` is `local` | 1 | none | gains the table with path and SHA-256 | 0 |
| `enforce`, the body edit is refused | 1 | none | not changed | 1 |
