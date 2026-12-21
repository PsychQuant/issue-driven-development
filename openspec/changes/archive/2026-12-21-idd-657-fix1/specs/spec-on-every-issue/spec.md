## MODIFIED Requirements

### Requirement: An Example the link check would refuse is reported before the archive

`spec-change.py delta-check` SHALL report, for the requirements under `ADDED` and `MODIFIED`, what `links` refuses whatever tests there are: a `No executable check:` line under an Example, which does not exempt it; an Example without a title; and an Example title used more than once in the capability as the archive will leave it (the titles of the delta, and those of the main spec's requirements whose text the delta does not replace or remove; a requirement that is only renamed keeps its Examples). Lines inside code fences are not read. The same line above the first Example, under the requirement itself, is not reported: it can say which part no test covers. A requirement with neither an Example nor the line is not reported, because a test marked with one of its Scenarios is a check too.

#### Scenario: prose rules written with Examples

- **GIVEN** a delta of five Examples, each with a `No executable check:` line under it
- **WHEN** the wrapper runs `delta-check` before apply
- **THEN** it lists the five, the wrapper corrects its delta, and no fix change is needed after the archive

##### Example: Examples that fail the link check after the archive

| the delta | `delta-check` |
| --- | --- |
| one Example with a title | `ok` |
| no Example and the line | `ok` |
| an Example, and the line under the requirement itself | `ok` |
| the line under the Example | `fix`, names the Example |
| the line under the Example, inside a code fence | `ok` |
| two Examples with one title, in one requirement or in two | `fix` |
| an Example without a title | `fix` |
| an added requirement with a title that a requirement of the main spec has | `fix` |
| the same, and the delta modifies or removes that requirement | `ok` |
| the same, and the delta only renames that requirement | `fix` |
| the same, and the delta renames and modifies it | `ok` |
