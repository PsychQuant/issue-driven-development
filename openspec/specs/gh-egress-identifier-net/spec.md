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