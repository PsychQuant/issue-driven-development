## ADDED Requirements

### Requirement: Current Status says whether something else changed it

When `idd-update` writes the `## Current Status` block into an issue body, `scripts/lib/current_status_splice.py` SHALL put a seal right below its heading: the line `<!-- idd:status sha256=… -->`, with a digest of the block without that line. White space at the end of a line, blank lines at the end of the block and the kind of line end SHALL NOT count, and neither SHALL an audit block that stands below the heading (requirement "An update of Current Status keeps the audit blocks below it"). A seal that was copied along with the text of an earlier block SHALL be replaced. The same block written twice SHALL give the same body.

A block whose digest does not agree with its seal, and a block without one, SHALL be read as changed by something else than `idd-update`. When `idd-update` writes over a block that has a seal that does not agree, the new block SHALL carry, below its seal and covered by it, the mark `<!-- idd:status-changed sha256=… -->` with a digest of the block that was replaced, and every later update SHALL keep that mark. A block without any seal, as an older `idd-update` wrote it, SHALL leave no mark.

The seal has no key. It shows a change by something else than `idd-update`; it does not show that a change was forged: whoever may edit the body can compute the seal again. No reader SHALL take a seal that agrees as evidence of who wrote the block.

#### Scenario: something else writes below Current Status

- **GIVEN** an issue body that `idd-update` wrote
- **WHEN** a person adds a line at the end of the body
- **THEN** the seal no longer agrees with the block, and after the next `idd-update` it agrees again and a mark says that the block before it was changed

##### Example: the seal and the block

| The body | The seal |
| --- | --- |
| has no `## Current Status` | there is no block |
| as `idd-update` wrote it | agrees |
| as `idd-update` wrote it from a block that still held an old seal | agrees, and there is one |
| one character of the block was changed | does not agree |
| `idd-update` wrote over that block, once or twice | agrees, and one mark stands below it |
| holds a `## Current Status` a person wrote | does not agree |
| `idd-update` wrote over that block, which has no seal | agrees, without a mark |
