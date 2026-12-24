## ADDED Requirements

### Requirement: Current Status says whether something else changed it

When `idd-update` writes the `## Current Status` block into an issue body, `scripts/lib/current_status_splice.py` SHALL put a seal right below its heading: the line `<!-- idd:status sha256=… -->`, with a digest of the block without that line. White space at the end of a line, blank lines at the end of the block and the kind of line end SHALL NOT count, and neither SHALL an audit block that stands below the heading (requirement "An update of Current Status keeps the audit blocks below it"). A seal that was copied along with the text of an earlier block SHALL be replaced. The same block written twice SHALL give the same body.

A block whose digest does not agree with its seal, and a block without one, SHALL be read as changed by something else than `idd-update`.

#### Scenario: something else writes below Current Status

- **GIVEN** an issue body that `idd-update` wrote
- **WHEN** a person adds a line at the end of the body
- **THEN** the seal no longer agrees with the block, and it agrees again after the next `idd-update`

##### Example: the seal and the block

| The body | The seal |
| --- | --- |
| has no `## Current Status` | there is no block |
| as `idd-update` wrote it | agrees |
| as `idd-update` wrote it from a block that still held an old seal | agrees, and there is one |
| one character of the block was changed | does not agree |
| holds a `## Current Status` a person wrote | does not agree |
