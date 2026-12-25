## MODIFIED Requirements

### Requirement: Nothing on the path of a cloud run needs GraphQL

Every GitHub call that `/idd-all #N` makes in a cloud session from its own bash blocks, from the spec wrapper's blocks and from the plugin's scripts SHALL be a REST call to a repository of the session. In the other skills of the path (`idd-issue`, `idd-diagnose`, `idd-plan`, `idd-implement`, `idd-verify`, `idd-update`, `idd-clarify`) and in `idd-list` the porcelain stays as it is: each SHALL carry one runtime note that points to `references/claude-code-remote-tools.md`, and that reference SHALL map every porcelain form, and every field, that their bash blocks use. The helpers of the close stage SHALL refuse a `gh` call that needs GraphQL in a cloud session before it is sent, with that reason.

`close-stage.py gate` SHALL read whether the verify report is hidden from the `minimized` field of the comment REST returns when it runs in a cloud session, and from GraphQL otherwise. An answer without that field SHALL make the result `unparseable`.

#### Scenario: a call that was not ported

- **WHEN** a bash block of `idd-all` that runs in a cloud session gains a `gh issue view` call
- **THEN** the cloud-session suite fails

##### Example: every script of the path answers over REST

- **GIVEN** a cloud session and a `gh` that answers REST and refuses porcelain, GraphQL and search with GitHub's 403
- **WHEN** the existing-work, readiness, attachment, summary, worktree and CI scripts, `gh-egress.sh` with `create`, `comment` and `edit`, and `close-stage.py` with `init`, `place`, `gate`, `next`, `rest-review` and `pr-check` run for an issue
- **THEN** each gives its usual answer, and none of their calls was refused

##### Example: a hidden verify report does not read clean

| `minimized` of the report | the gate |
| --- | --- |
| `null` | `clean` |
| `{"reason": "outdated"}` | `unparseable`, hidden on GitHub |
| the field is not there | `unparseable`, it could not tell |

- **GIVEN** a cloud session and a clean verify report
- **WHEN** `close-stage.py gate` reads it
- **THEN** it answers as the row says

##### Example: the skills and the reference agree

- **GIVEN** the skills, the spec wrapper, the reference, `gh_rest.py` and `gh_egress_rest.py`
- **WHEN** they are compared
- **THEN** no bash block of `idd-all` or of the spec wrapper that runs in a cloud session has porcelain; the reference maps every porcelain form and field of the other skills, and lists the fields and flags the code has; fourteen skills have the runtime note, `idd-close`, `idd-comment`, `idd-edit`, `idd-config` and `idd-reorganize` with their own blocks among them, and four the stop note

## ADDED Requirements

### Requirement: idd-reorganize lists what was built on an issue, or says what it could not read

