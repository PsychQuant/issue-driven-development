#!/usr/bin/env python3
"""plugin-dirs.py — find a plugin among the directories the caller declared in IDD_PLUGIN_DIRS (#403).

A plugin loaded with `claude --plugin-dir <path>` or the Agent SDK's plugins=[{"type": "local", "path": ...}]
is not in the plugin cache, and a skill's Bash subprocess cannot read the session's list of loaded plugins.
The caller that loaded them declares the same directories in IDD_PLUGIN_DIRS; check-plugin-presence.sh asks
this helper whether one of them holds the plugin.

Usage:
  plugin-dirs.py find --plugin <name>
  plugin-dirs.py locate --plugin <name> --marketplace <marketplace> --min <version>

`locate` answers for a skill that needs the plugin's own files and a version floor (#824): the directory `find`
gives when IDD_PLUGIN_DIRS is set and holds the plugin, else the highest x.y.z folder of the plugin cache. The
version is the folder's name in the cache and plugin.json's "version" in a declared directory. It prints one JSON
object {"dir", "version", "source", "status", "reason"} and exits 0 for every status; the status is one of four:
ok · absent · too-old · version-unknown (a declared directory whose plugin.json gives no x.y.z version: it is not
taken for new enough). "dir" and "version" are empty when they are not known.

IDD_PLUGIN_DIRS is read from the environment: entries separated by `:`. Each entry is one of exactly two
shapes, and no other:
  1. a plugin root: the entry itself has .claude-plugin/plugin.json. Only that file is read; the entry's
     subdirectories are not looked at.
  2. a folder of plugins: the entry has no .claude-plugin/plugin.json of its own; each immediate
     subdirectory that has one is a plugin, read in name order.
A plugin counts when its plugin.json is a JSON object whose "name" is a string equal to <name>. Nothing else
is compared (a plugin loaded from a path has no marketplace). The first entry, in declared order, that holds
the plugin wins.

An entry does not count, for exactly these reasons and no other: it is not an absolute path; it contains a
line break; it does not exist; it is not a directory; it is a folder whose contents cannot be listed; it holds
no plugin.json (itself or in a subdirectory); its plugin.json cannot be read, is not valid JSON, is not an
object or has no string "name"; the name is a different one. Empty entries (`a::b`, a leading or trailing `:`)
are skipped.

Exit:
  0 — found; stdout is the plugin's directory, one line
  1 — not found; stdout lists every declared location checked, one line each: "<entry>: <reason>"
  2 — usage error (also when IDD_PLUGIN_DIRS is unset or empty: there is nothing to look in)
"""

import json
import os
import re
import sys

MANIFEST = os.path.join(".claude-plugin", "plugin.json")


def shown(path):
    """A path as one printable line: line breaks are written as \\n and \\r."""
    return path.replace("\r", "\\r").replace("\n", "\\n")


def manifest_name(path):
    """(name, None) when the manifest names a plugin, else (None, reason)."""
    try:
        with open(path, "rb") as f:
            raw = f.read()
    except OSError:
        return None, "plugin.json cannot be read"
    try:
        data = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, ValueError, RecursionError):
        return None, "plugin.json is not valid JSON"
    if not isinstance(data, dict) or not isinstance(data.get("name"), str):
        return None, 'plugin.json has no string "name"'
    return data["name"], None


