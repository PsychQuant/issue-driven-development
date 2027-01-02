## MODIFIED Requirements

### Requirement: Issue writes pass the gates and leave over REST

`scripts/gh-egress.sh` SHALL stay the one way an issue is created, commented on or edited, with its attestation, privacy, mention and empty-body gates and its exit codes. After the gates it SHALL dispatch `create`, `comment`, `edit` and `edit-comment` with `gh api` REST calls in every environment, through `scripts/lib/gh_egress_rest.py`, which nothing else calls. On success stdout SHALL be one line, the URL of the issue or comment; on failure stdout SHALL be empty and the exit code SHALL be that of the `gh` call that failed, or 1 when that is not between 1 and 9 or when GitHub's answer holds no URL. The body SHALL reach `gh` on stdin, never as an argument.

The wrapper SHALL read its arguments as the transport does, so that the gates see what is sent: every flag that takes a value takes the next argument as it is, whatever it looks like, and `-b=X` is `X`. With exit 14, and before any request, it SHALL refuse: a flag the transport does not support, more than one body, a missing title or body of `create`, an issue reference, repository or host that could change the REST path (`#`, `?`, a `.` or `..` part, a user part), a label that is not in the repository, and a milestone that is no open milestone. It SHALL also refuse an argument of `edit-comment` that is not one comment number, `--repo` or the body file, a label or assignee list that is not CSV as `gh` reads it, and a list with an empty name. A body file it cannot read SHALL be refused with exit 12, and so SHALL a device path, a FIFO, a directory, and a file with NUL bytes or text that is not UTF-8.

What is sent SHALL be what the gates scanned: the wrapper SHALL read a body file once, into a private copy that it scans, sends and removes. The gates SHALL give the same answer in every locale: a login directly after a letter outside ASCII is a mention. A body of white space and invisible characters SHALL count as empty. Every Python process of the wrapper SHALL run isolated from the working directory and `PYTHONPATH`, and SHALL still find the Markdown parser in the user's site-packages.

The repository and its host SHALL come from one source: `--repo` as `HOST/OWNER/REPO` or a URL, the issue URL, else `GH_REPO`, else the git remote that `gh` would take. The host SHALL be passed to `gh` whenever one of these names it; a bare `OWNER/REPO` means `gh`'s default host. A write for which no repository can be told SHALL be refused with exit 14. When the remote `gh` would take names no repository, or a host `gh` has no login for, and another remote does name one, the call SHALL be refused instead of going to that other remote.

Before its first write the wrapper SHALL read what it is about to change (the repository for `create`, the issue or the comment otherwise) and SHALL send every write to the repository name in that answer, because GitHub redirects a write for a renamed repository and the write is lost. When the read fails or gives no address, nothing SHALL be written. `edit` SHALL refuse a pull request, and `comment` SHALL accept one; an issue that was moved to another repository under another number SHALL be refused. When GitHub leaves out an assignee that was asked for, stderr SHALL name that login, and the exit code SHALL stay 0, because the issue was written.

#### Scenario: an issue URL that points elsewhere

- **WHEN** `gh-egress.sh edit 'https://github.com/o/r#/issues/5' --remove-label bug` runs with a valid attestation
- **THEN** it exits 14 and `gh` is not called

##### Example: what the gates see is what is sent

| arguments after `--repo o/r` and a valid attestation | result |
| --- | --- |
| `create --title T --body "clean body" --label bug` | `POST repos/o/r/issues` with title, body and label; stdout is the issue URL |
| `create --title T --body x --project Roadmap` | exit 14, naming `--project`; no call |
| `create --title T --body x --label missing`, a label the repository does not have | exit 14; no issue is created |
| `comment 5 -b "--title=cc @victim"` | exit 11: the mention gate reads the value |
| `edit 5 --remove-label -b --body-file=F`, F holding a macOS home path | exit 10: the file is the body, and it was read |
| `edit 5 --body "<a long text>" --body ""` | exit 14: one body |

- **GIVEN** a stand-in `gh` that records its calls
- **WHEN** `gh-egress.sh` runs with the arguments of the row
- **THEN** it does what the row says

##### Example: the copy that was scanned is sent

- **GIVEN** a body file that is rewritten, with a home path and a mention, after the last scan and before the request
- **WHEN** `create`, `comment`, `edit` or `edit-comment` runs with it
- **THEN** the request holds the bytes that were scanned, and the copy is gone afterwards

##### Example: which repository and host a write goes to

| `--repo` or issue | `GH_REPO` | remotes of the directory | the call |
| --- | --- | --- | --- |
| `github.com/o/r`, or an issue URL of `github.com` | — | — | `o/r`, `--hostname github.com` |
| none | — | `origin` at the ssh address of `o/r` on `ghe.example.com` | `o/r`, `--hostname ghe.example.com` |
| none | — | `origin` `me/fork` and `upstream` `o/r` | `o/r`; `me/fork` once `gh repo set-default` marked `origin` |
| none | `ghe2.example.com/a/b` | any | `a/b`, `--hostname ghe2.example.com` |
| none | — | `origin` at `git@work:o/r.git`, where ssh resolves `work` to `github.com`, alone or beside another remote | `o/r`, `--hostname github.com` |
| none | — | `origin` at a path or an unknown host, beside a remote at `github.com` | exit 14; no call |
| none | — | none | exit 14; no call |

- **GIVEN** the state of the row
- **WHEN** `gh-egress.sh comment 5` runs there
- **THEN** it makes the call of the row

##### Example: a write to a renamed repository

- **GIVEN** a repository `o/old` that is now `o/new`: a read follows the redirect, and a write to the old name changes nothing
- **WHEN** `create`, `comment 7`, `edit 7`, `edit 7 --add-label x` or `edit-comment 9` names `o/old`
- **THEN** every write goes to `o/new` and stdout is one URL; when the read shows issue 7 as `o/new` #31, the call exits 14 and nothing is written

##### Example: what is read before a write

| call | what the read gives | result |
| --- | --- | --- |
| `edit 7`, text or labels | a pull request | exit 14; nothing written |
| `comment 7` | a pull request | written |
| `edit`, `create` | the read fails | exit 1; nothing written |
| `edit`, `comment` | no address | exit 1; nothing written |

- **GIVEN** the answer of the row
- **WHEN** the call runs
- **THEN** it ends as the row says

##### Example: an assignee GitHub leaves out is named

| asked | assigned in the answer | stderr |
| --- | --- | --- |
| `create --assignee Bob,eve` | `bob` | names `eve` |
| `create --assignee Bob` | `bob` | nothing |
| `edit 7 --add-assignee bob,eve` | `amy` | names `bob` and `eve` |

- **GIVEN** the answer of the row
- **WHEN** the call runs
- **THEN** it exits 0, stdout is the URL, and stderr is as the row says

##### Example: code in the working directory is not run

- **GIVEN** a working directory with its own `json.py`, `pathlib.py`, `re.py`, `html.py` and `os.py`, with and without `PYTHONPATH` naming it
- **WHEN** each verb runs there
- **THEN** none of those files runs, and a body with a path of `~/.claude.json` is still refused
