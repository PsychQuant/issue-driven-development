## MODIFIED Requirements

### Requirement: A trace block names only files the issue changed

Spectra's archive writes into each requirement it touches a comment `` whose `code:` and `tests:` lists can hold any file that is modified or untracked in the working tree. `spec-change.py archive-settle` SHALL rewrite the blocks whose `source:` is the archived change, in the main specs of its capabilities, before the archive is committed: a path stays only when a commit of this work that names the issue changed it. The commits of this work are those of HEAD's history that are not on the remote's default branch as the clone last saw it (`origin/HEAD`, else `origin/main`, else `origin/master`; without any of them, the whole history). A commit names the issue as `link-base` reads it (`#<N>`, or the configuration's `github_repo` as `<owner>/<repo>#<N>`); when one of them uses the second form, a bare `#<N>` does not count, because the code repository can have an issue of its own with that number. When no commit names the issue, a path stays when git tracks it. When none of the listed paths stays, the block SHALL list under `code:` the files that those commits changed, without those under the spec directory. A list that becomes empty loses its heading. The paths taken out SHALL be named in `untraced`. Blocks of other changes SHALL stay byte for byte.

#### Scenario: private files in the working tree

- **GIVEN** a working tree with untracked mail files, and an issue whose commits changed two scripts
- **WHEN** the change is archived and settled
- **THEN** the main spec names the two scripts and none of the mail files

##### Example: the files a trace block keeps

| the block lists | commits naming the issue changed | the block after `archive-settle` |
| --- | --- | --- |
| `a.py`, an untracked file, a tracked file of another commit | `a.py` | `a.py`; `untraced` names the other two |
| only an untracked file | `a.py` | `a.py` |
| `a.py`, `old.txt` | `a.py`; an older commit on the default branch that names the same number changed `old.txt` | `a.py` |
| `a.py`, `old.txt`, in a repository without a remote | `a.py`, in a commit that names `<owner>/<repo>#7`; `old.txt`, in one that names `#7` | `a.py` |
| an untracked and a tracked file | no commit names the issue | the tracked file |
| an untracked file, in the block of another change | `a.py` | unchanged |
