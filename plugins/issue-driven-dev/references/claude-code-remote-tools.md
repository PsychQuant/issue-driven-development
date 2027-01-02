# Claude Code Cloud Session Tool Contracts

Claude Code on the web, in the mobile app and in scheduled cloud sessions runs IDD inside a remote container. It is the
same Claude Code runtime as a local session (see [`claude-code-tools.md`](claude-code-tools.md)) with another way to
reach GitHub: GraphQL is blocked and REST works. This reference says what differs and how the skills keep their meaning
there (#416, capability `cloud-session-runtime`).

Each in-scope `SKILL.md` carries one runtime note that points here. `idd-all`'s own bash blocks, the contract of
`references/spec-wrapper.md`, the blocks of `idd-comment` and `idd-edit` (see
[their section](#idd-comment-and-idd-edit)), those of `idd-reorganize` (see [its section](#idd-reorganize)) and every script
are written in REST already. The blocks of `idd-close` and
`idd-config` source `scripts/lib/cloud-gh.sh`, which answers their porcelain over REST (see [`idd-close`](#idd-close) and
[`idd-config`](#idd-config)): run them as written. In
the other in-scope skills the agent applies the mapping below wherever the skill shows `gh` porcelain.

## Detection

Source `scripts/lib/cloud-session.sh`; Python code imports `scripts/lib/cloudsession.py`; Swift code asks `CloudSession`.

| Signal | Meaning |
|---|---|
| `CLAUDE_CODE_REMOTE` is exactly `true` | cloud session (`idd_is_cloud_session` exits 0) |
| `CLAUDE_CODE_SESSION_ATTENDED` is exactly `1` | a person is attending (`idd_cloud_interaction` prints `attended`) |
| anything else, unset included | not cloud, or `unattended` |

Unattended is the safe side: the questions of an attended run never time out, so a session nobody watches would wait
forever. Never infer a cloud session from a GitHub error.

## GitHub access in a cloud session

| Works | Does not work |
|---|---|
| `gh api repos/{owner}/{repo}/…` (REST) for repositories attached to the session | GitHub GraphQL, so every `gh issue …`, `gh pr …`, `gh label list` and `gh repo view` (HTTP 403 `GitHub GraphQL is not available from Claude Code sessions; use the REST API`) |
| `curl` of a file in a release of a public repository, and of `raw.githubusercontent.com`, for repositories not attached too (#896) | `gh release download` (HTTP 403, GraphQL) |
| `gh api -X GET search/issues` (seen in one session on 2026-12-25, #959): the query has to hold `is:issue` or `is:pull-request`, else HTTP 422. Nothing here relies on it | `gh search issues`, and `--search` of `gh issue list` and `gh pr list` (HTTP 403, GraphQL) |
| `gh api user` | `gh auth status` (the session's `GH_TOKEN` is a placeholder; the proxy injects the credential) |
| `git fetch`, and `git push` of a branch, for attached repositories | pushing a tag, and repositories not attached to the session (HTTP 403 `GitHub access to this repository is not enabled for this session`) |

## Porcelain to REST

`R` is `OWNER/REPO`; `gh-rest.sh` stands for `bash "${CLAUDE_PLUGIN_ROOT}/scripts/lib/gh-rest.sh"` and `gh-egress.sh` for
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh"`. `gh-rest.sh` prints JSON with the field names and shapes of
`gh … --json`, reads every page, and adds a `hint:` line when the cloud session refuses. Where a skill uses `--jq EXPR`
or `-q EXPR`, pipe the output to `jq -r EXPR`. `gh api` prints the error body on stdout when a request fails: decide by
its exit code, never by its output.

| Porcelain in a skill | In a cloud session |
|---|---|
| `gh issue view N --repo R --json F` | `gh-rest.sh issue-view N --repo R --json F` — fields `number,title,state,body,url,createdAt,updatedAt,closedAt,author,labels,assignees,milestone,comments,id`; `comments` is every comment, not the oldest 100; a pull request is refused, unless `--allow-pr` is given. `gh` has no `repository` field; the repository an issue is in: `gh api repos/R/issues/N --jq '.repository_url \| sub("^.*/repos/"; "")'` |
| `gh issue list --repo R --state S --label L --limit K --json F` | `gh-rest.sh issue-list --repo R --state S --label L --limit K --json F` — the same fields; pull requests are left out; `comments` costs one call per issue |
| `gh issue list … --search "sort:updated-desc"` (`idd-list`) | `gh-rest.sh issue-list … --sort updated` (GitHub sorts before the limit cuts, #299); `--search "closed:>=DATE"` is `--closed-since DATE`. Any other `--search` is GraphQL: unsupported, say so |
| `gh issue create …` | `gh-egress.sh create …` with the same arguments |
| `gh issue comment N …` | `gh-egress.sh comment N …` |
| `gh issue edit N …` | `gh-egress.sh edit N …` |
| `gh pr list --repo R --state S --head B --limit K --json F` | `gh-rest.sh pr-list --repo R --state S --head B --limit K --json F` — fields `number,title,body,state,url,createdAt,updatedAt,closedAt,mergedAt,headRefName,headRefOid,baseRefName,isDraft,author,mergeable,isCrossRepository`; `mergeable` costs one call per pull request; `--search` is unsupported (`idd-close` looks up `in:body "#N"` through `cloud-gh.sh`: the whole list, which its own exact filter reads) |
| `gh pr view P --repo R --json F` | `gh-rest.sh pr-view P --repo R --json F` — the fields of `pr-list`. `commits`: `gh api "repos/R/pulls/P/commits?per_page=100" --paginate`. `closingIssuesReferences` is GraphQL only: unsupported, the step that reads it prints its own "skipped" note |
| `gh pr diff P --repo R` | `gh api repos/R/pulls/P -H "Accept: application/vnd.github.diff"` |
| `gh pr checkout P --repo R` | `git fetch origin pull/P/head:pr-P && git checkout --no-overwrite-ignore pr-P` |
| `gh pr comment P …` | `gh-egress.sh comment P …` (a pull request takes issue comments by its number) |
| `gh pr create --title T --body-file B --base D --head H` | `gh-egress.sh pr-create --repo R --title T --body-file B --base D --head H` (#832) |
| `gh pr edit P --body-file B` | `gh-egress.sh pr-edit P --repo R --body-file B`; `--title T` changes the title |
| `gh repo view R --json F` | `gh-rest.sh repo-view --repo R --json F` — fields `nameWithOwner,defaultBranchRef,isFork,parent,visibility,isPrivate,url,viewerPermission` |
| `gh label list --repo R` | `gh api "repos/R/labels?per_page=100" --paginate --jq '.[].name'` |
| `gh label create NAME …` | `gh api repos/R/labels -X POST -f name=NAME -f color=… -f description=…` |
| `gh issue close N --reason "not planned"`, only where the skill cleans up an issue it made itself | `gh api repos/R/issues/N -X PATCH -f state=closed -f state_reason=not_planned` |
| `gh issue close N`, `gh issue reopen N`, only in `idd-close` | `scripts/lib/cloud-gh.sh` sends the PATCH (`state_reason` `completed`, `reopened`) and exits 1 unless GitHub answers with the new state; refused when nobody attends or the session has a `security` hold |
| `gh release download TAG -p FILE`, public repository | `curl -fL -o FILE https://github.com/R/releases/download/TAG/FILE`, without a token |
| `gh release view`, `gh release create`, `gh release upload` (attachments) | not called: `gh release view` is GraphQL (403). `attach-upload.py` uploads nothing in a cloud session and writes the list of the files with their size and SHA-256 (#958) |
| `gh api repos/R/collaborators`, `gh api orgs/O/members`, `gh api users/LOGIN` (REST, HTTP 403 from the session's proxy) | `gh api repos/R/assignees --paginate`: logins without names; `gh api repos/R/assignees/LOGIN` exits 0 for one that is in it (`rules/tagging-collaborators.md`) |
| `gh auth status` | `gh auth status \|\| gh api user --jq .login`: the first always fails in a cloud session, the second asks the API the run will use |

Issue writes, and the title and body of a pull request (#832), go through `scripts/gh-egress.sh`, cloud or not: it runs
the privacy, mention and attestation gates, and its dispatch is REST everywhere. Never write an issue, a comment or a
pull request with a raw `gh api -X POST`.

`gh-egress.sh` accepts a closed list of flags and refuses any other with exit 14, instead of dropping it:

- `create`: `--repo --title --body --body-file --label --assignee --milestone`
- `comment`: the issue (number or URL), `--repo --body --body-file`
- `edit`: the issue, `--repo --title --body --body-file --add-label --remove-label --add-assignee --remove-assignee --milestone --remove-milestone --allow-heading-loss` (the last one is the transport's own: it skips the #345 read of the body the edit replaces, and never reaches gh)
- `edit-comment`: the comment number, `--repo --body-file --allow-heading-loss` (the last one as for `edit`, for the comment it replaces; #858)
- `pr-create`: `--repo --title --body --body-file --base --head`, all of title, body, base and head
- `pr-edit`: the pull request (number or URL), `--repo --title --body --body-file`, at least one of title and body

`--repo` takes `OWNER/REPO`, `HOST/OWNER/REPO` or a repository URL. Without it both helpers take `GH_REPO`, then the git
remote `gh` would take, with its host; name the repository all the same: in a cloud session the remote can be a proxy
address that names no host, and a write for which no repository can be told is refused. Each call first reads what it
changes, so one more GET; `edit` refuses a pull request. A login GitHub does not assign is named in a warning on stderr. Labels and assignees are CSV
(`--label '"a,b",c'` is two labels), with spaces kept.

## `idd-all`

- **PR path, always.** A commit that was not pushed is lost with the container. The interaction follows
  `idd_cloud_interaction`; `--no-pr` is overridden with a notice; `--pr` is `(PR, unattended)` as anywhere. Spec:
  `idd-pr-hitl-modes`.
- **It stops at verified.** A cloud run behaves as if `--review` was given: it pushes, opens the pull request and says
  that it never merges or closes. `close-stage.py init` records every cloud run as a `--review` run, and `run`,
  `confirm-close` and `delete-branch` refuse on their own, so a lost flag cannot merge. With a stop mode (`--stop`, or
  `verify_stop.mode` in the config) it fixes as deep as the mode says and still stops at verified (#886).
- **Rest mode and `--in-chain` are refused** at Step 0.1, with what to do instead.
- **Without ralph-loop** a `(PR, unattended)` run removes the branch it made and stops; it does not degrade to
  direct-commit.
- **However it ends before Phase 5**, the run keeps its commits with one step, `scripts/keep-commits.sh`: it pushes the
  branch, without a pull request, unless a finding is a security finding or the commit check of #778 has a doubt: the
  commits may hold a secret, so a person looks first. A run whose branch setup made no branch (a meeting, #662) has nothing
  to keep: the step says so and pushes nothing, also when the user has an `idd/N-…` branch checked out. The line it prints goes into the report. A branch withheld that way is remembered in the clone and no later
  push publishes it, until the person says that it may be published. A complete clean verify of the present commit clears
  it too, but a cloud verify is Claude-only and does not count as complete.
- **Without a local CI command the remote CI decides.** A new container has no `.claude/.idd/local.json`, so
  `idd-ci-gate.sh` answers 3 (not configured). In a cloud session that counts as remote mode: the run pushes and opens the
  pull request, and the report says that no local CI ran. A gate that fails, times out or cannot run still stops it.
- **The spec stage needs the `spectra` CLI (#480).** In a repository you can write to, Step 0.35 warns when `spectra` is
  missing, and the spec preflight of Step 0.5 stops the run before anything is made, unless a person attends and npm can
  install the command, or the issue may be a meeting (#646). The desktop app that installs the command exists for macOS
  and Windows, so a Linux container does not have it unless your setup script provides it. Spectra's npm package
  (`@kaochenlong/spxa`) runs on Linux and names the command `spxa`, which IDD calls when `spectra` is absent (#742): an attended run offers to install it, for that session only. To
  have it in every session, see [Spectra's command](#spectras-command) below. A clone you cannot write to needs no Spectra.
- **What it checks before it posts or pushes (#778).** The rules are in `skills/idd-all/SKILL.md`, section
  〈雲端 session：先看清單〉; the decisions are made where text and commits leave the container. `gh-egress.sh` scans the
  exact text it sends (exit 16) and reads the session's hold (`$HOME/.claude/.idd/cloud-hold`, exit 17: `security`
  posts nothing; `show-first` posts nothing unattended, and attended only with `--shown <sha256 of the body>`).
  `scripts/publish-gate.sh` is the only way commits leave: the hold, origin (GitHub or the session's proxy, never a
  local path), the confirmed default branch, every commit from the merge-base, the pull request text; it pushes the
  frozen commit as `SHA:refs/heads/B`, and only its exit 0 is a push.

### What a cloud run calls on GitHub, in order

| Step | Call | How it reads or writes |
|---|---|---|
| 0.1 | `rest-queue.py args` | no GitHub call; refuses rest mode and `--in-chain` |
| 0.3 | `gh auth status`, then `gh api user` | REST after the first fails |
| 0.4 | issue state; `close-stage.py place` | `GET issues/N`; none |
| 0.5 | the cloud rule comes before the fork and permission probes; then `cloud-start` (#778): push access, origin, the authors | `GET repos/R`, `git remote get-url`, `GET issues/N`, `GET issues/N/comments` |
| 0.5.1 | `check-existing-work.sh`; `close-stage.py reset` | `gh-rest.sh repo-view`, `issue-view`, `GET pulls` (open and closed, #955), `GET issues/N/events`; none |
| 0.5 branch | default branch, issue title | `GET repos/R`, `GET issues/N` |
| 0.6 | default branch, only when it unwinds | `GET repos/R` |
| 0.7 | default branch; `close-stage.py init` | `GET repos/R`; none |
| 2 | `diagnosis-resume.py check`, then `process-attachments.sh` when it goes on (#350); sub-skill; actionability gate; `cloud-premise` (#778) | `GET issues/N/comments`, `GET issues/N`, `GET issues/N/events`, `GET commits?since=`, `GET user`; mapping above; `GET issues/N/comments`, `GET issues/N`; `GET issues/N/comments` |
| 3 | sub-skill; spec preflight, issue text, spec close-out | mapping above; `gh-rest.sh repo-view`, `GET issues/N`, `GET repos/R` |
| 4 | type guard; `idd-verify`; `close-stage.py gate`, `next` | `GET issues/N/comments`; mapping above; `GET user`, `GET issues/N/comments` (whether the report is hidden is its `minimized` field); none |
| 4.5 | repository facts; `idd-ci-gate.sh`; the record | `GET repos/R`; none; `gh-egress.sh comment` |
| any stop before 5 pushes | `keep-commits.sh` → `publish-gate.sh` | `GET repos/R`, `GET user`; `git ls-remote` and `git fetch` of the default branch, `git push SHA:refs/heads/B` |
| 5 | type guard, default branch; `rest-review`, `gate`, `next`, `pr-check`; `publish-gate.sh` (the push, #778); the pull request | `GET issues/N/comments`, `GET repos/R`; git; as in 4, `pr-check` uses git only; `GET user`, `GET pulls?head=`, `POST pulls` or `PATCH pulls/P` |
| 5c | not entered; `run`, `confirm-close`, `delete-branch` refuse | none |
| 6 | deferred records | `GET issues/N`, `GET issues/N/comments` |

## `idd-close`

`/idd-close #N` is typed as in a local session and needs no preparation (#779). `/idd-all` still ends at verified: closing
is a call of its own, made by a person after the pull request is merged.

- **`scripts/cloud-close-prep.sh` runs first**, from the block before Step 0. It stops the close when nobody attends the
  session or the repository cannot be read. It installs the packages of `scripts/requirements-egress.txt` when no `python3`
  on `PATH` loads them; when that fails the close stops before anything is posted, because the comment check is never
  skipped. It fetches the rest of a shallow history.
- **`scripts/lib/cloud-gh.sh` answers the porcelain.** Each block sources it. In a cloud session it defines a shell function
  `gh` for the forms the blocks use; a form it does not know goes to the real `gh` and its 403. Locally `gh`
  stays the command.
  The gates are the same text in both places.
- **A clone made before the merge is read with origin.** Steps 1 and 1.6 search the commits of `HEAD` and of the default
  branch as origin has it now; nothing is checked out.
- **Not seen is not "none".** When the history cannot be completed, Steps 1, 1.55 and 1.6 say that they did not check. The
  head of a squash-merged pull request is on no branch of a new clone; Step 1.55 fetches it by its commit, and
  asks origin for the branches `idd/N` and `idd/N-*` that an earlier run left there.
- **The session's hold counts (#778).** A `security` hold stops the close at the start; with `show-first`, or a match of the
  privacy line, the person sees the whole text and it is sent with `--shown`. Step 6.3 reports a stale document and commits
  nothing.
- **Left for a local session**: the distribution sync (the release skills are not there and tags cannot be pushed; the
  commands are written into the closing summary), and the worktrees, clones and tree lock of the person's own machine.

## `idd-comment` and `idd-edit`

Both are typed as in a local session and need no preparation (#958).

- **`scripts/cloud-post-prep.sh` runs first**: Step 0.3 of `idd-comment` (and of `idd-reorganize`, #959) calls it, and so does `run-start` of
  `idd-edit-helper.py` and, before it reopens the issue, the reopen of `idd-close`. It stops when the session has a `security` hold, the repository cannot be read, or the packages
  of `scripts/requirements-egress.txt` are missing and cannot be installed (`scripts/lib/cloud-post.sh`, shared with
  `idd-close`). For a comment any `python3` on `PATH` may have them, as `gh-egress.sh` looks (#580); for an edit the first
  one, which runs the helper. It ends with `SCRUB=`, the privacy level read through `gh-rest.sh repo-view`; what cannot be read is
  `enforce`.
- **What a person has to see first (#778).** `gh-egress.sh` refuses a comment with exit 17 or 16 and prints the digest;
  `idd-comment` sends the same file again with it after the person agreed. `idd-edit-helper.py prepare` prints `SHOWN=`
  with the preview and `apply --shown` takes it back, before anything is archived. The text of a `--correct` differs
  from its preview by the backup id; the helper checks that nothing else does. `restore`, and the recovery by hand in
  `skills/idd-edit/SKILL.md`, ask the same check (`idd_cloud_may_post`), without printing the archived text.
  `attach-upload.py`, when it writes the list of files into the issue body, keeps a text that was held back in a file,
  names it, and takes `--shown` as well.
- **A correction is made in place, and says before the write that its archive will not last** (`ARCHIVE=container-only`).
  `restore` works while the container lives. Afterwards the text from before is in GitHub's edit history, of an issue
  body as of a comment, for everyone who can read the repository, until someone with write access deletes that revision.
- **Nobody attends**: an edit that has to be asked about is refused (`REASON=unattended`), and nothing is restored, by
  `restore` (exit 4) or by hand; a comment follows the gates of
  `gh-egress.sh`, as every other post of the session. Whether to wait for an answer is #918.
- **Gone with the container**: the archive and the backups of `idd-edit`, and the Spectra bookmark of `idd-comment`.
- **Another GitHub account** cannot be switched to here: its comments are corrected from a local session.

## `idd-reorganize`

Typed as in a local session (#959). It works in a session a person attends; without one it goes as far as nothing has to be
asked.

- **One command lists what was built on the issue, in both places**: `scripts/reorganize-downstream.py list`. The issues and
  pull requests that refer to it come from the timeline (`GET repos/R/issues/N/timeline`, `cross-referenced`), not from a
  search; its sub-issues, its parent and what it blocks or is blocked by come from REST as well.
- **Before it reads commits it completes the clone** with `cloud-close-prep.sh history`, and reads the default branch as
  origin has it now (`tip`) and every branch origin has: work can stand on `idd/cluster-*` or on any other name. The commits
  are fetched, nothing is checked out and no branch is made. A commit that the timeline names (`referenced`) and that is on
  none of them is listed too.
- **Not seen is not "none".** Each of the five sources (`comments`, `references`, `commits`, `branches`, `changes`) says how
  many items were read, or `NOT READ` with the reason, a clone of another repository included; then the command exits 3 and
  Step 2 stops to ask. Step 4 runs `reorganize-downstream.py check` before it posts: each source that was not read needs its
  line in the comment (`check` prints the missing ones), and in a session nobody attends such a list is never posted from.
- **The Re-baseline comment leaves through `gh-egress.sh`**, after `cloud-post-prep.sh`; `--shown` works as for a comment.
  The corrections go through `/idd-edit` and `/idd-comment`, one question each; when nobody attends they are listed only.
- **Closing a pull request** that was ruled invalid is left to the person: `gh pr close` is GraphQL.

## `idd-config`

All four subcommands are typed as in a local session (#960). The questions of `init` (a fork, someone else's repository) never
time out, so run it in a session you attend. What differs is this:

- **`init` does not guess.** Its detection reads fork, parent and permission over REST through `cloud-gh.sh`. When the
  repository cannot be read, or GitHub names no permission, it prints `Init stopped: …` and writes nothing. Locally the same
  case still counts as someone else's repository (#192). In both places it stops when the URL of `origin` does not read as
  `OWNER/REPO`, and does not print that URL: it can hold a credential.
- **`init` says first whether the configuration stays.** A file that is not in git is lost with the container. When the
  target is `origin`, no configuration is in effect and there is nothing else to set, it makes no file: without one IDD takes
  `origin`. Otherwise it writes `.claude/.idd/local.json` as anywhere, and says what to do to keep it. A commit of that path
  makes `idd-ci-gate.sh` exit 4, so the file to commit is the old path, `.claude/issue-driven-dev.local.json`, which is still
  read; git tracks it then, so nothing offers to migrate it. A rule may ignore that path: `git check-ignore` tells before the
  commit. `ci`, `verify_forbidden`, `verify_copy`, `project_tests.test_command` (all four are read only from the untracked new
  path, and with one of the last three in the committed file a verify round or the project's tests stop) and `collaborators[].email` do
  not belong in it. In a fork, keep the file off branches that go upstream. The configuration for someone else's repository
  stays in the container. The skill commits nothing.
- **`validate` tells "not there" from "not attached".** A repository that is not attached gets
  `ℹ OWNER/REPO：這個雲端 session 看不到，沒有檢查`, which is neither a warning nor a failure. The proxy gives the same answer for
  a name that does not exist.
- **`show` and `which` know the git proxy.** `find-idd-config.sh repo`, which every skill asks, reads an `origin` at 127.0.0.1 or
  localhost as the repository of github.com its last two path parts name, as `origin-repo.py` does. Locally such an address names
  no target.

## Verify

`idd-verify` runs Claude-only: there is no Codex credential or executable in the container. The cross-model leg is
skipped before anything is dispatched (`codexEnabled: false`), codex-pro is not resolved, and the report says
`Codex leg not run — cloud session (degraded: Claude-only)` in its engine line and under Process Gaps. `--engine codex`
stops.

## Unsupported in a cloud session

These stop and say why. Run them from a local session.

| Surface | Why | What the user sees |
|---|---|---|
| `idd-find`, `idd-ask` | they search with `gh issue list --search` and GraphQL, both blocked; whether the REST search can take their place was not examined | the skill stops at its runtime note |
| `idd-report`, `idd-discuss` | Discussions exist only in GraphQL | the runtime note; `discussions_api.py` refuses before any request |
| `/idd-all` without an issue, `/idd-all rest` | reads the issues through GraphQL, merges and closes | `rest-queue.py args` answers `refuse` with the reason; its other subcommands exit 3 with it |
| `/idd-all … --in-chain`, `idd-all-chain` | commits are not pushed and are lost | refused at Step 0.1 |
| merge and close: `close-stage.py run`, `confirm-close`, `delete-branch`, `push` | a cloud run ends at verified | exit 3 and the reason |
| `idd-issue --blocked-by` as a native relation | GraphQL mutation | GitHub's 403 is printed; the blockquote in the body is still written |
| `--target` or a group issue in a repository that is not attached | the session is bound to its repositories | `hint: this cloud session cannot reach R; attach the repository …` |
| the tags `idd-N-baseline` and `idd-N-verified` | the proxy refuses tag pushes | the graceful-skip warning of the step |
| `idd-close` in a session nobody attends | a closing summary cannot be called back, and its warnings need a person | `Close stopped: Step 0 — nobody attends this cloud session …` |
| uploads of attachments (`attach-upload.py`) | `gh release view` is GraphQL (#958) | the files are listed with size and SHA-256 under "Attachments not uploaded", with the reason |
| attachments (`process-attachments.sh download`) | it authenticates with `gh auth token`, a placeholder there | not verified, for a public repository either: a release file downloads there without a token (#896), but the script sends the placeholder along. A failed download is recorded in the manifest and reported |

## Status

Checked in a cloud container (2026-10): GraphQL and `gh auth status` fail while REST works; `gh-rest.sh` reads an issue,
a repository and pull requests, and gives the hint for a repository that is not attached; an issue comment was posted
through `gh-egress.sh`'s REST dispatch; plugins installed in the user scope load after a restart; tag pushes are refused.
Checked on 2026-12-23 (#896; Ubuntu 24.04.5 on x86_64, the default network access "Limited"): `curl` without a token
downloads release files of two public repositories that were not attached, with HTTP 200 and the published size, through
`release-assets.githubusercontent.com`; `raw.githubusercontent.com` gives 200 as well; `gh release download` gives 403.
There is `sha256sum` and no `swift`, and `~/.cache` can be written to. So `scripts/idd` gets its executable from the
GitHub release with `curl`, and there is no second source.
Checked on 2026-12-25 (#958): `repos/R/assignees` answers, `repos/R/collaborators`, `orgs/O/members`, `users/LOGIN` and
`gh release view` give 403.

Checked on 2026-12-25 (#959): the timeline of 50 issues of one repository against the text of all its issues, pull requests
and comments; no reference was missing, those edited in later included. The list itself in such a session, from a new clone of
depth 1, for three issues: every source was read, the branch of a cluster and commits of deleted branches among them. `gh api -X GET search/issues` answers, `gh search
issues` gives 403.

Checked on 2026-12-25 (#960): the bash blocks of `idd-config` in such a session, against an attached repository, one that is
not attached, and an `origin` set to a proxy address by hand. No session with a proxy address of its own was at hand, and
neither was a fork.
Not checked: a session started from the setup script below, `/idd-all` from start to end in a cloud session, and
whether the proxy passes the `permissions` of a repository and the `minimized` field of a comment on. A run stops with a reason when either is
missing.

## Setup script

Plugins load when a session starts, so install them in the setup script of the cloud environment. The versions are those
of `scripts/requirements-egress.txt`, written out because the script may run before the repository is checked out.

```bash
claude plugin marketplace add PsychQuant/issue-driven-development
claude plugin marketplace add anthropics/claude-plugins-official
claude plugin marketplace add PsychQuant/parallel-ai-agents
claude plugin marketplace add PsychQuant/codex-pro
claude plugin install issue-driven-dev@issue-driven-development
claude plugin install ralph-loop@claude-plugins-official
python3 -m pip install markdown-it-py==4.0.0 linkify-it-py==2.0.3 uc-micro-py==2.0.0 mdurl==0.1.2
```

All four marketplaces are needed: `issue-driven-dev` declares superpowers, parallel-ai-agents and codex-pro as
dependencies and does not load without them. This is the plugin a cloud session uses: there is no separate cloud skill to
save or upload to the account.

### Spectra's command

In a repository you can write to, an issue that changes behaviour needs Spectra's command. Without it an unattended run
stops, and what an attended run installs is gone with the session. To have it in every session, add one line to the setup
script of your own environment:

```bash
npm install -g @kaochenlong/spxa@latest
```

- **Adding the line is your own acceptance of the licence.** Installing the command accepts
  [Spectra's licence](https://github.com/kaochenlong/spectra-app/blob/main/npm/spxa/native/LICENSE). It allows personal or
  internal business use on devices "that you own or control" and does not mention cloud containers, so you decide whether
  it covers yours. IDD never adds the line for anybody, and it asks before it installs a missing command.
- **What it needs**: Node.js 22.14 or newer, and a network access level that reaches `registry.npmjs.org`.
- **How it stays current (#747).** The line installs the newest version at the time the setup script runs, whatever its
  number. Claude Code keeps the result of the script and starts later sessions from it, so the version in a new session can
  be some days old. Before a run writes a spec it looks for a newer one, at most once a day, and installs it without a
  question when the first number of the version and the licence are the same. A new session has no note of an earlier
  check, so it looks again, and what it installs is gone with the session too. When the registry does not answer, the run
  goes on with the version it has. To stay on one version, write its number in place of `latest`, and set `IDD_SKIP_SPECTRA_UPDATE=1` in the
  environment variables of that environment.
