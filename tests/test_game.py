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
# File:    test_game.py
# Desc:    Play the game without a screen and test health, damage and enemies.
# Created: 2026
"""Play the game without a screen and test health, damage and enemies.

``game_dump.c`` runs the real modules of the engine in the order of the main
loop. Every test builds a small map, sends commands and reads the result.

* ``GameTest`` -- the rules of the game.
"""

from __future__ import annotations

import struct
import subprocess
import tempfile
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from engine_build import link_program

from map_plan import Plan, Room, Rule

# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

#: Folder of the project.
ROOT = Path(__file__).resolve().parent.parent
#: WAD with all pictures.
FREEDOOM = ROOT / "wads" / "freedoom2.wad"
#: Modules of the engine that the test program needs.
MODULES = """wad map grid movers body trace fight noise enemies enemy_kinds
effects health items weapons exits player net events mates copies keys switches""".split()
#: Type of every enemy, and its health.
ENEMIES = {
    3004: 20, 9: 30, 65: 70, 84: 50, 3001: 60, 3002: 150, 58: 150, 3006: 100, 3005: 400,
    69: 500, 3003: 1000, 66: 300, 67: 600, 68: 500, 16: 4000, 7: 3000,
}
#: Bits of the blue, the yellow and the red key.
BLUE, YELLOW, RED = 1, 2, 4
#: Doors with a lock, and their keys. The last six are opened by a switch.
LOCKED = {26: BLUE, 27: YELLOW, 28: RED, 32: BLUE, 33: RED, 34: YELLOW, 99: BLUE, 133: BLUE, 134: RED, 135: RED, 136: YELLOW, 137: YELLOW}
#: Keycards and skulls.
KEYS = {5: BLUE, 40: BLUE, 6: YELLOW, 39: YELLOW, 13: RED, 38: RED}
#: States of an enemy.
IDLE, CHASE, DEAD = 0, 1, 5
#: Key that uses doors.
KEY_E = 69
#: Key that walks.
KEY_W = 87

#: X, Y, angle and type of a thing.
Thing = tuple[int, int, int, int]


def build_game(program: Path) -> None:
    """Link the test program with the assembler modules.

    Args:
        program: Where to write it.
    """
    link_program(program, "game_dump.c", MODULES)


def make_hall(things: list[Thing], floor: int = 0) -> Plan:
    """Build one large room, or two with a step between them.

    Args:
        things: What stands in it. The player starts in the west.
        floor: Floor of the eastern half.

    Returns:
        The map.
    """
    plan = Plan(things=[(64, 512, 0, 1), *things])
    plan.paint((0, 0, 1024, 1024), Room(0, 256, 200))
    if floor:
        plan.paint((256, 0, 1024, 1024), Room(floor, 256, 200))
    return plan


def make_rooms(things: list[Thing], action: int = 1, gap: int = 0, wall: str = "") -> Plan:
    """Build two rooms with a door between them.

    Args:
        things: What stands in them.
        action: What the lines of the door do.
        gap: How far the door is open.
        wall: Texture of the door.

    Returns:
        The map.
    """
    plan = Plan(things=[(64, 128, 0, 1), *things])
    rooms = [Room(0, 128, 200), Room(0, gap, 200, tag=1), Room(0, 128, 200)]
    for box, room in zip(((0, 0, 512, 256), (512, 64, 528, 192), (528, 0, 1040, 256)), rooms):
        plan.paint(box, room)
    plan.join(rooms[0], rooms[1], Rule(action, 1, wall=wall))
    plan.join(rooms[2], rooms[1], Rule(action, 1))
    return plan


class Shown:
    """What the command ``show`` printed.

    Attributes:
        health: Health of the player.
        armor: Armor of the player.
        dead: 1 if the player is dead.
        killed: Number of killed enemies.
        total: Number of all enemies.
        done: 1 if the map is finished.
        place: Place of the player.
        weapon: Weapon and ammunition.
        enemies: Type, health, state, target, place, fit and sight of every enemy.
        counts: Sounds, pictures, missing pictures and faults.
    """

    def __init__(self, lines: list[list[int]]) -> None:
        """Read one block of lines.

        Args:
            lines: Numbers of the lines.
        """
        self.health, self.armor, self.dead, self.killed, self.total, self.done, *self.place = lines[0]
        self.weapon, self.enemies, self.counts = lines[1], lines[2:-1], lines[-1]


