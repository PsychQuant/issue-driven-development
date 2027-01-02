## MODIFIED Requirements

### Requirement: The last mode is selected by a closed list of argument forms

`/idd-issue` SHALL enter the last mode only for the two forms `last` and `last #N #M …` (closed list; no third form SHALL be inferred from similarity). The arguments SHALL be classified by `scripts/issue-last.py args -- <arguments>`, which prints one JSON object with `mode` (`last`, `other` or `refuse`), `sources` (the issue numbers named, sorted, without repeats) and `reason`, and exits 0 for `last` and `other` and 1 for `refuse`.

The mode is `last` only when the first positional argument is exactly the word `last` and every other positional argument is an issue number, with or without `#`. Every other call is `other` and SHALL behave as `/idd-issue` did before, a description that starts with the word `last` included. In the last mode the flags `--target`, `--mention`, `--cwd` and `--evidence` (#625, capability `evidence-modes`) SHALL be accepted with a value each (closed list); `--open` and `--draft` SHALL be refused as not available; every other flag SHALL be refused as not combinable with `last`. A refused call SHALL create nothing.

#### Scenario: a description that starts with the word

- **WHEN** `/idd-issue last login is slow` is called
- **THEN** the mode is `other` and the call creates an issue from the description as before

#### Scenario: a form that was proposed and is not available

- **WHEN** `/idd-issue last --open` is called
- **THEN** the mode is `refuse`, the reason says that `--open` is not available and that the issues can be named, and nothing is created

##### Example: argument forms

| Arguments | Mode | Sources | Exit |
| --------- | ---- | ------- | ---- |
| `last` | last | (none) | 0 |
| `last #61 #77 #103` | last | 61, 77, 103 | 0 |
| `last 77 61 #77` | last | 61, 77 | 0 |
| `last #5 --target o/r` | last | 5 | 0 |
| `--target=o/r last #5` | last | 5 | 0 |
| `last #12 --evidence sourced` | last | 12 | 0 |
| `last --evidence=sourced` | last | (none) | 0 |
| `the login page is slow` | other | (none) | 0 |
| `last login is slow` | other | (none) | 0 |
| `Last` | other | (none) | 0 |
| (no argument) | other | (none) | 0 |
| `#5 last` | other | (none) | 0 |
| `last --open` | refuse | (none) | 1 |
| `last --draft` | refuse | (none) | 1 |
| `last --bundle-mode ordered` | refuse | (none) | 1 |
| `last --parent 5` | refuse | (none) | 1 |
| `last --multi-finding` | refuse | (none) | 1 |
| `last #5 --opne` | refuse | (none) | 1 |
| `last --target` | refuse | (none) | 1 |
| `last --evidence` | refuse | (none) | 1 |
