## ADDED Requirements

### Requirement: The text the model writes into a pull request of idd-all passes no shell expansion

The block of `idd-all` Phase 5 SHALL take the three texts the model writes, the summary, the related issues and the title, each from a heredoc whose delimiter is quoted, so that the shell runs and replaces nothing in them and the model escapes nothing. The heredoc that puts the values of the run into the body (the issue number, the line of the verify gate, the number of commits) SHALL hold no text for the model to fill in: it takes the summary and the related issues as variables. The same title and the same body SHALL be used on every path that opens or refreshes the pull request: a local run, a cloud session and a rest run.

The three heredocs SHALL NOT stand inside a command substitution: bash 3.2 reads an apostrophe in such a heredoc as an open quote. When one of the texts cannot be written or read back, the block SHALL stop without opening or changing a pull request.

Limit: a line of the text that is exactly the delimiter, `IDD_PR_TEXT`, ends the heredoc there; the block says so.

#### Scenario: The summary of a pull request holds code spans

- **GIVEN** a summary, a line of related issues and a title that hold code spans, `$( )`, `${ }`, quotes and backslashes, written without any escape
- **WHEN** the block of Phase 5 opens the pull request, in a cloud session or locally
- **THEN** nothing in these texts has run, and the pull request holds each of them character for character

##### Example: the text the model writes reaches the pull request as it stands

| Placeholder | What is written there | In the pull request |
| --- | --- | --- |
| the summary | two lines with `` `touch ran1` ``, `"$(touch ran2)"`, `${HOME}`, `$PATH_AXIS`, an apostrophe, `` \`x\` ``, `C:\new` and one open parenthesis | the same two lines; no file `ran1` or `ran2` |
| the related issues | `` #8 `touch ran3` $(touch ran4) `` | the same; no file `ran3` or `ran4` |
| the title | `` Crash in `touch ran5` of $(touch ran6) "x" `` | the same, followed by ` (#7)`; no file `ran5` or `ran6` |
