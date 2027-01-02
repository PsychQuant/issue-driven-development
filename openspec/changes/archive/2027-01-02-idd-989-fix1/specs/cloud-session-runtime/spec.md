## RENAMED Requirements

- FROM: ### Requirement: The short API key prefix starts outside an English word
  TO: ### Requirement: The short API key prefix counts in three forms

## MODIFIED Requirements

### Requirement: The short API key prefix counts in three forms

In both cloud scans (`idd_cloud_secret_scan` and `idd_cloud_privacy_scan`) the prefix `sk-` SHALL count as the start of an API key in these three forms, and in no other:

1. at the start of a line or behind a byte that is no ASCII vowel letter, with eight or more key characters behind it (ASCII letters, digits, `_` and `-`);
2. behind any byte, with the word of a known vendor (`ant`, `proj`, `svcacct`, `admin`, `or-v1` or `lf`), a hyphen and 32 or more key characters behind it;
3. behind any byte, with 24 or more ASCII letters and digits in a row anywhere in the key characters behind it, so also behind the word of a vendor that form 2 does not name.

Both scans, and the commit check when it collects the added lines, SHALL read bytes in every locale: neither a byte that is no valid character nor a NUL byte SHALL hide a line. Both scans SHALL go on looking on the same line, also behind an ordinary word that holds the prefix. The other patterns of the two scans SHALL keep their text.

Three limits are known:

- A key that stands right behind a vowel letter and has neither of the two long forms passes, for example one behind an encoded line break (`%0A`) that has no 24 letters and digits in a row and no word of form 2.
- An ordinary compound is held when a consonant stands before the prefix, or when it has one of the two long forms, for example `task`, a hyphen and a hexadecimal number of 32 digits, also with another word between them, or a long branch name with `admin` as its second word.
- A full-width space (U+3000), like other white space outside ASCII, does not end a URL or a home path: a URL with a port, such a space and an `@` are held as a URL with a password when neither a slash nor an ASCII space stands between them.

A line that the second or the third limit holds is not sent, and it can be reworded.

#### Scenario: a template describes a risk

- **WHEN** a line holds a compound whose first word ends in the two letters of the prefix, as risk, task, disk, desk, kiosk and asterisk do, and the compound has neither of the two long forms
- **THEN** neither scan treats it as a credential

##### Example: a key prefix inside an English word

| Input | Both scans |
| --- | --- |
| The planning or diagnosis template about changes that carry a risk | No match, exit 0 |
| Such a compound in a list, in a long branch name, with `proj`, `admin` or `or` as its second word, or with a second word of 20 letters | No match, exit 0 |
| The template on line one and an API key on line two, alone, after punctuation, after Chinese text or behind a literal `\n` | Only line two, exit 1 |
| The template and a separate API key or GitHub token on line two | Only line two, exit 1 |
| A file that cannot be read | Error, exit 2 |

#### Scenario: a key stands right behind other text

- **WHEN** an API key in one of the two long forms follows other text without a separator
- **THEN** both scans print that line, in the C locale and in a UTF-8 locale

##### Example: what may stand right before a key

| Right before the key | Both scans, in both locales |
| --- | --- |
| A literal `\n`, `\t` or `\r\n` | The line, exit 1 |
| The color code of a terminal | The line, exit 1 |
| An encoded sign: `%3D`, `\u003d`, `\x3A`, `\u003a` or `%0A` | The line, exit 1 |
| A name that ends in a consonant, and one that ends in a vowel | The line, exit 1 |
| A byte that is no valid UTF-8 | The line, exit 1 |

##### Example: the lengths of the two long forms

| Behind a vowel letter and the prefix | Result |
| --- | --- |
| Each of the six vendor words, a hyphen and 32 characters | Held |
| The same with 31 characters, and no 24 letters and digits in a row | Passes |
| 24 letters and digits in a row | Held |
| 23 letters and digits in a row, or 32 characters with hyphens and no vendor word | Passes |
| A word that form 2 does not name, a hyphen and 24 letters and digits in a row, alone or with more of the key behind them | Held |
| The same with 23 letters and digits in a row | Passes |

##### Example: a key in a file with bytes that are no text

| The commits add | The commit check |
| --- | --- |
| A key behind a byte that is no valid UTF-8, read in the C locale and in a UTF-8 locale | `doubt: secret:` with that line, exit 1 |
| A file with a NUL byte after its first 8000 bytes, and a key in the next file | `doubt: secret:` with the line of the key, exit 1 |

#### Scenario: the gate scans both commits and pull requests

- **WHEN** the templates occur in a commit message, an added line, the pull request title and its body
- **THEN** the text alone does not hold the session
- **AND** a separate key in any one of those four places still stops publication

##### Example: a key and ordinary prose at the publish gate

| Input | Exit | Session hold | Branch |
| --- | --- | --- | --- |
| Ordinary prose in all four places | 0 | none | pushed to the fixture origin |
| One key mixed into any one place | 3 | security | withheld at the tip, no push |
| A key in an added line that is no valid UTF-8, in a UTF-8 locale | 3, and the line is shown | security | withheld at the tip, no push |

#### Scenario: a comment is posted

- **WHEN** `gh-egress.sh` is to post a comment in a cloud session
- **THEN** ordinary prose is posted, and a text with a key is refused

##### Example: a key and ordinary prose in a comment

| Comment | Exit | Posted |
| --- | --- | --- |
| The planning template | 0 | yes, and no session hold is written |
| The same with a key behind a literal `\n` | 16 | no |
