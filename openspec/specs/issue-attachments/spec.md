# issue-attachments Specification

## Purpose

How IDD handles the files that come with an issue: which repository `scripts/process-attachments.sh` reads them from, and what happens to files a source brings along.

## Requirements

### Requirement: The target repository of process-attachments.sh is read from the repository it runs in

When `scripts/process-attachments.sh` is called without `--repo`, it SHALL decide the target repository as follows. The working directory is the one given with `--cwd`, else the caller's, and its real path SHALL be used (symbolic links resolved).

Inside a git repository the script SHALL read IDD configuration files only between the working directory and the top of that repository, nearest first. The configuration files are these three and no other: `.claude/.idd/local.json`, `.claude/issue-driven-dev.local.json`, and the front matter of `.claude/issue-driven-dev.local.md`, in that order within one directory. The first `github_repo` found SHALL be the target.

When no configuration file of the repository names `github_repo`, the target SHALL be the repository its `origin` remote names. There are two exceptions and no other SHALL be inferred from similarity. Both apply only when the repository holds no IDD configuration file at all; the script then looks further up for the first `github_repo` and SHALL use it only in one of these two cases: (1) the directory holding that configuration is inside a git repository whose `origin` names the same repository as this one's `origin` (letter case aside); (2) this repository is a git submodule, the configuration lies in its superproject, and that configuration sets `"submodules": "off"`, in which case one line on stderr SHALL say so. When such a configuration of the superproject sets `"submodules": "off"` and names no `github_repo`, the target SHALL be the repository the superproject's `origin` names, and when that names none the script SHALL exit 2; the submodule's own `origin` SHALL NOT be used. In every other case (another repository, a directory in no repository, an `origin` that cannot be read on either side, a configuration file above that names no `github_repo`) the configuration above SHALL NOT be used.

An `origin` names a repository only when its URL reads as a host and exactly two path parts, and the host is the one `gh` asks for a bare `OWNER/REPO`: the value of `GH_HOST`, else `github.com`; the alias of an ssh URL is resolved to its HostName first. A local path, a URL with more path parts and a URL on another host SHALL NOT name the target. The script SHALL NOT print the URL of a remote; for another host it SHALL print the host.

When nothing names the target, the script SHALL exit 2 with a message that names `--repo owner/repo`, SHALL ask GitHub nothing and SHALL write no manifest.

Outside any git repository the walk SHALL go from the working directory up to `$HOME` or `/`, whichever comes first, and the first `github_repo` SHALL be the target.

#### Scenario: inner clone without any configuration under a configured repository

- **WHEN** a clone whose `origin` is `inner-owner/inner` holds no IDD configuration file and lies in a subdirectory of a repository whose configuration names `outer-owner/outer`
- **THEN** the issue is read from `inner-owner/inner`

#### Scenario: second clone of the same repository under `.claude/worktrees/`

- **WHEN** a clone without a configuration lies under a repository with the same `origin`, whose configuration names `tracker-owner/tracker`
- **THEN** the issue is read from `tracker-owner/tracker`

#### Scenario: the working directory is reached through a symbolic link

- **WHEN** the working directory is a symbolic link into a repository, and the directory that holds the link has a configuration naming another repository
- **THEN** the issue is read from the repository the link leads into

#### Scenario: origin on another host

- **WHEN** no configuration names `github_repo` and `origin` is `https://gitlab.com/o/r.git`
- **THEN** the script exits 2, names the host and `--repo owner/repo`, asks GitHub nothing and writes no manifest

##### Example: where the target comes from

