## MODIFIED Requirements

### Requirement: verbatim-preserve SHALL cover only original-source quotations and third-party content

The `verbatim-preserve` category SHALL cover exactly two kinds of content: (1) blockquote runs that quote original source text, identified by a line within the run containing one of exactly seven labels — `Original text`, `**Original` (the decision template's `**Original**` and every bold label that starts with Original), `**Point ` (the reply template's quotation of a reviewer), `**原始`, `**原文`, `(verbatim)` or `（逐字）`; the list is closed and SHALL NOT be extended by analogy, and a label outside the run does not count — and (2) comments and issue bodies authored by anyone other than `OWNER`, a bot, or the authenticated `gh` user. A bot's comment is outside `verbatim-preserve`, but it is still a third party's words, so `in-place-correction` SHALL NOT rewrite it. Issue-body prose in an issue opened by the authenticated `gh` user — interpretation paragraphs, Expected, Actual, Impact, including text an IDD skill wrote there — SHALL NOT be `verbatim-preserve`; it SHALL be correctable through `in-place-correction`. For `in-place-correction` a narrower rule applies on top of (2): only content by the authenticated `gh` user is correctable, so an issue body opened by anyone else — the OWNER's included when someone else runs it — is not. Attributing a whole issue body to the person who opened it is an approximation, accepted by the user on 2026-10-17: text a maintainer or an IDD skill later wrote into someone else's issue body is not correctable in place (it is answered with `/idd-comment --type correction`), and text a collaborator wrote into the user's own issue body is.

#### Scenario: Interpretation paragraph is correctable

- **WHEN** the plain-language interpretation under `## Problem` is confirmed wrong and the `Original text` blockquote above it is unchanged in the replacement
- **THEN** `/idd-edit issue:<N> --correct --section "## Problem"` SHALL be accepted

#### Scenario: Original quotation is not correctable

- **WHEN** a replacement for `## Problem` alters the `Original text` blockquote
- **THEN** the correction SHALL be refused as `verbatim-preserve`

##### Example: the seven verbatim labels

Each row is a blockquote run in a section the invoking user wrote; the correction drops the run.

| A line of the run holds | The run is `verbatim-preserve` | The correction |
| --- | --- | --- |
| `**Original text**:` | yes | refused |
| `**Original**:` | yes | refused |
| `**Original observation**:` | yes | refused |
| `**Point 1**（review）：` | yes | refused |
| `**原始需求（逐字）**：` | yes | refused |
| `**原文（使用者回饋）**：` | yes | refused |
| `**User clarification (verbatim)**:` | yes | refused |
| `使用者的話（逐字）：` | yes | refused |
| `**Quoted residue**:` | no | accepted |
| `copied verbatim from the log:` | no | accepted |
| `原文如下：` | no | accepted |
