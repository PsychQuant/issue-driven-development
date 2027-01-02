## MODIFIED Requirements

### Requirement: A report shows where each round was held and whether the rounds go round

For a review of a git range, `scripts/verify-round.py check` SHALL write a table of every round so far: for each row that held the round (the Blocking rows, or, without any, the In-scope fix rows above LOW) its file and line, the kind of defect, and where the line came from. The coordinator gives the place and the kind of each such row of the round; a missing one, or a place whose file is not at the reviewed commit (a deleted file included; a missing file is the place `none`), refuses the report, also when GitHub does not render the report, in which case the rows are read from the markdown. The kind SHALL name the rule that is broken, not the subject it belongs to, and SHALL repeat the name of an earlier round only when the same rule is broken again. Where the line came from SHALL be read from git, never judged: before the change, an earlier part of the change, or the last fix.

The report SHALL name a file as git does, counted from the top of the repository, whatever folder of it `check` runs in, and SHALL write the path in a code span, so that GitHub shows it unchanged. One rule SHALL find the file for the path the coordinator gives and for a path read back from an earlier report, each at the commit that its round reviewed: the path as it is written, from the top of the repository (`./a.py` is `a.py`); when no file has that name, the place on the disk that it names, from the top of the repository or else from the folder `check` runs in, with the symbolic links on the way to its folder followed. So an absolute path is accepted, and so is `../lib/g.py` in a subfolder. A path that cannot stand in a table (it holds a backtick, a `|` or a line break) refuses the report when the coordinator gives it, and a file of such a name is never taken for a path read back. The kind, which is compared as well, is written in a code span too, in the table and in the reason. Reading a report levels full-width and half-width forms, runs of spaces and characters without a width, so two files of one commit whose names differ in nothing else can be taken for each other. A report posted without code spans (before #981) is read as well. A path read back that names no file, for example because GitHub drew it in another way there, stays as it was read, and it is not counted as gone.

Below the table the report SHALL state one of four things: `first round`; `no loop seen`; `going round`, with the reason; `not checked`, with the reason, when the earlier rounds could not be read or one of the last ones did not record its places. The rounds go round in exactly two cases, and in no other: everything that held each of the last two rounds came from the fix before it; or the same kind of defect held each of the last three rounds, at three places of which each follows the one of the round before. A place follows an earlier one in exactly three cases, and in no other: it is in the same file; it is on a line that the fix between the two rounds wrote; or the file of the earlier place was at the commit its round reviewed and is not at the commit of the next round (renamed, written again under another name, or deleted). So a defect that goes to a new file and in the next round back to an old line of the first one, with both files still there, is not seen as going round. When the files differ, the reason SHALL name them in the order of the rounds; when there is more than one way to follow the defect, it SHALL name one with the fewest files, so that a defect that stayed in its file is not said to have moved.

Whether a place follows another SHALL be read from their paths and from git, and whether two kinds are the same from their names alone. So the report cannot tell one rule that was broken three times from three unrelated defects that share a wide name and follow each other: the fix looks at that first (capability `idd-pr-hitl-modes`, "Rounds that go round get one fix that writes the spec first"). The line says how the next fix is made; it does not change a severity, an Action, or whether a round may be merged.

#### Scenario: Two fixes in a row bring the next finding

- **GIVEN** what held rounds 2 and 3 is on lines that the fix before each of them wrote
- **WHEN** the report of round 3 is checked
- **THEN** it says `Convergence: going round`, and why

##### Example: when the rounds go round in circles

| Rounds | State |
| --- | --- |
| one | first round |
| two, the second from the last fix | no loop seen |
| three, the last two held by the last fix only | going round |
| three, one of the last two also held by an older line | no loop seen |
| three, the same kind in the same file in each | going round |
| three, the kind in another file in the second, on a line no fix wrote, every file still there | no loop seen |
| three, the same kind without a place | no loop seen |
| three, nothing to fix in the second | no loop seen |
| three, the same kind, the file gone after the first or after the second and the kind in another file from then on | going round |
| three, the same kind, in the third in another file on a line the last fix wrote, the first file still there, and older lines hold the rounds too | going round |
| three, the file gone after the second, and another kind in the file that came instead | no loop seen |
| three, the file gone after the first, the same kind in another file in the second, nothing to fix in the third | no loop seen |
| three unrelated defects named `date`, in three files, on lines no fix wrote | no loop seen |
| three unrelated defects named `date`, in three files, the last two on lines the fix before each wrote, and older lines hold the rounds too | going round |

##### Example: a report GitHub did not render still names its places

| GitHub renders | Place of the Blocking row | Result |
| --- | --- | --- |
| no | none given | not posted |
| no | given | exit 3, the section is in the report |
| yes | in a file the change deleted | not posted |

#### Scenario: The file was written again in another language

- **GIVEN** the same kind of defect held rounds 1 and 2 in `guard.py`, the fix after round 2 deleted that file and wrote the rule again in `Guard.swift`, and an older line holds round 3 too
- **WHEN** the report of round 3 names that kind in `Guard.swift`
- **THEN** it says `Convergence: going round`, with both files

##### Example: what became of the file of the earlier rounds

| The fix after round 2 | The kind in round 3 | `Convergence:`, as GitHub shows it |
| --- | --- | --- |
| deleted `guard.py` and wrote `Guard.swift` | the same, in `Guard.swift` | `going round (… in ./guard.py, then ./Guard.swift in each of the last three rounds)`, and the gate hands the reason on |
| renamed `guard.py` to `days.py`, the line unchanged | the same, on that line | `going round (… in ./guard.py, then ./days.py in each of the last three rounds)` |
| deleted `guard.py` and wrote `Guard.swift` | another, in `Guard.swift` | `no loop seen` |
| renamed `guard.py` to `days.py`, the line unchanged; the reports of rounds 1 and 2 were posted without code spans, and give the path with `./` before it, or as an absolute path | the same, on that line | `going round (… in ./guard.py, then ./days.py in each of the last three rounds)` |
| left `guard.py` as it is | the same, on an old line of another file | `no loop seen` |
| left `pkg/__init__.py` as it is; the reports of rounds 1 and 2 were posted without code spans, so they name a file that never was | the same, on an old line of another file | `no loop seen` |

##### Example: a path is read back as git names it

| The files of rounds 1 and 2 | The fix after round 2 | Round 3 |
| --- | --- | --- |
| 40 files, with names made at random from letters, digits and characters that Markdown, GitHub or the reading of a report treats in a way of its own, `pkg/__init__.py`, `src/__tests__/day.js` and `docs/規則（一）.md` among them; one more file of each name in a subfolder, and for each name with a space one whose name reads the same and holds a line break; `check` runs in that subfolder, through a symbolic link to the repository, and in the subfolder through the link; each place written as git names it, with `./` before it, as an absolute path, also through the link, or from the subfolder, every fifth one without a line | renames every second file and leaves the others | the table lists every file of rounds 1 and 2 as git names it; for eight of them, the same kind in that file alone is `going round`, with the names git has, and the gate hands that reason on |
