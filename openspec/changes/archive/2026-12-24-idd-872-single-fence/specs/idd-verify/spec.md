## MODIFIED Requirements

### Requirement: The cross-model seat gets everything in one message

`codex-call` has no file tool, so everything the cross-model seat needs SHALL be in the one prompt file `scripts/verify-round.py codex-prompt` assembles: the requirements of the issues, the record of writes outside the diff, the spec context and the diff, the text of others in each between one pair of markers and no more, with a token generated for this run, an occurrence of the token inside the text neutralised. Every sentence IDD writes to a reviewer, what the markers mean and how to read what is between them included, SHALL be outside every pair. A file whose data the step that wrote it has already marked goes in as it stands; one whose text before the first marker is not word for word that of the step, or that has a marker of another name, a marker that is not closed or text of others after a marker, SHALL be marked as a whole. The prompt SHALL NOT ask for a file to be read. A part that cannot be read SHALL be named as unavailable and unknown. The instructions given on the command line SHALL be fixed text: no title, body or other text of an issue is in the command. Both backends send this file. A prompt too large to send is not split or summarised: the call fails and the seat is `not completed`.

#### Scenario: Shell syntax in an issue body

- **GIVEN** an issue body with a double quote, a command substitution and backticks
- **WHEN** the command of Step 2b runs
- **THEN** the body reaches the prompt unchanged and nothing in it is executed

##### Example: what reaches the cross-model seat

| Input | In the prompt | In the arguments |
| --- | --- | --- |
| issue title | yes | no |
| issue body | yes | no |
| external-writes record | yes | no |
| spec context | yes | no |
| diff | yes | no |
| a path of the round, or a request to read a file | no | — |

#### Scenario: The files of a round arrive already marked

- **GIVEN** `context.md`, `settled.md`, `ew-block.md` and `spec-block.md`, each as the step that writes it leaves it
- **WHEN** `verify-round.py codex-prompt` assembles the prompt
- **THEN** between the two markers of any pair there is no other pair and no sentence of IDD to a reviewer

##### Example: what is between two markers

| File | In the prompt |
| --- | --- |
| as its step writes it, two issues in one file included | as it stands; each part has one pair |
| the same, with text of another person that looks like a marker | as it stands; that text stays data |
| one sentence of IDD and no data (no issue, a profile without the spec checks) | as it stands, without markers |
| no marker, a marker that is not closed, of another name or a fixed word, other words before it (also after the first words of the step), text after it | marked as a whole |
| a record of external writes that found nothing | the state between the markers, how to read it before them |