| working directory | IDD configuration in its repository | `origin` of its repository | configuration above the repository | target |
| --- | --- | --- | --- | --- |
| inner clone | `local.json` with only `ci` | `inner-owner/inner` | names `outer-owner/outer` | `inner-owner/inner` |
| inner clone | none | `inner-owner/inner` | in a repository with origin `outer-owner/outer`, names `outer-owner/outer` | `inner-owner/inner` |
| inner clone | legacy `.md` without `github_repo` | `inner-owner/inner` | names `outer-owner/outer` | `inner-owner/inner` |
| inner clone | legacy `.md` with `github_repo: md-owner/md` | `inner-owner/inner` | names `outer-owner/outer` | `md-owner/md` |
| clone under `.claude/worktrees/` | none | `Outer-Owner/Outer` over ssh | in a repository with origin `outer-owner/outer`, names `tracker-owner/tracker` | `tracker-owner/tracker` |
| linked worktree of the outer repository | none | `outer-owner/outer` | the same repository, names `tracker-owner/tracker` | `tracker-owner/tracker` |
| inner clone | none | none | names `outer-owner/outer` | none: exit 2 |
| submodule of the outer repository | none | `lib-owner/lib` | the superproject's, names `outer-owner/outer` | `lib-owner/lib` |
| submodule of the outer repository | none | `lib-owner/lib` | the superproject's, names `outer-owner/outer` and sets `"submodules": "off"` | `outer-owner/outer` |
| submodule of a superproject with origin `super-owner/super` | none | `lib-owner/lib` | the superproject's, sets `"submodules": "off"`, no `github_repo` | `super-owner/super` |
| submodule of a superproject without an origin | none | `lib-owner/lib` | the superproject's, sets `"submodules": "off"`, no `github_repo` | none: exit 2 |
| submodule of the outer repository | none | `lib-owner/lib` | the superproject's, names neither `github_repo` nor `submodules` | `lib-owner/lib` |
| inner clone that is no submodule | none | `inner-owner/inner` | names `outer-owner/outer` and sets `"submodules": "off"` | `inner-owner/inner` |
| repository under a plain directory | none | `proj-owner/proj` | in no repository, names `ws-owner/ws` | `proj-owner/proj` |
| plain directory, in no repository | (not applicable) | (not applicable) | names `ws-owner/ws` | `ws-owner/ws` |
| repository | none | `https://gitlab.com/group/sub/repo.git` | none | none: exit 2 |
| repository | none | `https://gitlab.com/o/r.git` | none | none: exit 2, the message names `gitlab.com` |
| repository, `GH_HOST=ghe.example.test` | none | `https://ghe.example.test/o/r.git` | none | `o/r` |


<!-- @trace
source: idd-636-submodule-off-without-repo
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/process-attachments.sh
  - plugins/issue-driven-dev/references/followup-ledger.md
  - plugins/issue-driven-dev/scripts/followup-ledger.py
  - plugins/issue-driven-dev/rules/process-attachments.md
tests:
  - plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh
  - plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh
-->

---
### Requirement: attach-upload.py decides before it publishes

`scripts/attach-upload.py --repo R --issue N --scrub-level LEVEL [--release NAME] [--public-policy upload|skip] [--create-release own|yes] [--record-file PATH] [--mention-attested LOGINS] [--email-attested ADDRESSES] [--check] [--file PATH [--desc TEXT]]...` SHALL be the one place that puts the files of a source on GitHub. It SHALL have exactly these three outcomes, all with exit status 0, and no fourth SHALL be inferred:

| outcome | when | what it does | stdout, one line a file |
| --- | --- | --- | --- |
| nothing to do | no `--file` | calls `gh` not at all | (none) |
| uploaded | none of the three cases below holds | ensures the release (default name `attachments`), uploads each file under `issue_<N>_<desc>.<ext>` | `uploaded`, asset name, URL, separated by tabs |
| not uploaded | one of the three cases below holds | creates no release and uploads nothing; records a list of asset name, size and SHA-256 | `not-uploaded`, asset name, bytes, SHA-256, separated by tabs |

Files SHALL NOT be uploaded in exactly these three cases, looked at in this order, and no fourth SHALL be inferred from similarity:

1. **No write access**: `LEVEL` is anything other than `warn` or `light`. `enforce`, an empty value and a value that is not known all count. The repository is not asked.
2. **Public repository under `--public-policy skip`**: the repository did not answer that it is private (it is public, or it could not be read). The answer SHALL be read over REST. Without `--public-policy`, or with `upload`, visibility SHALL NOT be looked at.
3. **No release on a repository of another account**: the release is not there (it could not be read), `--create-release` is `own` or not given, and the `OWNER` part of the repository is not the login of the account that runs the script, letter case aside, or that login could not be read. With `--create-release yes` the release SHALL be created. The permission SHALL be decided again at the moment of the creation: a release that was there at the first look and is gone by then SHALL NOT be created without it, and the files are not uploaded for this reason. A release that is there SHALL be used, whoever owns the repository.

In the first two cases the script SHALL make no release call at all; in the third it SHALL only look whether the release is there.

