## ADDED Requirements

### Requirement: Reviewers return their report as text

On the manual fan-out every reviewer SHALL return its complete report as the text of its final message and SHALL NOT be told to write a file; the report ends with one line `FINDING <SEVERITY>: <title>` per finding, or `NO FINDINGS`. The coordinator SHALL save the returned text unchanged with `scripts/verify-round.py save`, and SHALL start the devil's advocate after the four lens reports are saved. A later message of the same reviewer is appended, the earlier one is kept, and for two `FINDING` lines with the same title the later severity counts. A reviewer is missing when it returned no report: it is dispatched once more with its full prompt, and after that the coordinator reviews in its place and the report says so under its process gaps. The skill SHALL NOT suggest another way to write a file whose write was refused.

#### Scenario: A correction after the report

- **GIVEN** a reviewer returned `FINDING MEDIUM: null is not handled` and later sends `FINDING HIGH: null is not handled`
- **WHEN** the coordinator saves both
- **THEN** both messages are in the file and the finding counts as HIGH

##### Example: a returned report becomes a file

| What is saved | Result |
| --- | --- |
| a report with text | the file holds the text |
| a later message with `--append` | both texts, the later severity for the same title |
| only white space | refused, no file |
| an agent's output file whose last assistant message has text | that text, quotes included, and no earlier message |
| an output file that does not read that way | refused |
