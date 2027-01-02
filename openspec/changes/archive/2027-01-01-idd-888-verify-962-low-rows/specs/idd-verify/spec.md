## MODIFIED Requirements

### Requirement: An archived change is not held against the code

The documents of an archived change (`changes/archive/<date>-<name>/` in the spec directory) are never rewritten. In the code profile the rules of every seat SHALL say so, whatever the issue declares about its specs, SHALL say that such a document not agreeing with the code, the tests or the specs is no finding and gets no proposed fix, and SHALL say that the same error in a main spec is a finding, reported on the main spec with its file and line.

#### Scenario: An archived proposal is wider than the code

- **GIVEN** an issue that declares `change idd-7-x`, whose archived proposal has a sentence wider than the code while the main spec is right
- **WHEN** the rules of the six seats are written
- **THEN** each of them says that the sentence is no finding, and that it would be one in the main spec

##### Example: what an archived document counts for

| Profile and declaration | The rules of the seats |
| --- | --- |
| `code`, `change` | an archived document that does not agree is no finding; the same error in the main spec is one, reported there |
| `code`, `no-behaviour-change` | the same |
| `code`, `legacy`, `third-party-clone` or `declined` | the same, without the other rules about the specs |
| another profile | nothing about archived changes |
