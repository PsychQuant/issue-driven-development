## MODIFIED Requirements

### Requirement: Blocked-state output is preserved as a distinct display group

The gate SHALL produce a verdict together with its reason list, and the display layer SHALL group not-actionable issues by reason into exactly three groups. Issues whose reasons include any of `parking-lot-label`, `complexity-deferral-marker`, or `complexity-unparseable` SHALL appear under a parked grouping. Otherwise, issues whose reasons include `blocking-nonempty` SHALL appear under the existing blocked-state grouping, with its group heading, its all-blocked banner text, and its footer counts unchanged from the behavior established for blocked-state awareness. Otherwise — reason `complexity-missing` alone — the issue SHALL appear under an undiagnosed grouping that retains the diagnose lifecycle command, because an issue that has never been diagnosed is in its birth state, not a parked state; on the 2026-09-07 open backlog — measured before this change filed its own follow-up issues — that state held 11 of 14 issues, and filing it as parked hid the only correct next action and made the footer disagree with the parked-review flag by an order of magnitude.

The all-blocked banner SHALL be printed only when all three hold: the actionable group is empty, the undiagnosed group is empty, and the blocked-state group is not empty. An issue in the undiagnosed group has a next step the reader can take now (the diagnose command), so the banner's statement that everything controllable is done would be false while that group holds an issue. The banner text itself is unchanged, and so is the line about parked issues that follows it.

#### Scenario: Blocking-only issue keeps existing grouping

- **WHEN** an issue is not actionable with reason `blocking-nonempty` alone
- **THEN** the issue appears under the existing blocked-state group
- **AND** the group heading, banner text, and footer counts match the pre-change behavior

#### Scenario: Parked issue appears in the parked group

- **WHEN** an issue is not actionable with reason `parking-lot-label`
- **THEN** the issue appears under the parked group rather than the blocked-state group

#### Scenario: Undiagnosed issue keeps its diagnose command

- **WHEN** an issue is not actionable with reason `complexity-missing` alone
- **THEN** the issue appears under the undiagnosed group, not the parked group
- **AND** its row still offers the diagnose lifecycle command

#### Scenario: Missing diagnosis with a real blocker is blocked

- **WHEN** an issue is not actionable with reasons `complexity-missing` and `blocking-nonempty`
- **THEN** the issue appears under the blocked-state group

#### Scenario: Blocked issues next to undiagnosed ones

- **WHEN** a listing holds no actionable issue, 3 blocked issues and 17 undiagnosed issues
- **THEN** the all-blocked banner is not printed
- **AND** the footer counts still say 3 blocked and 17 undiagnosed

##### Example: the all-blocked banner waits for the undiagnosed group to be empty

| actionable | blocked | undiagnosed | parked | banner |
| --- | --- | --- | --- | --- |
| 0 | 3 | 0 | 0 | printed |
| 0 | 3 | 0 | 2 | printed, followed by the line about the 2 parked issues |
| 0 | 3 | 17 | 0 | not printed |
| 1 | 3 | 0 | 0 | not printed |
| 0 | 0 | 0 | 2 | not printed |

- **GIVEN** the text of `skills/idd-list/SKILL.md` Step 5
- **WHEN** the rule for the all-blocked banner is read
- **THEN** it names the three conditions of the table's first row together, no other sentence of Step 5 states a trigger without the undiagnosed group, and the banner text is the one established for blocked-state awareness, word for word
