## ADDED Requirements

### Requirement: The wrapper checks titles and bodies for home paths of Linux and Windows

In a session that is not a cloud session, `gh-egress.sh` SHALL look for absolute home paths of Linux and Windows in every title and body it scans, for every verb including `check`, and a finding SHALL have the result an email address has: at `enforce` the call is refused with exit 10, nothing is sent, and each finding is named; at `warn` and at `light` the call goes on and one warning on stderr names each finding. `--email-attested` SHALL name home paths too, in the same way. When the check itself cannot run the wrapper SHALL refuse with exit 12. In a cloud session this check SHALL NOT run.

A finding is the path up to and with the account name, and there are two forms:

1. `/home/<name>` at the start of an absolute path. It does not count directly after an ASCII letter or digit or one of `_ . ~ $ } / ) ] % @ #`: there it is part of a web address, a folder inside a project, a path below a variable, or an import alias. Directly after `file://`, the compiler options `-I` and `-L`, `=@` (a file that curl sends), or the `\n`, `\r` or `\t` of an escaped log line it does count
2. `<drive>:\Users\<name>` in any letter case, with one or more backslashes at each place, since JSON doubles them. It is named with single ones

An account name starts with an ASCII letter, a digit or `_`, so a placeholder in its place is not a finding. Accounts that are not findings, in any letter case, are a closed list, not extended by likeness; they belong to a CI service, a container image or the system and not to a person: `user`, `runner`, `vsts`, `circleci`, `travis`, `gitlab-runner`, `jenkins`, `vscode`, `codespace`, `gitpod`, `node`, `jovyan`, `linuxbrew`, `public`, `default`, `runneradmin`, `vssadministrator`, `containeradministrator`, `containeruser`.

The macOS form `/Users/<name>` is not part of this requirement: capability `privacy-scrubbing-gate` has it refused at every level, whatever the account. Not found, and left to the self-review: a home directory in another place, such as `/var/home/<name>`; a Linux home path that WSL writes with backslashes; a path after the host of an `ssh://` address; an account name that starts with a letter outside ASCII.

#### Scenario: A log line with a home path goes to a repository the user cannot write to

- **WHEN** `gh-egress.sh comment` runs with `--scrub-attested enforce` and a body that holds the path of a log file below a person's Linux home directory
- **THEN** it exits 10, nothing is sent, and the message names the path up to the account name and `--email-attested`

##### Example: what the identifier net does with a home path

| Session | Level | Text | `--email-attested` | Result |
| --- | --- | --- | --- | --- |
| local | enforce | `/home/<name>/x.log` with a person's account name, in the body | — | exit 10, nothing sent, the path up to the account name named |
| local | enforce | `C:\Users\<name>\x.log`, also with doubled backslashes and as `c:\users\<name>` | — | exit 10; named with single backslashes |
| local | warn, light | a Linux and a Windows home path | — | sent; one warning naming both |
| local | enforce | a Linux home path in the title, in a body file, with `check`, in the body of `pr-create` | — | exit 10 |
| local | enforce | a Linux home path directly after Chinese text, a backtick, `(`, `"`, `=`, `:`, `**`, `>`, `file://`, `-I`, `-L`, `=@`, or an escaped `\n`, `\r` or `\t` | — | exit 10 |
| local | enforce | `<name>`, `$USER`, `{user}` or `...` in the place of the Linux account name; `<name>` or `%USERNAME%` in the place of the Windows one | — | sent; no warning |
| local | enforce | a `/home` folder in a web address, after a port, below `src/pages`, `.`, `@` or `$ROOT`, or directly after any other character that item 1 excludes; `App\Users\Controller` | — | sent; no warning |
| local | enforce | a home path of each account of the closed list, on Linux and on Windows; one of them at the end of a sentence | — | sent; no warning |
| local | enforce | a home path of the account `runner2` | — | exit 10 |
| local | enforce | one home path | that path | sent; the flag does not reach gh |
| local | enforce | two home paths | one of them, in another letter case | exit 10; only the other one is named |
| local | warn, light | a macOS home path, also of an account of the closed list | that path | exit 10, as before |
| cloud | enforce | a Linux home path | — | exit 16, as before |
