## ADDED Requirements

### Requirement: A new test carries the marker that Spectra reads too

`references/spec-wrapper.md` step 3, the propose arguments of `idd-all` Step 3b.3 and `idd-implement`'s step about writing the tests SHALL ask for the marker `spectra-scenario: <capability> / <Scenario title> / <Example title>` on the test of an Example. `links` and `spectra coverage` both read it. A test marked `spec-example: <capability> / <Example title>` SHALL go on counting for `links`, and no test has to be changed; the contract SHALL say that `spectra coverage` does not read that form, and that the link check decides when the two disagree.

#### Scenario: a project whose tests follow the contract

- **GIVEN** a change with one Example and a test marked as the contract asks
- **WHEN** `spectra coverage <change>` runs
- **THEN** it lists the Example as annotated, with the test file

##### Example: where the contract names the marker of a new test

| text | asks for |
| --- | --- |
| contract step 3 | `spectra-scenario:` with the Scenario; says that `spec-example:` still counts |
| `idd-all`'s propose arguments | `spectra-scenario:` |
| `idd-implement`, where the tests are written | `spectra-scenario:` |
