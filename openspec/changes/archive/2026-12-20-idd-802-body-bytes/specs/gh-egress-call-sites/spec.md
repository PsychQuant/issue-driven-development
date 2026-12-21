## ADDED Requirements

### Requirement: An issue body is not changed on its way through a skill

A block of a skill that reads an issue body, changes one place in it and writes the whole body back SHALL give the same result in bash and in zsh, and every byte outside that place SHALL be the byte that was read, except line breaks at the end of the body. `idd-all-chain` (the proceed-anyway audit) and `idd-clarify --status` SHALL compose the new body with `scripts/issue-body.py`. No block in a skill, a reference or a rule SHALL pass a variable into a pipe through `echo`: the `echo` of zsh reads backslash sequences in its argument. What `gh` prints on stderr SHALL NOT become part of a body that is written back.

`issue-body.py clarity-status` SHALL exit 3 when the body has no `### Clarity Surface` block and 4 when the row does not exist, and SHALL print no body in either case; the skill then writes nothing.

#### Scenario: A body with LaTeX in it

- **GIVEN** an issue body that holds `$\nu \equiv \theta$` and `$a \cdot b$`, a Clarity Surface table and a Current Status
- **WHEN** the audit block of `idd-all-chain`, or Steps 3, 5b and 6 of `idd-clarify --status resolved=1,…`, run in zsh
- **THEN** the body that is sent differs from the body that was read only in the audit block, or only in the Status cell of row 1

##### Example: bodies with backslashes

| Block, in bash and in `zsh -f` | Result |
| --- | --- |
| `idd-all-chain` audit | the body that was read, with the audit block above its first `---` |
| `idd-clarify --status`, row 1, a reason with `\cdot`, `\nu` and a bar | one cell changed; the bar is written `\|` |
| `idd-clarify --status`, row 9 of 2 | exit 1, nothing sent, stderr names `rows 1..2` |
| `idd-clarify --status`, the read fails | exit 1, nothing sent |
| `idd-diagnose` Step 0.5, the table stands after a `\cdot` | refused with `SURFACED=2` |
