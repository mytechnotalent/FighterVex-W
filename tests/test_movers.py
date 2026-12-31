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
# File:    test_movers.py
# Desc:    Check that lifts and doors move as in the first Doom games.
# Created: 2026
"""Check that lifts and doors move as in the first Doom games.

    python -m unittest discover tests     # after build.ps1

See Also:
--------
* ``mover_dump.c`` -- the program that calls the engine.
"""

from __future__ import annotations

import subprocess
import tempfile
import unittest
from pathlib import Path

from map_plan import Plan, Room, Rule
from engine_build import link_program

# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

#: Modules of the engine that the test program needs.
MODULES = ("wad", "map", "grid", "movers")
#: How a line is used.
USE, WALK = 0, 1


def make_level(folder: Path, action: int, floor: int, ceiling: int) -> Path:
    """Write three rooms in a row. The one in the middle moves.

    Args:
        folder: Where the file goes.
        action: What the line between the first two rooms does.
        floor: Floor of the middle and the last room.
        ceiling: Ceiling of the room in the middle.

    Returns:
        Path of the file.
    """
    plan, path = Plan(), folder / "movers.wad"
    rooms = [Room(0, 128, 160), Room(floor, ceiling, 160, tag=1), Room(floor, floor + 128, 160)]
    for number, room in enumerate(rooms):
        plan.paint((128 * number, 0, 128 * number + 128, 128), room)
    plan.join(rooms[0], rooms[1], Rule(action, 1))
    path.write_bytes(plan.write("MAP01"))
    return path


class MoverTest(unittest.TestCase):
    """Test lifts and doors.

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
        link_program(cls.folder / "mover.exe", "mover_dump.c", MODULES)

    def run_level(self, level: tuple[int, int, int], how: int = USE, player: int = 20) -> list[list[int]]:
        """Use a line, wait, and use it again after 12 seconds.

        Args:
            level: Action, floor and ceiling for the map.
            how: USE or WALK.
            player: X of the player.

        Returns:
            Second, movement, floor and ceiling, once per second.
        """
        command = [self.folder / "mover.exe", make_level(self.folder, *level), str(how), str(player), "64"]
        text = subprocess.run(command, capture_output=True, text=True, check=True).stdout
        return [[int(value) for value in line.split("|")[1:]] for line in text.splitlines() if line.startswith("state|")]

    def test_lift(self) -> None:
        """A lift goes down, waits, comes back, and works again."""
        for action, how, second in ((62, USE, 116), (88, WALK, 116), (123, USE, 0), (120, WALK, 0)):
            floors = [state[2] for state in self.run_level((action, 256, 384), how)]
            self.assertAlmostEqual(floors[0], second, delta=3)
            self.assertEqual([floors[2], floors[8], floors[11]], [0, 256, 256])
            self.assertLess(floors[12], 256)

    def test_lift_once(self) -> None:
        """A lift of the kind that works once stays up the second time."""
        for action, how in ((21, USE), (10, WALK)):
            floors = [state[2] for state in self.run_level((action, 256, 384), how)]
            self.assertEqual([floors[2], floors[12], floors[14]], [0, 256, 256])

    def test_door(self) -> None:
        """A door opens to 4 units below the ceiling and closes, or stays open."""
        for action, how, end in ((1, USE, 0), (117, USE, 0), (90, WALK, 0), (31, USE, 124), (61, USE, 124), (2, WALK, 124)):
            ceilings = [state[3] for state in self.run_level((action, 0, 0), how)]
            self.assertEqual([ceilings[2], ceilings[11]], [124, end], action)

    def test_player_in_door(self) -> None:
        """A door does not crush a player who stands in it."""
        ceilings = [state[3] for state in self.run_level((1, 0, 0), player=192)]
        self.assertGreaterEqual(min(ceilings[1:]), 56)

    def test_wrong_way(self) -> None:
        """Switches need a hand, and other lines need a walker."""
        for action, how in ((62, WALK), (1, WALK), (88, USE), (90, USE)):
            states = self.run_level((action, 256, 384), how)
            self.assertEqual({tuple(state[1:]) for state in states}, {(0, 256, 384)})


if __name__ == "__main__":
    unittest.main()
