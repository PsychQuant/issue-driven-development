## MODIFIED Requirements

### Requirement: Rest mode is selected by a closed list of argument forms

`scripts/rest-queue.py args -- <argv>` SHALL classify an `/idd-all` invocation as `rest`, `other` or `refuse` and print one JSON line with the key `mode` (and `reason` for `refuse`). It SHALL exit 0 for `rest` and `other`, and 1 for `refuse`.

Flags are `--pr`, `--no-pr`, `--review`, `--in-chain`, `--keep-branch` (#644), `--accept-no-cross-model` (#629), `--cwd <path>`, `--cwd=<path>`, `--stop <mode>`, `--stop=<mode>` (#595), `--evidence <mode>` and `--evidence=<mode>` (#625). The value of `--cwd`, `--stop` and `--evidence` is never a positional argument, whatever it looks like; whether a `--stop` value is a mode is decided by Step 0.2 of `idd-all`, not here. A value of `--evidence` that is neither `credible` nor `sourced` is refused here already, and the reason names both (capability `evidence-modes`). Every other argument that does not begin with `--` is a positional argument. A flag the single-issue pipeline reads SHALL be a flag here as well: the classification runs first, and a flag it refuses never reaches the step that reads it. The classification is this closed list, first match wins:

1. An argument that begins with `--` and is not a flag, `--cwd`, `--stop` or `--evidence` without a value, another value of `--evidence` than the two, or a positional argument that is empty or holds only white space → `refuse`.
2. Two or more positional arguments of which at least one is exactly `rest` → `refuse`.
3. No positional argument, or exactly one positional argument that is exactly `rest`: `refuse` when `--in-chain` or `--evidence` is present, otherwise `rest`. Nothing a rest run records holds `--evidence`, so it would be lost at the first issue: the reason names what holds for such a run, the label `evidence:sourced` and the field `evidence_mode`.
4. Exactly one positional argument that is exactly `last` → `refuse`, with a reason that names `rest`. `last` is the word the request for this mode first used; it is not a mode and SHALL NOT be read as the description of a new issue.
5. Anything else → `other`.

`idd-all` SHALL run this classification before any other step. On `rest` it SHALL NOT ask which issue to run. On `refuse` it SHALL print the reason and the usage and do nothing else. On `other` its behaviour is unchanged.

#### Scenario: no positional argument starts rest mode

- **WHEN** `/idd-all` is invoked with no argument, or with flags only
- **THEN** the classification is `rest` and no question about which issue to run is asked

#### Scenario: a mistyped flag does not start a run

- **WHEN** `/idd-all` is invoked with an argument that begins with `--` and is not one of the flags
- **THEN** the classification is `refuse` and nothing runs

#### Scenario: the word last does not open an issue

- **WHEN** `/idd-all` is invoked with the single argument `last`
- **THEN** the classification is `refuse` and the reason tells the user to use `rest` or no argument

##### Example: argument forms

| argv | mode | Notes |
| ---- | ---- | ----- |
| (empty) | rest | no positional argument |
| `rest` | rest | the reserved word alone |
| `--pr` | rest | flags only |
| `--review --cwd <path>` | rest | flags only, `--cwd` consumes its value |
| `rest --no-pr` | rest | reserved word with a flag |
| `rest #12` | refuse | `rest` with another positional argument |
| `#12 rest` | refuse | order does not matter |
| `--in-chain` | refuse | chain-internal flag without an issue |
| `rest --in-chain` | refuse | chain-internal flag without an issue |
| `--reveiw` | refuse | unknown flag |
| `--cwd` | refuse | flag without its value |
| an empty argument | refuse | nothing to classify |
| an argument of two spaces | refuse | white space only |
| `last` | refuse | not a mode; the reason names `rest` |
| `last --pr` | refuse | the same with a flag |
| `#12` | other | one issue |
| `#12 #13` | other | explicit batch |
| `Rest` | other | the reserved word is case-sensitive |
| `rest in peace` given as one argument | other | not exactly `rest` |
| `last call for papers` given as one argument | other | not exactly `last` |
| `#12 --in-chain` | other | chain call with an issue |
| `#12 --keep-branch` | other | one issue, keeping its branch after the merge |
| `--accept-no-cross-model` | rest | flags only: go on without the cross-model reviewer |
| `#12 --stop early` | other | one issue with a stop mode; `early` is the value of `--stop` |
| `--stop exhaustive-all` | rest | flags only, `--stop` consumes its value |
| `--stop=early rest` | rest | the reserved word with a stop mode |
| `--stop rest` | rest | `rest` is the value of `--stop`, not a positional argument |
| `--stop` | refuse | flag without its value |
| `#12 --stop --review` | refuse | `--stop` is followed by a flag, not by a value |
| `#12 --evidence sourced` | other | one issue with an evidence mode |
| `--evidence=credible` | refuse | a rest run does not record the flag; the reason names the label and the field |
| `rest --evidence sourced` | refuse | the same with the reserved word |
| `#12 --evidence soruced` | refuse | neither of the two values; the reason names both |
| `--evidence=Sourced` | refuse | the values are written in lower case |
| `--evidence` | refuse | flag without its value |
