## MODIFIED Requirements

### Requirement: No section of a spec is lost in the archive

Spectra's archive writes only `## Purpose` and `## Requirements` into a main spec and drops any other `##` section of the delta without saying so. It also keeps the `## Purpose` of a main spec that exists and drops the one in the delta. Two subcommands SHALL guard against that; headings inside code fences are not headings.

`spec-change.py delta-check --cwd <dir> --change <name>` SHALL read the deltas of the open change and report each `##` section whose title is not `Purpose`, `Requirements` or one of the four operations (`ADDED`, `MODIFIED`, `REMOVED`, `RENAMED` followed by `Requirements`), with the file and what to do: for a capability without a main spec, put the text under `## Purpose` as a `###` section or under its requirement; for one that has a main spec, under its requirement. It SHALL report a `## Purpose` whose text is not in the Purpose of the existing main spec. The wrapper corrects the delta at most twice and then stops. It SHALL also run `spectra validate <name>` and report a failure of it. It SHALL print one JSON line with `status` `ok` (exit 0), `fix` with a list (exit 1) or `error` (exit 2: the change is not in the working tree, a delta cannot be read, or no Spectra command), and SHALL change nothing. The contract SHALL run it after the unpark and before `spectra-apply`, and again before `spectra archive`; on `fix` the wrapper corrects its own delta and runs it again, without stopping to ask.

`spec-change.py archive-settle --cwd <dir> --change <name> --issue <N>` SHALL run after the archive is confirmed and before it is committed. For every delta of the archived change it SHALL compare the main spec with the delta and with the main spec at HEAD, and SHALL answer `mismatch` (exit 1, one line for each item) when the text of a `##` section of either (apart from `## Requirements` and the operations) is not in the section of that name, when a requirement under `ADDED` or `MODIFIED` is absent or its text is not the text of the delta, when one under `REMOVED` is still there, when a requirement holds lines of a trace block that cannot be read as one (requirement "What only begins a trace block is text"), or when a code fence in the main spec never closes: a trace block at its end would stand in the fence. Text is compared line by line, without blank lines, separator lines, trailing spaces and the `@trace` comments that Spectra adds. On `mismatch` it SHALL write nothing, and the wrapper SHALL stop without committing. It SHALL answer `error` (exit 2) when the change is not archived in the working tree or a file cannot be read, and `ok` (exit 0) otherwise.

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

---
### Requirement: A trace block names only files the issue changed

Spectra's archive writes into each requirement it touches a `@trace` comment whose `code:` and `tests:` lists can hold any file that is modified or untracked in the working tree. `spec-change.py archive-settle` SHALL rewrite the blocks whose `source:` is the archived change, in the main specs of its capabilities, before the archive is committed: a path stays only when a commit of this work that names the issue changed it. The commits of this work are those of HEAD's history that are not on the remote's default branch as the clone last saw it (`origin/HEAD`, else `origin/main`, else `origin/master`; without any of them, the whole history). A commit names the issue as `link-base` reads it (`#<N>`, or the configuration's `github_repo` as `<owner>/<repo>#<N>`); when one of them uses the second form, a bare `#<N>` does not count, because the code repository can have an issue of its own with that number. When no commit names the issue, a path stays when git tracks it. When none of the listed paths stays, the block SHALL list under `code:` the files that those commits changed and that git still tracks, without those under the spec directory and without a name that cannot stand in the comment: one that is not UTF-8, or that holds a line end, `-->` or `--!>`. A list that becomes empty loses its heading. The paths taken out SHALL be named in `untraced`. A block that cannot be read as one is not rewritten; requirement "What only begins a trace block is text" says that the answer is `mismatch` then. Blocks of other changes SHALL stay byte for byte.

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

---
### Requirement: A trace block that the archive took out is put back

