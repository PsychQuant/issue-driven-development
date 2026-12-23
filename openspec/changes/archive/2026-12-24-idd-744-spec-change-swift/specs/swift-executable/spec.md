## ADDED Requirements

### Requirement: idd spec-change does what spec-change.py does

`idd spec-change` SHALL have every subcommand of `scripts/spec-change.py` and SHALL give the same stdout, stderr and exit code and leave the same files for the same input, as the Python program does under Python 3.12. This includes input that is not UTF-8 and the text of the messages. The differences SHALL be only these:

- An error that the Python program does not catch ends it with a traceback. The Swift program SHALL print one line, `spec-change <subcommand>: <the last line of that traceback>`, and SHALL exit 1 as well.
- git, gh and Spectra read an empty stdin; the Python program hands over its own.
- JSON may be nested 4,998 deep, where the limit of Python depends on its version. JSON that is nested deeper gives the same error.
- At the limit of a command, what that command started is ended with it; Python ends only the command itself.
- When stdout is closed or nobody reads it, the exit code is 120 and stderr is empty. Python exits 0 when it is closed, and 120 with a message on stderr when nobody reads it.

#### Scenario: A subcommand is called with the same input

- **WHEN** a caller runs `idd spec-change` and `spec-change.py` with the same arguments in the same folder
- **THEN** both give the same stdout, stderr, exit code and files

##### Example: an error that no part of the program expects

- **GIVEN** a `gh` that prints the byte 0xFF as the name of the account
- **WHEN** `ic --comments c.json --authors writers-or-operator` asks for it
- **THEN** the exit code is 1, stdout is empty, and stderr of the Swift program is the line `spec-change ic: UnicodeDecodeError: 'utf-8' codec can't decode byte 0xff in position 0: invalid start byte`

---
### Requirement: What the programs need from Python's library gives the same results

The target `IDDSystem` and the type `Str` SHALL give the results of Python's `str`, `json`, `shlex.quote` and `posixpath` for every row of the table `Tests/fixtures/python-library.json`. A program that runs each row through Python SHALL make the table, and the suite `idd-binary-release` SHALL make it again and fail when it differs from the tracked one.

#### Scenario: Text that Swift and Python treat in other ways

- **WHEN** a program splits, compares, quotes or writes a text
- **THEN** the result is the one of Python

##### Example: text, JSON and paths as in Python

| Call | Input | Result |
| --- | --- | --- |
| `splitlines()` | `a`, U+001C, `b`, U+000D, U+000A, `c` | `a`, `b`, `c` |
| `json.dumps` | U+1F600 | `"\ud83d\ude00"` |
| `json.loads` | `{"a"` | the error `Expecting ':' delimiter: line 1 column 5 (char 4)` |
| `posixpath.normpath` | `//a/..` | `//` |

---
### Requirement: Another program is run to its end or to its limit

When the package runs another program, it SHALL read stdout and stderr while it writes the input, so that no amount of output or input can stop both. A program that gets no input SHALL read an empty stdin. At the limit the package SHALL end the program and the programs it started that can still be found through their parents, and SHALL report the limit as an error.

#### Scenario: A program that is run by a helper

- **WHEN** a helper runs git, gh or Spectra
- **THEN** it gets the whole output, or an error at the limit

##### Example: more output than a pipe holds

- **GIVEN** a program that copies 1 MiB of stdin to stdout, then writes 1 MiB to stderr and 1 MiB to stdout
- **WHEN** it is run with 1 MiB of input
- **THEN** it ends with exit code 0, with 2 MiB of stdout and 1 MiB of stderr

##### Example: the stdin of a program that is started

- **GIVEN** the program `cat`, and no input for it
- **WHEN** it is run
- **THEN** it ends at once with an empty stdout, whatever the stdin of `idd` is

##### Example: the end at the limit

- **GIVEN** a program that starts two others and waits, each of which sleeps for 300 seconds
- **WHEN** it is run with a limit of 2 seconds
- **THEN** the caller receives an error that says `timed out after 2 seconds`, and the other programs have ended

---
### Requirement: A file is replaced in one step

When the package replaces a file, it SHALL write the new content to a temporary file in the same folder and rename it, so that a reader sees the old content or the new one. The file SHALL have the permissions the caller names. When it cannot be replaced, the temporary file SHALL be removed.

#### Scenario: A file is written again

- **WHEN** a helper replaces a file
- **THEN** no other file is left in its folder

##### Example: a file is replaced in one step

- **GIVEN** the file `a b.yaml` with the content `old`
- **WHEN** it is replaced with the bytes 0xFF and 0x0A and the permissions 0640
- **THEN** it holds those two bytes, has the permissions 0640, and is the only file in the folder
