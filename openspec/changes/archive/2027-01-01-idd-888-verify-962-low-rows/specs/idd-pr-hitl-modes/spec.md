## MODIFIED Requirements

### Requirement: A continued issue keeps its Spectra change and starts with the open rows

In Phase 3b, after the spec preflight and before discuss, `idd-all` SHALL ask `scripts/spectra-resume.sh` whether the issue already has its change, and SHALL NOT propose a second one. An open or parked change goes on from apply; `idd-all` SHALL first hold it against the Diagnosis of Phase 2 and the decisions after it, and SHALL change what does not agree or is missing in the change before it is applied. When the commits that are not on origin's default branch archived a change of the issue, `spectra-resume.sh` SHALL also print when the newest of them was archived. When this run diagnosed the issue again, when the Diagnosis is newer than that time, or when a maintainer decided something after the Diagnosis or the Verify (the answer to a Needs decision row included), `idd-all` SHALL make what the archived changes do not cover, as the next `idd-<N>-fix<k>` when a requirement changes. It SHALL repair the Blocking and In-scope fix rows of the Verify that Phase 2 printed, SHALL NOT make the archived changes again, and SHALL then go on with the close-out of Step 3b.6, whose Implementation Complete names all changes. When it cannot be told, the run SHALL stop. The propose step SHALL ask for a change named `idd-<N>-…`, by which a later run finds it. In Phase 3a `idd-all` SHALL give `idd-implement` the address of that Verify when it has such a row, and tell it to repair those rows first. In Phase 3p it SHALL give `idd-plan` the same address and sentence; `idd-plan` SHALL put those rows first in the plan that the person approves, SHALL write no plan when it cannot read that Verify, and SHALL hand the sentence on to `idd-implement`. A security vulnerability among the rows is not repaired by any of them.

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
