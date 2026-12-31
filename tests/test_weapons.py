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
# File:    test_weapons.py
# Desc:    Compare fire rates, ammunition and pickups with the known rules.
# Created: 2026
r"""Compare fire rates, ammunition and pickups with the known rules.

``weapon_dump.c`` is linked with the real weapon module. Stand-ins replace the
screen, the mouse and the map.

    python -m unittest discover tests     # after build.ps1

See Also:
--------
* ``weapon_dump.c`` -- the program that calls the engine.
"""

from __future__ import annotations

import subprocess
import tempfile
import unittest
from pathlib import Path

from engine_build import link_program

# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

#: Seconds that each trigger is held.
SECONDS = 20
#: Weapons: steps of 1/35 second per shot, bullets, missiles, ammunition, spread to the side, upward.
WEAPONS = (
    (17, 1, 0, 0, 0.09, 0),
    (4, 1, 0, 0, 0.09, 0),
    (14, 1, 0, 1, 0.03, 0.02),
    (37, 7, 0, 1, 0.098, 0.03),
    (55, 20, 0, 2, 0.198, 0.125),
    (4, 1, 0, 1, 0.07, 0.03),
    (20, 0, 1, 1, 0, 0),
    (3, 0, 1, 1, 0, 0),
    (40, 0, 1, 40, 0, 0),
)
#: Highest damage of one bullet or strike.
STRENGTH = (20, 20, 15, 15, 15, 15, 0, 0, 0)
#: Sound, chosen weapon and ammunition after each pickup.
GIFTS = [
    "DSWPNUP|3|50|8|0|0",
    "DSITEMUP|3|50|50|0|0",
    "|3|50|50|0|0",
    "DSITEMUP|3|60|54|1|20",
    "DSITEMUP|3|60|100|1|20",
    "DSWPNUP|1|60|100|1|20",
]
#: Keys and the weapon after each. The first two come before the player owns all.
KEYS = ["3|2", "1|0", "3|3", "3|4", "4|5", "5|6", "6|7", "7|8", "1|0", "1|1", "2|2", "2|2"]


class WeaponTest(unittest.TestCase):
    """Test the weapons of the engine.

    Attributes:
        lines: Printed lines of the test program.
    """

    lines: list[str]

    @classmethod
    def setUpClass(cls) -> None:
        """Link the test program with the weapon module and run it."""
        with tempfile.TemporaryDirectory() as folder:
            program = Path(folder) / "weapon.exe"
            link_program(program, "weapon_dump.c", ("weapons",))
            cls.lines = subprocess.run([program], capture_output=True, text=True, check=True).stdout.splitlines()

    def pick(self, word: str) -> list[str]:
        """Pick the lines of one check.

        Args:
            word: First word of the lines.

        Returns:
            The lines without this word.
        """
        return [line.split("|", 1)[1] for line in self.lines if line.startswith(word + "|")]

    def check_fire(self, line: str) -> None:
        """Compare one weapon with its row in ``WEAPONS``.

        Args:
            line: Printed line without its first word.
        """
        weapon, _, bullets, missiles, used, side, high, noises, damage = map(float, line.split("|"))
        steps, count, flying, need, widest, highest = WEAPONS[int(weapon)]
        shots = (bullets + missiles) / (count + flying)
        self.assertAlmostEqual(shots, SECONDS * 35 / steps, delta=1.1)
        self.assertEqual(used, shots * need)
        self.assertEqual([noises, damage], [shots, bullets * STRENGTH[int(weapon)]])
        self.assertTrue(0.6 * widest <= side <= widest + 0.001)
        self.assertTrue(0.6 * highest <= high <= highest + 0.001)

    def test_fire(self) -> None:
        """Rate, ammunition and spread are right at 20, 60 and 165 frames per second."""
        lines = self.pick("fire")
        self.assertEqual(len(lines), 27)
        for line in lines:
            with self.subTest(line):
                self.check_fire(line)

    def test_pickups(self) -> None:
        """Limits, backpacks and new weapons follow the rules."""
        self.assertEqual(self.pick("give"), GIFTS)

    def test_keys(self) -> None:
        """Number keys choose owned weapons only, and change between two."""
        self.assertEqual(self.pick("key"), KEYS)

    def test_empty(self) -> None:
        """An empty pistol becomes the fist. In the Booth mode it never gets empty."""
        self.assertEqual(self.pick("empty"), ["0|0"])
        self.assertEqual(self.pick("booth"), ["2|0|50"])


if __name__ == "__main__":
    unittest.main()
