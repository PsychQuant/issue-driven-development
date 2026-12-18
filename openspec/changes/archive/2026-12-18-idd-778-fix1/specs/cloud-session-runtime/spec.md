## MODIFIED Requirements

### Requirement: Every text a cloud run posts passes a privacy check that needs no installation

Before a text is posted in a cloud session, the agent SHALL read it sentence by sentence. `gh-egress.sh` SHALL itself run `idd_cloud_privacy_scan` of `scripts/lib/cloud-session.sh`, one `grep` line that needs nothing installed, on the exact title and body it would send, and SHALL refuse with exit 16 when it prints a line, in a public and in a private repository alike, for every verb, `check` included; a sub-skill's post goes through the same wrapper. A grep that cannot run (exit 2) or a file that cannot be read SHALL count as a doubt, never as clean. A text known to come from a private conversation, a private repository or another person's own words SHALL be a doubt (row 2 of the show-first list); no output SHALL NOT by itself mean that the text is clean. A token, a password or a private key SHALL NOT be posted, committed or pushed, whatever the answer. The helper's own pattern SHALL NOT match its own source line. Outside a cloud session the wrapper SHALL NOT run this scan.

#### Scenario: a text holds a local path

- **WHEN** a text holds an absolute path below `/Users/` or `/home/`
- **THEN** the scan prints it, and the text is a doubt

##### Example: what the mechanical privacy line prints

| Text holds | Printed |
| --- | --- |
| a home path on macOS or Linux, or a temporary folder | yes |
| a GitHub token, an API key or a bearer value | yes |
| a URL with a user name and a password | yes |
| an email address | yes |
| the placeholder `/Users/<name>/` | no |
| a path inside the repository, an issue number, an ordinary URL | no |
| a file that cannot be read | yes (a doubt) |

##### Example: a scan that cannot run is a doubt

| Case | Result |
| --- | --- |
| grep exits 2 (a pattern it cannot use) | a doubt |
| the secret scan on a token | printed |
| the secret scan on an email address | not printed |

##### Example: what gh-egress sends in a cloud session

| Session | Hold | Text | `--shown` | Exit |
| --- | --- | --- | --- | --- |
| cloud | none | plain words | — | 0 |
| cloud | none | a token, an email address, a home path in a body file, a temporary path in a title | — | 16, nothing sent |
| cloud | none | a token, with `check` | — | 16 |
| local | none | an email address | — | 0 |
| cloud, unattended | show-first | any | — | 17, names the reason |
| cloud, attended | show-first | any | none, or the sha256 of another text | 17 |
| cloud, attended | show-first | a body file, no title | `idd_cloud_shown_sum` of an empty title and its exact bytes | 0 |
| cloud, attended | show-first | a title and a body file | the sha256 of the body alone | 17: the title is part of what is sent |
| cloud, attended | show-first | a title and a body file | `idd_cloud_shown_sum` of the title and the body | 0 |
| cloud, attended | show-first | a title, a body file and a label | `idd_cloud_shown_sum` of the title and the body only | 17 |
| cloud, attended | security | a Verify report | its sha256 | 17, nothing sent |
| cloud, attended | a file that cannot be read | any | — | 17 |
| local | security | plain words | — | 0 |

### Requirement: A cloud push sends only the branch, to the repository, after every commit it adds was read

