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
# GitHub:  https://github.com/mytechnotalent
# File:    test_engine.py
# Desc:    Compare what the engine reads with an independent WAD reader.
# Created: 2026
r"""Compare what the engine reads with an independent WAD reader.

``wad_dump.c`` is linked with the real assembler modules and prints every lump.
This program reads the same files with Python and compares both. It also makes
broken WAD files, which the engine must refuse without a crash.

    python -m unittest discover tests     # after build.ps1

See Also:
--------
* ``wad_dump.c`` -- the program that calls the engine.
"""

from __future__ import annotations

import struct
import subprocess
import tempfile
import unittest
from pathlib import Path

from engine_build import link_program

# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

#: Folder of the project.
ROOT = Path(__file__).resolve().parent.parent
#: Complete WAD with a free licence.
FREEDOOM = ROOT / "wads" / "freedoom2.wad"
#: Modules of the engine that the test program needs.
MODULES = ("wad", "options", "config")
#: Text that game.cfg gets, with the mark of Notepad and Windows line ends.
CONFIG = b"\xef\xbb\xbf# note = x\r\n title =  My Game  \r\nbase = b.wad\r\nwad=a b.wad\r\nscale = 3\r\n\r\nbad line\r\nmusic = m/t.ogg"
#: Command lines of the editor, and what the engine must understand.
COMMANDS = {
     ("-warp", "7"): "options|MAP07|0|0|0|0|0|0",
     ("-warp", "2", "5", "-skill", "4"): "options|E2M5|4|0|0|0|0|0",
     ("+map", "town", "-nomonsters"): "options|TOWN|0|0|0|0|0|0",
     ("-warp", "1", "2.wad", "-window"): "options|MAP01|0|1|0|0|0|0",
     ("-skill", "3", "-warp"): "options||3|0|0|0|0|0",
     ("-at", "-64.5", "32", "90"): "options||0|0|1|-64.5|32|90",
     ("-at", "1", "2"): "options||0|2|0|0|0|0",
}
#: Markers in a WAD file, and the kind of the lumps behind them.
MARKERS = {"F_START": 1, "FF_START": 1, "TX_START": 2, "HI_START": 3, "S_START": 4, "SS_START": 4}
MARKERS |= dict.fromkeys(("F_END", "FF_END", "TX_END", "HI_END", "S_END", "SS_END"), 0)

#: One lump: name, contents.
Entry = tuple[str, bytes]


def make_wad(entries: list[Entry], magic: bytes = b"PWAD") -> bytes:
    """Build a WAD file.

    Args:
        entries: Lumps of the file.
        magic: First four bytes.

    Returns:
        Contents of the file.
    """
    body, directory = b"", b""
    for name, data in entries:
        directory += struct.pack("<ii8s", 12 + len(body), len(data), name.encode())
        body += data
    return struct.pack("<4sii", magic, len(entries), 12 + len(body)) + body + directory


def expect_lumps(data: bytes, file: int) -> list[str]:
    """Read a WAD file and write its lumps like ``wad_dump.c`` does.

    Args:
        data: Contents of the file.
        file: Number of the file.

    Returns:
        One line for each lump.
    """
    count, place = struct.unpack_from("<ii", data, 4)
    lines, kind = [], 0
    for entry in struct.iter_unpack("<ii8s", data[place : place + 16 * count]):
        name = entry[2].split(b"\0")[0].decode().upper()
        total, kind = sum(data[entry[0] : entry[0] + entry[1]]), MARKERS.get(name, kind)
        lines.append(f"lump|{name}|{entry[1]}|{file}|{kind}|{total}")
    return lines


