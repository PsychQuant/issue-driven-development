## ADDED Requirements

### Requirement: Files that an external source brings along are downloaded and kept

When a skill reads an external source (a Telegram message, a mail, a document) that carries files which are not on the issue yet, the files SHALL be kept by the rule in `rules/process-attachments.md`, section「外部來源帶來的檔案」, which is the single source for it. The rule SHALL apply to exactly these two and no third SHALL be inferred from similarity: `idd-issue` Step 1, and every type of `idd-comment` (`decision`, `note`, `question`, `correction`, `link`, `errata`, `reply`), where only whether the quoted message carries a file matters, not the type.

The files SHALL be downloaded to a temporary directory of the session, not into the working tree. For Telegram the download SHALL use `mcp__plugin_che-telegram-mcp_telegram-all__download_message_media` with `chat_id`, `message_id` and `output_dir`, one message a call, and the returned `path` SHALL be what is handed on. A tool whose definition is not loaded yet SHALL be loaded before it is taken to be missing. The manual fallback (the user saves the file) SHALL be used only when the call failed, and its prompt SHALL carry the reason the tool returned. A file SHALL NOT be skipped silently.

After the download the files SHALL go to `scripts/attach-upload.py`. `idd-comment` SHALL call it with `--public-policy skip --record-file <file>`: on a private repository the files are uploaded and linked in the comment; on a public repository, or one whose visibility could not be read, they are not uploaded and the comment carries the list of asset name, size and SHA-256 with the words `公開 repo，未上傳`. `idd-comment` SHALL use `--public-policy upload` only when the user said in this conversation that the files are to be uploaded to the public repository. `idd-issue` SHALL call the script without `--public-policy`.

When a file could not be kept, the comment or issue SHALL name the file and the reason. `idd-comment` Step 0 SHALL list this step as a task.

#### Scenario: a note about a Telegram message with a PDF, on a public repository

- **WHEN** `idd-comment --type note` quotes a Telegram message that carries a PDF and the issue is on a public repository
- **THEN** the PDF is downloaded with `download_message_media` to a session temporary directory
- **AND** it is not uploaded, and the comment lists its asset name, size and SHA-256 with `公開 repo，未上傳`

#### Scenario: the download call fails

- **WHEN** `download_message_media` returns an error for a message
- **THEN** the skill lists the file with the returned reason and asks the user to save it, and does not write that the file is only in Telegram

##### Example: files of an external source by skill and repository

| skill | repository | what the user said | call to attach-upload.py | in the issue or comment |
| --- | --- | --- | --- | --- |
| `idd-comment`, any type | private, write access | nothing | `--public-policy skip --record-file F` | links to the uploaded assets |
| `idd-comment`, any type | public, write access | nothing | `--public-policy skip --record-file F` | the list from `F`, with `公開 repo，未上傳` |
| `idd-comment`, any type | public, write access | upload them | `--public-policy upload` | links to the uploaded assets |
| `idd-comment`, any type | no write access | nothing | `--public-policy skip --record-file F` | the list from `F`, with the no-write-access reason |
| `idd-issue` | any, write access | nothing | no `--public-policy` | links to the uploaded assets |
