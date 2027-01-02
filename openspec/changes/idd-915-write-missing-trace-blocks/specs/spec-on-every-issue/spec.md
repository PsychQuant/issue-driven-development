## ADDED Requirements

### Requirement: Every requirement of a change names the files of its issue

IDD commits the work before the archive, and `spectra archive` writes no `@trace` comment when the working tree holds no other change, so a requirement came out of the archive without one and nothing said so. When a requirement that the change added or modified has no `@trace` comment of this change, `spec-change.py archive-settle` SHALL write one at its end, behind those of earlier changes: `source:` is the change, `updated:` the date in the name of its directory under `changes/archive/`, and `code:` lists the files of the issue, sorted. These are the files that requirement "A trace block names only files the issue changed" has in an emptied block: changed by the commits that name the issue, tracked by git, not under the spec directory, with a name that can stand in the comment. A requirement that is only renamed, or that does not belong to the change, SHALL get none. `trace_written` SHALL name each requirement that got a block, as `<capability> / <requirement>`.

When there is no such file, because no commit names the issue or its commits changed only specs, `archive-settle` SHALL write no block. It SHALL name under `trace_missing`, in the same form, each added or modified requirement that has no `@trace` comment of this change or one that lists nothing, and SHALL still answer `ok`. The contract SHALL print `trace_missing` and go on. A run after another commit that names the issue SHALL give these requirements their files.

#### Scenario: the work was committed before the archive

- **GIVEN** a change that adds a requirement, a commit `work (#7)` that changed `a.py`, and a working tree that held nothing else when the change was archived
- **WHEN** `archive-settle` runs with `--issue 7`
- **THEN** the requirement ends with a `@trace` comment of the change that lists `a.py`, and `trace_written` names the requirement

##### Example: which requirements get a trace block of the change

| requirement, after the archive | the commits that name the issue | after `archive-settle` |
| --- | --- | --- |
| added or modified, without a block of this change | changed `a.py` | a block with `a.py`, behind one of an earlier change; `trace_written` names the requirement |
| renamed and modified, without one | changed `a.py` | the same, under the new name |
| only renamed, or not in the change | changed `a.py` | no block of this change |
| added, without one | there are none | no block; `trace_missing` names the requirement |
| added, without one | changed only files under the spec directory | no block; `trace_missing` names the requirement |
| added, with one that lists only a file of another commit | changed only files under the spec directory | the block lists nothing; `trace_missing` names the requirement |
| a requirement that `trace_missing` named, and a second run | another one changed `new.py` | a block with the file; `trace_missing` is empty |
| added, without one | changed `a.py`, deleted `gone.py`, renamed `old.py` to `new.py` | a block with `a.py` and `new.py` |
| added, without one | changed `a.py`, and files whose names are not UTF-8 or hold a line end or `-->` | `ok`, exit 0, a block with `a.py` |

## MODIFIED Requirements

### Requirement: A trace block names only files the issue changed

Spectra's archive writes into each requirement it touches a `@trace` comment whose `code:` and `tests:` lists can hold any file that is modified or untracked in the working tree. `spec-change.py archive-settle` SHALL rewrite the blocks whose `source:` is the archived change, in the main specs of its capabilities, before the archive is committed: a path stays only when a commit of this work that names the issue changed it. The commits of this work are those of HEAD's history that are not on the remote's default branch as the clone last saw it (`origin/HEAD`, else `origin/main`, else `origin/master`; without any of them, the whole history). A commit names the issue as `link-base` reads it (`#<N>`, or the configuration's `github_repo` as `<owner>/<repo>#<N>`); when one of them uses the second form, a bare `#<N>` does not count, because the code repository can have an issue of its own with that number. When no commit names the issue, a path stays when git tracks it. When none of the listed paths stays, the block SHALL list under `code:` the files that those commits changed and that git still tracks, without those under the spec directory and without a name that cannot stand in the comment: one that is not UTF-8, or that holds a line end or `-->`. A list that becomes empty loses its heading. The paths taken out SHALL be named in `untraced`. Blocks of other changes SHALL stay byte for byte.

#### Scenario: private files in the working tree

- **GIVEN** a working tree with untracked mail files, and an issue whose commits changed two scripts
- **WHEN** the change is archived and settled
- **THEN** the main spec names the two scripts and none of the mail files

##### Example: the files a trace block keeps

| the block lists | commits naming the issue changed | the block after `archive-settle` |
| --- | --- | --- |
| `a.py`, an untracked file, a tracked file of another commit | `a.py` | `a.py`; `untraced` names the other two |
| only an untracked file | `a.py` | `a.py` |
| only an untracked file | `a.py`, and `gone.py`, which a later one of them deleted | `a.py` |
| `a.py`, `old.txt` | `a.py`; an older commit on the default branch that names the same number changed `old.txt` | `a.py` |
| `a.py`, `old.txt`, in a repository without a remote | `a.py`, in a commit that names `<owner>/<repo>#7`; `old.txt`, in one that names `#7` | `a.py` |
| an untracked and a tracked file | no commit names the issue | the tracked file |
| an untracked file, in the block of another change | `a.py` | unchanged |
