## MODIFIED Requirements

### Requirement: Attachments can be kept on this machine

No upload is wanted in exactly these two cases, and no third SHALL be inferred: `scripts/attach-upload.py` was called with `--no-upload yes`, or the IDD configuration in effect for its working directory (`scripts/find-idd-config.sh path`) says `"attachments_mode": "local"`. The value SHALL be the one of the entry of `candidates` whose `github_repo` is the repository of the issue, when that entry has one, else the one at the top; without the field it is `release`. The script SHALL read the configuration itself. Neither `--public-policy upload` nor `--create-release yes` SHALL lead to an upload then. A public repository SHALL NOT change the mode.

The configuration of a user is not tracked, so a folder made from the main folder can lack it, or have a copy of the one at the top only. The configuration in effect at the same place of the main folder SHALL therefore count as well, and `local` there SHALL mean that no upload is wanted, whatever the folder itself says. This holds in exactly these three kinds of folder: a linked worktree; a clone whose git directory has the mark of `scripts/idd-clone.py` or of `scripts/rest-queue.py`, which names its main folder; and a submodule of one of these, when the main folder has the same submodule checked out. A main folder that is itself one of these leads on to its own. The folder a mark names SHALL count as the main folder only when it is the top of a git working tree whose `origin` names the repository of the clone; anything else that stands there is "not there". When the main folder does not have the place, the nearest folder above it that is there counts, and when that one does not say `local` while a configuration below it does, the script SHALL exit 2 and do nothing: a branch can have renamed the folder that has the setting. A setting of the main folder that cannot be read, or that nothing reads, SHALL be refused as below. When no configuration was found for the working directory and the main folder is not there or cannot be told, the script SHALL exit 2 and do nothing. A worktree of a bare repository has no main folder.

A configuration that git tracks, or that is reached through a link or a submodule git tracks, can come with somebody's pull request. It SHALL only make the setting stricter: when it does not say `local`, the configuration in effect in the folder above it, up to the top of the working tree, SHALL be asked too, and `local` there SHALL mean that no upload is wanted. A setting in a file of the same folder that ranks below it SHALL be refused as one that nothing reads.

A setting that nothing reads SHALL be refused with exit status 2 instead of ending as an upload. That is exactly: a key that spells `attachments_mode` another way, or `no_upload` (`MODE_WORDS` in the script, compared by letters only); the key in another place than the top and the entries of `candidates`; and, when the top of the file in effect has no `attachments_mode` and it is the top that counts, one in a file of the same folder that ranks below it, or in a legacy `.claude/issue-driven-dev.local.md`, which is read for the repository only. A file of these that cannot be read counts as one that names it.

`idd-issue` and `idd-comment` SHALL accept `--no-upload` for one run. They and `idd-implement` SHALL carry the answer as a literal `yes` or `no`, and the directory of the clone as a literal, in the block that calls the script, so that a block whose values were not filled in stops instead of uploading. `idd-issue` SHALL accept `--cwd <clone>`, which is that directory and the one whose `evidence_mode` counts for the new issue (capability `evidence-modes`), and changes nothing else; without it the directory is the one of the session. `/idd-all` SHALL pass both `--target` and `--cwd` to `idd-issue`: the folder of the session can be the clone of another repository. When the folder of the run is held by another session and the run has none of its own yet (`→ Working in: not settled`), `/idd-all` SHALL have `idd-issue` leave the attachments out and SHALL attach them once the branch setup has named the folder.

The files SHALL be kept with `scripts/process-attachments.sh register-local N --file PATH --name NAME --source TEXT`, which SHALL be the one place that writes them:

- It SHALL copy the file to `.claude/.idd/attachments/issue-<N>/NAME` below its working directory. A name that another file or another entry has, letter case aside, SHALL be changed by a numeric suffix and SHALL NOT be overwritten; two calls at the same time SHALL NOT take one name or lose an entry. The same file under the same name SHALL be the same entry: the call made again changes nothing, and puts the file back when it is gone.
- Before the copy it SHALL make sure that git ignores the target. When git does not, it SHALL add `.claude/.idd/attachments/*/*` and `!.claude/.idd/attachments/*/_manifest.json` to the `.gitignore` of its working directory, as one marked block. In every case it SHALL write the same rule to `info/exclude` of the common git directory: `.gitignore` is a tracked file, and a branch without that commit, or a stash, takes it away while the file stays. Then it SHALL ask git again, about the folder the file goes to: a repository of its own there (a `.claude` that is one) counts as "cannot tell". When a rule cannot be written, or git still does not ignore the file, or cannot tell, it SHALL copy nothing, register nothing and exit 1. Outside a git repository there is nothing to ignore.
- It SHALL add to the manifest an entry with `storage` `local`, `filename`, `sha256`, `size_bytes` and `source`, and no `url`.
- It SHALL ask GitHub nothing. `NAME` SHALL hold only ASCII letters, digits, `.`, `_` and `-`, SHALL begin with a letter, a digit or `_`, and SHALL NOT be `_manifest.json`. A wrong call, and a manifest that cannot be read, SHALL exit 2 with nothing written.
- In a cloud session it SHALL say on stderr that the file is gone when the session ends.

