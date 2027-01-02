## MODIFIED Requirements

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
| `pr-check` asks (an owner in CODEOWNERS for a changed path), unattended, Phase 5 | nothing pushed, no pull request |
