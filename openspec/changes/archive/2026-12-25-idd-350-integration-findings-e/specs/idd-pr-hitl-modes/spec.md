## ADDED Requirements

### Requirement: A diagnosis that posted nothing ends the run

When Phase 2 of `idd-all` calls `idd-diagnose`, it SHALL read the address of the newest Diagnosis by an author who counts before the call and again after it, with `diagnosis-resume.py newest`. When there is no other one after the call, or this cannot be read, `idd-all` SHALL end the run of that issue in Phase 2, whatever `idd-diagnose` printed: it SHALL NOT evaluate the actionability gate, which would read the old Diagnosis, SHALL NOT route on it, and SHALL report the reason `idd-diagnose` gave.

#### Scenario: idd-diagnose refuses on an issue that has an old Diagnosis

- **GIVEN** #7 with a Diagnosis from before its body was changed, and `idd-diagnose` called again
- **WHEN** the call left behind what the row says
- **THEN** the run goes on only when a new Diagnosis is there

##### Example: what idd-diagnose left behind

| Before the call | Posted since | The run |
| --- | --- | --- |
| a Diagnosis | nothing: a clarity row is not answered | ends |
| a Diagnosis | a question | ends |
| a Diagnosis | a Diagnosis by an account that cannot write | ends |
| a Diagnosis | a Diagnosis, also one with the same words | goes on |
| a Diagnosis | the comments cannot be read | ends |
| none | nothing | ends |
| none | a Diagnosis | goes on |

---
### Requirement: A continued issue keeps its Spectra change and starts with the open rows

In Phase 3b, after the spec preflight and before discuss, `idd-all` SHALL ask `scripts/spectra-resume.sh` whether the issue already has its change, and SHALL NOT propose a second one. An open or parked change goes on from apply. When the commits that are not on origin's default branch archived a change of the issue, `idd-all` SHALL repair only the Blocking and In-scope fix rows of the Verify that Phase 2 printed and then go on with the close-out of Step 3b.6, whose Implementation Complete names all changes. When it cannot be told, the run SHALL stop. The propose step SHALL ask for a change named `idd-<N>-…`, by which a later run finds it. In Phase 3a `idd-all` SHALL give `idd-implement` the address of that Verify when it has such a row, and tell it to repair those rows first. A security vulnerability among the rows is not repaired by either.

#### Scenario: a Spectra run was broken off after its change was made

- **GIVEN** #7 on its branch, with a change `idd-7-earlier` that landed long ago
- **WHEN** Phase 3b begins
- **THEN** it does what the row says

##### Example: what Phase 3b does with the change of the branch

| The branch of #7 | Phase 3b |
| --- | --- |
| nothing but the change that landed | discuss and propose |
| an open change `idd-7-login`, parked or not | goes on from apply |
| `idd-7-login` was archived on it | repairs the open rows, then the close-out |
| `idd-7-login` was archived on it and `idd-7-fix2` is open | goes on from apply with `idd-7-fix2` |
| only changes of #70 | discuss and propose |
| two open changes of #7 | stops |
| the list of changes or the default branch cannot be read | stops |