`spectra archive` replaces a modified requirement together with the `@trace` comments behind it, so what earlier changes recorded there is lost without a word. `spec-change.py archive-settle` SHALL compare each requirement that the change modified or renamed with the same requirement at HEAD (a renamed one with the requirement of its old name), and SHALL put back every trace block that it had there and no longer has. This holds whether or not the archive wrote a block of its own. A block is known by its `source:` line, and a comment shown inside a code fence does not count. Where trace blocks are looked for and put in, a requirement goes on to the next `### Requirement:` or `##` heading outside code fences, because Spectra's archive replaces all of that; another heading, such as `### Part`, does not end it.

When a code fence in the main spec at HEAD never closes, a block behind it cannot be told from one that is only shown, and it is not put back. `trace_missing` SHALL then name each trace block of earlier changes in the main spec at HEAD that the main spec no longer holds, by its `source:` line, as `<capability> / source: <change>`.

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
| `Alpha` with a `### Part` heading in its text, and the block of `idd-1-x` behind that text | modifies or renames `Alpha`; no block, or only the block of this change behind the text | the block of `idd-1-x`, behind the whole text and in front of the block of this change |
| `Alpha` with a block only inside a code fence | modifies `Alpha`; no block | none |
| `Alpha` with the block of `idd-1-x` behind a code fence that never closes | modifies `Alpha` and closes the fence; no block | none; `trace_missing` has `cap / source: idd-1-x` |
| the first row, with lines that end in `\r\n` | modifies `Alpha`; no block | the block of `idd-1-x`, once |
| any row | `archive-settle` a second time | no byte changes, and `trace_written` is empty |

---
### Requirement: Every requirement of a change names the files of its issue

IDD commits the work before the archive, and `spectra archive` writes no `@trace` comment when the working tree holds no other change, so a requirement came out of the archive without one and nothing said so. When a requirement that the change added or modified has no `@trace` comment of this change outside code fences, `spec-change.py archive-settle` SHALL write one at its end, behind those of earlier changes: `source:` is the change, `updated:` the date in the name of its directory under `changes/archive/`, and `code:` lists the files of the issue, sorted. These are the files that requirement "A trace block names only files the issue changed" has in an emptied block: changed by the commits that name the issue, tracked by git, not under the spec directory, with a name that can stand in the comment. A requirement that is only renamed, or that does not belong to the change, SHALL get none. `trace_written` SHALL name each requirement that got a block, as `<capability> / <requirement>`.

