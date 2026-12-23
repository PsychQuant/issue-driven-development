## MODIFIED Requirements

### Requirement: A declared exemption is reviewed with its definition

When the issue declares `no behaviour change`, the rules of every seat SHALL hold, next to the rule that any behaviour change is HIGH, the definition of behaviour and the four cases (a) to (d) in which the declaration is right, word for word as step 2 of `references/spec-wrapper.md` has them. They SHALL be read from that file when the rules are written, from between its two `no-behaviour-change` markers, and SHALL NOT be kept a second time in the plugin. The definition names skills, scripts, hooks and rules; the rules SHALL add, in their own text, that any other code that runs, such as the code of an application or a library, counts as behaviour in the same way. The rules SHALL say that a change of one of the four cases is not reported as a behaviour change, and that a diff of only tests or CI settings is reviewed as tests: whether what they check is right, what they leave out, whether they can still fail.

When the file cannot be read, a marker is missing, or the text between the markers does not begin with the definition (the line that starts with `先問一句：`) or does not hold the four cases, `verify-round.py rules` SHALL exit 2, name the file and write no rules file.

#### Scenario: An issue that changes only tests

- **GIVEN** an issue that declares `no behaviour change` under case (c)
- **WHEN** the rules of the six seats are written
- **THEN** each of them quotes the definition and the four cases and says how tests alone are reviewed

##### Example: what a declared exemption is reviewed with

| The contract | `rules` with `no-behaviour-change` |
| --- | --- |
| whole | exit 0; all six files quote the definition and (a) to (d) |
| missing, without case (c), without the closing marker, or without the definition between the markers | exit 2, no rules file |
