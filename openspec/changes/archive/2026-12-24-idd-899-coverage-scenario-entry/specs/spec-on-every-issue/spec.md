## MODIFIED Requirements

### Requirement: A new test carries the marker that Spectra reads too

`references/spec-wrapper.md` step 3, the propose arguments of `idd-all` Step 3b.3 and `idd-implement`'s step about writing the tests SHALL ask for the marker `spectra-scenario: <capability> / <Scenario title> / <Example title>` on the test of an Example. `links` and `spectra coverage` both read it. A test marked `spec-example: <capability> / <Example title>` SHALL go on counting for `links`, and no test has to be changed; the contract SHALL say that `spectra coverage` does not read that form, and that the link check decides when the two disagree.

The contract SHALL also say how to read `missing` of `spectra coverage` when every Example has the marker. An entry whose `example` is `null` is the Scenario itself: it is expected, and no marker is added for it. An entry that names an Example is an Example without the `spectra-scenario:` marker. Whether a test or a marker is added SHALL be decided by the link check. The step that runs `spectra-verify` SHALL point there.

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

#### Scenario: every Example is marked and spectra coverage is not at zero

- **GIVEN** a change with two Scenarios and three Examples, each Example with a test marked as the contract asks
- **WHEN** `spectra coverage` lists two entries under `missing`, and `spec-change.py links` answers `ok`
- **THEN** the run adds no test and no marker, and goes on

##### Example: how the contract reads an entry of spectra coverage

| `example` of the entry | what it is | what is done |
| --- | --- | --- |
| `null` | the Scenario itself | nothing |
| the title of an Example | the Example has no `spectra-scenario:` marker | the link check decides: `ok` with the old marker, `missing` with none |
