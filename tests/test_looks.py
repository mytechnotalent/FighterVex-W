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
# Author:  Kevin Thomas
# Email:   kevin@mytechnotalent.com
# File:    test_looks.py
# Desc:    Check that textures move and switches change as the WAD files say.
# Created: 2026
"""Check that textures move and switches change as the WAD files say.

    python -m unittest discover tests     # after build.ps1

See Also:
--------
* ``looks_dump.c`` -- the program that calls the engine.
"""

from __future__ import annotations

import struct
import subprocess
import tempfile
import unittest
from pathlib import Path

from engine_build import link_program
from test_engine import FREEDOOM, ROOT

# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

#: WAD with the textures and both lists.
OTEX = ROOT / "wads" / "otex.wad"
#: Modules of the engine that the test program needs.
MODULES = ("wad", "textures", "looks")
#: Size of an entry in ANIMATED and in SWITCHES.
MOVE_BYTES, SWITCH_BYTES = 23, 20


def clean(name: bytes) -> str:
    """Read a name.

    Args:
        name: Bytes with zeros at the end.

    Returns:
        The name.
    """
    return name.split(b"\0")[0].decode("latin-1")


def read_lumps(path: Path) -> list[tuple[str, bytes]]:
    """Read a WAD file.

    Args:
        path: Path of the file.

    Returns:
        Names and contents.
    """
    data = path.read_bytes()
    count, start = struct.unpack("<ii", data[4:12])
    entries = [struct.unpack("<ii8s", data[start + 16 * i : start + 16 * i + 16]) for i in range(count)]
    return [(clean(name), data[place : place + size]) for place, size, name in entries]


def read_walls(lump: bytes) -> list[str]:
    """Read the names of all wall textures in their order.

    Args:
        lump: Contents of TEXTURE1 or TEXTURE2.

    Returns:
        The names.
    """
    places = struct.unpack_from(f"<{struct.unpack('<i', lump[:4])[0]}i", lump, 4)
    return [clean(lump[place : place + 8]) for place in places]


def write_lists(moves: bytes, switches: bytes) -> bytes:
    """Write a WAD file with both lists.

    Args:
        moves: Contents of ANIMATED.
        switches: Contents of SWITCHES.

    Returns:
        Contents of the file.
    """
    table = struct.pack("<ii8s", 12, len(moves), b"ANIMATED")
    table += struct.pack("<ii8s", 12 + len(moves), len(switches), b"SWITCHES")
    return struct.pack("<4sii", b"PWAD", 2, 12 + len(moves) + len(switches)) + moves + switches + table


class LooksTest(unittest.TestCase):
    """Test textures that change.

    Attributes:
        folder: Temporary folder with the test program and its files.
        lumps: Contents of both WAD files. OTEX replaces what Freedoom has.
        orders: Names of walls and of floors, in the order of the files.
    """

    folder: Path
    lumps: dict[str, bytes]
    orders: dict[str, list[str]]

    @classmethod
    def setUpClass(cls) -> None:
        """Link the test program and read the WAD files."""
        temporary = tempfile.TemporaryDirectory()
        cls.addClassCleanup(temporary.cleanup)
        cls.folder = Path(temporary.name)
        cls.build()
        entries = read_lumps(FREEDOOM) + read_lumps(OTEX)
        cls.lumps = dict(entries)
        walls = read_walls(cls.lumps["TEXTURE1"]) + read_walls(cls.lumps["TEXTURE2"])
        cls.orders = {"W": walls, "F": [name for name, data in entries if len(data) == 4096]}

    @classmethod
    def build(cls) -> None:
        """Link the test program with the assembler modules."""
        link_program(cls.folder / "looks.exe", "looks_dump.c", MODULES)

    def look(self, words: list[str], pack: Path = OTEX) -> dict[str, dict[str, list[str]]]:
        """Load textures.

        Args:
            words: W for a wall or F for a floor, and the name.
            pack: WAD file with both lists.

        Returns:
            Printed lines by their kind and by the name of the texture.
        """
        command = [self.folder / "looks.exe", FREEDOOM, pack, *words]
        text = subprocess.run(command, capture_output=True, text=True, check=True).stdout
        rows = [line.split("|") for line in text.splitlines()]
        return {kind: {row[1]: row[2:] for row in rows if row[0] == kind} for kind in ("look", "shown")}

    def animations(self) -> dict[str, list[str]]:
        """Read ANIMATED without the engine.

        Returns:
            All pictures of each animation by W or F and the name of the first one.
        """
        data, result = self.lumps["ANIMATED"], {}
        for i in range(0, len(data) - MOVE_BYTES + 1, MOVE_BYTES):
            kind, last, first = "FW"[data[i] & 1], clean(data[i + 1 : i + 10]), clean(data[i + 10 : i + 19])
            order = self.orders[kind]
            if first in order and last in order:
                result[kind + first] = order[order.index(first) : order.index(last) + 1]
        return result

    def test_animations(self) -> None:
        """Every animation shows all of its pictures in their order, and begins again."""
        moves = self.animations()
        shown = self.look(list(moves))["shown"]
        self.assertGreater(len(moves), 70)
        for word, names in moves.items():
            self.assertEqual(shown[word[1:]], [*names, names[0]], word)

    def test_middle(self) -> None:
        """A texture from the middle of an animation goes on from there."""
        shown = self.look(["WOCOMPA04"])["shown"]["OCOMPA04"]
        self.assertEqual(shown, [f"OCOMPA0{i}" for i in (4, 5, 6, 7, 8, 1, 2, 3, 4)])

    def test_switches(self) -> None:
        """Both textures of every switch lead to each other."""
        data = self.lumps["SWITCHES"]
        pairs = [(clean(data[i : i + 9]), clean(data[i + 9 : i + 18])) for i in range(0, len(data) - 39, SWITCH_BYTES)]
        pairs = [pair for pair in pairs if set(pair) <= set(self.orders["W"])]
        looks = self.look(["W" + pair[0] for pair in pairs])["look"]
        self.assertGreater(len(pairs), 25)
        for off, on in pairs:
            self.assertEqual([looks[off][4], looks[on][4]], [on, off])

    def test_still(self) -> None:
        """Usual textures and missing ones stand still."""
        looks = self.look(["WOBASEL33", "FOHEXAA01", "WNOTHING", "FNOTHING"])["look"]
        for name, (_, count, _, _, other) in looks.items():
            self.assertEqual([count, other], ["0", ""], name)

    def test_broken(self) -> None:
        """Damaged lists are left out and do not stop the program."""
        good = struct.pack("<B9s9si", 1, b"BFALL4", b"BFALL1", 0)
        for moves in (b"", b"\1", good[:-1], good, struct.pack("<B9s9si", 1, b"BFALL1", b"BFALL4", 8), b"\0" * 230, b"x" * 999):
            for switches in (b"", b"S", b"\1" * 99, b"\0" * 40):
                (self.folder / "lists.wad").write_bytes(write_lists(moves, switches))
                look = self.look(["WBFALL1"], self.folder / "lists.wad")["look"]["BFALL1"]
                self.assertEqual(look[1:3], ["4", "8"] if moves == good else ["0", "0"])


if __name__ == "__main__":
    unittest.main()
