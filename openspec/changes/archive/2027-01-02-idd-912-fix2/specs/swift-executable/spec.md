## MODIFIED Requirements

### Requirement: idd spec-change does what spec-change.py does

`idd spec-change` SHALL have every subcommand of `scripts/spec-change.py` and SHALL give the same stdout, stderr and exit code and leave the same files for the same input, as the Python program does under Python 3.12. This includes input that is not UTF-8 and the text of the messages. The differences SHALL be only these:

- An error that the Python program does not catch ends it with a traceback. The Swift program SHALL print one line, `spec-change <subcommand>: <the last line of that traceback>`, and SHALL exit 1 as well.
- git, gh and Spectra read an empty stdin; the Python program hands over its own.
- JSON may be nested 4,998 deep, where the limit of Python depends on its version. JSON that is nested deeper gives the same error.
- At the limit of a command, what that command started is ended with it; Python ends only the command itself.
- When stdout is closed or nobody reads it, the exit code is 120 and stderr is empty. Python exits 0 when it is closed, and 120 with a message on stderr when nobody reads it.
- The output is always UTF-8. Python writes in the encoding of the locale and fails for a character that it does not have; for half of a surrogate pair the two can also differ when the locale does not exist or `PYTHONUTF8` is set.
- A SIGINT ends both programs by that signal, after what was to be put back is put back. Python prints a traceback on stderr then, the Swift program nothing.
- A pattern that needs more than 10,000,000 steps ends the Swift program with exit code 1 and a line on stderr that names the limit; Python goes on. In what the program reads that takes about ten million blanks at the end of one line, or about five million characters behind one `<!-- @trace` without an end.

#### Scenario: A subcommand is called with the same input

- **WHEN** a caller runs `idd spec-change` and `spec-change.py` with the same arguments in the same folder
- **THEN** both give the same stdout, stderr, exit code and files

##### Example: an error that no part of the program expects

- **GIVEN** a `gh` that prints the byte 0xFF as the name of the account
- **WHEN** `ic --comments c.json --authors writers-or-operator` asks for it
- **THEN** the exit code is 1, stdout is empty, and stderr of the Swift program is the line `spec-change ic: UnicodeDecodeError: 'utf-8' codec can't decode byte 0xff in position 0: invalid start byte`

##### Example: a line with thousands of blanks

- **GIVEN** a tasks.md with the item `- [ ] a`, 6,000 blanks and `x`
- **WHEN** `tasks` reads it
- **THEN** both programs answer ok with that item

##### Example: files that the caller closed

- **GIVEN** a change whose `.openspec.yaml` holds an address
- **WHEN** `scrub-authors` is started with stdin and stdout closed
- **THEN** the address is removed, as with the Python program

##### Example: nobody can read the answer

- **WHEN** `scrub-authors` is started with stdout closed, or with a stdout whose reader has ended
- **THEN** the Swift program exits 120 with an empty stderr

##### Example: a locale that is not UTF-8

- **GIVEN** the locale `en_US.ISO8859-1`
- **WHEN** `ic` prints a comment that holds U+4E2D
- **THEN** the Swift program prints it in UTF-8 and exits 0

##### Example: a folder that can be listed and not entered

- **GIVEN** a folder of mode 0644 under `openspec/changes/` that holds another folder
- **WHEN** `scrub-authors` runs
- **THEN** it exits 2, names the inner folder and changes no file

#### Scenario: The user stops it

- **WHEN** a SIGINT comes while it runs another program
- **THEN** that program is ended, what was to be put back is put back, and `idd` ends by the signal

##### Example: Ctrl-C while spectra init runs

- **GIVEN** a `.claude/settings.json` that `spectra init` has changed, and `spectra init` still running
- **WHEN** `init` gets a SIGINT, alone or with its process group
- **THEN** the file has its old content, nothing is committed, Spectra has ended, and `init` has ended by SIGINT