`/idd-reorganize` SHALL run in a Claude Code cloud session, typed as in a local session and without any preparation by the person (#959). Step 2 SHALL list what was built on the issue with one command in both places, `scripts/reorganize-downstream.py list --repo R --issue N --cwd DIR`, which SHALL write nothing to GitHub and check nothing out. It SHALL read these five sources, a closed list:

| source | what it lists |
| --- | --- |
| `comments` | every comment of the issue, with its id |
| `references` | the issues and pull requests of the `cross-referenced` events of `GET repos/R/issues/N/timeline`, every page, each once; no text search |
| `commits` | the commits of `HEAD` and of the branches below that name the issue, by the pattern of `scripts/issue-ref.py` or as `R#N`; in a cloud session those of origin's default branch as well |
| `branches` | `idd/N` and `idd/N-*`: those the clone knows and, in a cloud session, those origin has |
| `changes` | the Spectra changes, open or archived, that carry the issue's number in their name or name the issue in their text: in the working tree and on the branches read above |

A number that only looks like the issue's (`#41` for `#416`, `x#N`, `other/x#N`) SHALL NOT bring anything into the list. In a local session origin is not asked for its branches, and the list SHALL say so. In a cloud session the rest of a shallow history SHALL be fetched first (`scripts/cloud-close-prep.sh history`).

What was not seen SHALL NOT read as absent. Each source SHALL say how many items were read, or `NOT READ` with the reason, and what was found before it failed SHALL still be listed. A source that was read in part SHALL be `NOT READ`: a clone that stays shallow, in a local session too; origin that does not answer in a cloud session; fewer comments than GitHub counts; a reference without its issue; a pull request linked by hand, which REST counts and does not name. When a source was not read the command SHALL exit 3 and name the sources in its last line. Step 2 SHALL then stop and ask the person, and SHALL NOT go on to the rulings by itself; when nobody attends it SHALL end there. When `origin` of the clone is another repository, or does not read as one, the three sources of the clone SHALL say so.

The Re-baseline comment SHALL leave through `scripts/gh-egress.sh`, after `scripts/cloud-post-prep.sh --for idd-reorganize` made the session ready (Step 0.3) and, in the same Bash call as the post, `reorganize-downstream.py check` passed. The command SHALL keep the result of the last list per issue, and `check` SHALL refuse the comment when there is no list of the last 24 hours, when a source that was not read is not named in backticks below the heading `### 沒有查的來源`, or when a source was not read and nobody attends the cloud session. When nobody attends, the proposed corrections SHALL be listed and not made.

#### Scenario: a premise turns out wrong in a new cloud session

- **WHEN** a person runs `/idd-reorganize #7` in a new cloud session
- **THEN** Step 2 lists what a whole local clone lists, the Re-baseline comment is posted after the person agreed to what has to be shown, and no call was refused for GraphQL

##### Example: the same list from a whole local clone and from a new cloud clone

- **GIVEN** issue #7 with two comments, a timeline of two pages that names a merged and a closed pull request, an issue and an issue of another repository, commits on `main` and on `idd/7-wip`, changes in the working tree, in the archive and on that branch, neighbours of #70, and a `gh` that answers REST and refuses porcelain, GraphQL and search
- **WHEN** the block of Step 2 runs in a whole clone as a local session, and in a new clone of depth 1 as a cloud session
- **THEN** both exit 0 with the same items in every source, nothing of #70 among them, and no call was refused; what was merged after the clone was made is listed too, and the clone stands where it stood

##### Example: the comment of a session that shows its texts first

- **GIVEN** an attended cloud session with a `show-first` hold and a complete list
- **WHEN** the block of Step 4 runs, then again with the printed digest
- **THEN** the first posts nothing and prints the digest, and the second posts the comment

#### Scenario: a source of the list cannot be read

- **WHEN** GitHub or git does not answer for one source of the list
- **THEN** the step stops and names that source, and no comment is posted that does not name it

##### Example: each source that cannot be read stops the list

| what fails | `NOT READ` |
| --- | --- |
| the comments, or fewer are read than GitHub counts | `comments` |
| the timeline, a reference without its issue, a pull request linked by hand | `references` |
| the rest of a shallow history cannot be fetched; `git log` fails | `commits` |
| origin does not give its default branch | `commits`, `changes` |
| origin does not list its branches | `branches` |
| the commit of a branch cannot be fetched | `commits`, `changes` |
| the spec directory, or the changes on a branch, cannot be read | `changes` |
| the directory is not a git repository | `commits`, `branches`, `changes` |

- **GIVEN** a cloud session where the row fails
- **WHEN** the block of Step 2 runs
- **THEN** it exits 3, the last line names the sources of the row, each with its reason, and every other source is listed

##### Example: the comment names what was not read

| last list of the issue | the comment | posted |
| --- | --- | --- |
| none, or older than 24 hours, or it does not read | any | no |
| complete | any | yes |
| `commits` not read | does not name it | no |
| `commits` not read | names it elsewhere, or in a code block | no |
| `commits` not read | names it below `### 沒有查的來源` | yes |
| `commits` not read, nobody attends | any | no |

- **GIVEN** the list and the comment of the row
- **WHEN** the block of Step 4 runs in a cloud session
- **THEN** the comment is posted or not, as the row says
