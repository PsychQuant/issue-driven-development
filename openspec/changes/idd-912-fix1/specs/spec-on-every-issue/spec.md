## MODIFIED Requirements

### Requirement: No section of a spec is lost in the archive

Spectra's archive writes only `## Purpose` and `## Requirements` into a main spec and drops any other `##` section of the delta without saying so. It also keeps the `## Purpose` of a main spec that exists and drops the one in the delta. Two subcommands SHALL guard against that; headings inside code fences are not headings.

`spec-change.py delta-check --cwd <dir> --change <name>` SHALL read the deltas of the open change and report each `##` section whose title is not `Purpose`, `Requirements` or one of the four operations (`ADDED`, `MODIFIED`, `REMOVED`, `RENAMED` followed by `Requirements`), with the file and what to do: for a capability without a main spec, put the text under `## Purpose` as a `###` section or under its requirement; for one that has a main spec, under its requirement. It SHALL report a `## Purpose` whose text is not in the Purpose of the existing main spec. The wrapper corrects the delta at most twice and then stops. It SHALL also run `spectra validate <name>` and report a failure of it. It SHALL print one JSON line with `status` `ok` (exit 0), `fix` with a list (exit 1) or `error` (exit 2: the change is not in the working tree, a delta cannot be read, or no Spectra command), and SHALL change nothing. The contract SHALL run it after the unpark and before `spectra-apply`, and again before `spectra archive`; on `fix` the wrapper corrects its own delta and runs it again, without stopping to ask.

`spec-change.py archive-settle --cwd <dir> --change <name> --issue <N>` SHALL run after the archive is confirmed and before it is committed. For every delta of the archived change it SHALL compare the main spec with the delta and with the main spec at HEAD, and SHALL answer `mismatch` (exit 1, one line for each item) when the text of a `##` section of either (apart from `## Requirements` and the operations) is not in the section of that name, when a requirement under `ADDED` or `MODIFIED` is absent or its text is not the text of the delta, when one under `REMOVED` is still there, or when a code fence in the main spec never closes: a trace block at its end would stand in the fence. Text is compared line by line, without blank lines, separator lines, trailing spaces and the `@trace` comments that Spectra adds. On `mismatch` it SHALL write nothing, and the wrapper SHALL stop without committing. It SHALL answer `error` (exit 2) when the change is not archived in the working tree or a file cannot be read, and `ok` (exit 0) otherwise.

#### Scenario: a fixture shared by every Example

- **GIVEN** a delta for a new capability with `## Purpose`, `## Fixture` and `## ADDED Requirements`
- **WHEN** the wrapper reaches apply
- **THEN** `delta-check` names `## Fixture`, the wrapper moves it under `## Purpose` as `### Fixture`, and the main spec holds it after the archive

##### Example: sections of a delta that an archive drops

| delta | `delta-check` |
| --- | --- |
| `## Purpose` with a `###` section, `## ADDED Requirements` | `ok` |
| the same and `## Fixture` | `fix`, names the file, `Fixture` and `### Fixture` |
| `## Not a heading` inside a code fence | `ok` |
| `## Fixture`, and the main spec already has a section of that name | `fix` |
| `spectra validate` fails | `fix`, with its output |
| no open change of that name | `error` |
| `## Purpose` with other text than the existing main spec's | `fix`, says that the archive keeps the old one |

##### Example: what the main specs hold after the archive

| delta | main spec after the archive | `archive-settle` |
| --- | --- | --- |
| adds `Beta` | has `Beta` | `ok` |
| has `## Fixture` | without it | `mismatch`, names `Fixture` |
| adds `Beta`; the main spec at HEAD has `## Notes` | without `## Notes` | `mismatch`, names `Notes` |
| modifies `Beta` | without `Beta` | `mismatch` |
| modifies `Alpha` | `Alpha` with its old text | `mismatch`, names `Alpha` |
| modifies `Alpha` | `Alpha` with the new text and a `@trace` comment | `ok` |
| has `## Purpose` with `### Shared` | `## Purpose` without it | `mismatch` |
| adds `Beta`; the main spec at HEAD has text under `## Notes` | `## Notes` without the text | `mismatch` |
| removes `Alpha` | still has `Alpha` | `mismatch` |
| adds `Beta` | has `Beta`, and a code fence that never closes | `mismatch`, names the capability |
| the change is not under `changes/archive/` | any | `error` |

