## ADDED Requirements

### Requirement: The link check has nothing to link for an exempt issue without specs

`spec-change.py links` SHALL accept `--file <comment>`, the issue's Implementation Complete comment, and read the form it declares the way `declared` does. When the form is `no-behaviour-change`, `third-party-clone`, `declined` or `legacy`, and neither the base nor the head revision holds a tracked file under the spec directory's `specs/`, the command SHALL print `ok` with the form in its reason. These four forms are a closed list. In every other case `--file` SHALL NOT change the answer: a head without any spec stays `error` when the comment declares a change, when its line is invalid, when the base held specs, and when no comment is given; and an exempt issue whose range adds or changes a requirement is checked as any other. A comment that cannot be read is `error`. `idd-verify` SHALL pass the comment it read the declaration from.

#### Scenario: an analysis in a repository that keeps no specs

- **GIVEN** a repository without a spec directory and an issue that declares `**Spec**: no behaviour change`
- **WHEN** `idd-verify` builds its spec context
- **THEN** the link check prints `ok` and Step 3 writes no Blocking row for it

##### Example: the link check of an issue that declares no change

| specs at base | specs at head | `**Spec**:` line of the comment | `status` | Exit |
| --- | --- | --- | --- | --- |
| none | none | `no behaviour change` | `ok`, the reason names `no-behaviour-change` | 0 |
| none | none | `third-party clone` | `ok` | 0 |
| none | none | a comment without the marker and without the line | `ok` | 0 |
| none | none | `change idd-1-x` | `error` | 2 |
| none | none | not one of the forms | `error` | 2 |
| none | none | no `--file` | `error` | 2 |
| none | none | the file cannot be read | `error` | 2 |
| none | a requirement without a check | `no behaviour change` | `missing` | 1 |
| present | none | `no behaviour change` | `error` | 2 |