In a cloud session every push of the run's commits (Phase 5's, and that of `scripts/keep-commits.sh` after an early stop) SHALL be made by `scripts/publish-gate.sh`, and only its exit 0 SHALL be a push; any other code SHALL leave the commits local. The gate SHALL check, in this order, and stop at the first that fails: the session's hold (a `security` hold stops whatever is approved; a `show-first` hold stops an unattended run, and an attended one unless the commit and the pull request text were approved); the branch's withheld record (only an approval of that commit releases it); origin, through `idd_cloud_origin_check`, whose every fetch and push URL, as git will use it after `insteadOf`, SHALL go to `github.com` or the session's git proxy (`127.0.0.1`, `localhost`) and end in the repository (`.git` and case ignored), a local path SHALL be refused, and its reason SHALL NOT print the URL; the default branch, confirmed by GitHub and by origin, where anything that cannot be read stops (exit 2) and no tracking ref is guessed; every commit from the merge-base of that branch and the frozen commit, through `idd_cloud_commit_doubts`; the pull request title and body, through the privacy line. The commit check SHALL read each commit against each parent, merge commits included: the messages and the added lines through the privacy line (`doubt: secret:` for a credential), and as doubts a binary file, a Git LFS pointer, a submodule (mode 160000 in the raw difference, `--submodule=short --ignore-submodules=none` where diff text is read), a path below `.github/` (read separated by NUL, so that no quoted name slips past; a list that cannot be read is a doubt), and an author or committer whose address is not exactly the session's git identity, the session's own `<id>+<login>@users.noreply.github.com`, or `noreply@github.com`; the repository's diff drivers SHALL NOT hide a line. A doubt SHALL record the branch as withheld and print its lines. `--person-approved` SHALL name the commit the person was shown, and SHALL release only that commit: a later tip is checked and shown again. A credential in the commits or in the pull request text SHALL NOT be released by any approval. `--shown` SHALL be `idd_cloud_shown_sum` of the title file and the body file, so that a doubt in the title is released only when the title was shown. In `keep-commits.sh` an approval SHALL count only when it names the present tip, and SHALL NOT lift `--security yes`. The gate SHALL push the frozen commit as `SHA:refs/heads/BRANCH`, never the moving branch, with no tag, whatever `push.followTags` says, and no submodule. Phase 5 SHALL run `pr-check` on the final title and body before the push; when it asks, an unattended run SHALL NOT push, and an attended one SHALL push only after the person agreed to that reason and that text. Outside a cloud session the gate SHALL refuse (exit 64); Phase 5's local push SHALL keep `--no-follow-tags --recurse-submodules=no`.

#### Scenario: a later commit removes what an earlier one added

- **WHEN** one commit adds a local path and a later commit of the same branch removes it
- **THEN** the check names the line, since the earlier commit would be pushed too

##### Example: what the commit check reads

| The range adds | Doubt |
| --- | --- |
| a plain commit by the session's identity | no; an `identity:` line names it |
| a line a later commit removes again | yes, the line |
| a line only a merge commit adds | yes |
| a message line that starts with a dash and holds a home path | yes |
| a binary file | yes: its content is not shown |
| a line hidden by a diff driver of the repository | yes: the driver is not used |
| a file below `.github/` | yes: it runs in CI once pushed |
| a gitlink (mode 160000) | yes: a submodule |
| a commit by another email address | yes |
| a commit by the session's own `<id>+<login>@users.noreply.github.com`, or by `noreply@github.com` | no |
| a commit by another account's noreply address, or an address that only contains `noreply` | yes |
| a file below `.github/` whose name git would quote | yes |
| a file `.githubx` | no |

##### Example: where a push may go

| origin URL | push URL | Result |
| --- | --- | --- |
| `https://github.com/o/r.git` | — | goes on |
| `https://github.com/O/R/` | — | goes on |
| the scp form on `github.com` | — | goes on |
| the session's proxy on `127.0.0.1`, or `localhost`, with the path `/git/o/r` | — | goes on |
| a local path or `file://` URL | — | stops |
| `https://gitlab.com/o/r` or `https://github.com.example/o/r` | — | stops |
| `https://github.com/o/other` | — | stops |
| `https://github.com/o/r` | another host, or a local path | stops |
| `:o/r` or `o/r` | — | stops |
| `https://github.com/o/r`, rewritten by `insteadOf` to another host | — | stops |

##### Example: a doubt in the commits withholds the push