The URL the script prints for an uploaded file SHALL name the host the file is on: the host of `--repo HOST/OWNER/REPO`, else the value of `GH_HOST`, else `github.com`, in lower case.

The asset name SHALL hold only ASCII letters, digits, `.`, `_` and `-`: every other byte of the description is folded to `_`, runs are collapsed, and a description that folds to nothing becomes `attachment_<index>`; an extension with no ASCII letter or digit, or none, becomes `bin`. Without `--desc` the name SHALL be `attachment_<index>` too: the file's own name SHALL NOT be published. A name that an asset of the release already has SHALL be changed by a numeric suffix and SHALL NOT be overwritten. The script SHALL NOT pass `--clobber`; when the name was taken between the reading of the list and the upload it SHALL read the list again and take another name, at most five times for one file. When the list of assets cannot be read, the script SHALL upload nothing more, print gh's reason and exit 1.

The list of files that were not uploaded SHALL NOT hold a local path or the original file name. Without `--record-file` it SHALL be added to the body of issue `N` through `scripts/gh-egress.sh`, keeping the rest of the body, and a list from an earlier run SHALL be replaced, not repeated. The values of `--mention-attested` and `--email-attested` SHALL be handed to `scripts/gh-egress.sh` unchanged for that edit. With `--record-file` it SHALL be written to that file and the issue body SHALL NOT be edited. One line on stderr SHALL give the reason, followed by where each file is on the local machine.

With `--check` the script SHALL write nothing, on GitHub or on disk, and SHALL print one line, `plan<TAB>WORD<TAB>REASONS`, with exit status 0. `WORD` SHALL be one of exactly these four: `nothing` (no `--file`; `gh` is not called), `upload` (the same call without `--check` would upload every file), `not-uploaded` (no write access, which nobody can allow), and `ask`. With `ask`, `REASONS` SHALL name, separated by commas, every thing a person can allow and has not allowed yet; `public-repo` is allowed with `--public-policy upload`, and `new-release` with `--create-release yes`.

The script SHALL exit 1 when an upload fails or when the list cannot be written to the issue body, and SHALL exit 2, having done nothing, for a wrong call: a missing `--repo`, `--issue` or `--scrub-level`, an issue that is not a number, a repository that is not `OWNER/REPO` or `HOST/OWNER/REPO`, a `GH_HOST` that is not a host name while `--repo` names no host, a `--file` that is not a file, a `--desc` without its `--file`, an unknown `--public-policy` or `--create-release`, a release name with other characters than letters, digits, `.`, `_` and `-`.

#### Scenario: no write access

- **WHEN** the script is called with `--scrub-level enforce` and one file
- **THEN** no `gh release` command and no `…/releases` API path is called, the issue body gains the list, and the exit status is 0

#### Scenario: an asset of that name exists

- **WHEN** the release already holds `issue_10_report.pdf` and two files are given with the description `report`
- **THEN** the uploads are named `issue_10_report_001.pdf` and `issue_10_report_002.pdf`, and the existing asset is not replaced

#### Scenario: public repository under the skip policy

- **WHEN** the script is called with `--scrub-level warn --public-policy skip --record-file F` and the repository is public
- **THEN** nothing is uploaded, `F` holds the list with the words `公開 repo，未上傳`, and the issue body is not edited

##### Example: what --check answers

| `--scrub-level` | `--public-policy` | repository answers | files | WORD | REASONS |
| --- | --- | --- | --- | --- | --- |
| `warn` | `skip` | (not asked) | none | `nothing` | empty |
| `enforce` | `skip` | (not asked) | one | `not-uploaded` | `no-write-access` |
| `warn` | `skip` | public, or the read fails | one | `ask` | `public-repo` |
| `light` | `skip` | private | one | `upload` | empty |
| `warn` | `upload` | (not asked) | one | `upload` | empty |
| `warn`, the release is missing, another account's repository | (not given) | (not asked) | one | `ask` | `new-release` |
| `warn`, the release is missing, another account's repository | `skip` | public | one | `ask` | `public-repo,new-release` |

##### Example: what attach-upload.py does with the files

