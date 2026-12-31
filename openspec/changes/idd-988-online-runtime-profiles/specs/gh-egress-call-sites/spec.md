## MODIFIED Requirements

### Requirement: The title and the body of a pull request go through the wrapper

`scripts/gh-egress.sh` SHALL take two verbs for pull requests, and the text they send SHALL pass every gate an issue write passes, in a local session and in a cloud session: the attestation (`--scrub-attested`), the home-path net and the `~/.claude.json` net on the title and the body, the mention net on the body, the empty-body guard, the email net, and in a cloud session the privacy line and the hold of the session. The exit codes SHALL be those of the other verbs: 10 and more is a refusal of the wrapper, a code below 10 is that of `gh`.

- `pr-create --repo R --title T (--body B | --body-file F) --base D --head H [--draft]` SHALL open a pull request with one `POST repos/R/pulls` whose JSON holds `title`, `body`, `head` and `base`, after one read of the repository, and SHALL print the URL GitHub answers with on one line. Title, body, base and head are all required; a positional argument and every other flag SHALL be refused with exit 14. Without `--draft` the existing ready-PR transport remains unchanged. With the explicit boolean `--draft`, after the exact same gates, the single POST SHALL include JSON `draft: true`. Its response SHALL be checked for an open draft, a pull URL in the settled repository and host, and the requested base and head refs and repository identity (or explicit fork owner). The gate SHALL only output a URL when these match. A transport failure, non-JSON, missing or mismatched receipt SHALL stop with no success URL and require authoritative readback, never automatic POST replay or ready-PR fallback. This receipt does not replace the downstream exact-head handoff, approval or verification gate.
- `pr-edit <number|URL> [--repo R] [--title T] [--body B | --body-file F]` SHALL change the title, the body or both with one `PATCH repos/R/pulls/N`, after one read of that pull request; when the read fails nothing is written. At least one of title and body is required. It overwrites, so the empty-body guard SHALL apply to it as to `edit`: a body of fewer than 10 visible characters is refused with exit 15 unless `--allow-empty-body` is given.

`--base` and `--head` SHALL take the next argument as their value, as the transport does, and SHALL NOT be part of the digest `--shown` names: that digest is the title and then the body, the same one `scripts/publish-gate.sh` computes for the pull request text, so that one approval of the person serves both.

Every code block of a skill or a reference that opens or rewrites a pull request SHALL call these verbs: `idd-implement` Step 5.5, `idd-all-chain` Phase 3, `references/pr-flow.md`, and `idd-all` Phase 5 (open with `pr-create`; refresh the open one with `pr-edit`, sending the title along only when `PR_SHOWN` is set). `idd-all` Phase 5 SHALL resolve the privacy level in the block that sends, and SHALL say, when the pull request was not opened, whether the wrapper refused the text or `gh` failed. When `pr-edit` of the open pull request fails, `idd-all` Phase 5 SHALL NOT say that the body was refreshed: it SHALL stop the run with exit 1 and say that the open pull request keeps its earlier text, and whether the wrapper refused the text or `gh` failed. In a rest run `close-stage.py push` opens or refreshes the pull request itself; before that call the block SHALL run `gh-egress.sh check` on the title and the body file, and when it refuses SHALL push the branch without opening or changing a pull request and print one line for the report.

Limits — the complete list: (1) `close-stage.py` still calls `gh pr create` and `gh pr edit` itself; the check before it covers the same text, and nothing checks a call of `close-stage.py push` made outside `idd-all`; (2) the message of a merge commit (`commit_title`, `commit_message`) is not a pull request title or body and passes no gate here; (3) review comments and review bodies are not covered by these verbs.

#### Scenario: A pull request body holds a home path

- **WHEN** `gh-egress.sh pr-create` runs in a local session with an attestation and a body that holds `/Users/alice/x.sh`
- **THEN** it exits 10 and no request reaches GitHub

#### Scenario: Explicit draft with an uncertain creation response

- **WHEN** `pr-create` passes all gates with `--draft` and the POST's response is lost or does not confirm the requested open draft
- **THEN** the call stops without a success URL, requests authoritative readback, and sends no second POST
- **AND** it does not open a ready PR as a fallback

#### Scenario: The person was shown the title and the body in a cloud session

- **WHEN** the session has a show-first hold, is attended, and `pr-create` runs with `--shown` naming the digest of the title and the body that `publish-gate.sh` was given
- **THEN** the pull request is opened; without `--shown`, or unattended, it exits 17

##### Example: what pr-create and pr-edit send and refuse