class EngineTest(unittest.TestCase):
    """Test the modules of the engine that read files.

    Attributes:
        folder: Temporary folder with the test program and its files.
    """

    folder: Path

    @classmethod
    def setUpClass(cls) -> None:
        """Link the test program with the assembler modules."""
        temporary = tempfile.TemporaryDirectory()
        cls.addClassCleanup(temporary.cleanup)
        cls.folder = Path(temporary.name)
        link_program(cls.folder / "dump.exe", "wad_dump.c", MODULES)

    def dump(self, *words: str | Path) -> list[str]:
        """Run the test program.

        Args:
            *words: Words of the command line.

        Returns:
            Printed lines without the messages of raylib.
        """
        result = subprocess.run([self.folder / "dump.exe", *words], capture_output=True, text=True, check=True)
        return [line for line in result.stdout.splitlines() if "|" in line]

    def save(self, name: str, data: bytes) -> Path:
        """Write a file into the temporary folder.

        Args:
            name: File name.
            data: Contents.

        Returns:
            Path of the file.
        """
        path = self.folder / name
        path.write_bytes(data)
        return path

    def refuse(self, data: bytes) -> None:
        """Check that a broken file is refused.

        Args:
            data: Contents of the file.
        """
        lines = self.dump(self.save("broken.wad", data))
        self.assertIn("load|0", lines)
        self.assertFalse([line for line in lines if line.startswith("lump")])

    def test_freedoom(self) -> None:
        """Every lump of Freedoom has the right name, size and contents."""
        lines = self.dump("-iwad", FREEDOOM)
        lumps = [line for line in lines if line.startswith("lump")]
        expected = expect_lumps(FREEDOOM.read_bytes(), 0)
        self.assertEqual(len(lumps), len(expected))
        self.assertEqual([pair for pair in zip(lumps, expected) if pair[0] != pair[1]][:5], [])
        self.assertIn("empty|-1", lines)

    def test_later_file_wins(self) -> None:
        """A map in a second file replaces the one of the main WAD."""
        data = make_wad([("TX_START", b""), ("other", b"abc"), ("TX_END", b""), ("map01", b"")])
        lines = self.dump("-iwad", FREEDOOM, "-file", "", self.save("mine.wad", data))
        count = struct.unpack_from("<i", FREEDOOM.read_bytes(), 4)[0]
        self.assertIn(f"find|{count + 3}|-1", lines)
        self.assertEqual([x for x in lines if x.startswith("lump")][count:], expect_lumps(data, 1))

    def test_lists_of_files(self) -> None:
        """Every file keeps its own list of patches."""
        first = self.save("first.wad", make_wad([("PNAMES", b"a"), ("OTHER", b"")]))
        second = self.save("second.wad", make_wad([("OTHER", b""), ("PNAMES", b"b")]))
        self.assertIn("lists|0|3|-1", self.dump("-iwad", first, "-file", second))

    def test_broken_files(self) -> None:
        """Broken headers are refused."""
        self.refuse(b"")
        self.refuse(b"PWAD")
        self.refuse(b"NOPE" + bytes(20))
        for count, place in ((-1, 12), (1, -1), (1, 12), (0x7FFFFFFF, 12), (0x10000000, 12)):
            self.refuse(struct.pack("<4sii", b"PWAD", count, place))

    def test_lump_outside(self) -> None:
        """A lump that reaches outside of the file becomes empty."""
        for place, size in ((12, 1000), (-1, 1), (1 << 30, 1 << 30), (12, -1)):
            entry = struct.pack("<ii8s", place, size, b"BAD")
            lines = self.dump(self.save("bad.wad", struct.pack("<4sii", b"PWAD", 1, 12) + entry))
            self.assertIn("lump|BAD|0|0|0|0", lines)

    def test_options(self) -> None:
        """All forms of the command line of the editor work."""
        for words, line in COMMANDS.items():
            self.assertEqual(self.dump(*words)[0], line)

    def test_config(self) -> None:
        """Notes, blanks and lines without a value are handled."""
        path = self.save("game.cfg", CONFIG)
        self.addCleanup(path.unlink)
        self.assertEqual(self.dump()[1], "config|My Game|b.wad|a b.wad|3||m/t.ogg|")


if __name__ == "__main__":
    unittest.main()
