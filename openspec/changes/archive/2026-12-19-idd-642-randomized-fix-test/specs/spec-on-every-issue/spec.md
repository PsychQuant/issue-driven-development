## ADDED Requirements

### Requirement: A Blocking fix on input-handling code carries a randomized test

When a verify round's Blocking finding is that some input makes the output malformed, and the fix changes code of one of exactly four kinds — a parser, a generator, a text transform, or a serializer or deserializer; no other kind by resemblance — the fix SHALL carry, besides the test that fails before the fix, a test for which all three hold: (1) its inputs are generated at random from a fixed seed, and a failure prints the seed and the input; (2) the inputs go through the real entry point, not an internal helper; (3) the oracle is a structural property of the output (it parses, paired marks match, counts agree), not a comparison with hand-written expectations. The test SHALL fail on the commit before the fix and pass after it, and the fix round SHALL NOT go back to `idd-verify` before it passes. The new Implementation Complete comment SHALL name the test, the number of cases and the seed. A Blocking finding of another kind is not subject to this requirement, and `idd-verify` runs as before.

No executable check: whether a finding is of this class, and whether the test meets the three conditions, are judged by the model that makes the fix and by the reviewers of the next verify round; the suite `spec-wrapper-contract` checks that the contract's step 7 and `idd-implement` carry the rule.

#### Scenario: a fix to a text transform

- **GIVEN** a Blocking finding that a list label with a nested mark produces unbalanced markup, in a function that inserts markup around labels
- **WHEN** the fix round ends
- **THEN** the branch holds a test that feeds randomly generated lines through the transform's entry point and checks that the marks of the output pair up, and that test fails on the commit before the fix

#### Scenario: a Blocking finding of another kind

- **GIVEN** a Blocking finding that an exit code is wrong
- **WHEN** the fix round ends
- **THEN** the fix carries the test that fails before the fix, and no randomized test is required