| Call (with `--scrub-attested warn` unless the row says otherwise) | Result |
| --- | --- |
| `pr-create --repo o/r --title "A title (#5)" --base main --head idd/5-x --body "Refs #5, a clean body"` | exit 0; one `POST repos/o/r/pulls` with `{"title","body","head","base"}`; stdout is one URL line |
| the same with `--draft` | exit 0 only when the one POST sends `draft: true` and a matching open draft receipt is returned; otherwise readback required |
| the same without `--scrub-attested` | exit 13; nothing written |
| the same with a home path in the body, or in the title | exit 10 |
| the same with `@victim` in the body | exit 11 |
| the same with a body of white space | exit 15 |
| the same with an email address, at `enforce` | exit 10 |
| the same without `--base`, `--head`, `--title` or a body; with a positional; with `--label bug`; with `--draft=false`; with two bodies | exit 14 |
| `pr-create --repo o/r --title T --base -b --body-file=<a file with a home path>` (also `-B`, `--head`, `-H`) | exit 10: the file is still scanned |
| `comment 5 --repo o/r --base main --body "a comment"` | exit 14 |
| `pr-edit 7 --repo o/r --body "a refreshed body, long enough"` | exit 0; one read of `repos/o/r/pulls/7`, then one `PATCH` with `{"body"}` |
| `pr-edit https://github.com/o/r/pull/7 --title "T2 (#5)"` | exit 0; `PATCH` with `{"title"}`, the host named |
| `pr-edit 7 --repo o/r --body "x"`, `--body ""` | exit 15 |
| `pr-edit 7 --repo o/r` with nothing to change; without a pull request; with `--base main` | exit 14 |
| `pr-edit 7 …` when the pull request cannot be read | the exit code of `gh` (1); nothing written |
| `check --title "A title" --body "a clean body"` | exit 0; with a home path in the title, exit 10 |
| cloud session, a title that holds `/tmp/x` | exit 16 |
| cloud session, show-first hold, attended: `pr-create` without `--shown` | exit 17 |
| the same with `--shown` naming the title and the body | exit 0 |
| the same hold: `pr-edit` with that title and body and that `--shown` | exit 0 |
| the same hold: `pr-edit` with the body only and that `--shown` | exit 17 |
| the same hold, unattended, with `--shown` | exit 17 |

##### Example: the pull request writes that went around the wrapper

| File | The raw line that is gone | What is there instead |
| --- | --- | --- |
| `skills/idd-implement/SKILL.md` | `gh pr create --title "$PR_TITLE" --body "$PR_BODY"` | `gh-egress.sh" pr-create … --scrub-attested "$SCRUB_LEVEL"` |
| `references/pr-flow.md` | the same line | the same call |
| `skills/idd-all-chain/SKILL.md` | `PR_URL=$(gh pr create -R "$GITHUB_REPO"` | `gh-egress.sh" pr-create …`, and the block stops when it fails |
| `skills/idd-all/SKILL.md` Phase 5 | `gh api "repos/$GITHUB_REPO/pulls" -X POST …` and `gh api "repos/$GITHUB_REPO/pulls/…" -X PATCH …` | `gh-egress.sh" pr-create …` and `gh-egress.sh" pr-edit …`; `SCRUB_LEVEL` resolved in the block; the message says `10 or more` for a refusal |
| `skills/idd-all/SKILL.md` Phase 5, rest run | — | `gh-egress.sh" check --title … --body-file …` before `close-stage.py push` |


## ADDED Requirements

### Requirement: Opt-in exact positive issue creation receipt

The internal `create --intake-receipt REPO_ID:WRITER_ID:REQUEST_ID:PAYLOAD_SHA256`
transport SHALL retain every existing canonical egress gate. It SHALL
require explicit GitHub.com repository, pinned authenticated numeric
repository and writer, exact digest of UTF-8 title + NUL + body, and exactly
one standalone request marker. Metadata flags are not supported in this
mode. The one issue POST SHALL send only the approved title and body.
The full response SHALL match title/body byte-for-byte, open issue (not PR),
numeric issue ID and number, actor, repository URL and issue URL. All authority and receipt JSON SHALL use strict UTF-8 and reject duplicate keys. The same
numeric repository and writer SHALL be re-checked before returning a
compact positive receipt (no issue prose). Missing/mismatched response or
transport failure SHALL require authoritative readback with no repeat POST.
Legacy issue create retains the existing URL-only output. The opt-in
transport does not grant approval or a reservation; only a canonically
approved fixed writer with a winning durable claim may invoke it.

#### Scenario: changed payload or writer

- **WHEN** the declared approved digest, numeric writer/repository or actual request marker fails to match
- **THEN** zero POSTs occur, no success receipt is emitted

#### Scenario: positive response or unknown outcome

- **WHEN** the single canonical gated POST returns matching creation identity and exact payload
- **THEN** the receipt contains the stable numeric IDs, issue number and approved digest without issue prose
- **AND** an uncertain response never yields a receipt or automatic POST replay

### Requirement: Opt-in exact positive draft receipt

The internal `pr-create --draft --draft-receipt REPO_ID:WRITER_ID:BASE_SHA:HEAD_SHA:TEXT_SHA256:LOCATION_SHA256`
SHALL retain every canonical egress gate. Explicit GitHub.com same-repo
numeric authority, exact base/head commit refs, title-NUL-body digest and
lowercase-repo-NUL-base-ref-NUL-head-ref digest are required. The winning,
already-authorized fixed host alone may invoke this transport. It SHALL
check the authority and refs before one POST with draft=true and again after
an exact positive response. The response SHALL match numeric PR number/id,
URL, open draft state, both numeric repo IDs and names, base/head refs/SHAs,
writer and exact title/body, with strict UTF-8 and unique JSON keys. Emit a compact receipt, not raw PR prose.
Legacy URL-only modes remain unchanged. A pin is not permission, a reservation,
an atomic GitHub compare-and-swap, or a replacement for readback.

#### Scenario: stale destination or failed policy

- **WHEN** the pinned writer/repo/refs/text or usual egress policy fails before sending
- **THEN** zero POSTs occur and no positive receipt is emitted

#### Scenario: uncertain publication

- **WHEN** the POST response is lost, mismatched, ambiguous, or a subsequent authority/ref check fails
- **THEN** no positive receipt is emitted, authoritative readback is required, and there is no repeat POST or ready fallback
