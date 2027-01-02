# gh-egress-identifier-net Specification

## Purpose

TBD - created by archiving change 'idd-355-identifier-net'. Update Purpose after archive.

## Requirements

### Requirement: The wrapper checks titles and bodies for email addresses and Message-ID headers

In a session that is not a cloud session, `gh-egress.sh` SHALL look for email addresses and `Message-ID:` headers in every title and body it scans, for every verb including `check`. The result depends on the attested level: at `enforce` a finding SHALL refuse the call with exit 10, send nothing, and name each finding; at `warn` and at `light` the call SHALL go on and the wrapper SHALL print one warning on stderr that names each finding. A call without a finding SHALL print nothing about this check. Label, assignee and milestone values are not scanned.

An email address is a local part, an at sign and a host whose last label is two or more letters. A Message-ID header is a line that starts, after spaces and quote marks, with `Message-ID:` in any letter case; its value is the finding, with or without an at sign. Addresses that are not findings are a closed list, not extended by likeness:

1. an address at `users.noreply.github.com`, and `noreply@github.com`
2. an address at `example.com`, `example.org`, `example.net` or one of their subdomains, or at a host whose top-level name is `example`, `test`, `invalid` or `localhost`
3. `git@<host>` directly followed by a colon and, with nothing between, the first character of a path: an ASCII letter or digit, `_`, `~`, `/`, `.`, or the `$`, `<` or `{` that starts a placeholder (an scp-style remote). A colon before white space, at the end of the text, or before any other character does not make a remote

`--email-attested <a,b>` SHALL name findings a person confirmed may be posted; they are compared without regard to letter case and are not findings. The flag SHALL be consumed by the wrapper and SHALL NOT reach gh; the flag where a body, title or body-file value is expected, and the flag without a value, SHALL exit 14. When the check itself cannot run the wrapper SHALL refuse with exit 12. In a cloud session this check SHALL NOT run: the cloud privacy line of capability `cloud-session-runtime` decides there.

#### Scenario: A log line with an address goes to a repository the user cannot write to

- **WHEN** `gh-egress.sh comment` runs with `--scrub-attested enforce` and a body that holds a person's email address
- **THEN** it exits 10, nothing is sent, and the message names the address and `--email-attested`

#### Scenario: The same body on the user's own public repository

- **WHEN** the same call runs with `--scrub-attested warn`
- **THEN** the comment is sent and one warning on stderr names the address

##### Example: what the identifier net does with an address

| Session | Level | Text | `--email-attested` | Result |
| --- | --- | --- | --- | --- |
| local | enforce | an email address in the body | — | exit 10, nothing sent, the address named |
| local | warn, light | the same | — | sent; one warning naming the address |
| local | warn | no address | — | sent; no warning |
| local | enforce | an address in the title | — | exit 10 |
| local | enforce | `Message-ID: <…@…>` in a body file | — | exit 10, named as a Message-ID |
| local | enforce | `> message-id:   <…>` without an at sign | — | exit 10 |
| local | enforce | an address, with `check` | — | exit 10 |
| local | enforce | a `users.noreply.github.com` address; `noreply@github.com`; `git@github.com:o/r.git`; `git@` another host followed by a colon; addresses at `example.com`, a subdomain of `example.org`, `.test`, `.invalid` | — | sent |
| local | enforce | `react@18.2.0`, `actions/checkout@v4.1.0`, `user@host` | — | sent |
| local | enforce | `git@` a host with no colon after it | — | exit 10 |
| local | enforce | `git@` a host, then `: escalation`, a colon at the end of a line or of the text, `:)`, or a full-width comma after the colon | — | exit 10 |
| local | enforce | `git@` a host, then `:/srv/repo.git`, `:~team/repo.git` or `:<owner>/<repo>.git` | — | sent |
| local | enforce | one address | that address | sent; the flag does not reach gh |
| local | enforce | two addresses | one of them, in another letter case | exit 10; only the other one is named |
| local | enforce | the flag where the body value is expected; the flag without a value | — | exit 14 |
| cloud | enforce | an address in a body file | — | exit 16, as before |
| cloud, attended | enforce | the same, with `--shown` of exactly that text | — | sent, as before |

