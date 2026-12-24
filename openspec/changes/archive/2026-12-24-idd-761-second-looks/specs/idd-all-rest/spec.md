## MODIFIED Requirements

### Requirement: The Diagnosis says whether the premise of the issue still holds

An old issue may be solved by another change, name a file or a behaviour that is gone, or be replaced by a later decision; no label and no Complexity says so. `idd-diagnose` SHALL judge, before it writes its report, whether the premise of the issue still holds, from what it looks up (what the body names is still there, the behaviour it describes is still that of the code, no later comment, issue or merged pull request replaced it), and SHALL write it into the Diagnosis as a section `### Premise` whose first line is `- **Premise**: <score> — <reason>`. The score is an integer from 1 (it certainly holds) to 6 (it certainly does not), without a midpoint, with an example for each score in the skill: 1 to 3 say that the premise holds, 4 that it cannot be confirmed, 5 and 6 that it probably or certainly no longer holds. The reason names the evidence. The age of an issue alone is not evidence. An issue of type `meeting` gets no such section. The judgment is the model's; `idd-diagnose` neither stops nor closes an issue because of it.

One function of `scripts/lib/intent.py` SHALL read the score, from the newest trusted Diagnosis only. A Diagnosis without exactly one such section outside a code fence, or whose first line with text is not of that form (a code block before the line, or the line indented as code, is not), gives no score, and no score is not read as "it holds". An HTML comment that begins its line, from that line to the line that ends it or to the end of the text, SHALL NOT be read, since GitHub does not draw it (#761): a section in it is none, and one between the heading and the line of the score does not stand before that line. A rest run does not implement an issue without a score of 1 to 3 (requirement "An issue is looked at again between its diagnosis and its implementation"). Before it merges an issue of a rest run, `close-stage.py run` SHALL look at the score again, by the same function, from the comments it reads after the wait for CI, and SHALL stop at verified without merging unless it is 1 to 3: the skill is what runs `recheck`, and the merge is the step that is not taken back. A run that names its issue goes on, and is merged, whatever the score is: a person named the issue.

#### Scenario: the premise of an old issue is gone

- **WHEN** the Diagnosis of the issue in flight gives its premise the score 5
- **THEN** the issue is recorded as stopped with the score and the reason, it is not implemented, and the report of the run lists it

##### Example: the diagnosis says whether the premise of the issue still holds

| the Diagnosis of #5 | `recheck` |
| --- | --- |
| score 1 | exits 0 |
| score 2 | exits 0 |
| score 3 | exits 0 |
| score 4 | exits 1, and its line gives the score and the reason |
| score 5 | exits 1, and its line gives the score and the reason |
| score 6 | exits 1, and its line gives the score and the reason |
| there is none | exits 1, and its line says that the Diagnosis does not say |
| it has no `### Premise` | exits 1, and its line says that the Diagnosis does not say |
| it has a `### Premise` with score 1 only inside an HTML comment | exits 1, and its line says that the Diagnosis does not say |

- **GIVEN** a rest run at `T` with #5 in flight, whose body shows no open clarity row, and the Diagnosis of the row by an account with write access
- **WHEN** `recheck` runs for #5
- **THEN** it does what the row says

##### Example: a rest run does not merge an issue whose premise is gone

| the run of #7 | the Diagnosis gives the premise | `close-stage.py run` |
| --- | --- | --- |
| of a rest run | 3 | merges |
| of a rest run | 4 | stops, and its reason gives the score |
| of a rest run | 6 | stops, and its reason gives the score |
| of a rest run | nothing | stops, and its reason says that the Diagnosis does not say |
| of a rest run | 1, and 5 from a change made while it waited for CI | stops, and its reason gives 5 |
| names the issue | 6 | merges |

- **GIVEN** an issue that is ready to merge otherwise, and the Diagnosis of the row by an account with write access
- **WHEN** `close-stage.py run` runs for it
- **THEN** it does what the row says
