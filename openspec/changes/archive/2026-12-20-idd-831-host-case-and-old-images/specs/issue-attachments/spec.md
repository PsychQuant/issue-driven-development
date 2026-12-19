## MODIFIED Requirements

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
