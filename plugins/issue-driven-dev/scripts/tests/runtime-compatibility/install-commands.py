#!/usr/bin/env python3
"""The install commands in the text of the plugin, against the dependencies in plugin.json (#967).

Usage: install-commands.py hints|blocks <plugin.json> <file or folder>...

hints   every `claude plugin install <dependency>@<marketplace>` names the marketplace plugin.json declares, and adds it
        first on the same line unless it is Anthropic's own, which Claude Code adds by itself
blocks  every code block that installs issue-driven-dev adds its marketplace and that of each dependency before that command

One line for each command or block that is wrong, then `checked <n>`. Folders are read for .md, .sh and .py files, without
CHANGELOG.md and without scripts/tests. A marketplace is added by a repository of the same name.
"""
import json
import os
import re
import sys

MINE = 'claude plugin install issue-driven-dev@issue-driven-development'
OFFICIAL = 'claude-plugins-official'
ADD = re.compile(r'claude plugin marketplace add [\w./-]*?([\w-]+)(?=\s|$)', re.M)


def files(paths):
    for path in paths:
        if os.path.isfile(path):
            yield path
            continue
        for top, folders, names in os.walk(path):
            folders[:] = sorted(f for f in folders if not (f == 'tests' and os.path.basename(top) == 'scripts'))
            for name in sorted(names):
                if name.endswith(('.md', '.sh', '.py')) and name != 'CHANGELOG.md':
                    yield os.path.join(top, name)


def main():
    mode, manifest, paths = sys.argv[1], sys.argv[2], sys.argv[3:]
    with open(manifest, encoding='utf-8') as f:
        declared = {d['name']: d['marketplace'] for d in json.load(f)['dependencies']}
    checked = 0
    for path in files(paths):
        with open(path, encoding='utf-8') as f:
            text = f.read()
        if mode == 'hints':
            for m in re.finditer(r'plugin install ([\w-]+)@([\w-]+)', text):
                if m[1] in declared:
                    checked += 1
                    if m[2] != declared[m[1]]:
                        print(f'{path}: {m[1]}@{m[2]}, plugin.json says {declared[m[1]]}')
                    elif m[2] != OFFICIAL and m[2] not in ADD.findall(text[text.rfind('\n', 0, m.start()) + 1:m.start()]):
                        print(f'{path}: {m[1]}@{m[2]}, the command does not add the marketplace')
        else:
            for block in re.findall(r'^```[^\n]*\n(.*?)^```', text, re.M | re.S):
                if MINE not in block:
                    continue
                checked += 1
                added = ADD.findall('\n'.join(re.findall(r'^\s*claude .*', block.split(MINE)[0], re.M)))
                for missing in sorted({'issue-driven-development', *declared.values()} - set(added)):
                    print(f'{path}: the block does not add {missing}')
    print(f'checked {checked}')


main()
