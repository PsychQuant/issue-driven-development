## MODIFIED Requirements

### Requirement: Dual pre-flight at delegation sites

Each delegation site SHALL verify, before delegating: (1) the `superpowers` plugin is present — in a directory the caller declared in `IDD_PLUGIN_DIRS`, or else in the local plugin cache — and (2) the target skill exists by name within the copy that was found. On either failure the invoking skill SHALL abort with an error message containing the one-step install command `claude plugin install superpowers@claude-plugins-official`. The invoking skill SHALL NOT fall back to built-in equivalent process descriptions and SHALL NOT silently degrade. The sole documented exception is the audited operator override `IDD_SKIP_PLUGIN_CHECK=1`, which prints a stderr warning and exits 0 — an explicit, logged operator action, not a silent degrade (R2 verify reconciliation).

The check is `scripts/check-plugin-presence.sh`; it serves every plugin it is asked about (`check-ralph-loop.sh` included), and the rules below hold for all of them. `IDD_PLUGIN_DIRS` declares plugins the caller loaded from a path (`claude --plugin-dir`, the Agent SDK's `plugins=[{"type": "local", "path": ...}]`), which are not in the plugin cache:

- The value is entries separated by `:`; empty entries are skipped. Each entry is exactly one of two shapes: a plugin root, which has its own `.claude-plugin/plugin.json` and whose subdirectories are not looked at; or a folder of plugins, which has no `.claude-plugin/plugin.json` of its own and whose immediate subdirectories that have one are plugins, read in name order.
- A plugin counts when its `plugin.json` is a JSON object whose `name` is a string equal to the plugin name asked for. Nothing else is compared; the marketplace argument is not. The first entry, in declared order, that holds the plugin decides.
- An entry does not count for exactly these reasons and no other, and none may be added by analogy: it is not an absolute path; it contains a line break; it does not exist; it is not a directory; it is a folder whose contents cannot be listed; it holds no `plugin.json`, itself or in a subdirectory; its `plugin.json` cannot be read, is not valid JSON, or is not an object with a string `name`; the name is a different one.
- When a declared entry holds the plugin, the check SHALL print one stderr line naming that directory, SHALL NOT consult the plugin cache or the enabled state, and with a skill argument SHALL look for `skills/<skill>/SKILL.md` in that directory only (exit 1 when it is missing there, whatever the cache holds).
- When no declared entry holds the plugin, the plugin cache is checked as before, with one stderr line saying so; when the cache does not hold it either, the not-found message SHALL list every declared location checked, each with its reason.
- Parsing the declaration is done by `scripts/plugin-dirs.py`. When `python3` is not on PATH, or the helper fails, no declared entry counts (fail closed); a stderr line says so and the plugin cache is still checked.
- When `IDD_PLUGIN_DIRS` is unset or empty, the check's stdout, stderr and exit status SHALL be byte-identical to the check before this variable existed. The exit statuses stay 0 (present), 1 (missing), 2 (usage error), 3 (installed but disabled).

A declared directory is trusted as the filesystem cache is: it counts whether or not the session really loaded it. This grants nothing beyond `IDD_SKIP_PLUGIN_CHECK=1`, and the stderr line leaves an audit trail.

#### Scenario: Plugin absent triggers fail-fast

- **WHEN** `idd-implement` reaches the TDD delegation site and the `superpowers` plugin is neither in a declared directory nor in the plugin cache
- **THEN** the skill aborts and the error message contains the literal install command

#### Scenario: Plugin present but target skill renamed upstream

- **WHEN** the `superpowers` plugin is present but a target skill name is not found in the copy that was found
- **THEN** the skill aborts and the error message names the missing skill; no built-in fallback executes

#### Scenario: Plugin loaded from a path

- **WHEN** the session loaded `superpowers` with `claude --plugin-dir` and the caller declared that directory in `IDD_PLUGIN_DIRS`, while the plugin cache holds no copy, or a disabled or older one
- **THEN** the pre-flight passes on the declared copy, stderr names the directory, and the skill check looks in that directory

##### Example: a plugin loaded from a declared directory

| `IDD_PLUGIN_DIRS` | plugin cache | arguments | exit | stderr contains |
| --- | --- | --- | --- | --- |
| `<D>/sp` (`name` is `superpowers`) | empty | `claude-plugins-official superpowers` | 0 | `IDD_PLUGIN_DIRS` and `<D>/sp` |
| `<D>/plugins` (subdirectory `superpowers/` holds the plugin) | empty | `claude-plugins-official superpowers` | 0 | `<D>/plugins/superpowers` |
| `<D>/one:<D>/two` (only `two` is `superpowers`) | empty | `claude-plugins-official superpowers` | 0 | |
| `<D>/sp` | empty | `some-other-marketplace superpowers` | 0 | |
| `<D>/sp` | a copy, disabled in `claude plugin list` | `claude-plugins-official superpowers` | 0 | no `DISABLED` |
| `<D>/with space/sp` (has the skill) | empty | `claude-plugins-official superpowers systematic-debugging` | 0 | |
| `<D>` (subdirectory `ralph-loop/`), through `check-ralph-loop.sh` | empty | (none) | 0 | |

##### Example: the declared copy decides the skill check

| declared copy has the skill | cache copy has the skill | exit | stderr contains |
| --- | --- | --- | --- |
| yes | no copy | 0 | |
| no | yes | 1 | `<D>/sp/skills/systematic-debugging/SKILL.md` and the install command |
| yes | no | 0 | |

##### Example: a declared entry that does not count

`IDD_PLUGIN_DIRS` is `rel/sp:<D>/missing:<D>/wrong:<D>/empty:<D>/broken:<D>/noname`, the plugin cache is empty, the arguments are `claude-plugins-official superpowers`: exit 1, the install command, the searched cache path, and one line per entry:

| entry | line |
| --- | --- |
| `rel/sp` | `rel/sp: not an absolute path` |
| `<D>/missing` | `<D>/missing: does not exist` |
| `<D>/wrong` (`name` is `not-superpowers`) | `<D>/wrong: plugin.json names 'not-superpowers'` |
| `<D>/empty` (no `plugin.json` anywhere) | `<D>/empty: no plugin.json here or in its subdirectories` |
| `<D>/broken` (truncated JSON) | `<D>/broken: plugin.json is not valid JSON` |
| `<D>/noname` (`"name": 7`) | `<D>/noname: plugin.json has no string "name"` |

`IDD_PLUGIN_DIRS=":"` exits 1 and reports that there is no entry. `<D>/wrong` with a copy in the plugin cache exits 0 through the cache and says `using the plugin cache`.

#### Scenario: No declaration leaves the check unchanged

- **WHEN** `IDD_PLUGIN_DIRS` is unset or empty
- **THEN** every output and exit status is the one the check gave before the variable existed

##### Example: no declaration leaves the check unchanged

| `IDD_PLUGIN_DIRS` | plugin cache | exit | stderr |
| --- | --- | --- | --- |
| empty | empty | 1 | exactly the earlier not-found message, starting `✗ superpowers plugin not found.` |
| unset | empty | 1 | the same bytes as with the empty value |
| empty | an enabled copy | 0 | nothing |

#### Scenario: python3 is missing

- **WHEN** `IDD_PLUGIN_DIRS` is set and `python3` is not on PATH
- **THEN** no declared entry counts, stderr says the declaration was not read, and the plugin cache is still checked

##### Example: python3 is missing

| declared copy | cache copy | exit | stderr contains |
| --- | --- | --- | --- |
| yes | none | 1 | `python3 is not on PATH` |
| yes | yes | 0 | |
