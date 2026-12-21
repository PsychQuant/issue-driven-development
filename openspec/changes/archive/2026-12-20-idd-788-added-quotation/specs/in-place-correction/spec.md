## ADDED Requirements

### Requirement: A refusal about quotations says what happened to them

When the verbatim blocks of the replacement are not those of the original region, `check-correction` SHALL exit 6 with one of two messages. When a block of the original is missing from the replacement (dropped, or changed in any byte), the message SHALL say that a quotation is not preserved and SHALL name a missing block. When no block is missing and the replacement holds one the original does not, the message SHALL say that the replacement adds a quotation, SHALL name the added block, and SHALL say where the words go instead: a decision comment, with ordinary text in the section.

#### Scenario: A quotation is added and none is touched

- **GIVEN** a `## Problem` section with one `Original text` quotation
- **WHEN** the replacement keeps that quotation byte for byte and holds a second one
- **THEN** `check-correction` exits 6, the message says a quotation is added and names the second one, and it does not say that a quotation was not preserved

##### Example: a quotation the replacement adds

| Replacement | Message |
| --- | --- |
| the quotation of the section, and a new one | adds a quotation; names the new one; names the decision comment |
| a new quotation in place of the old one | does not preserve a quotation; names the old one |
| a section without a quotation gets one | adds a quotation |
