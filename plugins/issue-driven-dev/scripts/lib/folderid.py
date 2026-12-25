"""folderid.py — is the folder at a path the one that was recorded earlier? (#478, #590, #933)

A helper that made a folder and wants to know it again in a later command records its device and its inode:
[st_dev, st_ino]. The inode is what tells a copy put in its place from the folder itself. It is the folder's number
within its volume and stays for as long as the folder does. The device number does not: the system gives it to a volume
when it mounts it, and on macOS a volume can have another one after a restart (#933).

Two folders looked at in one command are compared by both numbers, where they are looked at; that needs nothing of this.
"""
import os


def recorded(ident, path, beside):
    """True when the folder at `path` is the one recorded as `ident`, [device, inode]: both numbers are the same; or the
    inode is, and the folder is on the volume of `beside`, a folder that the caller expects on the same volume (when it is
    on another one, only both numbers do). Then the volume got another device number, and both show it. An inode means nothing on
    another volume, so a folder of one that is mounted at `path` is not the folder, whatever its inode. False when either
    cannot be read."""
    try:
        s = os.stat(path)
        return s.st_ino == ident[1] and (s.st_dev == ident[0] or s.st_dev == os.stat(beside).st_dev)
    except (OSError, ValueError):
        return False