When there is no such file, `archive-settle` SHALL write no block. That is so when no commit of this work names the issue (one that is on the remote's default branch already is not read), and when those that do changed only files that cannot be listed: specs, files that git no longer tracks, and files whose name cannot stand in the comment. It SHALL name under `trace_missing`, in the same form, each added or modified requirement that has no `@trace` comment of this change outside code fences, or one that lists nothing, and SHALL still answer `ok`. The contract SHALL print `trace_missing` and go on. A run after another commit that names the issue SHALL give these requirements their files.

#### Scenario: the work was committed before the archive

- **GIVEN** a change that adds a requirement, a commit `work (#7)` that changed `a.py`, and a working tree that held nothing else when the change was archived
- **WHEN** `archive-settle` runs with `--issue 7`
- **THEN** the requirement ends with a `@trace` comment of the change that lists `a.py`, and `trace_written` names the requirement

##### Example: which requirements get a trace block of the change

| requirement, after the archive | the commits that name the issue | after `archive-settle` |
| --- | --- | --- |
| added or modified, without a block of this change | changed `a.py` | a block with `a.py`, behind one of an earlier change; `trace_written` names the requirement |
| added, without one, with a `### Part` heading in its text | changed `a.py` | the same, behind the whole text |
| added, with one only inside a code fence | changed `a.py` | that one, and another one with `a.py` behind the text; `trace_written` names the requirement |
| the same | there are none | no other block; `trace_missing` names the requirement |
| renamed and modified, without one | changed `a.py` | a block with `a.py`, under the new name |
| only renamed, or not in the change | changed `a.py` | no block of this change |
| added, without one | there are none | no block; `trace_missing` names the requirement |
| added, without one | changed only files under the spec directory | no block; `trace_missing` names the requirement |
| added, without one | only deleted a file, or changed only `x-->.py` | the same |
| added, without one | are on the remote's default branch already | the same |
| added, with one that lists only a file of another commit | changed only files under the spec directory | the block lists nothing; `trace_missing` names the requirement |
| a requirement that `trace_missing` named, and a second run | another one changed `new.py` | a block with the file; `trace_missing` is empty |
| added, without one | changed `a.py`, deleted `gone.py`, renamed `old.py` to `new.py` | a block with `a.py` and `new.py` |
| added, without one | changed `a.py`, and files whose names are not UTF-8 or hold a line end, `-->` or `--!>` | `ok`, exit 0, a block with `a.py` |

---
### Requirement: What only begins a trace block is text

A spec can show how a trace block begins without showing its end, for example in a code fence, and the name of a file in a block can hold what ends one. `spec-change.py` SHALL take lines for a trace block only when the first one is `<!-- @trace` and nothing else, the last one starts with `-->`, and no line between them holds `-->`, is another line `<!-- @trace`, is a heading (one to six `#` and a space, behind at most three spaces), or starts a code fence or ends one (three or more backticks or tildes, behind any white space). Nothing else between them ends a block: a line that holds `--!>`, and `##` alone or with a tab behind it, belong to the block, so `links` reads no change of them. Where a block is rewritten, a carriage return inside a line is a character like any other, because the name of a file can hold one. All other lines are text. This SHALL hold wherever `links` and `archive-settle` leave trace blocks out of a comparison, look for them, rewrite them, or put a block in front of one. A whole block inside a code fence is a block for the comparison and for the rewriting, because Spectra has written one there; it is none where `archive-settle` looks for the blocks that a requirement has.

The name of a file can break the block that the archive wrote, so that it is none by this rule and the other names in it are not checked. In each requirement that the change adds, modifies or renames, as far as requirement "A trace block that the archive took out is put back" reads it, `archive-settle` SHALL count the lines outside trace blocks that are `<!-- @trace` or `source: <the archived change>` or start with `-->`. When there are more of them than in the text that the delta has for the requirement or, when it has none, than there were at HEAD under the old name, the answer SHALL be `mismatch` and name the capability and the requirement, and nothing SHALL be written.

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

The specs are made from fixed seeds, out of whole blocks, texts that only begin one, code fences, headings, lists and comments. In the last two rows each capability has a block of the change that lists files named `secret…`, one of them with an odd name.

| run | result |
| --- | --- |
| `links`, on a commit that changes some of their lines and adds blocks | names exactly the requirements that changed outside trace blocks |
| `archive-settle`, after an archive that modified some requirements | every line outside trace blocks is as the archive left it, and each of these requirements has a block of the change, behind its text |
| `archive-settle` a second time | no byte changes |
| `archive-settle`, with the odd names | `mismatch`, names exactly the capabilities with a block that a name breaks; no byte changes |
| the same without those capabilities | `ok`, and no spec holds `secret` |

#### Scenario: the name of a file breaks the block of the change

- **GIVEN** a change that only renames a requirement, and a working tree with the untracked files `mail/secret.md` and `mail/Anna --> payroll.md`, whose names Spectra wrote into the block of the change
- **WHEN** `archive-settle` runs
- **THEN** it answers `mismatch` and names the capability and the requirement, and nothing is written

##### Example: odd names in the block of the change

Each block lists `a.py` of the issue, the untracked `mail/secret.md` and one more untracked file.

| the change | the name of the other file | `archive-settle` |
| --- | --- | --- |
| adds, modifies or only renames a requirement | `a`, a carriage return and `b.md` | `ok`; the block lists `a.py`, and `untraced` names the other two |
| only renames one | `Anna --> payroll.md` | `mismatch`, names the requirement |
| only renames one | `c`, a line feed, and `# d.md` or `-->d.md` | `mismatch`, names the requirement |
| modifies one with a `### Part` heading in its text | `Anna --> payroll.md` | `mismatch`, names the requirement |
| only renames one whose text shows the first lines of a block of the change | `plain.md` | `ok`; the block lists `a.py`, and `untraced` names the other two |
