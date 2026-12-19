## ADDED Requirements

### Requirement: Spectra's skills read the clone the run works in

The Skill tool runs a skill in the session's directory, and Spectra's command takes no directory. When the directory of the run (`$CWD`) is not in the same working tree as the session's directory, the wrapper SHALL NOT call Spectra's skills with the Skill tool. It SHALL follow their text as requirement "Spectra's skills are followed from their own text when the session lacks them" states, with every Spectra command run after `cd "$CWD"` and every file read and written under it. The contract SHALL give a bash block that decides between the two by comparing the two top-level directories, and a directory that cannot be read SHALL give the answer `instructions`. A `spectra-verify` that reports that it cannot find the change SHALL NOT count as run: the wrapper follows its text in `$CWD` instead.

#### Scenario: the close-out of a run in a standalone clone

- **GIVEN** a run with `--cwd` set to a clone other than the session's directory, and the change only in that clone
- **WHEN** the close-out reaches `spectra-verify`
- **THEN** the change in the clone is checked, and Implementation Complete says that the text of the skill was followed

##### Example: which way Spectra's skills are run

| the session's directory | `$CWD` | the block prints |
| --- | --- | --- |
| the top of repository A | repository A | `→ spectra skills: Skill tool, when the session lists them` |
| a directory below A | repository A | the same |
| repository A | repository B | `→ spectra skills: instructions` |
| not a repository | repository B | `→ spectra skills: instructions` |
| repository A | empty | `→ spectra skills: instructions` |
