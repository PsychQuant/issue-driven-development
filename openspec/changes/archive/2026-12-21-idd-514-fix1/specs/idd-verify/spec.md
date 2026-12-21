## MODIFIED Requirements

### Requirement: A finding says how its code is reached

Under the `code` profile every reviewer SHALL be told that a finding which says some code runs for some input gives the chain of calls from the entry point to that code (file and line of each), or the command that was run and what it printed, and that with neither the finding says `read only, not traced from the entry point`. The cross-model seat, which has the diff and no file tool, SHALL be told to write the chain as the diff shows it, and that phrase whenever the diff does not show the whole chain. The devil's advocate SHALL be told to check the premise of another reviewer's finding itself, by tracing the calls or by running the code, before it confirms it, and to say which of the two it did. Before it classifies a finding of MEDIUM or above that rests on reading alone, the coordinator SHALL trace the calls or run the code and write in the Finding cell what it did and what came out.

#### Scenario: A dispatch refuses the command before the code in question

- **GIVEN** a reviewer reads a function that passes a flag on and reports that the command `open` reaches it
- **AND** the dispatch above that function refuses `open`
- **WHEN** the finding is written
- **THEN** it either shows the chain of calls, which ends at the dispatch, or says that it was read only and not traced

##### Example: how a finding shows that code is reached

| Seat | What its rules ask for |
| --- | --- |
| each of the four lenses | the chain of calls or the command that was run, else the phrase |
| the devil's advocate | the same, and a check of the premise before it confirms another finding |
| the cross-model seat | the chain as the diff shows it, else the phrase |