| `--scrub-level` | `--public-policy` | repository answers | files | gh calls | stdout | exit |
| --- | --- | --- | --- | --- | --- | --- |
| any | any | (not asked) | none | none | empty | 0 |
| `enforce` | (not given) | (not asked) | `年會議程.pdf`, description `tpa2026_agenda` | issue read, body edit; no release call | `not-uploaded`, `issue_7_tpa2026_agenda.pdf`, bytes, SHA-256 | 0 |
| empty, `bogus`, `ENFORCE` | (not given) | (not asked) | one | issue read, body edit; no release call | one `not-uploaded` line | 0 |
| `warn` | (not given) | (not asked) | descriptions `tpa2026_年會議程` and `成果發表` | release view, create, two uploads | `uploaded` for `issue_10_tpa2026.pdf` and `issue_10_attachment_002.png` | 0 |
| `warn`, the release holds `issue_10_report.pdf` | (not given) | (not asked) | two with description `report` | uploads of `issue_10_report_001.pdf`, `issue_10_report_002.pdf` | two `uploaded` lines | 0 |
| `warn`, the assets cannot be listed | (not given) | (not asked) | one | release view, no upload | empty; stderr gives gh's reason | 1 |
| `warn`, the name is taken after the list was read | (not given) | (not asked) | description `report` | a refused upload, a second list, an upload | `uploaded` for `issue_10_report_001.pdf`; no asset is replaced | 0 |
| `warn` | (not given) | (not asked) | `shot one.png` and `年會議程.pdf`, no description | two uploads | `uploaded` for `issue_10_attachment_001.png` and `issue_10_attachment_002.pdf` | 0 |
| `enforce`, the body holds an address | (not given) | (not asked) | one, with `--email-attested` naming the address | issue read, body edit | one `not-uploaded` line; without the flag: exit 1, and the message names the address | 0 |
| `light` | `skip`, with `--record-file` | private | one | repository read, upload | one `uploaded` line | 0 |
| `warn` | `skip`, with `--record-file` | public, or the read fails | one | repository read only | one `not-uploaded` line; the file holds the list with `公開 repo，未上傳` | 0 |
| `warn` | `skip`, no `--record-file` | public | one | repository read, issue read, body edit; no release call | one `not-uploaded` line; the issue body gains the list with `公開 repo，未上傳` | 0 |
| `warn` | `upload` | (not asked) | one | upload | one `uploaded` line | 0 |
| `enforce` | `skip`, with `--record-file` | (not asked) | one | none | one `not-uploaded` line; the file holds the list with the no-write-access reason | 0 |
| `warn`, release missing, `OWNER` is not the login, or the login cannot be read | (not given) | (not asked) | one | release view, login, issue read, body edit; no create, no upload | one `not-uploaded` line; the list says that no release was created | 0 |
| the same, and the release was there at the first look only | (not given) | (not asked) | one | two release views, login, issue read, body edit; no create | one `not-uploaded` line | 0 |
| the same, with `--record-file` | (not given) | (not asked) | one | release view, login | one `not-uploaded` line; the file holds the list | 0 |
| the same, with `--create-release yes` | (not given) | (not asked) | one | release view, create, upload | one `uploaded` line | 0 |
| `warn`, release present, `OWNER` is not the login | (not given) | (not asked) | one | release view, upload | one `uploaded` line | 0 |
| `warn`, release missing, `OWNER` is the login in other letter case | (not given) | (not asked) | one | release view, login, create, upload | one `uploaded` line | 0 |
| `warn`, release present, `GH_HOST=gh.corp.test`, `--repo o/r` | (not given) | (not asked) | one | release view, upload | `uploaded`, with a URL on `https://gh.corp.test/o/r/` | 0 |
| `warn`, release present, `GH_HOST=gh.corp.test`, `--repo other.test/o/r` | (not given) | (not asked) | one | release view, upload | `uploaded`, with a URL on `https://other.test/o/r/` | 0 |
| `warn`, `GH_HOST` is `bad host` | (not given) | (not asked) | one | none | empty | 2 |
| `warn`, the upload fails | (not given) | (not asked) | one | upload | empty; stderr names the asset | 1 |
| `enforce`, the body edit is refused | (not given) | (not asked) | one | issue read, refused edit | empty | 1 |
| (missing) | (not given) | (not asked) | one | none | empty | 2 |


<!-- @trace
source: idd-430-permission-at-creation
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/attach-upload.py
  - plugins/issue-driven-dev/scripts/find-idd-config.sh
  - plugins/issue-driven-dev/scripts/process-attachments.sh
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/attachment_links.py
tests:
  - plugins/issue-driven-dev/scripts/tests/attach-upload/test.sh
  - plugins/issue-driven-dev/scripts/tests/find-idd-config/test.sh
  - plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh
  - plugins/issue-driven-dev/scripts/tests/blocked-by-handler/test.sh
