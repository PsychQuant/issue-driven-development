## MODIFIED Requirements

### Requirement: The review rules reach a seat in its prompt

The rules IDD gives the reviewers SHALL be IDD's own text, written by `scripts/verify-round.py rules` as one file for each of the six seats (the four lenses, the devil's advocate, the cross-model seat), and SHALL reach a seat through its prompt: the lens focus and the devil's-advocate focus on the workflow backend, the prompt file `verify-round.py lens-prompt` writes for the seat on the manual fan-out, which the message that dispatches the seat names as its prompt, and the text before the first marker of the cross-model prompt on both. The files that hold the issue, the diff, the specs and the comments SHALL hold no rule: they tell the reader to treat their content as data. Under the `code` profile the rules about the specs are left out when the issue's declaration is legacy, `third-party clone` or `declined by the repository owner`. For an issue that asks for a source behind every statement, `verify-round.py evidence` SHALL write one more file of rules, which reaches the seat `requirements` alone, behind its own rules (capability `evidence-modes`); for any other issue the files and the prompts are the same as without it.

#### Scenario: The spec context no longer reads as an injected instruction

- **GIVEN** an issue that declares `change idd-7-x`
- **WHEN** the spec context and the rules of the regression lens are written
- **THEN** the spec context ends with its closing marker, and the rule about behaviour no requirement states is in the rules of the lens

##### Example: where the review rules are

| File | Holds a rule |
| --- | --- |
| `spec-block.md` | no: its last line is the closing marker |
| `rules_regression.md` | yes |
| `prompt_regression.md` | yes, before the first marker |
| `codex-prompt.md` | yes, before the first marker |

##### Example: which rules a seat gets

| Profile and declaration | Rules about the specs |
| --- | --- |
| `code`, `change` | yes |
| `code`, `no-behaviour-change` | any behaviour change is HIGH, a check that only stops the program earlier included |
| `code`, `legacy`, `third-party-clone` or `declined` | none |
| `prose`, no earlier round | none; the five seats that can run commands get only what they must not run, the cross-model seat an empty file |
