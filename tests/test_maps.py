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
# File:    test_maps.py
# Desc:    Compare the maps of the engine with an independent map reader.
# Created: 2026
r"""Compare the maps of the engine with an independent map reader.

``map_dump.c`` is linked with the real assembler modules. It loads a map, makes
all surfaces and walks around. This program reads the same map with Python and
calculates the area of all floors in another way.

    python -m unittest discover tests     # after build.ps1

See Also:
--------
* ``map_dump.c`` -- the program that calls the engine.
"""

from __future__ import annotations

import struct
import subprocess
import tempfile
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from engine_build import link_program
from test_engine import FREEDOOM, ROOT, make_wad

# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

#: Modules of the engine that the test program needs.
MODULES = ("wad", "map", "grid", "mesh", "body", "trace")
#: Names of the lumps of a map, and the sizes of their entries.
SIZES = {"VERTEXES": 4, "SECTORS": 26, "SIDEDEFS": 30, "LINEDEFS": 14, "THINGS": 10}
#: Corners of a square room, clockwise.
ROOM = ((0, 0), (0, 256), (256, 256), (256, 0))
#: Corners of a room with a low ceiling, a narrow gap and a step at the wall.
LEDGE = ((0, 0), (0, 256), (100, 256), (116, 256), (124, 256), (124, 0), (116, 0), (100, 0))
#: Its lines: start, end, sector on the right, sector on the left or -1.
LEDGE_LINES = (
    (0, 1, 0, -1), (1, 2, 0, -1), (2, 3, 1, -1), (3, 4, 2, -1), (4, 5, 2, -1),
    (5, 6, 2, -1), (6, 7, 1, -1), (7, 0, 0, -1), (2, 7, 0, 1), (3, 6, 1, 2),
)  # fmt: skip
#: Floor and ceiling of its sectors: the low ceiling, the gap, the step.
LEDGE_SECTORS = ((0, 70), (0, 128), (24, 128))

#: Lumps of a map by name.
Map = dict[str, bytes]


def read_lumps(data: bytes) -> list[tuple[str, bytes]]:
    """Read all lumps of a WAD file.

    Args:
        data: Contents of the file.

    Returns:
        Name and contents of each lump.
    """
    count, place = struct.unpack_from("<ii", data, 4)
    entries = struct.iter_unpack("<ii8s", data[place : place + 16 * count])
    return [(e[2].split(b"\0")[0].decode(), data[e[0] : e[0] + e[1]]) for e in entries]


def triangle(points: list[tuple[int, int]], start: int, end: int) -> float:
    """Calculate the signed area between a line and the middle of the map.

    Args:
        points: Vertices of the map.
        start: Number of the first vertex.
        end: Number of the second vertex.

    Returns:
        Area, positive if the line goes clockwise.
    """
    return (points[end][0] * points[start][1] - points[start][0] * points[end][1]) / 2


def floor_area(level: Map) -> float:
    """Calculate the area of all floors from the lines alone.

    Args:
        level: Lumps of the map.

    Returns:
        Area in square map units.
    """
    points = list(struct.iter_unpack("<hh", level["VERTEXES"]))
    sides = len(level["SIDEDEFS"]) // 30
    total = 0.0
    for start, end, front, back in struct.iter_unpack("<HH6xHH", level["LINEDEFS"]):
        inside = (front < sides) - (back < sides)
        total += inside * triangle(points, start, end)
    return total


def make_room() -> Map:
    """Build a map with one square room.

    Returns:
        Lumps of the map.
    """
    return {
        "THINGS": struct.pack("<hhhHH", 128, 128, 90, 1, 7),
        "LINEDEFS": b"".join(struct.pack("<7H", i, (i + 1) % 4, 1, 0, 0, i, 0xFFFF) for i in range(4)),
        "SIDEDEFS": struct.pack("<hh8s8s8sH", 0, 0, b"-", b"-", b"WALL", 0) * 4,
        "VERTEXES": b"".join(struct.pack("<hh", *corner) for corner in ROOM),
        "SECTORS": struct.pack("<hh8s8sHHH", 0, 128, b"FLOOR", b"CEIL", 160, 0, 0),
    }


