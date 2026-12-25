## ADDED Requirements

### Requirement: The change of an issue whose title has no slug has a fixed name

When the title of an issue has no ASCII letter or digit, the slug of the change name `idd-<N>-<slug>` is empty. `references/spec-wrapper.md` SHALL then name the change `idd-<N>-change`: `idd-<N>-` is no change name, and a change named `idd-<N>` is not found by `spec-change.py open-change`, so that a run that was interrupted after the propose would propose a second time.

#### Scenario: a change of an issue with a title in Chinese is found again

- **GIVEN** an open change `idd-19-change`
- **WHEN** `spec-change.py open-change --issue 19` runs
- **THEN** it answers `open` with that name
