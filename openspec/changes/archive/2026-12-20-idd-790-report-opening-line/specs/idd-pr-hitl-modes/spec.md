## ADDED Requirements

### Requirement: A verify report is found by the first line a person sees

When the close stage looks for this run's verify report, it SHALL skip blank lines and lines that hold one whole HTML comment at the start of a comment, and SHALL read the next line as its opening line. The newest comment by the session account since the run began that has a verify heading as its opening line, or a `## Verify: #<N>` heading further down outside a code fence, SHALL be the one judged; an older report SHALL NOT be judged in its place. When the opening line of that comment is not `## Verify: #<N>`, the gate SHALL report `unparseable` and the reason SHALL say that the report does not open with that heading, not that there is no report. The count of rounds does not change: a reading without a readable report is still a round.

#### Scenario: A report that opens with the marker of IDD comments

- **GIVEN** a clean report whose first line is `<!-- idd:comment type=verify -->` and whose second line is `## Verify: #7`
- **WHEN** the gate looks for the report
- **THEN** it judges that report

##### Example: which comment is the verify report by its opening lines

| Newest comment by the session account | Older report | Result |
| --- | --- | --- |
| the marker line, then the heading, PASS | none | merged |
| two HTML comments, then the heading, PASS | none | merged |
| a sentence, then the heading | none | stopped: does not open with the heading |
| a sentence, then the heading, FAIL | PASS | stopped: does not open with the heading |
| the marker line, then the heading, FAIL | PASS | stopped: the verdict is FAIL |
| `## 🔍 Verify: #7`, FAIL | PASS | stopped: not the expected heading |
| the heading only inside a code fence | PASS | merged |