<!-- @trace
source: idd-355-scp-remote-needs-path
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/scripts/egress-callsites.py
  - plugins/issue-driven-dev/references/followup-ledger.md
  - plugins/issue-driven-dev/rules/privacy-scrubbing.md
  - plugins/issue-driven-dev/rules/process-attachments.md
  - plugins/issue-driven-dev/scripts/followup-ledger.py
  - plugins/issue-driven-dev/CHANGELOG.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/scripts/process-attachments.sh
  - plugins/issue-driven-dev/scripts/attach-upload.py
  - plugins/issue-driven-dev/scripts/lib/egress_body.py
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
tests:
  - plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh
  - plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh
  - plugins/issue-driven-dev/scripts/tests/attach-upload/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh
-->

---
### Requirement: The wrapper checks titles and bodies for home paths of Linux and Windows

In a session that is not a cloud session, `gh-egress.sh` SHALL look for absolute home paths of Linux and Windows in every title and body it scans, for every verb including `check`, and a finding SHALL have the result an email address has: at `enforce` the call is refused with exit 10, nothing is sent, and each finding is named; at `warn` and at `light` the call goes on and one warning on stderr names each finding. `--email-attested` SHALL name home paths too, in the same way. When the check itself cannot run the wrapper SHALL refuse with exit 12. In a cloud session this check SHALL NOT run.

A finding is the path up to and with the account name, and there are two forms. What stands before or after a path SHALL NOT change whether it is found, except for the characters named here:

1. `/home/<name>`, not directly after an ASCII letter or digit or one of `_ . ~ $ } / ) ] % @ #`: there it is mostly part of a web address, a folder inside a project, a path below a variable, or an import alias
2. `<drive>:\Users\<name>`, not directly after an ASCII letter or digit: there the letter before the colon is the end of a word. Any letter case counts, and at each place one or more backslashes or slashes in any mix, since JSON doubles a backslash and some programs write slashes. It is named with single backslashes

Both forms do count directly after the compiler options `-I` and `-L` and after the `\n`, `\r` or `\t` of an escaped log line; the first one also directly after `file://` and `=@` (a file that curl sends).

An account name starts with an ASCII letter, a digit or `_`, so a placeholder in its place is not a finding. It ends before the first character that is not one of these, `.` or `-`, and a `.` or `-` at its end does not belong to it. That part alone is named, and that part alone is compared with `--email-attested` and with the accounts that are not findings. These, in any letter case, are a closed list, not extended by likeness; they belong to a CI service, a container image or the system and not to a person: `user`, `runner`, `vsts`, `circleci`, `gitlab-runner`, `vscode`, `codespace`, `gitpod`, `node`, `jovyan`, `linuxbrew`, `public`, `default`, `runneradmin`, `vssadministrator`, `containeradministrator`, `containeruser`. The accounts `travis` and `jenkins` are findings, since both are names of people too.

The macOS form `/Users/<name>`, also behind a drive letter, is not part of this requirement: capability `privacy-scrubbing-gate` has it refused at every level, whatever the account.

The check looks at these shapes and at nothing else, so it errs in both directions. Not found, and left to the self-review:

- a path directly after a character that item 1 or 2 excludes, also where it does start an absolute path: after another one-letter option (`cmake -S`, `docker run -v`), the `]` of a log tag, the colour code of a terminal, or the host of a `file://localhost`, `vscode://file` or `ssh://` address
- a home directory written in another way: in another place, such as `/var/home/<name>`; a Linux one with backslashes, as WSL writes it, or with the `\/` of JSON; a Windows one without its drive
- an account name that starts with a letter outside ASCII, or whose part before a space or another character that ends it is on the closed list, such as `User <surname>`. For the same reason one path confirmed with `--email-attested` releases every account that begins with the same part

Refused by mistake at `enforce`, and released with `--email-attested`: a web route written without its host or in a query, such as `?next=/home/<route>`; a `/home` in a web address or a project below a folder whose name ends with a character that item 1 does not exclude, such as a Chinese one; the Windows folder `All Users`; the 8.3 short name of an account of the closed list when its part before the `~` is not on the list, such as `CONTAI~1`; a `<drive>:\Users` without an account directly before an escaped line end, whose letter is read as the start of an account, such as `nDone` in `C:\Users\nDone`.

