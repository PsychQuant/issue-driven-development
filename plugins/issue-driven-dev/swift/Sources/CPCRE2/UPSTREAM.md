# PCRE2 10.50

- Source: `pcre2-10.50.tar.gz` of <https://github.com/PCRE2Project/pcre2/releases/tag/pcre2-10.50>
- SHA-256 of the archive: `6b82c13aec938cc8187e31d067277160ebd2262524c3ecd2dbf392511d623e4d`
- Licence: `LICENCE.md`, unchanged

The files are copies without a change. Three have the name that `NON-AUTOTOOLS-BUILD.md` of the archive asks for:

| Here | In the archive |
| --- | --- |
| `config.h` | `src/config.h.generic` |
| `include/pcre2.h` | `src/pcre2.h.generic` |
| `pcre2_chartables.c` | `src/pcre2_chartables.c.dist` |

Ours are `include/CPCRE2.h` and `include/module.modulemap`. The settings are in `Package.swift`: 8-bit code units, Unicode,
no JIT. Left out are the JIT compiler (`pcre2_jit_*`), the POSIX wrapper, `pcre2test` and `pcre2grep`.

To update: replace the files from the new archive, change this page, run `swift test`, and release a new executable.
