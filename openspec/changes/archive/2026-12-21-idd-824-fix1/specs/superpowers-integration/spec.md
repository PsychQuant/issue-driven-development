## MODIFIED Requirements

### Requirement: A plugin's own files are found where it was loaded from

A skill that needs a directory or the version of another plugin SHALL ask `scripts/plugin-dirs.py locate --plugin <name> --marketplace <marketplace> --min <version>` and SHALL NOT list the plugin cache itself. The command answers with the first directory declared in `IDD_PLUGIN_DIRS` that holds the plugin, and only when none does with the highest `x.y.z` folder of the plugin cache. The version is the folder's name in the cache and `version` of `plugin.json` in a declared directory. The status is one of four, and no other: `ok`; `absent`; `too-old`; `version-unknown`, a declared directory whose `plugin.json` gives no version that is exactly `x.y.z` (`0.7.0-rc.1` and `0.7.0dev` are not), which is not taken for new enough. The cache never stands in for a declared plugin that is too old or has no version: the session runs the declared one.

#### Scenario: perspective-writer loaded from a path without a version

- **GIVEN** `IDD_PLUGIN_DIRS` names a perspective-writer whose `plugin.json` has no `version`
- **WHEN** `idd-comment` writes a reply
- **THEN** the reply is posted without calibration and the reason given is that the version is unknown, not that it is too old

##### Example: what locate answers

| Declared | Plugin cache | Status and source |
| --- | --- | --- |
| nothing | nothing | absent |
| nothing | 0.9.0 and 0.11.0, a folder `latest` | ok, 0.11.0 from the cache |
| at the floor | 0.11.0 | ok, declared |
| below the floor | 0.11.0 | too-old, declared |
| no version, or one that is not exactly `x.y.z` (`main`, `0.7.0-rc.1`, `0.7.0dev`) | 0.11.0 | version-unknown, declared |
| entries without this plugin | 0.11.0 | ok, from the cache |

##### Example: where a plugin's files and version are read

| perspective-writer | Reply |
| --- | --- |
| cache holds 4.9.0, 4.13.1 and 4.2.0 | calibrated |
| cache holds 4.9.0 only | not calibrated, too-old |
| declared at 4.13.0, not in the cache | calibrated |
| declared at 4.12.9, 4.13.1 in the cache | not calibrated, too-old |
| declared without a version | not calibrated, version-unknown |
