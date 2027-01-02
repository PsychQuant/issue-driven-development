# issue-attachments Specification

## Purpose

How IDD handles the files that come with an issue: which repository `scripts/process-attachments.sh` reads them from, and what happens to files a source brings along.

## Requirements

### Requirement: The target repository of process-attachments.sh is read from the repository it runs in

When `scripts/process-attachments.sh` is called without `--repo`, it SHALL decide the target repository as follows. The working directory is the one given with `--cwd`, else the caller's, and its real path SHALL be used (symbolic links resolved).

Inside a git repository the script SHALL read IDD configuration files only between the working directory and the top of that repository, nearest first. The configuration files are these three and no other: `.claude/.idd/local.json`, `.claude/issue-driven-dev.local.json`, and the front matter of `.claude/issue-driven-dev.local.md`, in that order within one directory. The first `github_repo` found SHALL be the target.

When no configuration file of the repository names `github_repo`, the target SHALL be the repository its `origin` remote names. There are two exceptions and no other SHALL be inferred from similarity. Both apply only when the repository holds no IDD configuration file at all; the script then looks further up for the first `github_repo` and SHALL use it only in one of these two cases: (1) the directory holding that configuration is inside a git repository whose `origin` names the same repository as this one's `origin` (letter case aside); (2) this repository is a git submodule, the configuration lies in its superproject, and that configuration sets `"submodules": "off"`, in which case one line on stderr SHALL say so. When such a configuration of the superproject sets `"submodules": "off"` and names no `github_repo`, the target SHALL be the repository the superproject's `origin` names, and when that names none the script SHALL exit 2; the submodule's own `origin` SHALL NOT be used. In every other case (another repository, a directory in no repository, an `origin` that cannot be read on either side, a configuration file above that names no `github_repo`) the configuration above SHALL NOT be used.

An `origin` names a repository only when its URL reads as a host and exactly two path parts, and the host is the one `gh` asks for a bare `OWNER/REPO`: the value of `GH_HOST`, else `github.com`; the alias of an ssh URL is resolved to its HostName first. In a Claude Code cloud session, and only there, an `http` or `https` URL whose host is `127.0.0.1` or `localhost`, the git proxy of the session, SHALL read as the repository of `github.com` that its last two path parts name. A local path, any other URL with more path parts and a URL on another host SHALL NOT name the target. The script SHALL NOT print the URL of a remote; for another host it SHALL print the host.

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

`scripts/attach-upload.py --repo R --issue N --scrub-level LEVEL [--release NAME] [--public-policy upload|skip] [--create-release own|yes] [--record-file PATH] [--mention-attested LOGINS] [--email-attested ADDRESSES] [--shown DIGEST] [--no-upload yes|no] [--cwd DIR] [--check] [--file PATH [--desc TEXT]]...` SHALL be the one place that puts the files of a source on GitHub. It SHALL have exactly these four outcomes, all with exit status 0, and no fifth SHALL be inferred:

| outcome | when | what it does | stdout, one line a file |
| --- | --- | --- | --- |
| nothing to do | no `--file` | calls `gh` not at all | (none) |
| uploaded | an upload is wanted, and none of the cases below holds | ensures the release (default name `attachments`), uploads each file under `issue_<N>_<desc>.<ext>` | `uploaded`, asset name, URL, separated by tabs |
| kept here | no upload is wanted, and neither of the first two cases below holds | creates no release and uploads nothing; keeps each file in the working tree and lists it (requirement "Attachments can be kept on this machine") | `local`, asset name, path, bytes, SHA-256, separated by tabs |
| not uploaded | one of the six cases below holds | creates no release and uploads nothing; records a list of asset name, size and SHA-256 | `not-uploaded`, asset name, bytes, SHA-256, separated by tabs |

Files SHALL be neither uploaded nor kept here in exactly these six cases, looked at in this order, and no seventh SHALL be inferred from similarity:

1. **No write access**: `LEVEL` is anything other than `warn` or `light`. `enforce`, an empty value and a value that is not known all count. The repository is not asked.
2. **The working tree of another repository**: no upload is wanted, and `scripts/find-idd-config.sh repo` names for `DIR` (the value of `--cwd`, else the current directory) another repository than `R`, one on another host, or none. The folder an attachment is kept in has only the number of the issue in its name.
3. **A Claude Code cloud session** (`CLAUDE_CODE_REMOTE` is exactly `true`): an upload is wanted. `gh` reads a release through GraphQL, which is blocked there, and that refusal does not mean that the release is missing (#958). No flag SHALL allow it.
4. **Whose setting it is cannot be told, under `--public-policy skip`**: an upload is wanted, `DIR` is no clone of `R` (its `origin` is another repository, or there is none), and the configuration in effect there names `R` nowhere, neither as `github_repo` nor as `tracking_upstream`. The clone of `R` may say `local`. With `--public-policy upload` a person has decided, and this SHALL NOT be looked at.
5. **Public repository under `--public-policy skip`**: the repository did not answer that it is private (it is public, or it could not be read). The answer SHALL be read over REST. Without `--public-policy`, or with `upload`, visibility SHALL NOT be looked at.
6. **No release on a repository of another account**: the release is not there (it could not be read), `--create-release` is `own` or not given, and the `OWNER` part of the repository is not the login of the account that runs the script, letter case aside, or that login could not be read. With `--create-release yes` the release SHALL be created. The permission SHALL be decided again at the moment of the creation: a release that was there at the first look and is gone by then SHALL NOT be created without it, and the files are not uploaded for this reason. A release that is there SHALL be used, whoever owns the repository.

In the first five cases, and when files are kept here, the script SHALL make no release call at all; in the sixth it SHALL only look whether the release is there.

The URL the script prints for an uploaded file SHALL name the host the file is on: the host of `--repo HOST/OWNER/REPO`, else the value of `GH_HOST`, else `github.com`, in lower case.

The asset name SHALL hold only ASCII letters, digits, `.`, `_` and `-`: every other byte of the description is folded to `_`, runs are collapsed, and a description that folds to nothing becomes `attachment_<index>`; an extension with no ASCII letter or digit, or none, becomes `bin`. Without `--desc` the name SHALL be `attachment_<index>` too: the file's own name SHALL NOT be published. A name that an asset of the release already has SHALL be changed by a numeric suffix and SHALL NOT be overwritten. The script SHALL NOT pass `--clobber`; when the name was taken between the reading of the list and the upload it SHALL read the list again and take another name, at most five times for one file. When the list of assets cannot be read, the script SHALL upload nothing more, print gh's reason and exit 1.

The list of files that were not uploaded SHALL NOT hold a local path or the original file name. Without `--record-file` it SHALL be added to the body of issue `N` through `scripts/gh-egress.sh`, keeping the rest of the body, and a list from an earlier run SHALL be replaced, not repeated. The values of `--mention-attested`, `--email-attested` and `--shown` SHALL be handed to `scripts/gh-egress.sh` unchanged for that edit. In a Claude Code cloud session, when that edit is not made, such as when a person has to see the whole text first (#778), the script SHALL keep the text in a file that only the user can read, name it on stderr, and exit 1; the same call with `--shown` and the digest that was printed SHALL send it. The same SHALL hold for the table of the files kept here. With `--record-file` it SHALL be written to that file and the issue body SHALL NOT be edited. One line on stderr SHALL give the reason, followed by where each file is on the local machine.

With `--check` the script SHALL write nothing, on GitHub or on disk, and SHALL print one line, `plan<TAB>WORD<TAB>REASONS`, with exit status 0. `WORD` SHALL be one of exactly these five: `nothing` (no `--file`; `gh` is not called), `upload` (the same call without `--check` would upload every file), `local` (every file would be kept here), `not-uploaded` (`REASONS` is `no-write-access`, `other-repo` or `cloud-session`, which nobody can allow), and `ask`. With `ask`, `REASONS` SHALL name, separated by commas, every thing a person can allow and has not allowed yet; `mode-unknown` (the fourth case) and `public-repo` are allowed with `--public-policy upload`, and `new-release` with `--create-release yes`.

The script SHALL exit 1 when an upload or a copy fails or when the list cannot be written to the issue body, and SHALL exit 2, having done nothing, for a wrong call: a missing `--repo`, `--issue` or `--scrub-level`, an issue that is not a number, a repository that is not `OWNER/REPO` or `HOST/OWNER/REPO`, a `GH_HOST` that is not a host name while `--repo` names no host, a `--file` that is not a file, a `--desc` without its `--file`, an unknown `--public-policy` or `--create-release`, a `--no-upload` that is not `yes` or `no`, a `--shown` that is not 64 hexadecimal digits, a `--cwd` that is no directory, a release name with other characters than letters, digits, `.`, `_` and `-`. It SHALL do the same when files were given and the configuration in effect cannot be read or its `attachments_mode` is anything but `release` and `local`, or when a setting is there that nothing reads (requirement "Attachments can be kept on this machine"): then it is not known whether the files may be uploaded. What `scripts/find-idd-config.sh` says when it finds no configuration, such as that one above the repository is not used, SHALL reach stderr.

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
| `warn`, `attachments_mode` is `local` | `skip` | (not asked) | one | `local` | empty |
| the same, in the working tree of another repository | `skip` | (not asked) | one | `not-uploaded` | `other-repo` |
| `warn`, no clone of the repository and nothing there names it | `skip` | private | one | `ask` | `mode-unknown` |
| the same | `skip` | public | one | `ask` | `mode-unknown,public-repo` |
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

#### Scenario: an upload in a cloud session

- **WHEN** the script is called in a cloud session for a private repository with write access
- **THEN** nothing is uploaded, no release is looked up or created, and the files are listed with the reason

##### Example: an attachment in a cloud session

| call in a cloud session, private repository, level `light`, one file | result |
| --- | --- |
| with `--record-file` | one `not-uploaded` line, exit 0; the file holds the list under `### Attachments not uploaded`, with the cloud session as the reason |
| the same with `--public-policy upload --create-release yes` | the same |
| the same with `--check` | `plan`, `not-uploaded`, `cloud-session` |

- **GIVEN** a `gh` that refuses GraphQL
- **WHEN** the call of the row is made
- **THEN** it ends as the row says, and no release call was made

##### Example: the list for the body in a session that shows its texts first

| state | call without `--record-file` | result |
| --- | --- | --- |
| `show-first` | no `--shown` | exit 1, nothing written, the digest is printed, the whole text is kept |
| `show-first` | `--shown` of another text, or nobody attends | the same, nothing written |
| `show-first` | `--shown` with the printed digest | exit 0, the body has the list once |
| `security` hold | any | exit 1, nothing written, no digest, the whole text is kept |
| no hold, the body holds an email address | as `show-first` | as `show-first` |

- **GIVEN** a cloud session and one file
- **WHEN** the call of the row is made
- **THEN** it ends as the row says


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

After the download the files SHALL go to `scripts/attach-upload.py`. `idd-comment` SHALL call it with `--public-policy skip --record-file <file>`: on a private repository the files are uploaded and linked in the comment; on a public repository, or one whose visibility could not be read, they are not uploaded and the comment carries the list of asset name, size and SHA-256 with the words `公開 repo，未上傳`. `idd-issue` SHALL call it with `--public-policy skip` and without `--record-file`: on such a repository the same list goes into the issue body. Both skills SHALL use `--public-policy upload` only when the user said in this conversation that the files are to be uploaded to that repository.

The same holds, on a private repository as well, when `--check` gives `mode-unknown`; the list then says that it is not known whether the files may be uploaded.

This holds on a public repository for every file, whoever made it: a file of a third party, the attachment of a mail, and a screenshot the user pasted are treated alike. `idd-issue` SHALL first make the same call with `--check` in an attended run, and when the answer is `ask` it SHALL ask the user once for the whole run, with all files, all repositories and all reasons in that one question; no answer counts as no. When the user already said it in this conversation, it SHALL NOT ask. `idd-comment` SHALL NOT ask: it reports that the files were not uploaded and that the user can have them uploaded. `--create-release yes` SHALL be used only when the user agreed, in that same question or before, to a release being created on that repository; agreeing to the upload alone is not that.

When `attachments_mode` is `local`, or the user gave `--no-upload`, neither skill SHALL ask or upload: the same call keeps the files on this machine (requirement "Attachments can be kept on this machine"), and the report SHALL say that only this machine has them and that git does not back them up.

In an unattended run neither skill SHALL ask, create a release on another account's repository, upload to a public one or to one whose setting is not known, or stop the run for it; the report SHALL name the files that were not uploaded.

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
| `idd-comment`, any type | write access, `attachments_mode` is `local` | nothing | `--public-policy skip --record-file F` | the table from `F`, with path and SHA-256 |
| `idd-issue` | write access | `--no-upload` | `--no-upload yes`, no question | the table, with path and SHA-256 |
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

`process-attachments.sh download` SHALL write no file and no folder for an issue that has no attachment and no manifest, SHALL say that the issue has no attachments (or, when the issue lists files kept on one machine, that there is nothing to fetch), and SHALL exit 0. When a manifest of the issue is there, it SHALL be brought up to date with a `files` list that holds its local entries and nothing else (requirement "The manifest keeps local entries"). `check` and `verify` SHALL go on exiting 0 for such an issue without a manifest.

#### Scenario: no attachment

- **WHEN** `idd-diagnose` runs for an issue without attachments in a clean repository
- **THEN** `git status` shows nothing that `download` wrote

##### Example: download for an issue without attachments

| manifest of the issue | exit | afterwards |
| --- | --- | --- |
| none | 0 | no file and no folder |
| lists one file with a URL | 0 | its `files` list is empty |
| lists one local file | 0 | its `files` list holds that entry |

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

---
### Requirement: Attachments can be kept on this machine

No upload is wanted in exactly these two cases, and no third SHALL be inferred: `scripts/attach-upload.py` was called with `--no-upload yes`, or the IDD configuration in effect for its working directory (`scripts/find-idd-config.sh path`) says `"attachments_mode": "local"`. The value SHALL be the one of the entry of `candidates` whose `github_repo` is the repository of the issue, when that entry has one, else the one at the top; without the field it is `release`. The script SHALL read the configuration itself. Neither `--public-policy upload` nor `--create-release yes` SHALL lead to an upload then. A public repository SHALL NOT change the mode.

The configuration of a user is not tracked, so a folder made from the main folder can lack it, or have a copy of the one at the top only. The configuration in effect at the same place of the main folder SHALL therefore count as well, and `local` there SHALL mean that no upload is wanted, whatever the folder itself says. This holds in exactly these three kinds of folder: a linked worktree; a clone whose git directory has the mark of `scripts/idd-clone.py` or of `scripts/rest-queue.py`, which names its main folder; and a submodule of one of these, when the main folder has the same submodule checked out. A main folder that is itself one of these leads on to its own. The folder a mark names SHALL count as the main folder only when it is the top of a git working tree whose `origin` names the repository of the clone; anything else that stands there is "not there". When the main folder does not have the place, the nearest folder above it that is there counts, and when that one does not say `local` while a configuration below it does, the script SHALL exit 2 and do nothing: a branch can have renamed the folder that has the setting. A setting of the main folder that cannot be read, or that nothing reads, SHALL be refused as below. When no configuration was found for the working directory and the main folder is not there or cannot be told, the script SHALL exit 2 and do nothing. A worktree of a bare repository has no main folder.

A configuration that git tracks, or that is reached through a link or a submodule git tracks, can come with somebody's pull request. It SHALL only make the setting stricter: when it does not say `local`, the configuration in effect in the folder above it, up to the top of the working tree, SHALL be asked too, and `local` there SHALL mean that no upload is wanted. A setting in a file of the same folder that ranks below it SHALL be refused as one that nothing reads.

A setting that nothing reads SHALL be refused with exit status 2 instead of ending as an upload. That is exactly: a key that spells `attachments_mode` another way, or `no_upload` (`MODE_WORDS` in the script, compared by letters only); the key in another place than the top and the entries of `candidates`; and, when the top of the file in effect has no `attachments_mode` and it is the top that counts, one in a file of the same folder that ranks below it, or in a legacy `.claude/issue-driven-dev.local.md`, which is read for the repository only. A file of these that cannot be read counts as one that names it.

`idd-issue` and `idd-comment` SHALL accept `--no-upload` for one run. They and `idd-implement` SHALL carry the answer as a literal `yes` or `no`, and the directory of the clone as a literal, in the block that calls the script, so that a block whose values were not filled in stops instead of uploading. `idd-issue` SHALL accept `--cwd <clone>`, which is that directory and changes nothing else; without it the directory is the one of the session. `/idd-all` SHALL pass both `--target` and `--cwd` to `idd-issue`: the folder of the session can be the clone of another repository. When the folder of the run is held by another session and the run has none of its own yet (`→ Working in: not settled`), `/idd-all` SHALL have `idd-issue` leave the attachments out and SHALL attach them once the branch setup has named the folder.

The files SHALL be kept with `scripts/process-attachments.sh register-local N --file PATH --name NAME --source TEXT`, which SHALL be the one place that writes them:

- It SHALL copy the file to `.claude/.idd/attachments/issue-<N>/NAME` below its working directory. A name that another file or another entry has, letter case aside, SHALL be changed by a numeric suffix and SHALL NOT be overwritten; two calls at the same time SHALL NOT take one name or lose an entry. The same file under the same name SHALL be the same entry: the call made again changes nothing, and puts the file back when it is gone.
- Before the copy it SHALL make sure that git ignores the target. When git does not, it SHALL add `.claude/.idd/attachments/*/*` and `!.claude/.idd/attachments/*/_manifest.json` to the `.gitignore` of its working directory, as one marked block. In every case it SHALL write the same rule to `info/exclude` of the common git directory: `.gitignore` is a tracked file, and a branch without that commit, or a stash, takes it away while the file stays. Then it SHALL ask git again, about the folder the file goes to: a repository of its own there (a `.claude` that is one) counts as "cannot tell". When a rule cannot be written, or git still does not ignore the file, or cannot tell, it SHALL copy nothing, register nothing and exit 1. Outside a git repository there is nothing to ignore.
- It SHALL add to the manifest an entry with `storage` `local`, `filename`, `sha256`, `size_bytes` and `source`, and no `url`.
- It SHALL ask GitHub nothing. `NAME` SHALL hold only ASCII letters, digits, `.`, `_` and `-`, SHALL begin with a letter, a digit or `_`, and SHALL NOT be `_manifest.json`. A wrong call, and a manifest that cannot be read, SHALL exit 2 with nothing written.
- In a cloud session it SHALL say on stderr that the file is gone when the session ends.

`scripts/attach-upload.py` SHALL then write this table into the body of the issue, or into the `--record-file`: the heading `### Local attachments（僅存本機的附件）`, a line that says who can read the files, and the columns `File`, `Path` and `SHA-256` with one row a file. The path SHALL be the one relative to the repository. Rows that the body has already SHALL stay. In a body with one `## Current Status` heading, this table, and the list of files that were not uploaded, SHALL stand above that heading and the `---` above it: `idd-update` replaces what stands below. One that an earlier version left below SHALL be moved there, and the block of Current Status SHALL NOT be changed. For a body without that heading the script SHALL NOT need the Markdown parser; for one with it, when the `python3` that runs the script has no parser, the script SHALL use the first `python3` on `PATH` that has it. When the table cannot be written, the script SHALL exit 1 and say so; the files stay where they are.

#### Scenario: a photo that must not leave the machine

- **WHEN** `attachments_mode` is `local` and `idd-issue` attaches a photo to issue 7 on a private repository
- **THEN** no release is created and nothing is uploaded
- **AND** the photo is in `.claude/.idd/attachments/issue-7/`, `git add -A` stages the manifest and not the photo, and the issue body has a row with its path and SHA-256

#### Scenario: git would commit the copy

- **WHEN** a later line of `.gitignore` takes the file back in
- **THEN** the file is not copied, the manifest is not changed, nothing is uploaded, and the exit status is 1

##### Example: when a file is kept on this machine

| `attachments_mode` | `--no-upload` | other flags | working directory | file | exit |
| --- | --- | --- | --- | --- | --- |
| `local` | (not given) | `--public-policy upload --create-release yes` | of the repository | kept | 0 |
| (not set) | `yes` | `--record-file F` | of the repository | kept; the table is in `F` | 0 |
| (not set) | `no` | (none) | of the repository | uploaded | 0 |
| `local` | `yes` | `--public-policy upload` | of another repository, or of none | listed as not uploaded, not copied | 0 |
| `local` | `yes` | `--scrub-level enforce` | of the repository | listed as not uploaded, not copied | 0 |
| `lokal`, `null`, a list, or a file that is not JSON | (not given) | (none) | of the repository | neither | 2 |
| (not set) | empty, `<yes\|no>`, `true` | (none) | of the repository | neither | 2 |
| `local` at the top, `release` in the candidate of the issue's repository | (not given) | `--check` | of the repository at the top | `plan`, `upload` | 0 |

##### Example: whose setting it is

The issue is on `o/elsewhere`, a private repository; the call has `--public-policy skip` and no `--no-upload`.

| working directory | its configuration | what happens |
| --- | --- | --- |
| in no repository | none | listed as not uploaded; `--check`: `ask`, `mode-unknown` |
| a clone of `o/r` | names `o/r` only, with or without `"attachments_mode": "release"` | the same |
| the same | the same, and the call has `--public-policy upload` | uploaded |
| a clone of `o/r` | names `o/elsewhere` in `candidates`, in a group, or as `tracking_upstream` | uploaded |
| a clone of `o/elsewhere` | names another repository as its target | uploaded |

##### Example: a mode that would not be read

| where it is | exit |
| --- | --- |
| `.claude/issue-driven-dev.local.json` or `.local.md`, below a `local.json` without one | 2 |
| `.local.md`, below an `issue-driven-dev.local.json` without one | 2 |
| `.local.md` in a folder nearer than the JSON in effect | 2 |
| a key `attachment_mode`, `attachments-mode`, `attachmentsMode`, `Attachments_Mode`, `attachements_mode` or `no_upload`, at the top or in a candidate | 2 |
| `attachments_mode` in an entry of `groups` | 2 |
| `issue-driven-dev.local.json`, below a `local.json` that has one itself | 0, the one of `local.json` counts |

##### Example: what register-local writes

| before | afterwards |
| --- | --- |
| nothing | the copy, `.gitignore`, a manifest with one local entry |
| the same call was made | nothing changed |
| the same call was made and the copy was deleted | the copy is back, the manifest unchanged |
| another file has the name | the copy under `<name>_001.<ext>`, a second entry |
| the file is in the folder already | an entry for it where it is |

##### Example: when register-local copies nothing

| the target | exit |
| --- | --- |
| is tracked by git | 1 |
| is taken back in by a later line of `.gitignore` | 1 |
| lies behind a link | 1 |
| lies in a `.claude` that is a git repository of its own, in a repository or in none | 1 |
| could be ignored, but `info/exclude` or its folder is a link | 1 |

##### Example: git goes on ignoring a kept file

The file was kept, and then `git add -A` runs.

| what happened in between | the file |
| --- | --- |
| `.gitignore` was committed on a branch, and a branch without that commit is checked out (at the top, and in a subdirectory) | not staged |
| `git stash` took the change of `.gitignore` away | not staged |
| `.gitignore` had `.claude/` and lost it | not staged |
| it was kept in a linked worktree, whose `.gitignore` was removed | not staged |

##### Example: two writers of one manifest

| at the same time | afterwards |
| --- | --- |
| twelve calls with twelve files and one name, one issue | twelve entries, each with its own file |
| eight calls for eight issues | each exits 0; the rule is in `.gitignore` and in `info/exclude` once |
| a `download`, and a `register-local` while it fetches | the local entry and its file are there, beside the fetched ones |
| another run holds the folder longer than the wait | `register-local` and `download` exit 1 and write nothing |
| the run that held the folder was killed | the next call goes on |

##### Example: what each skill passes on about an upload

| skill | in the block that calls the script |
| --- | --- |
| `idd-issue` Step 4, `idd-comment` Step 2.7, `idd-implement` Step 5b | `CWD='<CWD>'`, checked by `block-values.py`; `--no-upload '<yes\|no>'`; `--cwd "$CWD"` |

##### Example: what idd-all passes to idd-issue

| call | arguments |
| --- | --- |
| Phase 1 (from scratch), and the follow-up issue of a finding | `--target $GITHUB_REPO --cwd $CWD` |
| Phase 1 after `→ Working in: not settled`, a source with attachments | the same, and a line that leaves out Step 4; its block runs after the branch setup, with the folder that names |

##### Example: the setting of the main folder counts in a folder made from it

`x` is a configuration that names `o/r` and has no `attachments_mode`. The folder made from the main one is outside it.

| the main folder | the folder made from it | what happens |
| --- | --- | --- |
| `local` | a linked worktree without a configuration | kept in the worktree |
| `local`, in `.claude/issue-driven-dev.local.json` | a clone of `idd-clone.py create --dir`, `config: none` | kept |
| `local`, `.claude` is writable by the group | the same, `config: not copied` | kept |
| `x` at the top, `local` in `pkg/x` | a linked worktree, `--cwd` is its `pkg/x` | kept; at the top: uploaded |
| `release` at the top, `local` in `pkg/x` | a clone, `config: copied`, `--cwd` is its `pkg/x`; also a linked worktree of that clone | kept |
| `local` | the clone of an issue in a rest run | kept |
| `local`, in a submodule | the submodule of a linked worktree | kept |
| not JSON, or the key `attachment_mode` | a linked worktree | exit 2 |
| not there any more | a clone without a configuration, or with a mark that cannot be read | exit 2 |
| not there any more | a clone with `x` | uploaded |
| moved away; a plain folder, a clone of another repository, or a folder inside a working tree stands there | a clone without a configuration | exit 2 |
| the same repository, its `origin` written another way | a clone without a configuration | uploaded |
| `local` in `pkg/x` only | a linked worktree on a branch that renamed `pkg/x`, `--cwd` is the new folder | exit 2; with `--no-upload yes`: kept |
| `local` at the top | the same | kept |
| `x`, or no configuration | a linked worktree | uploaded |
| none: the repository is bare | a worktree of it | uploaded |

##### Example: where the block goes in the body

| the body | afterwards |
| --- | --- |
| text, `---`, `## Current Status` | text, the block, `---`, `## Current Status`; the next update by `idd-update` keeps the block |
| the same with a block above | one block there, with its earlier rows |
| the same with a block below the heading | the block above; Current Status as it was |
| no `## Current Status` | the block at the end |

##### Example: what a tracked setting changes

The configuration in `pkg/x` is tracked by git, and `--cwd` is `pkg/x`.

| at the top, not tracked | in `pkg/x` | what happens |
| --- | --- | --- |
| `local` | `release`, or no `attachments_mode` | kept |
| `local` | the same, and another tracked one in `pkg` | kept |
| `local` | `release`, behind a tracked link, inside or outside the repository | `--check`: `plan`, `local` |
| `local` | `release`, but not tracked | uploaded |
| names the repository only | `local` | kept |
| names the repository only | `release` | uploaded |
| `local` in `.claude/issue-driven-dev.local.json`, below a tracked `local.json` with `release` | (none) | exit 2 |

##### Example: which python3 finds the place in the body

| the first `python3` on `PATH` | the body | the table or the list |
| --- | --- | --- |
| has no Markdown parser | without `## Current Status` | is written |
| has no Markdown parser, a later one has it | with `## Current Status` | is written above it |
| none has it | any | exit 1, and that is said |

---
### Requirement: The manifest keeps local entries

`process-attachments.sh download` SHALL carry the local entries of the manifest over into the one it writes, with and without URLs on the issue, and SHALL NOT store a fetched file under a name that a local entry, or a row of the issue's table of local attachments, has, letter case aside, whether or not that file is there. It SHALL NOT write over a file on disk either, unless that file is what the manifest records for the same URL (its SHA-256): the manifest that names it can be on another branch, and anyone can post a URL that ends in its name. In these cases the fetched file SHALL get another name, the same one in every run; when the file on disk has the bytes that were fetched, it SHALL be used as it is. It SHALL replace the manifest in one step.

`download` and `register-local` SHALL hold the folder of the issue while they choose names and write files and the manifest, and read the manifest again then. The lock SHALL end with the process and leave no file. A run that waited longer than `IDD_ATTACHMENTS_LOCK_WAIT` seconds (default 60) SHALL write nothing and exit 1. On a file system without such locks the script SHALL say so and go on. A manifest that cannot be read and names local entries SHALL NOT be overwritten (exit 2); any other one that cannot be read is built again.

`check` and `download` SHALL read the table of local attachments from the body and from every comment, each on its own. A row SHALL count only below the fixed heading, up to the next heading, outside a code block, and only when it has the fixed form: a plain name, the path `.claude/.idd/attachments/issue-<N>/<the same name>` with the number of this issue, and 64 hexadecimal digits. Any other row there SHALL be counted on stderr and SHALL NOT be repeated: the text is written by anyone. `check` SHALL exit 1 when a row has no local entry with the same name and SHA-256, and SHALL say that no download brings the file; `download` SHALL say the same and keep its exit status. An issue that has such rows SHALL NOT be reported as one without attachments.

`verify` SHALL compare each file that is there with the `sha256` of its entry, for entries of every kind that have one, and SHALL exit 1 when one differs. A local entry whose file is not in this working tree SHALL be reported as that, not as a file of another machine, which the script cannot know, and SHALL NOT change the exit status; when the main working tree has the file with the recorded SHA-256, the report SHALL give its path; a downloaded file that is gone still exits 1. `verify` SHALL read the manifest only, so that nobody can hold up a close with a comment.

#### Scenario: diagnose runs again

- **WHEN** the manifest has a local entry and `idd-diagnose` runs `download`
- **THEN** the entry is still there afterwards, and the file is as it was

#### Scenario: the issue is closed where the file is not

- **WHEN** `idd-close` runs `verify` where the manifest is checked out and the local file is not there
- **THEN** it says 「僅存本機、這個工作目錄沒有」 and exits 0

##### Example: download keeps local entries

| manifest | the issue | exit | afterwards |
| --- | --- | --- | --- |
| one local entry | no URL | 0 | the entry |
| one local entry `photo.jpg` | two URLs, one of a file `photo.jpg` | 0 | three entries; the fetched one has another name |
| broken, with a local entry | any | 2 | unchanged |
| broken, without one | two URLs | 0 | two entries |
| none | rows of local files only | 0 | no file; stderr names them |

##### Example: a download writes over no file that is kept here

| in the folder | the manifest | the issue has a URL that ends in | afterwards |
| --- | --- | --- | --- |
| `photo.jpg`, kept here | none in this branch | `photo.jpg` | `photo.jpg` as it was, the download as `photo-<8 digits>.jpg`; the same after a second run |
| `photo.jpg`, kept here | gives the name to that URL, with another SHA-256 | `photo.jpg` | the same |
| nothing | none; the issue's table has a row `photo.jpg` | `Photo.JPG` | the download under another name |
| `report.pdf`, a download | records it | `report.pdf`, another URL beside the first | both files, the first as it was |
| `spec.pdf`, the bytes that are fetched | none | `spec.pdf` | one file |
| a link that leads nowhere | none | its name | nothing is written through the link |
| `spec.pdf`, not a download | none | `spec.pdf`, and the fetch fails | the file as it was; `verify` exits 1 |

##### Example: where a kept file is not

| `check` or `verify` in a linked worktree without the file | stderr |
| --- | --- |
| the main working tree has it | the path there |
| the main working tree has other bytes under that name | not in this working tree, no path |

##### Example: check reads the table

| the issue | manifest | exit |
| --- | --- | --- |
| a row | none here | 1 |
| a row, also with CRLF line ends | the entry | 0 |
| a row with another SHA-256 | the entry | 1 |
| two rows | one entry | 1 |
| a row not below the heading, or in a code block | none | 0 |
| a row with the number of another issue, a path with `..` or a separator, a reserved name, other characters, or a short SHA-256 | none | 0, and stderr counts it |

##### Example: verify compares the content

| entry | file | exit |
| --- | --- | --- |
| local | as recorded | 0 |
| local | changed | 1 |
| local | not in this working tree | 0, with a warning |
| downloaded | as recorded | 0 |
| downloaded | changed | 1 |
| downloaded | gone | 1 |

---
### Requirement: The release for attachments is kept out of releases/latest

The release for attachments holds files of issues and no version of a program, while download links and updaters read `/releases/latest` to find the newest version. When `scripts/attach-upload.py` creates the release, whatever its name, it SHALL create it as a prerelease and SHALL ask GitHub not to mark it as the latest (`gh release create` with `--prerelease` and `--latest=false`). The first is what keeps it out: GitHub does not answer `releases/latest` with a draft or a prerelease, while with `--latest=false` alone it still answers with the release for attachments in a repository that has no other.

A release that is there already SHALL be used as it is: the script SHALL NOT edit it, also when it is the latest release of the repository. It can be somebody's own, or hold more than attachments.

#### Scenario: the first attachment of a repository with a released program

- **GIVEN** a repository whose releases are versions of a program, with no release `attachments`
- **WHEN** `attach-upload.py` uploads a file of an issue to it
- **THEN** the release it creates for the file is a prerelease and is not marked as the latest
- **AND** `/releases/latest` leads to the version of the program it led to before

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