`scripts/attach-upload.py` SHALL then write this table into the body of the issue, or into the `--record-file`: the heading `### Local attachments（僅存本機的附件）`, a line that says who can read the files, and the columns `File`, `Path` and `SHA-256` with one row a file. The path SHALL be the one relative to the repository. Rows that the body has already SHALL stay. In a body with one `## Current Status` heading, this table, and the list of files that were not uploaded, SHALL stand above that heading and the `---` above it: `idd-update` replaces what stands below. One that an earlier version left below SHALL be moved there, and the block of Current Status SHALL NOT be changed. For a body without that heading the script SHALL NOT need the Markdown parser; for one with it, when the `python3` that runs the script has no parser, the script SHALL use the first `python3` on `PATH` that has it. When the table cannot be written, the script SHALL exit 1 and say so; the files stay where they are.

#### Scenario: a photo that must not leave the machine

- **WHEN** `attachments_mode` is `local` and `idd-issue` attaches a photo to issue 7 on a private repository
- **THEN** no release is created and nothing is uploaded
- **AND** the photo is in `.claude/.idd/attachments/issue-7/`, `git add -A` stages the manifest and not the photo, and the issue body has a row with its path and SHA-256

#### Scenario: git would commit the copy

- **WHEN** a later line of `.gitignore` takes the file back in
- **THEN** the file is not copied, the manifest is not changed, nothing is uploaded, and the exit status is 1

##### Example: when a file is kept on this machine

| `attachments_mode` | `--no-upload` | other flags | working directory | file | exit |
| --- | --- | --- | --- | --- | --- |
| `local` | (not given) | `--public-policy upload --create-release yes` | of the repository | kept | 0 |
| (not set) | `yes` | `--record-file F` | of the repository | kept; the table is in `F` | 0 |
| (not set) | `no` | (none) | of the repository | uploaded | 0 |
| `local` | `yes` | `--public-policy upload` | of another repository, or of none | listed as not uploaded, not copied | 0 |
| `local` | `yes` | `--scrub-level enforce` | of the repository | listed as not uploaded, not copied | 0 |
| `lokal`, `null`, a list, or a file that is not JSON | (not given) | (none) | of the repository | neither | 2 |
| (not set) | empty, `<yes\|no>`, `true` | (none) | of the repository | neither | 2 |
| `local` at the top, `release` in the candidate of the issue's repository | (not given) | `--check` | of the repository at the top | `plan`, `upload` | 0 |

##### Example: whose setting it is

The issue is on `o/elsewhere`, a private repository; the call has `--public-policy skip` and no `--no-upload`.

| working directory | its configuration | what happens |
| --- | --- | --- |
| in no repository | none | listed as not uploaded; `--check`: `ask`, `mode-unknown` |
| a clone of `o/r` | names `o/r` only, with or without `"attachments_mode": "release"` | the same |
| the same | the same, and the call has `--public-policy upload` | uploaded |
| a clone of `o/r` | names `o/elsewhere` in `candidates`, in a group, or as `tracking_upstream` | uploaded |
| a clone of `o/elsewhere` | names another repository as its target | uploaded |

##### Example: a mode that would not be read

| where it is | exit |
| --- | --- |
| `.claude/issue-driven-dev.local.json` or `.local.md`, below a `local.json` without one | 2 |
| `.local.md`, below an `issue-driven-dev.local.json` without one | 2 |
| `.local.md` in a folder nearer than the JSON in effect | 2 |
| a key `attachment_mode`, `attachments-mode`, `attachmentsMode`, `Attachments_Mode`, `attachements_mode` or `no_upload`, at the top or in a candidate | 2 |
| `attachments_mode` in an entry of `groups` | 2 |
| `issue-driven-dev.local.json`, below a `local.json` that has one itself | 0, the one of `local.json` counts |

##### Example: what register-local writes

| before | afterwards |
| --- | --- |
| nothing | the copy, `.gitignore`, a manifest with one local entry |
| the same call was made | nothing changed |
| the same call was made and the copy was deleted | the copy is back, the manifest unchanged |
| another file has the name | the copy under `<name>_001.<ext>`, a second entry |
| the file is in the folder already | an entry for it where it is |

##### Example: when register-local copies nothing

| the target | exit |
| --- | --- |
| is tracked by git | 1 |
| is taken back in by a later line of `.gitignore` | 1 |
| lies behind a link | 1 |
| lies in a `.claude` that is a git repository of its own, in a repository or in none | 1 |
| could be ignored, but `info/exclude` or its folder is a link | 1 |

