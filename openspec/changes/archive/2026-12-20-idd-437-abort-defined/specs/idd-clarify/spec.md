## ADDED Requirements

### Requirement: A block of the skill that stops, stops by itself

Every bash block of `/idd-clarify` that calls `abort` SHALL define it above the first call, print the message on stderr, and exit non-zero: 64 in the argument block, 1 in the others. No line after the call SHALL run.

#### Scenario: no issue number

- **WHEN** `/idd-clarify` is called without an issue number, or with `#12abc`
- **THEN** the argument block exits 64 and no later line of it runs

#### Scenario: a row that is not a number

- **WHEN** update mode is called with a row that is not a number
- **THEN** the block exits non-zero before a new status is computed

##### Example: the argument block stops by itself

| arguments | exit | later lines run |
| --- | --- | --- |
| none | 64 | no |
| `#12abc` | 64 | no |