-->

---
### Requirement: Files that an external source brings along are downloaded and kept

When a skill reads an external source (a Telegram message, a mail, a document) that carries files which are not on the issue yet, the files SHALL be kept by the rule in `rules/process-attachments.md`, section「外部來源帶來的檔案」, which is the single source for it. The rule SHALL apply to exactly these two and no third SHALL be inferred from similarity: `idd-issue` Step 1, and every type of `idd-comment` (`decision`, `note`, `question`, `correction`, `link`, `errata`, `reply`), where only whether the quoted message carries a file matters, not the type.

The files SHALL be downloaded to a temporary directory of the session, not into the working tree. For Telegram the download SHALL use `mcp__plugin_che-telegram-mcp_telegram-all__download_message_media` with `chat_id`, `message_id` and `output_dir`, one message a call, and the returned `path` SHALL be what is handed on. A tool whose definition is not loaded yet SHALL be loaded before it is taken to be missing. The manual fallback (the user saves the file) SHALL be used only when the call failed, and its prompt SHALL carry the reason the tool returned. A file SHALL NOT be skipped silently.

After the download the files SHALL go to `scripts/attach-upload.py`. `idd-comment` SHALL call it with `--public-policy skip --record-file <file>`: on a private repository the files are uploaded and linked in the comment; on a public repository, or one whose visibility could not be read, they are not uploaded and the comment carries the list of asset name, size and SHA-256 with the words `公開 repo，未上傳`. `idd-issue` SHALL call it with `--public-policy skip` and without `--record-file`: on such a repository the same list goes into the issue body. Both skills SHALL use `--public-policy upload` only when the user said in this conversation that the files are to be uploaded to the public repository.

This holds on a public repository for every file, whoever made it: a file of a third party, the attachment of a mail, and a screenshot the user pasted are treated alike. `idd-issue` SHALL first make the same call with `--check` in an attended run, and when the answer is `ask` it SHALL ask the user once for the whole run, with all files, all repositories and all reasons in that one question; no answer counts as no. When the user already said it in this conversation, it SHALL NOT ask. `idd-comment` SHALL NOT ask: it reports that the files were not uploaded and that the user can have them uploaded. `--create-release yes` SHALL be used only when the user agreed, in that same question or before, to a release being created on that repository; agreeing to the upload alone is not that.

In an unattended run neither skill SHALL ask, create a release on another account's repository, upload to a public one, or stop the run for it; the report SHALL name the files that were not uploaded.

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
| `idd-issue` | private, write access | nothing | `--public-policy skip` | links to the uploaded assets |
| `idd-issue`, attended | public, write access | nothing before; "yes" to the one question | `--check`, then `--public-policy upload` | links to the uploaded assets |
| `idd-issue`, attended | public, write access | nothing before; "no", or no answer | `--check`, then `--public-policy skip` | the list, with `公開 repo，未上傳` |
| `idd-issue` | public, write access | upload them | `--public-policy upload`, no question | links to the uploaded assets |
| `idd-issue`, unattended | public, write access | nothing | `--public-policy skip`, no question | the list, with `公開 repo，未上傳` |
| `idd-issue`, attended | private, another account's, no release | "yes" to creating the release | `--check`, then `--public-policy skip --create-release yes` | links to the uploaded assets |
| `idd-issue`, unattended, or `idd-comment` | private, another account's, no release | nothing | `--public-policy skip`, no question | the list, which says that no release was created |

<!-- @trace
source: idd-430-no-release-on-others-repos
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/rules/process-attachments.md
  - plugins/issue-driven-dev/scripts/attach-upload.py
  - docs/commands.md
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/attach-upload/test.sh
  - plugins/issue-driven-dev/scripts/tests/attachment-retention/test.sh
-->

---
### Requirement: Attachment links are read on the host the issue is on

`scripts/process-attachments.sh` SHALL read attachment links on `github.com` and on the host of the issue, and on no other: the host of `--repo HOST/OWNER/REPO`, else the value of `GH_HOST`, else `github.com`. The host SHALL NOT be taken from the text of the issue. What counts as an attachment on these hosts, and which of those links are refused, is the requirement "An attachment URL is judged before a token is sent". A host name SHALL be compared, and the token chosen, without regard to letter case; the URL is requested and recorded with its host in lower case. A value that is not a host name SHALL end the script with exit status 2 before anything is read.