##### Example: git goes on ignoring a kept file

The file was kept, and then `git add -A` runs.

| what happened in between | the file |
| --- | --- |
| `.gitignore` was committed on a branch, and a branch without that commit is checked out (at the top, and in a subdirectory) | not staged |
| `git stash` took the change of `.gitignore` away | not staged |
| `.gitignore` had `.claude/` and lost it | not staged |
| it was kept in a linked worktree, whose `.gitignore` was removed | not staged |

##### Example: two writers of one manifest

| at the same time | afterwards |
| --- | --- |
| twelve calls with twelve files and one name, one issue | twelve entries, each with its own file |
| eight calls for eight issues | each exits 0; the rule is in `.gitignore` and in `info/exclude` once |
| a `download`, and a `register-local` while it fetches | the local entry and its file are there, beside the fetched ones |
| another run holds the folder longer than the wait | `register-local` and `download` exit 1 and write nothing |
| the run that held the folder was killed | the next call goes on |

##### Example: what each skill passes on about an upload

| skill | in the block that calls the script |
| --- | --- |
| `idd-issue` Step 4, `idd-comment` Step 2.7, `idd-implement` Step 5b | `CWD='<CWD>'`, checked by `block-values.py`; `--no-upload '<yes\|no>'`; `--cwd "$CWD"` |

##### Example: what idd-all passes to idd-issue

| call | arguments |
| --- | --- |
| Phase 1 (from scratch), and the follow-up issue of a finding | `--target $GITHUB_REPO --cwd $CWD` |
| Phase 1 after `→ Working in: not settled`, a source with attachments | the same, and a line that leaves out Step 4; its block runs after the branch setup, with the folder that names |

##### Example: the setting of the main folder counts in a folder made from it

`x` is a configuration that names `o/r` and has no `attachments_mode`. The folder made from the main one is outside it.

| the main folder | the folder made from it | what happens |
| --- | --- | --- |
| `local` | a linked worktree without a configuration | kept in the worktree |
| `local`, in `.claude/issue-driven-dev.local.json` | a clone of `idd-clone.py create --dir`, `config: none` | kept |
| `local`, `.claude` is writable by the group | the same, `config: not copied` | kept |
| `x` at the top, `local` in `pkg/x` | a linked worktree, `--cwd` is its `pkg/x` | kept; at the top: uploaded |
| `release` at the top, `local` in `pkg/x` | a clone, `config: copied`, `--cwd` is its `pkg/x`; also a linked worktree of that clone | kept |
| `local` | the clone of an issue in a rest run | kept |
| `local`, in a submodule | the submodule of a linked worktree | kept |
| not JSON, or the key `attachment_mode` | a linked worktree | exit 2 |
| not there any more | a clone without a configuration, or with a mark that cannot be read | exit 2 |
| not there any more | a clone with `x` | uploaded |
| moved away; a plain folder, a clone of another repository, or a folder inside a working tree stands there | a clone without a configuration | exit 2 |
| the same repository, its `origin` written another way | a clone without a configuration | uploaded |
| `local` in `pkg/x` only | a linked worktree on a branch that renamed `pkg/x`, `--cwd` is the new folder | exit 2; with `--no-upload yes`: kept |
| `local` at the top | the same | kept |
| `x`, or no configuration | a linked worktree | uploaded |
| none: the repository is bare | a worktree of it | uploaded |

##### Example: where the block goes in the body

| the body | afterwards |
| --- | --- |
| text, `---`, `## Current Status` | text, the block, `---`, `## Current Status`; the next update by `idd-update` keeps the block |
| the same with a block above | one block there, with its earlier rows |
| the same with a block below the heading | the block above; Current Status as it was |
| no `## Current Status` | the block at the end |

##### Example: what a tracked setting changes

The configuration in `pkg/x` is tracked by git, and `--cwd` is `pkg/x`.

| at the top, not tracked | in `pkg/x` | what happens |
| --- | --- | --- |
| `local` | `release`, or no `attachments_mode` | kept |
| `local` | the same, and another tracked one in `pkg` | kept |
| `local` | `release`, behind a tracked link, inside or outside the repository | `--check`: `plan`, `local` |
| `local` | `release`, but not tracked | uploaded |
| names the repository only | `local` | kept |
| names the repository only | `release` | uploaded |
| `local` in `.claude/issue-driven-dev.local.json`, below a tracked `local.json` with `release` | (none) | exit 2 |

##### Example: which python3 finds the place in the body

| the first `python3` on `PATH` | the body | the table or the list |
| --- | --- | --- |
| has no Markdown parser | without `## Current Status` | is written |
| has no Markdown parser, a later one has it | with `## Current Status` | is written above it |
| none has it | any | exit 1, and that is said |