### Requirement: The archive commit holds only the archive

When `spec-change.py archive-settle` answers `ok` it SHALL first put back what `spectra archive` changed without being asked: `.gitignore`, when the copy at HEAD holds a line ending in `.vector-search.db*`, with the star, and without those lines it is what the working tree holds (trailing newlines aside); and the newline at the end of a main spec of the change, when the file had one at HEAD. A `.gitignore` with any other difference SHALL be left alone. Its answer SHALL name under `restored` the `.gitignore` it put back, under `commit` the paths of this archive that git reports as changed (the directory of the open change, its directory under `changes/archive/`, the directories of its capabilities under `specs/`, and `specs/.gitkeep`), and under `outside` every other path git reports.

The contract SHALL commit only the paths under `commit`, adding and committing them with `--literal-pathspecs` so that a character such as `*` matches only itself, SHALL print the paths under `outside`, and SHALL neither commit nor undo them.

#### Scenario: the archive changes .gitignore

- **GIVEN** a repository whose `.gitignore` holds `openspec/.vector-search.db*`, and another session's uncommitted files in the tree
- **WHEN** the close-out archives a change and commits
- **THEN** `.gitignore` is as it was, the commit holds the archived change and the main specs, and the other session's files are printed and still uncommitted

##### Example: what archive-settle does with files outside the change

| in the working tree after the archive | answer |
| --- | --- |
| `.gitignore` without the line of Spectra | put back, `restored` names it |
| `.gitignore` without that line and another one | left alone, `outside` names it |
| `.gitignore` with a new line of one's own | left alone, `outside` names it |
| `.gitignore` that only lost its newline at the end, or a `.vector-search.db` rule without the star | left alone, `outside` names it |
| another file staged before the commit, and a capability named `c*` next to a changed `cz` | the commit holds neither the staged file nor `cz` |
| a main spec without the newline it had at the end | the newline is put back |
| a main spec that had none at HEAD | no newline is added at its end, also behind a trace block |
| a changed script, an untracked file, a file of another change, another capability's spec | `outside` names the four; a commit of the `commit` paths leaves them out |
| a removed spec, the deleted files of the open change, a new `specs/.gitkeep` | `commit` names them |

### Requirement: A trace block names only files the issue changed

Spectra's archive writes into each requirement it touches a `@trace` comment whose `code:` and `tests:` lists can hold any file that is modified or untracked in the working tree. `spec-change.py archive-settle` SHALL rewrite the blocks whose `source:` is the archived change, in the main specs of its capabilities, before the archive is committed: a path stays only when a commit of this work that names the issue changed it. The commits of this work are those of HEAD's history that are not on the remote's default branch as the clone last saw it (`origin/HEAD`, else `origin/main`, else `origin/master`; without any of them, the whole history). A commit names the issue as `link-base` reads it (`#<N>`, or the configuration's `github_repo` as `<owner>/<repo>#<N>`); when one of them uses the second form, a bare `#<N>` does not count, because the code repository can have an issue of its own with that number. When no commit names the issue, a path stays when git tracks it. When none of the listed paths stays, the block SHALL list under `code:` the files that those commits changed and that git still tracks, without those under the spec directory and without a name that cannot stand in the comment: one that is not UTF-8, or that holds a line end, `-->` or `--!>`. A list that becomes empty loses its heading. The paths taken out SHALL be named in `untraced`. Blocks of other changes SHALL stay byte for byte.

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

### Requirement: The link check compares a requirement without its trace blocks