A release asset SHALL be looked up and fetched through the API of the host its URL names. A request SHALL carry the token `gh` holds for the host of that request and no other token; when `gh` holds none, it SHALL carry none.

A link that looks like an attachment and is not fetched SHALL NOT be reported as "no attachments". These are exactly three kinds and no fourth SHALL be inferred from similarity: a link that begins like one of the attachment forms and has another number of path segments; a `/releases/download/` link on any other host; and, on a host of the issue that is not `github.com`, the links `/storage/user/N/files/…` and `/OWNER/REPO/assets/N/…`. `download` and `check` SHALL name each one on stderr, together with the hosts that are read, and SHALL keep the exit status they have without it. `check` SHALL compare the links with the manifest in one order, whatever the locale is: what was just downloaded is not new.

#### Scenario: the issue is on another host

- **WHEN** `GH_HOST` is `ghe.corp.test` and the issue links an asset of `https://ghe.corp.test/o/r/releases/download/attachments/`
- **THEN** `download` fetches it from the API of that host with the token of that host, and the manifest lists it

#### Scenario: the host was not named

- **WHEN** `GH_HOST` is not set, `--repo` is `o/r`, and the issue links a release asset on `ghe.corp.test`
- **THEN** `download` exits 0, does not say that the issue has no attachments, and names the link and `GH_HOST` on stderr

##### Example: attachment links by host

| host of the issue | link in the issue | what happens | token sent |
| --- | --- | --- | --- |
| `ghe.corp.test`, from `GH_HOST` in either letter case or from `--repo` | `https://ghe.corp.test/o/r/releases/download/attachments/shot.png` | fetched from `https://ghe.corp.test/api/v3/…/releases/assets/701` | of `ghe.corp.test` |
| `ghe.corp.test` | `https://ghe.corp.test/user-attachments/files/4/n.pdf` | fetched | of `ghe.corp.test` |
| `ghe.corp.test` | `https://github.com/user-attachments/files/9/notes.pdf` | fetched | of `github.com`, or none when `gh` holds none |
| `github.com` | `https://ghe.corp.test/o/r/releases/download/attachments/shot.png` | named on stderr, not fetched; `download` and `check` exit 0 | none |
| `ghe.corp.test` | `https://ghe-corp.test/x/y/releases/download/t/z.png` | named on stderr, not fetched | none |
| `ghe.corp.test` | `https://ghe.corp.test/storage/user/7/files/ab-cd`, `https://ghe.corp.test/o/r/assets/7/ab-cd` | named on stderr, not fetched | none |
| `bad host\|x` | any | exit 2, no manifest | none |


<!-- @trace
source: idd-831-host-case-and-old-images
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/lib/attachment_links.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/process-attachments.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh
-->

---
### Requirement: An attachment URL is judged before a token is sent

The text of an issue is written by anyone, and a request for an attachment carries a token. `scripts/lib/attachment_links.py` SHALL judge every link before `scripts/process-attachments.sh` requests it, on the path without query and fragment, segment by segment. Only these forms, each with its exact number of segments, SHALL be requested, and no other SHALL be inferred from similarity:

1. on `github.com` and the host of the issue: `/user-attachments/files/N/NAME`
2. there: `/user-attachments/assets/ID`, or the same with one `NAME` after it
3. there: `/OWNER/REPO/files/N/NAME`
4. there: `/OWNER/REPO/releases/download/TAG/NAME`
5. on `github.com` only: `/OWNER/REPO/assets/N/ID`, which its web page wrote until 2023
6. on `user-images.githubusercontent.com` and `private-user-images.githubusercontent.com`: `/USER/NAME`

A link with one of these beginnings in whose path a segment, percent-decoded, is `.` or `..`, or holds `/` or a backslash, SHALL NOT be requested in any way. `download` SHALL record it in the manifest with `filename` `null` and `error` `unsafe_filename`, without `reason`, SHALL fetch the other attachments, and SHALL exit 1 as for any refused name.

`curl` SHALL be called with `--path-as-is` and `--globoff`, so that what is requested is the path that was judged. A redirect to another host SHALL be followed without the token.

