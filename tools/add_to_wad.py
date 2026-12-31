#!/usr/bin/env python3
# MIT License
#
# Copyright (c) 2026 Kevin Thomas
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.
#
#
# Author:  Kevin Thomas
# Email:   kevin@mytechnotalent.com
# File:    add_to_wad.py
# Desc:    Copy a WAD file and add own sounds or music to the copy.
# Created: 2026
r"""Copy a WAD file and add own sounds or music to the copy.

Each file of a folder becomes one entry of the new WAD. The name of the file is
the name of the entry, so ``DSPISTOL.wav`` replaces the sound of the pistol.

    python tools/add_to_wad.py game.wad my_sounds my_game.wad

The first WAD is only read. An existing WAD is never overwritten.

See Also:
--------
* ``HOWTO.md`` -- explains the whole way from a sound to the game.
"""

from __future__ import annotations

import struct
import sys
from pathlib import Path

# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

#: Header of a WAD: mark, number of entries, place of the list.
HEADER = struct.Struct("<4sii")
#: One entry of the list: place, size, name.
ENTRY = struct.Struct("<ii8s")
#: Longest name of an entry.
MAX_NAME = 8

#: Name and contents of one entry.
Lump = tuple[bytes, bytes]


class WadError(Exception):
    """A file that can't be used."""


# ---------------------------------------------------------------------------
# WAD files
# ---------------------------------------------------------------------------


def read_wad(path: Path) -> list[Lump]:
    """Read all entries of a WAD file.

    Args:
        path: The WAD file.

    Returns:
        Name and contents of each entry, in their order.

    Raises:
        WadError: If the file is not a WAD.
    """
    data = path.read_bytes()
    if data[:4] not in (b"PWAD", b"IWAD"):
        raise WadError(f"{path} is not a WAD file")
    _, count, start = HEADER.unpack_from(data)
    entries = [ENTRY.unpack_from(data, start + number * ENTRY.size) for number in range(count)]
    return [(name.rstrip(b"\0"), data[place : place + size]) for place, size, name in entries]


def read_folder(folder: Path) -> list[Lump]:
    """Read all files of a folder as entries.

    Args:
        folder: Folder with sounds or music.

    Returns:
        Name and contents of each file.

    Raises:
        WadError: If there is no file or a name is too long.
    """
    files = [path for path in sorted(folder.glob("*")) if path.is_file()]
    if not files:
        raise WadError(f"no files in {folder}")
    if wrong := [path.name for path in files if len(path.stem) > MAX_NAME]:
        raise WadError(f"names with more than {MAX_NAME} letters: {', '.join(wrong)}")
    return [(path.stem.upper().encode("ascii"), path.read_bytes()) for path in files]


def write_wad(path: Path, lumps: list[Lump]) -> None:
    """Write a new WAD file.

    Args:
        path: The new file.
        lumps: Name and contents of each entry.
    """
    place, table = HEADER.size, b""
    for name, data in lumps:
        table += ENTRY.pack(place, len(data), name)
        place += len(data)
    contents = b"".join(data for _, data in lumps)
    path.write_bytes(HEADER.pack(b"PWAD", len(lumps), place) + contents + table)


# ---------------------------------------------------------------------------
# Program
# ---------------------------------------------------------------------------


def add_folder(source: Path, folder: Path, target: Path) -> list[Lump]:
    """Copy a WAD and add the files of a folder.

    Args:
        source: WAD that is copied.
        folder: Folder with the new files.
        target: The new WAD.

    Returns:
        The entries that were added.

    Raises:
        WadError: If the new WAD exists already.
    """
    if target.exists():
        raise WadError(f"{target} exists already, choose another name")
    added = read_folder(folder)
    names = {name for name, _ in added}
    write_wad(target, [lump for lump in read_wad(source) if lump[0] not in names] + added)
    return added


def main(argv: list[str] | None = None) -> int:
    """Make the new WAD.

    Args:
        argv: Old WAD, folder and new WAD, or None for the command line.

    Returns:
        Exit code, 0 for success.
    """
    source, folder, target = (Path(text) for text in argv or sys.argv[1:])
    try:
        added = add_folder(source, folder, target)
    except (WadError, OSError, UnicodeEncodeError) as error:
        print(f"Error: {error}")
        return 1
    print(f"Made: {target} with {', '.join(name.decode() for name, _ in added)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
