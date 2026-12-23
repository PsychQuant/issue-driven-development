# port-parity Specification

## Purpose

A program that moves from Python or bash to Swift has to behave as before. This capability says how the Swift programs read text the way the Python ones do, and what is compared before an old program is deleted.

## Requirements

### Requirement: Text is read the way the Python programs read it

The package SHALL have one text layer that splits lines, compares strings and matches patterns with the results of Python. Lines SHALL be split at U+000A only. Two strings SHALL be equal only when their Unicode scalars are the same. The other targets of the package SHALL use this layer for text that comes from outside the program and SHALL NOT use the `Regex` of Swift; a test SHALL search the sources for it, and for the ways of Swift to split lines.

#### Scenario: Text with carriage returns and combining marks

- **WHEN** the text layer reads text from GitHub that was edited in a browser
- **THEN** it finds the same lines and the same equalities as Python

##### Example: lines and equality

| Input | Result |
| --- | --- |
| split `a\r\nb` | `a\r` and `b` |
| split `a\n` | `a` and an empty string |
| `é` (U+00E9) equals `e` with U+0301 | no |

---
### Requirement: A pattern gives the matches Python gives

A pattern SHALL give the same matches as `re` of Python 3.12, in the same places, for every row of the table `Tests/fixtures/python-text.json`. The table SHALL be made by a program that runs each row through `re`, and CI SHALL make it again and fail when it differs from the tracked one. When a helper moves to Swift, each pattern it uses SHALL be a row of the table. A pattern in a form the text layer does not have, or for which the engine is known to give other matches than Python, SHALL be an error, not a pattern with another meaning. The one known difference is characters that Unicode got after version 15.0, which Python 3.12 does not have: for the text layer they can be letters and digits.

#### Scenario: Patterns where other engines differ

- **WHEN** a pattern uses an end anchor, a word class, a lookbehind or ignores letter case
- **THEN** its matches are those of `re`

##### Example: patterns and their matches

| Pattern | Text | Matches |
| --- | --- | --- |
| `c$` | `abc\n` | 1 |
| `c$` | `abc\n\n` | 0 |
| `(?m)^b` | `a\r\nb` | 1 |
| `(?m)^b` | `a\rb` | 0 |
| `a.` | `a`, U+2028, `a`, U+000D | 2 |
| `(?i)s` | U+017F, `s`, `S` | 3 |
| `\w` | `中é_`, U+0663, `ª²①`, U+0301 | 7 |
| `(?<!x)y` | `xy y` | 1 |

##### Example: patterns that are an error

| Pattern | Why |
| --- | --- |
| `(?<=a\|ab)c` | a look-behind of more than one length; an error in Python as well |
| `(a)(?<=\1)` | a reference in a look-behind |
| `(?:()\|b\1)+` | an item that can match nothing, repeated more than once |
| `(?:a+){2}+` | a `+` behind the quantifier of more than one character or class |
| `(a){0}` | an item repeated zero times |
| `(?i)(s)\1` | a reference where letter case is ignored |

---
### Requirement: A pattern that cannot be decided is an error

When the engine reports an error or reaches its limit, the text layer SHALL throw an error. It SHALL NOT answer that there is no match.

#### Scenario: A pattern that backtracks without end

- **WHEN** a match passes the limit of the engine
- **THEN** the caller receives an error

##### Example: the limit

- **GIVEN** the pattern `(a+)+$` and a text of 40 times `a` and one `b`, with a match limit of 1000
- **WHEN** the text layer matches it
- **THEN** it throws an error that names the limit

---
### Requirement: The old and the new program are compared on the same cases

`scripts/port-parity.sh` SHALL run two commands on every case of a folder, each in a fresh copy of the files of the case, with the same arguments and the same stdin. It SHALL compare stdout, stderr, the exit code, and the files that are left with their content and mode. A file or folder that is left without the permission to read SHALL be made readable in the temporary copy, after its mode was noted. It SHALL exit 0 when every case is the same, 1 when a case differs, naming the case and what differs, and 2 when it could not compare, which includes a folder without a case and a file that stays unreadable. A helper SHALL be deleted only after this comparison and the suites of the helper passed.

#### Scenario: Two programs that differ in one thing

- **WHEN** the two commands differ on a case
- **THEN** the exit code is 1 and the output names the case and the kind of difference

##### Example: what the comparison finds

| The new command | Exit code | Named |
| --- | --- | --- |
| does the same | 0 | nothing |
| prints another line | 1 | stdout |
| prints another warning | 1 | stderr |
| ends with another code | 1 | exit code |
| leaves a file with another mode | 1 | files |
| leaves other bytes in a folder of mode 0000 | 1 | files |
| leaves the same file of mode 0000 | 0 | nothing |
| leaves a file that cannot be made readable | 2 | the file |
| no case in the folder | 2 | no cases |