| State | Result |
| --- | --- |
| a commit adds a home path | `keep-commits.sh` exit 3, not pushed, the line printed |
| the same, the step again with `unverified` | exit 3, still withheld |
| the same, Phase 5 | exit 1, not pushed, no pull request |
| `--person-approved yes` | exit 3: an approval names a commit |
| `--security yes` with an approval of the tip | exit 3, not pushed, the hold is `security` |
| no security answer, an approval of another commit | exit 3, not pushed: the approval does not count |
| the person approved this tip | pushed |
| then Phase 5 without the approval | not pushed again: the gate asks |
| then Phase 5 with the approval of this commit | pushed, one pull request |
| then a commit that adds another home path, Phase 5 with the old approval | not pushed |
| locally, `--check` | exit 0, nothing read |
| origin names another repository | exit 3, says so; Phase 5 stops too |
| origin cannot be read | exit 3, nothing pushed |
| `push.followTags` set and an annotated tag on the commit | the branch is pushed, the tag is not, by the step and by Phase 5 |

##### Example: what the publish gate lets out

| State | Result |
| --- | --- |
| two commits, the gate given the first | the first is on origin, not the later tip |
| outside a cloud session | exit 64 |
| an orphan branch (no merge-base) holding a token | exit 2, nothing pushed; through Phase 5 too, with no pull request |
| a token in a commit, approved | exit 3, nothing pushed |
| the default branch cannot be confirmed | exit 2, nothing pushed |
| a security hold, approved | exit 3, nothing pushed |
| a show-first hold, unattended | exit 3 |
| a show-first hold, attended, not approved | exit 3 |
| a show-first hold, attended, this commit approved | pushed |
| a privacy doubt in the pull request text | exit 3; `--shown` of the body alone: exit 3; `--shown` of the title and the body: allowed |
| a privacy line in the title, `--shown` of the body alone | exit 3 |
| `pr-check` asks (CODEOWNERS), unattended, Phase 5 | nothing pushed, no pull request |

## ADDED Requirements

### Requirement: A cloud session keeps one hold that the places of egress read

A cloud session SHALL keep one hold, a file at `$IDD_CLOUD_HOLD` or else `$HOME/.claude/.idd/cloud-hold`, of kind `show-first` or `security`, which `gh-egress.sh` and `scripts/publish-gate.sh` SHALL read before anything leaves. `/idd-all` SHALL write a `show-first` hold when a condition of the show-first list holds (Step 0.5 `cloud-start` writes it for row 3 and clears an earlier run's show-first hold). A security finding SHALL write a `security` hold (`keep-commits.sh --security yes`, and `idd-verify` before it posts its report in a cloud session); then nothing of the session SHALL be posted or pushed, the Verify report included, and no flag SHALL release it; it SHALL be cleared only when the person says so. A `security` hold SHALL NOT be lowered to `show-first`, and a file that cannot be read SHALL count as `security`. What a person saw SHALL be named by one digest, `idd_cloud_shown_sum` of `scripts/lib/cloud-session.sh`: the sha256 of the sent texts joined by one NUL each, in a fixed order (gh-egress: the title, the exact body bytes, then every other text value in argument order; the publish gate: the title, then the body); a missing title is empty. Outside a cloud session the hold SHALL NOT be read.

#### Scenario: a security finding during verify

- **WHEN** a finding is a security vulnerability in a cloud session
- **THEN** the hold is `security`, and gh-egress refuses the Verify report

##### Example: the hold of a cloud session

| Step | Kind |
| --- | --- |
| no file | none |
| set show-first | show-first |
| set security, then show-first | security |
| clear without `security` | security (refused) |
| clear `security` | none |
| a file that holds something else | security |

##### Example: a security finding holds every post of the session

| Step | Result |
| --- | --- |
| `keep-commits.sh --security yes` | the hold is `security` |
| then gh-egress posts a Verify report | exit 17, nothing posted |

### Requirement: The Current Status of a cloud run is replaced only where its end is known

A cloud run SHALL replace the `## Current Status` block through `idd-update`, whose `current_status_splice.py` SHALL NOT change the body when a `#` or `##` heading follows the block, since the text after it may be someone else's.

#### Scenario: someone wrote below the Current Status

- **WHEN** a `## Other` section follows `## Current Status`
- **THEN** the splice exits 3 and the body is not changed

##### Example: the Current Status of a cloud run is replaced only where its end is known

| Body | Splice |
| --- | --- |
| `## Current Status` at the end | replaced (exit 0) |
| `## Other` after `## Current Status` | not changed (exit 3) |