#### Scenario: a link whose path climbs out of the attachment

- **WHEN** an issue body holds `https://github.com/user-attachments/files/%2e%2e/a.pdf` and an ordinary attachment
- **THEN** no request is made for the first, the manifest records it as `unsafe_filename`, the second is fetched, and `download` exits 1

#### Scenario: the download answers with a redirect to another host

- **WHEN** the host of an attachment URL redirects to another host
- **THEN** the file is fetched from there, and the request to that host has no `Authorization` header

##### Example: links that are refused or not fetched

| path on `github.com` | what happens |
| --- | --- |
| `/user-attachments/files/../../settings/tokens`, `/user-attachments/files/1/./a.pdf` | refused, `unsafe_filename` in the manifest |
| `/user-attachments/files/%2e%2e/a.pdf`, `…/%2E%2e/a.pdf`, `…/.%2e/a.pdf`, `…/%2E/a.pdf` | refused |
| `/user-attachments/files/1%2f..%2fb/a.pdf`, `…/1/a%2Fb.pdf`, `…/1/a%5cb.pdf`, `…/1\2/a.pdf` | refused |
| `/../r/releases/download/v1/a.zip`, `/o/r/releases/download/../a.zip`, `/o/r/releases/download/%2e%2e/%2e%2e/settings` | refused |
| `/user-attachments/files/1/a/b.pdf`, `/user-attachments/files/a.pdf`, `/user-attachments/files/x/a.pdf`, `/user-attachments/assets/1/a/b.png` | not requested, named on stderr, exit 0 |
| `/o/r/assets/1/%2e%2e` | refused |
| `/o/r/assets/1502855/04f7ee72-eb58` | fetched |
| `/o/r/assets/1/a/b` | not requested, named on stderr, exit 0 |
| `/o/r/files/1/a/b.pdf`, `/o/r/releases/download/v1/a/b.zip` | not requested, named on stderr, exit 0 |
| `/user-attachments/files/1/..a.pdf`, `/o/r/files/12/a%20b.pdf`, `/o/r/releases/download/v1.0/a.zip` | fetched |


<!-- @trace
source: idd-831-host-case-and-old-images
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/scripts/lib/attachment_links.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/scripts/process-attachments.sh
tests:
  - plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh
-->

---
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

<!-- @trace
source: idd-415-implementation-figures
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/rules/process-attachments.md
  - plugins/issue-driven-dev/scripts/attach-upload.py
  - plugins/issue-driven-dev/scripts/find-idd-config.sh
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/attachment_links.py
  - plugins/issue-driven-dev/skills/idd-implement/SKILL.md
  - plugins/issue-driven-dev/scripts/process-attachments.sh
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/find-idd-config/test.sh
  - plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh
  - plugins/issue-driven-dev/scripts/tests/blocked-by-handler/test.sh
  - plugins/issue-driven-dev/scripts/tests/attachment-retention/test.sh
  - plugins/issue-driven-dev/scripts/tests/attach-upload/test.sh
-->

---
### Requirement: An issue without attachments leaves no manifest

`process-attachments.sh download` SHALL write no file and no folder for an issue that has no attachment and no manifest, SHALL say that the issue has no attachments, and SHALL exit 0. When a manifest of the issue is there, it SHALL be brought up to date with an empty `files` list. `check` and `verify` SHALL go on exiting 0 for such an issue without a manifest.

#### Scenario: no attachment

- **WHEN** `idd-diagnose` runs for an issue without attachments in a clean repository
- **THEN** `git status` shows nothing that `download` wrote

##### Example: download for an issue without attachments

| manifest of the issue | exit | afterwards |
| --- | --- | --- |
| none | 0 | no file and no folder |
| lists one file | 0 | its `files` list is empty |

<!-- @trace
source: idd-404-run-state-ignored
updated: 2026-12-20
code:
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/scripts/process-attachments.sh
  - plugins/issue-driven-dev/scripts/close-stage.py
  - plugins/issue-driven-dev/scripts/lib/unattended-state.sh
  - plugins/issue-driven-dev/references/working-tree-writers.md
  - plugins/issue-driven-dev/scripts/lib/runtime-ignore.sh
  - plugins/issue-driven-dev/references/unattended-contract.md
tests:
  - plugins/issue-driven-dev/scripts/tests/unattended-state/test.sh
  - plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh
-->