def look(entry, plugin):
    """(directory, None) when the entry holds the plugin, else (None, [report lines])."""
    if not entry.startswith("/"):
        return None, [f"{shown(entry)}: not an absolute path"]
    if "\n" in entry or "\r" in entry:
        return None, [f"{shown(entry)}: contains a line break"]
    if not os.path.exists(entry):
        return None, [f"{entry}: does not exist"]
    if not os.path.isdir(entry):
        return None, [f"{entry}: not a directory"]
    own = os.path.join(entry, MANIFEST)
    if os.path.exists(own):
        name, why = manifest_name(own)
        if why:
            return None, [f"{entry}: {why}"]
        if name != plugin:
            return None, [f"{entry}: plugin.json names '{shown(name)}'"]
        return entry, None
    try:
        children = sorted(os.listdir(entry))
    except OSError:
        return None, [f"{entry}: cannot be listed"]
    lines, seen = [], False
    for child in children:
        sub = os.path.join(entry, child)
        manifest = os.path.join(sub, MANIFEST)
        if not os.path.isdir(sub) or not os.path.exists(manifest):
            continue
        seen = True
        if "\n" in child or "\r" in child:
            lines.append(f"{shown(sub)}: contains a line break")
            continue
        name, why = manifest_name(manifest)
        if why:
            lines.append(f"{sub}: {why}")
        elif name != plugin:
            lines.append(f"{sub}: plugin.json names '{shown(name)}'")
        else:
            return sub, None
    if not seen:
        return None, [f"{entry}: no plugin.json here or in its subdirectories"]
    return None, lines


def declared(plugin):
    """The directory of a declared plugin, or ""."""
    for entry in os.environ.get("IDD_PLUGIN_DIRS", "").split(":"):
        found = look(entry, plugin)[0] if entry else None
        if found:
            return found
    return ""


def parts(version):
    """(x, y, z) of a version that is exactly three numbers, else None."""
    m = re.fullmatch(r"([0-9]+)\.([0-9]+)\.([0-9]+)", version)   # 0.7.0-rc.1 and 0.7.0dev are not x.y.z
    return tuple(int(x) for x in m.groups()) if m else None


def locate(plugin, marketplace, floor):
    root, source, version = declared(plugin), "declared", ""
    if root:
        with open(os.path.join(root, MANIFEST), "rb") as f:
            given = json.loads(f.read().decode("utf-8")).get("version")
        version = given if isinstance(given, str) and parts(given) else ""
    else:
        source = "cache"
        home = os.path.join(os.path.expanduser("~"), ".claude", "plugins", "cache", marketplace, plugin)
        try:
            names = [n for n in os.listdir(home) if re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", n) and os.path.isdir(os.path.join(home, n))]
        except OSError:
            names = []
        if names:
            version = max(names, key=parts)
            root = os.path.join(home, version)
    if not root:
        status, reason = "absent", f"{plugin} is not installed" + (" and no directory of IDD_PLUGIN_DIRS holds it" if os.environ.get("IDD_PLUGIN_DIRS") else "")
    elif not version:
        status, reason = "version-unknown", f"{plugin} is loaded from {shown(root)}, whose plugin.json gives no version x.y.z; {floor} or newer is needed"
    elif parts(version) < parts(floor):
        status, reason = "too-old", f"{plugin} {version} is older than {floor}"
    else:
        status, reason = "ok", ""
    return {"dir": root, "version": version, "source": source if root else "", "status": status, "reason": reason}


def main(argv):
    if len(argv) == 7 and argv[0] == "locate":
        given = dict(zip(argv[1::2], argv[2::2]))
        names = [given.get("--plugin", ""), given.get("--marketplace", "")]
        if all(re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", n) for n in names) and parts(given.get("--min", "")):
            print(json.dumps(locate(*names, given["--min"]), ensure_ascii=False))
            return 0
    if len(argv) != 3 or argv[0] != "find" or argv[1] != "--plugin" or not argv[2]:
        print("usage: plugin-dirs.py find --plugin <name> | locate --plugin <name> --marketplace <marketplace> --min <x.y.z>", file=sys.stderr)
        return 2
    plugin = argv[2]
    value = os.environ.get("IDD_PLUGIN_DIRS", "")
    if not value:
        print("plugin-dirs.py: IDD_PLUGIN_DIRS is not set", file=sys.stderr)
        return 2
    report = []
    for entry in value.split(":"):
        if not entry:
            continue
        found, lines = look(entry, plugin)
        if found:
            print(found)
            return 0
        report.extend(lines)
    if not report:
        report.append(f"'{shown(value)}': no entry (only separators)")
    print("\n".join(report))
    return 1


if __name__ == "__main__":
    try:
        sys.stdout.reconfigure(errors="surrogateescape")
    except (AttributeError, ValueError):
        pass
    sys.exit(main(sys.argv[1:]))