#### Scenario: A log line with a home path goes to a repository the user cannot write to

- **WHEN** `gh-egress.sh comment` runs with `--scrub-attested enforce` and a body that holds the path of a log file below a person's Linux home directory
- **THEN** it exits 10, nothing is sent, and the message names the path up to the account name and `--email-attested`

##### Example: what the identifier net does with a home path

| Session | Level | Text | `--email-attested` | Result |
| --- | --- | --- | --- | --- |
| local | enforce | `/home/<name>/x.log` with a person's account name, in the body | — | exit 10, nothing sent, the path up to the account name named |
| local | enforce | `C:\Users\<name>\x.log`, also with doubled backslashes, as `c:\users\<name>`, as `c:/users/<name>`, and with a slash at one place and a backslash at the other | — | exit 10; named with single backslashes |
| local | warn, light | a Linux and a Windows home path | — | sent; one warning naming both |
| local | enforce | a Linux home path in the title, in a body file, with `check`, in the body of `pr-create` | — | exit 10 |
| local | enforce | a Linux home path directly after Chinese text, a backtick, `(`, `"`, `=`, `:`, `**`, `>`, `file://`, `-I`, `-L`, `=@`, or an escaped `\n`, `\r` or `\t` | — | exit 10 |
| local | enforce | a Windows home path directly after Chinese text, a backtick, `(`, `"`, `=`, `:`, `-I`, `-L`, or an escaped `\n`, `\r` or `\t` | — | exit 10 |
| local | enforce | two Windows home paths that touch: `C:\Users\<name>.C:\Users\<name>`, `C:\Users\C:\Users\<name>`, `C:\\Users\nC:\\Users\\<name>` in JSON | —, or the first one | exit 10; the second one named, whatever the first one is read as |
| local | enforce | a home path of an account that starts with a digit or `_`, on Linux and on Windows | — | exit 10 |
| local | enforce | `<name>`, `$USER`, `{user}` or `...` in the place of the Linux account name; `<name>` or `%USERNAME%` in the place of the Windows one | — | sent; no warning |
| local | enforce | a `/home` directly after the host or the port of a web address, below `src/pages`, `.`, `@` or `$ROOT`, or directly after any other character that item 1 excludes; `App\Users\Controller`; `FooC:\Users\<name>` | — | sent; no warning |
| local | enforce | a home path of each account of the closed list, on Linux and on Windows; one of them at the end of a sentence | — | sent; no warning |
| local | enforce | a home path of the account `runner2`, `travis` or `jenkins` | — | exit 10 |
| local | enforce | `cmake -S/home/<name>`, `[ERROR]/home/<name>`, `file://localhost/home/<name>`, `/var/home/<name>`, a Linux home path with the `\/` of JSON, `\Users\<name>`, `C:\Users\User <surname>` | — | sent, a known limit |
| local | enforce | `GET /home/<route>`, `?next=/home/<route>`, a `/home/<route>` below a Chinese folder of a web address, `C:\Users\All Users`, `C:\Users\CONTAI~1`, `C:\\Users\nDone` in JSON | — | exit 10, a known limit |
| local | enforce | one home path | that path | sent; the flag does not reach gh |
| local | enforce | two home paths | one of them, in another letter case | exit 10; only the other one is named |
| local | enforce | `C:\Users\<first name> <surname>` of two accounts with the same first name | `C:\Users\<first name>` | sent, a known limit |
| local | enforce, warn, light | any, and the check ends with an exit code that is neither 0 nor 1 | — | exit 12, nothing sent |
| local | warn, light | a macOS home path, also of an account of the closed list | that path | exit 10, as before |
| cloud | enforce | a Linux home path | — | exit 16, as before |

##### Example: home paths in texts put together at random

- **GIVEN** 25 texts made with fixed seeds, each of 40 lines. A line holds one path of the two forms, directly after characters that count or characters that do not, with an account of a person, an account of the closed list or a placeholder, and with other characters behind it; or two Windows paths that touch
- **WHEN** `gh-egress.sh check --scrub-attested enforce` reads each text in a local session
- **THEN** it names exactly the paths that were built to count