def read_shown(text: str) -> list[Shown]:
    """Cut the output into blocks.

    Args:
        text: Output of the test program.

    Returns:
        One entry for each command ``show``.
    """
    result, block = [], []
    for line in text.splitlines():
        if line.split("|")[0] in ("player", "weapon", "enemy", "end"):
            block.append([int(value) for value in line.split("|")[1:]])
        if line.startswith("end"):
            result, block = [*result, Shown(block)], []
    return result


class GameTest(unittest.TestCase):
    """Test the rules of the game.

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
        build_game(cls.folder / "game.exe")

    def play(self, plan: Plan, *commands: str, before: str = "") -> list[Shown]:
        """Play a map. Nothing that can never be right may happen.

        Args:
            plan: The map.
            commands: What to do on the map.
            before: What to do before the map starts.

        Returns:
            One entry for each command ``show``.
        """
        shown = read_shown(self.run_map(plan, "\n".join([before, "map MAP01", *commands, ""])))
        self.assertEqual([entry.counts[2:] for entry in shown], [[0, 0]] * len(shown))
        return shown

    def run_map(self, plan: Plan, text: str) -> str:
        """Play a map.

        Args:
            plan: The map.
            text: All commands.

        Returns:
            Output of the test program.
        """
        with tempfile.NamedTemporaryFile(dir=self.folder, suffix=".wad", delete=False) as file:
            file.write(plan.write("MAP01"))
        command = [self.folder / "game.exe", FREEDOOM, file.name]
        return subprocess.run(command, input=text, capture_output=True, text=True, check=True).stdout

    def use_door(self, action: int, keys: list[int], *commands: str) -> list[list[str]]:
        """Stand in front of a door and use it.

        Args:
            action: What the line of the door does.
            keys: Types of the things that lie there.
            commands: What to do before the result is printed.

        Returns:
            Printed lines about keys, lines and rooms.
        """
        plan = make_rooms([(480, 128, 0, key) for key in keys], action, wall="SWITCH1")
        text = "\n".join(["at 480 128 0", "map MAP01", "wait 0.2", f"press {KEY_E}", *(commands or ["wait 2.5"]), "lines", "mates", ""])
        return [line.split("|") for line in self.run_map(plan, text).splitlines() if "|" in line]

    def test_keys(self) -> None:
        """A door with a lock opens only with one of its two keys, and the player hears why."""
        for action, card in LOCKED.items():
            for key, color in {0: 0, **KEYS}.items():
                rows = self.use_door(action, [key])
                self.assertEqual(rows[0][1], str(color))
                self.assertEqual(rows[-2][2] == "124.0", card == color, (action, key))
                self.assertEqual(rows[0][2].startswith("You need the"), card != color)

    def test_keys_lost(self) -> None:
        """Death takes the keys away, and they wait on the map again."""
        rows = self.use_door(1, [5, 13, 39], "lines", "wound 200", "wait 2", "at 64 128 0", f"press {KEY_E}")
        self.assertEqual([row[1] for row in rows if row[0] == "keys"], ["7", "0"])

    def test_switches(self) -> None:
        """A switch changes when it works. The kind that works again comes back after a second."""
        for action, soon, late in ((103, "7", "7"), (61, "3", "1"), (62, "3", "1"), (11, "7", "7"), (31, "1", "1"), (1, "1", "1")):
            looks = [self.use_door(action, [], f"wait {time}")[1][2] for time in (0.5, 1.5)]
            self.assertEqual(looks, [soon, late], action)
        self.assertEqual([self.use_door(99, keys)[1][2] for keys in ([], [5])], ["1", "1"])
        self.assertEqual([self.use_door(133, keys)[1][2] for keys in ([], [5])], ["1", "7"])

    def test_enemies_hurt(self) -> None:
        """Every enemy finds a player who stands still, and kills the player."""
        plans = [make_hall([(700, 512, 180, kind)]) for kind in ENEMIES]
        with ThreadPoolExecutor(8) as pool:
            results = list(pool.map(lambda plan: self.play(plan, "show", "wait 90", "show"), plans))
        for kind, (first, last) in zip(ENEMIES, results):
            with self.subTest(kind):
                self.assertEqual([first.health, first.total, first.enemies[0][1]], [100, 1, ENEMIES[kind]])
                self.assertEqual([last.health, last.dead, last.enemies[0][2]], [0, 1, IDLE])

    def test_enemies_die(self) -> None:
        """Every enemy lives with 1 health and dies with 0."""
        for kind, health in ENEMIES.items():
            with self.subTest(kind):
                hall = make_hall([(700, 512, 180, kind)])
                near, dead = self.play(hall, "booth 1", f"hurt 0 {health - 1}", "show", "hurt 0 1", "wait 9", "show")
                self.assertEqual([near.enemies[0][1], near.killed], [1, 0])
                self.assertEqual([dead.enemies[0][1:3], dead.killed], [[0, DEAD], 1])

    def test_burst(self) -> None:
        """Very much damage gives a violent death, which ends the same way."""
        shown = self.play(make_hall([(700, 512, 180, 3004)]), "hurt 0 500", "wait 5", "show")[0]
        self.assertEqual([shown.killed, shown.enemies[0][2]], [1, DEAD])

    def test_drop(self) -> None:
        """Zombies lose ammunition and weapons, but only half of the usual amount."""
        for kind, result in ((3004, [0, 55, 0]), (9, [3, 50, 4]), (65, [5, 60, 0])):
            commands = ("booth 1", "hurt 0 999", "wait 1", "hold 87 1", "wait 2", "show")
            shown = self.play(make_hall([(200, 512, 180, kind)]), *commands)[0]
            self.assertEqual([shown.weapon[0] % 5 or shown.weapon[0], *shown.weapon[1:3]][1:], result[1:], kind)

    def test_weapons_kill(self) -> None:
        """Every weapon kills an enemy in front of the player."""
        for weapon in range(9):
            place = 130 if weapon < 2 else 500
            commands = ("booth 1", f"weapon {weapon}", "wait 1", "fire 1", "wait 15", "show")
            shown = self.play(make_hall([(place, 512, 0, 3001)]), *commands)[0]
            self.assertEqual(shown.killed, 1, weapon)

    def test_skill(self) -> None:
        """The easiest skill halves all damage. Things appear only for their skill."""
        for skill, health in ((1, 80), (3, 60), (5, 60)):
            shown = self.play(make_hall([]), "wound 40", "show", before=f"skill {skill}")[0]
            self.assertEqual(shown.health, health)

    def test_armor(self) -> None:
        """Green armor saves a third, blue armor one half, until it is used up."""
        for kind, points, health, rest in ((2018, 100, 80, 90), (2019, 200, 85, 185)):
            hall = make_hall([(100, 512, 0, kind)])
            first, hit, last = self.play(hall, "wait 0.1", "show", "wound 30", "show", "wound 60", "wound 9", "show")
            self.assertEqual([first.armor, hit.health, hit.armor], [points, health, rest])
            self.assertLess(last.armor, rest)

    def test_gifts(self) -> None:
        """Health and armor go up to their limits, and stay where nobody needs them."""
        rows = ((2011, 60, 0), (2012, 75, 0), (2014, 51, 0), (2013, 150, 0), (2015, 50, 1), (83, 200, 200), (2023, 100, 0))
        for kind, health, armor in rows:
            shown = self.play(make_hall([(100, 512, 0, kind)]), "wound 50", "wait 0.1", "show")[0]
            self.assertEqual([shown.health, shown.armor], [health, armor], kind)
        full, later = self.play(make_hall([(100, 512, 0, 2012)]), "wait 1", "show", "wound 50", "wait 0.1", "show")
        self.assertEqual([full.health, later.health], [100, 75])

    def test_booth(self) -> None:
        """Nothing hurts in the Booth mode."""
        hall = make_hall([(500, 512, 180, 16), (500, 700, 180, 7)])
        shown = self.play(hall, "booth 1", "wound 500", "wait 30", "show")[0]
        self.assertEqual([shown.health, shown.dead], [100, 0])

    def test_death(self) -> None:
        """A dead player waits a second and starts the map again with the first weapons."""
        commands = ("weapon 6", "wound 100", "show", f"press {KEY_E}", "show", "hold 87 1", "wait 2", "show")
        dead, early, still, again = self.play(
            make_hall([(500, 900, 90, 3004)]), *commands, f"press {KEY_E}", "wait 0", "show"
        )
        self.assertEqual([dead.health, dead.dead, early.dead, still.dead], [0, 1, 1, 1])
        self.assertAlmostEqual(still.place[0], 64, delta=8)
        self.assertEqual([again.health, again.dead, again.weapon[1:], again.killed], [100, 0, [50, 0, 0, 0], 0])

    def test_floors(self) -> None:
        """Dangerous floors hurt about once per second, and only on the ground."""
        for kind, damage in ((5, 10), (7, 5), (16, 20), (4, 20), (11, 20), (9, 0)):
            shown = self.play(make_hall([]), f"special 0 {kind}", "wait 1.9", "show")[0]
            self.assertEqual(shown.health, 100 - 2 * damage, kind)

    def test_anger(self) -> None:
        """An enemy that is hurt by another one fights back, and one of both dies."""
        hall = make_hall([(500, 300, 0, 3001), (700, 300, 180, 3002)])
        first, last = self.play(hall, "booth 1", "anger 0 1 1", "show", "wait 60", "show")
        self.assertEqual(first.enemies[0][3], 1)
        self.assertGreaterEqual(last.killed, 1)

    def test_same_kind(self) -> None:
        """The fire of an imp does not hurt other imps, so they never kill each other."""
        things = [(300 + 80 * i, 512, 180, 3001) for i in range(8)]
        shown = self.play(make_hall(things), "booth 1", "wait 60", "show")[0]
        self.assertEqual([enemy[1] for enemy in shown.enemies], [60] * 8)

    def test_barrels(self) -> None:
        """A barrel takes others with it, and does not count as an enemy."""
        things = [(400 + 60 * i, 512, 0, 2035) for i in range(6)] + [(740, 560, 0, 3004)]
        shown = self.play(make_hall(things), "booth 1", "hurt 0 20", "wait 6", "show")[0]
        self.assertEqual([shown.killed, shown.total, {enemy[0] for enemy in shown.enemies[:6]}], [1, 1, {0}])

    def test_blast(self) -> None:
        """An explosion gets weaker with the distance, and walls protect."""
        near, far = (self.play(make_hall([]), f"blast {x} 512 30", "show")[0] for x in (130, 250))
        self.assertTrue(near.health < far.health <= 100)
        plan = make_rooms([])
        hidden = self.play(plan, "blast 540 128 30", "show", before="at 480 128 0")[0]
        self.assertEqual(hidden.health, 100)

    def test_sight(self) -> None:
        """An enemy that looks away does not see the player, but hears a shot."""
        for commands, state in ((("wait 5",), IDLE), (("fire 1", "wait 1", "fire 0", "wait 1"), CHASE)):
            shown = self.play(make_hall([(900, 512, 0, 3002)]), "booth 1", *commands, "show")[0]
            self.assertEqual(shown.enemies[0][2] != IDLE, state != IDLE)

    def test_noise(self) -> None:
        """A closed door stops noise, an open gap does not."""
        for gap, awake in ((0, False), (8, True)):
            shown = self.play(make_rooms([(900, 64, 0, 3002)], 0, gap), "fire 1", "wait 1", "show")[0]
            self.assertEqual(shown.enemies[0][2] != IDLE, awake)

    def test_doors(self) -> None:
        """Enemies open usual doors, but not the ones of a switch."""
        for action, inside in ((1, True), (63, False)):
            plan = make_rooms([(900, 128, 180, 3002)], action)
            shown = self.play(plan, "booth 1", "hurt 0 1", "wait 20", "show")[0]
            self.assertEqual(shown.enemies[0][4] < 512, inside)

    def test_door_on_enemy(self) -> None:
        """A door does not close on an enemy, but on a dead one."""
        for damage, killed in ((0, 0), (999, 1)):
            plan = make_rooms([(520, 128, 0, 3004)], gap=124)
            shown = self.play(plan, f"hurt 0 {damage}", "wait 1", "show")[0]
            self.assertEqual([shown.killed, shown.counts[3]], [killed, 0])

    def test_edges(self) -> None:
        """Enemies on the ground do not jump down or climb, flying ones come up."""
        for kind, floor, comes in ((3002, 64, False), (3002, 24, True), (3005, 64, True), (3002, -64, False)):
            shown = self.play(make_hall([(700, 512, 180, kind)], floor), "booth 1", "hurt 0 1", "wait 40", "show")[0]
            self.assertEqual(shown.enemies[0][4] < 230, comes, (kind, floor))

    def test_stairs(self) -> None:
        """Enemies walk up and down stairs, also when they touch three steps at once."""
        for deep, high, kind in ((32, 16, 3004), (16, 16, 3002), (32, 24, 69), (32, -16, 3002), (16, -8, 3001)):
            plan = make_hall([(900, 512, 180, kind)])
            for i in range(8):
                plan.paint((256 + deep * i, 0, 1024, 1024), Room(high * (i + 1), 512, 200))
            shown = self.play(plan, "booth 1", "hurt 0 1", "wait 40", "show")[0]
            self.assertEqual([shown.enemies[0][4] < 256, shown.enemies[0][7]], [True, 1], (deep, high, kind))

    def test_pushes(self) -> None:
        """Nobody walks through anybody else or into a wall."""
        things = [(300 + 70 * i, 300 + 70 * j, 180, 3002) for i in range(5) for j in range(5)]
        shown = self.play(make_hall(things), "booth 1", "wait 20", "hold 87 1", "wait 5", "show")[0]
        places = [enemy[4:6] for enemy in shown.enemies]
        gaps = [abs(complex(*a) - complex(*b)) for i, a in enumerate(places) for b in places[:i]]
        self.assertGreater(min(gaps), 55)
        self.assertEqual({enemy[7] for enemy in shown.enemies}, {1})

    def test_unknown_things(self) -> None:
        """Things that the game does not know, also those with type 0, are left out."""
        things = [(700, 512, 0, kind) for kind in (0, 1, 2, 64, 71, 9999, -1)]
        shown = self.play(make_hall(things), "wait 1", "show")[0]
        self.assertEqual([shown.total, shown.enemies, shown.counts], [0, [], [0, 0, 0, 0]])

    def test_empty_map(self) -> None:
        """A map without lines is refused, and does not stop the program."""
        path = self.folder / "empty.wad"
        names = (b"MAP01", b"THINGS", b"LINEDEFS", b"SIDEDEFS", b"VERTEXES", b"SECTORS")
        path.write_bytes(struct.pack("<4sII", b"PWAD", 6, 12) + b"".join(struct.pack("<II8s", 12, 0, n) for n in names))
        command = [self.folder / "game.exe", FREEDOOM, path]
        self.assertEqual(subprocess.run(command, input="map MAP01\n", text=True, check=False).returncode, 2)

    def test_rates(self) -> None:
        """An imp needs about the same time at any number of frames per second."""
        hall, times = make_hall([(700, 512, 180, 3001)]), []
        for rate in (20, 60, 240, 1000):
            shown = self.play(hall, *["wait 1", "show"] * 90, before=f"rate {rate}")
            times.append(sum(1 - entry.dead for entry in shown))
        self.assertTrue(all(5 < time < 80 for time in times), times)


if __name__ == "__main__":
    unittest.main()
