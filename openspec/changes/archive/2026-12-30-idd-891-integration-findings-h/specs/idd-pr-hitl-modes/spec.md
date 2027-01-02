## MODIFIED Requirements

### Requirement: A diagnosis that posted nothing ends the run

When Phase 2 of `idd-all` calls `idd-diagnose`, it SHALL read the address of the newest Diagnosis by an author who counts before the call and again after it, with `diagnosis-resume.py newest`. When there is no other one after the call, or this cannot be read, `idd-all` SHALL end the run of that issue in Phase 2, whatever `idd-diagnose` printed: it SHALL NOT evaluate the actionability gate, which would read the old Diagnosis, SHALL NOT route on it, and SHALL report the reason `idd-diagnose` gave. A value the shell lost SHALL NOT cost a diagnosis: when `diagnosis-resume.py check` says that its arguments are wrong (exit 2), `idd-all` SHALL put the values back and run the block again before it calls `idd-diagnose`, and without the address of the newest Diagnosis, or the answer that there is none, it SHALL NOT call `idd-diagnose`: it reads the address again and stops when it still cannot. After the call, exit 2 and exit 3 of the second read SHALL lead to one more read, and the report SHALL then say that it cannot be confirmed whether a new Diagnosis exists, not that none was posted. `newest` SHALL NOT need the Markdown parser.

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

##### Example: what Phase 2 says when it cannot read which Diagnosis is the newest

| When | What went wrong | What the block says |
| --- | --- | --- |
| before the call | the directory, the repository or the number is lost | put the values back and run this block again before any diagnosis |
| before the call | the comments cannot be read | run this block again before any diagnosis |
| after the call | the address from before the call is not filled in | whether there is a new Diagnosis cannot be confirmed |
| after the call | the comments cannot be read | whether there is a new Diagnosis cannot be confirmed |
| after the call | nothing: the newest Diagnosis is the one from before | no new Diagnosis was posted |

---
### Requirement: A continued issue keeps its Spectra change and starts with the open rows

In Phase 3b, after the spec preflight and before discuss, `idd-all` SHALL ask `scripts/spectra-resume.sh` whether the issue already has its change, and SHALL NOT propose a second one. An open or parked change goes on from apply; `idd-all` SHALL first hold it against the Diagnosis of Phase 2 and the decisions after it, and SHALL change what does not agree or is missing in the change before it is applied. When the commits that are not on origin's default branch archived a change of the issue, `spectra-resume.sh` SHALL also print when the newest of them was archived. When this run diagnosed the issue again, when the Diagnosis is newer than that time, or when a maintainer decided something after the Diagnosis or the Verify (the answer to a Needs decision row included), `idd-all` SHALL make what the archived changes do not cover, as the next `idd-<N>-fix<k>` when a requirement changes. It SHALL repair the Blocking and In-scope fix rows of the Verify that Phase 2 printed, SHALL NOT make the archived changes again, and SHALL then go on with the close-out of Step 3b.6, whose Implementation Complete names all changes. When it cannot be told, the run SHALL stop. The propose step SHALL ask for a change named `idd-<N>-…`, by which a later run finds it. In Phase 3a `idd-all` SHALL give `idd-implement` the address of that Verify when it has such a row, and tell it to repair those rows first. A security vulnerability among the rows is not repaired by either.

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

#### Scenario: the Diagnosis asks for more than the change of the branch

- **GIVEN** #7 on its branch, which archived `idd-7-login`
- **WHEN** something is asked for that this change does not hold
- **THEN** it is made before the run goes to verify

##### Example: what Phase 3b does with what is asked for after the change

| The change of the branch | What came after it | Phase 3b |
| --- | --- | --- |
| archived | the body changed, and this run made a new Diagnosis | makes what is not covered as `idd-7-fix1`, then the close-out |
| archived | an earlier run made a new Diagnosis and was broken off | the same |
| archived | a maintainer answered a Needs decision row | the same |
| archived | nothing, and the Verify has a Blocking row | repairs the row, then the close-out |
| open | a new Diagnosis | changes `idd-7-login` to what the Diagnosis asks for, then apply |