`spec-change.py links` SHALL take a requirement that is at both revisions for a changed one only when its text differs by more than trace blocks, blank lines, separator lines (`---`, `***`, `___`) and spaces at the end of a line. This is what "whose text differs" means in requirement "Added and modified requirements carry an executable check", and it is how `archive-settle` compares a delta with a main spec. A change that corrects only the files listed in a trace block therefore gets no finding about a check that was missing before it. A requirement whose text differs is checked whatever happened to its trace blocks, and so is a new one. A whole trace block shown inside a code fence is left out of the comparison like any other; requirement "What only begins a trace block is text" says what is no block.

#### Scenario: a change that only corrects trace blocks

- **GIVEN** a requirement with a trace block and with neither an Example, a marked test nor a `No executable check:` line
- **WHEN** a commit changes only the files listed in the block, and the link check runs on that commit
- **THEN** it answers `ok`

##### Example: which edits of a requirement the link check reads as a change

| the range changes, in such a requirement | `status` |
| --- | --- |
| only the files its trace block lists | `ok` |
| takes the trace block away, or adds one | `ok` |
| only blank lines, a separator line or spaces at the end of a line | `ok` |
| one word of its text and the trace block | `missing` |
| only a trace block shown inside a code fence | `ok` |

### Requirement: A trace block that the archive took out is put back

`spectra archive` replaces a modified requirement together with the `@trace` comments behind it, so what earlier changes recorded there is lost without a word. `spec-change.py archive-settle` SHALL compare each requirement that the change modified or renamed with the same requirement at HEAD (a renamed one with the requirement of its old name), and SHALL put back every trace block that it had there and no longer has. This holds whether or not the archive wrote a block of its own. A block is known by its `source:` line, and a comment shown inside a code fence does not count.

The blocks that are put back SHALL be as they were at HEAD, byte for byte, in their order; in a spec whose lines end in `\r\n` the lines of such a block end in `\n`. They SHALL stand in front of the block of the archived change, or behind the last line of the requirement when it has none. Two blank lines SHALL follow each block that is put in front of another one, and precede each block that is put behind the last line. Every other byte of the spec SHALL stay, so the block of the archived change keeps the blank lines that the archive left in front of it, and the blocks put back stand behind those. A requirement under `ADDED` is a new one: it gets no block of an earlier change, also when it takes a name that the same change renamed or removed. The answer SHALL name under `trace_written` the requirements that got a block, each as `<capability> / <requirement>`. A second run before the archive is committed SHALL write nothing.

#### Scenario: a later change modifies a requirement that has a block

- **GIVEN** a requirement with the trace block of `idd-1-x` at HEAD, and a change `idd-7-x` that modifies it and whose archive took the block out
- **WHEN** `archive-settle` runs for `idd-7-x`
- **THEN** the block of `idd-1-x` stands behind the new text again, and `trace_written` names the requirement

##### Example: which trace blocks come back after the archive

| at HEAD | the change, and the main spec after the archive | blocks of earlier changes after `archive-settle` |
| --- | --- | --- |
| `Alpha` with the block of `idd-1-x` | modifies `Alpha`; no block | the block of `idd-1-x`, byte for byte |
| the same | modifies `Alpha`; only the block of this change | the block of `idd-1-x`, in front of that one |
| the same | modifies `Alpha`; only the block of this change, with one blank line in front of it | the block of `idd-1-x`, in front of that one, with one blank line in front of it |
| `Alpha` with two blocks | modifies `Alpha`; no block | both, in their order |
| `Alpha` with the block of `idd-1-x` | modifies `Alpha`, and its delta holds a copy of the block | that block, once |
| the same | renames `Alpha` to `Omega`, with or without a new text; no block | the block, under `Omega` |
| the same | renames `Alpha` to `Omega` and adds a new `Alpha` | the block under `Omega`, none under `Alpha` |
| the same | removes `Alpha` and adds a new `Alpha` | none |
| `Alpha` with a block only inside a code fence | modifies `Alpha`; no block | none |
| the first row, with lines that end in `\r\n` | modifies `Alpha`; no block | the block of `idd-1-x`, once |
| any row | `archive-settle` a second time | no byte changes, and `trace_written` is empty |

### Requirement: Every requirement of a change names the files of its issue