def make_ledge() -> Map:
    """Build a room where a step follows close to a low ceiling. The start is below the ceiling.

    Returns:
        Lumps of the map.
    """
    lines, sides = b"", b""
    for start, end, *sectors in LEDGE_LINES:
        numbers = [len(sides) // 30 + i if sector >= 0 else 0xFFFF for i, sector in enumerate(sectors)]
        lines += struct.pack("<7H", start, end, 1 if sectors[1] < 0 else 4, 0, 0, *numbers)
        sides += b"".join(struct.pack("<hh8s8s8sH", 0, 0, *[b"WALL"] * 3, i) for i in sectors if i >= 0)
    floors = b"".join(struct.pack("<hh8s8sHHH", *pair, b"FLOOR", b"CEIL", 160, 0, 0) for pair in LEDGE_SECTORS)
    fixed = {"THINGS": struct.pack("<hhhHH", 50, 128, 90, 1, 7), "VERTEXES": struct.pack("<16h", *sum(LEDGE, ()))}
    return fixed | {"LINEDEFS": lines, "SIDEDEFS": sides, "SECTORS": floors}


class MapTest(unittest.TestCase):
    """Test the modules of the engine that load and walk maps.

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
        link_program(cls.folder / "map.exe", "map_dump.c", MODULES)

    def run_map(self, wad: Path, name: str) -> dict[str, list[str]]:
        """Run the test program on one map.

        Args:
            wad: WAD file.
            name: Name of the map.

        Returns:
            Printed values by the first word of the line.
        """
        command = [self.folder / "map.exe", wad, name]
        text = subprocess.run(command, capture_output=True, text=True, check=True).stdout
        return {line.split("|")[0]: line.split("|")[1:] for line in text.splitlines() if "|" in line}

    def run_level(self, level: Map) -> dict[str, list[str]]:
        """Run the test program on a map of this test.

        Args:
            level: Lumps of the map.

        Returns:
            Printed values by the first word of the line.
        """
        path = self.folder / "level.wad"
        path.write_bytes(make_wad([("MAP01", b""), *level.items()]))
        return self.run_map(path, "MAP01")

    def check_level(self, name: str, level: Map, result: dict[str, list[str]]) -> None:
        """Compare one map with its independent reading.

        Args:
            name: Name of the map.
            level: Lumps of the map.
            result: Values of the engine.
        """
        counts = [str(len(level[lump]) // size) for lump, size in SIZES.items()]
        with self.subTest(name):
            self.assertEqual(result["map"], ["1", *counts])
            self.assertAlmostEqual(float(result["floors"][0]) / floor_area(level), 1, places=3)
            self.assertEqual([result["floors"][1], result["sorting"][0], result["walk"][0]], ["0"] * 3)
            shots = [int(value) for value in result["shots"]]
            self.assertGreater(shots[1], 20)
            self.assertLessEqual(shots[2] + shots[3], shots[0] / 100)

    def test_freedoom(self) -> None:
        """All 32 maps load, have whole floors and keep a walker inside."""
        lumps = read_lumps(FREEDOOM.read_bytes())
        places = {name: i for i, (name, _) in enumerate(lumps) if name.startswith("MAP") and name[3:].isdigit()}
        with ThreadPoolExecutor(8) as pool:
            results = pool.map(lambda name: self.run_map(FREEDOOM, name), places)
        for (name, place), result in zip(places.items(), results):
            self.check_level(name, dict(lumps[place + 1 : place + 11]), result)
        self.assertEqual(len(places), 32)

    def test_room(self) -> None:
        """A walker in a square room comes close to the walls, but not through."""
        result = self.run_level(make_room())
        self.assertEqual(result["floors"], ["65536.0", "0"])
        self.assertEqual(result["walk"][0], "0")
        self.assertTrue(112 <= float(result["walk"][1]) <= 160)

    def test_ledge(self) -> None:
        """Nobody climbs a step if the head would be inside of a low ceiling."""
        result = self.run_level(make_ledge())
        self.assertEqual(result["floors"], ["31744.0", "0"])
        self.assertEqual(result["walk"][0], "0")

    def test_broken_links(self) -> None:
        """Maps with numbers that do not exist are refused."""
        for lump, place in (("LINEDEFS", 0), ("LINEDEFS", 2), ("LINEDEFS", 10), ("SIDEDEFS", 28)):
            level = make_room()
            level[lump] = level[lump][:place] + b"\x63\x00" + level[lump][place + 2 :]
            self.assertEqual(self.run_level(level)["map"], ["0"] * 6)

    def test_missing_lumps(self) -> None:
        """Maps without a needed lump, or in the Hexen format, are refused."""
        for lump in SIZES:
            level = make_room()
            del level[lump]
            self.assertEqual(self.run_level(level)["map"], ["0"] * 6)
        self.assertEqual(self.run_level(make_room() | {"BEHAVIOR": b"x"})["map"], ["0"] * 6)


if __name__ == "__main__":
    unittest.main()
