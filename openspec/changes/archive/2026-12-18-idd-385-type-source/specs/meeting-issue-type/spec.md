## MODIFIED Requirements

### Requirement: Meeting closing maps decisions to actions without a TDD verify pass

Closing an issue with `type=meeting` SHALL use a decision-to-action mapping as the closing summary and SHALL NOT require an `/idd-verify` TDD verification pass. `/idd-close` SHALL gate a `type=meeting` issue with a **meeting-specific gate** — NOT the generic code-issue checklist gate / `authoritative_source` resolution. The meeting gate SHALL scan the authoritative meeting deliverable — the approved Meeting Plan's Phase C action items, falling back to the diagnose Strategy deliberation's Phase C when no plan stage ran (when both exist, only the Meeting Plan Phase C is scanned) — and each action item SHALL carry a disposition marker (`[x]` done / `[~]` tracked in a follow-up / `[-]` dropped). A bare undispositioned `- [ ]` action item SHALL block close.

For `/idd-close`, `type=meeting` has one source: the `### Type` of the latest `## Diagnosis` comment written by an account whose association is OWNER, MEMBER or COLLABORATOR, read with `idd_diagnosis_type`. `/idd-close` SHALL read it once for each issue, before its Step 0, and SHALL print the line `close type #N: TYPE=<value>`; every later step that branches on the type SHALL use that line. The labels and the body of the issue SHALL NOT choose the branch. The read has only these four outcomes, and no other is derived from them:

| what is read | what `/idd-close` does |
| --- | --- |
| the latest trusted Diagnosis records `meeting` | the meeting branch: the meeting-specific gate and the decision-to-action summary |
| it records another type, or a `### Type` that is not one of the five types (`unknown`), or there is no trusted Diagnosis (`none`); no label and no body `## Type` line says meeting | the generic flow, from the generic checklist gate on |
| the same, and a `meeting` label or the body `## Type` line says meeting | the generic flow, after one line that states the mismatch and that a meeting close needs a Diagnosis that records meeting; the close goes on |
| the comments cannot be read, the issue number is not a number, or the helper is missing | the close stops with a line that begins `Close stopped: Step 0`; the type is not taken from a label or the body instead |

When the labels and the body cannot be read, the close SHALL follow the Diagnosis and SHALL say that a meeting declaration was not checked. A line this read prints for a person SHALL state what is missing and SHALL NOT tell the person to run a command. The `--retroactive` path runs the same read and uses it only to choose the form of the summary.

#### Scenario: meeting close needs no TDD verify

- **WHEN** an issue with `type=meeting` is closed
- **THEN** the closing summary records each decision mapped to its follow-up action, and no `/idd-verify` TDD pass is required as a precondition of closing

#### Scenario: meeting gate blocks on an undispositioned Phase C action item

- **WHEN** a `type=meeting` issue with an approved Meeting Plan whose Phase C contains a bare `- [ ]` action item (no owner / no disposition) is closed
- **THEN** the meeting-specific gate blocks close until that item is marked `[x]`, `[~] — tracked in #NNN`, or `[-] — <reason>` (mirroring the generic checklist markers), and the generic `authoritative_source` resolution is not consulted for the meeting issue

#### Scenario: the body is changed to meeting after a maintainer's diagnosis

- **WHEN** the latest trusted Diagnosis of an issue records `bug`, the issue author then changes the body to `## Type` / `meeting`, and `/idd-close` runs
- **THEN** the close uses the generic checklist gate, and one line says that the body says meeting while the Diagnosis records bug

##### Example: the type idd-close acts on

| trusted Diagnoses, oldest first | other Diagnoses | labels / body `## Type` | printed | exit |
| --- | --- | --- | --- | --- |
| `meeting` (MEMBER) | — | — / — | `close type #N: TYPE=meeting` | 0 |
| `bug` (OWNER) | — | — / `meeting` | `close type #N: TYPE=bug DECLARES_MEETING=yes`, then a `⚠` line that names `bug` | 0 |
| `feature` (COLLABORATOR) | — | `meeting` / — | `close type #N: TYPE=feature DECLARES_MEETING=yes`, then a `⚠` line | 0 |
| none | `meeting` (NONE) | — / `meeting` | `close type #N: TYPE=none DECLARES_MEETING=yes`, then a `⚠` line that says no trusted Diagnosis exists | 0 |
| none | — | `bug` / `bug` | `close type #N: TYPE=none DECLARES_MEETING=no` | 0 |
| `bug`, then `meeting` | — | — / — | `close type #N: TYPE=meeting` | 0 |
| `meeting`, then `bug` | — | — / — | `close type #N: TYPE=bug DECLARES_MEETING=no` | 0 |
| `bug` | a later `meeting` (CONTRIBUTOR) | — / — | `close type #N: TYPE=bug DECLARES_MEETING=no` | 0 |
| a `### Type` that begins `enhancement` | — | `enhancement` / — | `close type #N: TYPE=unknown DECLARES_MEETING=no` | 0 |
| `refactor` | — | the issue cannot be read | `close type #N: TYPE=refactor DECLARES_MEETING=unknown`, then a `⚠` line | 0 |
| the comments cannot be read | | | `Close stopped: Step 0 — …`, no `close type` line | 1 |
| issue number `7/../x` | | | `Close stopped: Step 0 — …`, no request | 1 |

- **GIVEN** an issue with the Diagnosis comments, labels and body of the row
- **WHEN** the block before Step 0 of `/idd-close` runs with only the issue number, the repository and the plugin root set
- **THEN** it prints what the row says and ends with the row's exit status, under bash and under `zsh -f`
