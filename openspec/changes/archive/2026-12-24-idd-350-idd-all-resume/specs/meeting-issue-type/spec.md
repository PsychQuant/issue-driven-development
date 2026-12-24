## MODIFIED Requirements

### Requirement: Diagnose records meeting only from a trusted source

`/idd-diagnose` SHALL record `meeting` under the Diagnosis `### Type` only in two cases: the issue's only IDD type label is `meeting`; or the issue carries no IDD type label, its body's `## Type` declares `meeting`, and the issue's author association is `OWNER`, `MEMBER` or `COLLABORATOR` (the accounts the gate counts as able to write). It SHALL NOT infer `meeting` from the issue's content. When the body declares `meeting` but the author association is outside that set or cannot be read, `/idd-diagnose` SHALL resolve the type as if the body declared no type, and the Diagnosis SHALL say that a maintainer can add the `meeting` label. Two or more IDD type labels SHALL count as no type label. The `### Type` line SHALL begin with the adopted value; a declaration that was not adopted SHALL NOT appear at its start, because the gate reads only the leading word. This rule is carried out by the model that runs `/idd-diagnose`; it governs Diagnoses written under it. `/idd-all` goes on from an earlier Diagnosis only while the body is the one it was made from and its type is still the one the labels and the body give (capability `idd-pr-hitl-modes`); an edited body is diagnosed again, under this rule. So the rule is what keeps an issue author outside that set from switching off the Complexity signal by editing the body.

#### Scenario: an outside author's body declaration is not adopted

- **WHEN** an issue with no type label, opened by an author whose association is `NONE` or `CONTRIBUTOR`, declares `meeting` in its body's `## Type`
- **THEN** `/idd-diagnose` does not record `meeting` under `### Type`
- **AND** a later `/idd-all` run on the issue, whether it goes on from that Diagnosis or diagnoses the issue again, still evaluates its Complexity signal

#### Scenario: a maintainer's body declaration is adopted

- **WHEN** an issue with no type label, opened by an author whose association is `OWNER`, declares `meeting` in its body's `## Type`
- **THEN** `/idd-diagnose` records `meeting` under `### Type`

#### Scenario: the meeting label is adopted whoever opened the issue

- **WHEN** an issue opened by an author whose association is `NONE` carries the `meeting` type label
- **THEN** `/idd-diagnose` records `meeting` under `### Type`

#### Scenario: two type labels do not make a meeting

- **WHEN** an issue opened by an author whose association is `NONE` carries both the `bug` and the `meeting` type labels, and its body does not declare a type
- **THEN** `/idd-diagnose` does not record `meeting` under `### Type`
- **AND** the Diagnosis names the conflicting labels

#### Scenario: a rejected declaration does not lead the Type line

- **WHEN** `/idd-diagnose` does not adopt a body's `meeting` declaration
- **THEN** the line under `### Type` does not begin with `meeting`

#### Scenario: an unreadable author association is not trusted

- **WHEN** the body of an issue with no type label declares `meeting` and the author association lookup fails
- **THEN** `/idd-diagnose` does not record `meeting` under `### Type`
