## MODIFIED Requirements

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
3. **No release on a repository of another account**: the release is not there (it could not be read), `--create-release` is `own` or not given, and the `OWNER` part of the repository is not the login of the account that runs the script, letter case aside, or that login could not be read. With `--create-release yes` the release SHALL be created. A release that is there SHALL be used, whoever owns the repository.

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

## ADDED Requirements

### Requirement: Attachment links are read on the host the issue is on

`scripts/process-attachments.sh` SHALL read attachment links on `github.com` and on the host of the issue, and on no other: the host of `--repo HOST/OWNER/REPO`, else the value of `GH_HOST`, else `github.com`. The host SHALL NOT be taken from the text of the issue. On both hosts the same three forms count: `/user-attachments/files|assets/…`, `/OWNER/REPO/files/N/…` and `/OWNER/REPO/releases/download/TAG/FILE`; `user-images.githubusercontent.com` counts as before. A value that is not a host name SHALL end the script with exit status 2 before anything is read.

A release asset SHALL be looked up and fetched through the API of the host its URL names. A request SHALL carry the token `gh` holds for the host of that request and no other token; when `gh` holds none, it SHALL carry none.

A link that looks like an attachment and is not fetched SHALL NOT be reported as "no attachments". These are exactly two kinds and no third SHALL be inferred from similarity: a `/releases/download/` link on any other host; and, on a host of the issue that is not `github.com`, the links `/storage/user/N/files/…` and `/OWNER/REPO/assets/N/…`. `download` and `check` SHALL name each one on stderr, together with the hosts that are read, and SHALL keep the exit status they have without it.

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