IDD commits the work before the archive, and `spectra archive` writes no `@trace` comment when the working tree holds no other change, so a requirement came out of the archive without one and nothing said so. When a requirement that the change added or modified has no `@trace` comment of this change, `spec-change.py archive-settle` SHALL write one at its end, behind those of earlier changes: `source:` is the change, `updated:` the date in the name of its directory under `changes/archive/`, and `code:` lists the files of the issue, sorted. These are the files that requirement "A trace block names only files the issue changed" has in an emptied block: changed by the commits that name the issue, tracked by git, not under the spec directory, with a name that can stand in the comment. A requirement that is only renamed, or that does not belong to the change, SHALL get none. `trace_written` SHALL name each requirement that got a block, as `<capability> / <requirement>`.

When there is no such file, `archive-settle` SHALL write no block. That is so when no commit of this work names the issue (one that is on the remote's default branch already is not read), and when those that do changed only files that cannot be listed: specs, files that git no longer tracks, and files whose name cannot stand in the comment. It SHALL name under `trace_missing`, in the same form, each added or modified requirement that has no `@trace` comment of this change or one that lists nothing, and SHALL still answer `ok`. The contract SHALL print `trace_missing` and go on. A run after another commit that names the issue SHALL give these requirements their files.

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
| added, without one | only deleted a file, or changed only `x-->.py` | the same |
| added, without one | are on the remote's default branch already | the same |
| added, with one that lists only a file of another commit | changed only files under the spec directory | the block lists nothing; `trace_missing` names the requirement |
| a requirement that `trace_missing` named, and a second run | another one changed `new.py` | a block with the file; `trace_missing` is empty |
| added, without one | changed `a.py`, deleted `gone.py`, renamed `old.py` to `new.py` | a block with `a.py` and `new.py` |
| added, without one | changed `a.py`, and files whose names are not UTF-8 or hold a line end, `-->` or `--!>` | `ok`, exit 0, a block with `a.py` |

## ADDED Requirements

### Requirement: What only begins a trace block is text

A spec can show how a trace block begins without showing its end, for example in a code fence. `spec-change.py` SHALL take lines for a trace block only when the first one is `<!-- @trace` and nothing else, the last one starts with `-->`, and no line between them holds `-->`, is another line `<!-- @trace`, is a heading, or starts a code fence or ends one (three or more backticks or tildes, behind any white space). All other lines are text. This SHALL hold wherever `links` and `archive-settle` leave trace blocks out of a comparison, look for them, rewrite them, or put a block in front of one. A whole block inside a code fence is a block too: Spectra has written one there.

#### Scenario: a spec shows how a trace block begins

- **GIVEN** a requirement whose code fence shows only the line `<!-- @trace`, followed by a list and by a real trace block
- **WHEN** a commit changes one word of the list and the files of the block, and the link check runs on that commit
- **THEN** it answers `missing`, as for any other change of the text

##### Example: what is no trace block

Each of these stands in front of a list with indented items; a real trace block follows, in the first column behind the list, in the second in the next requirement.

| in front of the list | `links`, when one word of the list and the files of the real block change | the list after `archive-settle`, and after a second run |
| --- | --- | --- |
| a code fence that shows only `<!-- @trace` | `missing` | unchanged |
| a code fence that shows the first lines of a block, cut short with `...` | `missing` | unchanged |
| a code fence that shows a block whose `-->` stands behind the name of a file | `missing` | unchanged |
| the first lines of a block, outside a code fence | `missing` | unchanged |
| a code fence that shows a whole block | `missing` | unchanged |

##### Example: specs made at random

The specs are made from fixed seeds, out of whole blocks, texts that only begin one, code fences, headings, lists and comments.

| run | result |
| --- | --- |
| `links`, on a commit that changes some of their lines and adds blocks | names exactly the requirements that changed outside trace blocks |
| `archive-settle`, after an archive that modified some requirements | every line outside trace blocks is as the archive left it, and each of these requirements has a block of the change, behind its text |
| `archive-settle` a second time | no byte changes |
