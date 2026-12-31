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
# File:    test_exits.py
# Desc:    Check where exits lead and when they work.
# Created: 2026
r"""Check where exits lead and when they work.

``exit_dump.c`` is linked with the real modules for exits and lines. The player
looks to the north, and the exit is 40 units away.

    python -m unittest discover tests     # after build.ps1

See Also:
--------
* ``exit_dump.c`` -- the program that calls the engine.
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

#: Map, map behind the usual exit, map behind the secret exit.
ORDER = """
MAP01 MAP02 MAP02
MAP09 MAP10 MAP10
MAP15 MAP16 MAP31
MAP30 - -
MAP31 MAP16 MAP32
MAP32 MAP16 MAP16
MAP99 - -
E1M1 E1M2 E1M9
E1M8 - E1M9
E1M9 E1M4 E1M9
E3M9 E3M7 E3M9
TOWN - -
"""
#: Kind of line, old and new place, key, number of lines, and 1 if the map must be finished.
EXITS = [
    "52|30|50|0|1|1",
    "52|30|39|0|1|0",
    "124|50|30|0|1|1",
    "1|30|50|69|1|0",
    "11|0|0|69|1|1",
    "11|0|0|32|1|1",
    "11|0|0|0|1|0",
    "11|-30|-30|69|1|0",
    "51|0|0|69|1|1",
    "11|60|60|69|1|0",
    "11|0|0|69|2|0",
    "11|25|25|69|2|1",
]


class ExitTest(unittest.TestCase):
    """Test the exits of the engine.

    Attributes:
        lines: Printed lines of the test program.
    """

    lines: list[str]

    @classmethod
    def setUpClass(cls) -> None:
        """Link the test program with the modules and run it."""
        with tempfile.TemporaryDirectory() as folder:
            program = Path(folder) / "exit.exe"
            link_program(program, "exit_dump.c", ("exits", "trace"))
            cls.lines = subprocess.run([program], capture_output=True, text=True, check=True).stdout.splitlines()

    def test_order(self) -> None:
        """Every map leads to the one that the old games have there."""
        expected = []
        for row in ORDER.split("\n")[1:-1]:
            name, usual, secret = row.replace("-", "").split(" ")
            expected += [f"next|{name}|0|{usual}", f"next|{name}|1|{secret}"]
        self.assertEqual([line for line in self.lines if line.startswith("next")], expected)

    def test_exits(self) -> None:
        """Exits work by walking and by hand, but not from afar, from behind or through walls."""
        self.assertEqual([line[5:] for line in self.lines if line.startswith("exit")], EXITS)


if __name__ == "__main__":
    unittest.main()
