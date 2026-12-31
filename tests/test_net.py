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
# File:    test_net.py
# Desc:    Let up to four games play together over a bad network.
# Created: 2026
"""Let up to four games play together over a bad network.

Every player is one copy of the test program of ``test_game.py``. This file is
the network between them. It loses, delays, repeats and mixes packets.

* ``Player``  -- one running game.
* ``Net``     -- all games and the packets between them.
* ``NetTest`` -- what has to work for everybody.
"""

from __future__ import annotations

import random
import struct
import subprocess
import tempfile
import unittest
from collections.abc import Callable
from pathlib import Path

import test_game
from map_plan import Plan, Room, Rule

# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

#: Seconds between two exchanges of packets.
STEP = 1 / 30
#: Share of lost packets, share of repeated ones, and longest delay in steps.
GOOD, BAD = (0.0, 0.0, 0), (0.3, 0.1, 6)
#: Role of a game: alone, knocking, host, client.
ALONE, KNOCKS, HOST, CLIENT = range(4)
#: Start places of all four players.
STARTS = [(64, 200, 0, 1), (64, 400, 0, 2), (64, 600, 0, 3), (64, 800, 0, 4)]
#: Keys that walk and use.
KEY_W, KEY_E = 87, 69
#: Address of the sender, address of the receiver, and the bytes as text.
Packet = tuple[int, int, str]


def make_hall(things: list[tuple[int, ...]]) -> Plan:
    """Build one large room with four starts.

    Args:
        things: What else stands in it.

    Returns:
        The map.
    """
    plan = Plan(things=[*STARTS, *things])
    plan.paint((0, 0, 1024, 1024), Room(0, 256, 200))
    return plan


def make_door(action: int, things: list[tuple[int, ...]] = (), wall: str = "") -> Plan:
    """Build two rooms with a line between them.

    Args:
        action: What the line does.
        things: What else stands in the rooms.
        wall: Texture of the door.

    Returns:
        The map. The second player stands in front of the line.
    """
    plan = Plan(things=[(64, 32, 0, 1), (470, 128, 0, 2), (64, 200, 0, 3), *things])
    rooms = [Room(0, 128, 200), Room(64 if action > 50 else 0, 128 if action > 50 else 0, 200, tag=1), Room(0, 128, 200)]
    for box, room in zip(((0, 0, 512, 256), (512, 64, 528, 192), (528, 0, 1040, 256)), rooms):
        plan.paint(box, room)
    plan.join(rooms[0], rooms[1], Rule(action, 1, wall=wall))
    return plan


# ---------------------------------------------------------------------------
# Network
# ---------------------------------------------------------------------------


class Player:
    """One running game.

    Attributes:
        number: Address, 1 is the first game.
        program: The running program.
        packets: Packets that it sent.
        inbox: Packets that wait for it.
    """

    def __init__(self, number: int, program: Path, wads: list[Path]) -> None:
        """Start the program.

        Args:
            number: Address.
            program: The test program.
            wads: WAD files.
        """
        self.number, self.packets, self.inbox = number, [], []
        pipes = {"stdin": subprocess.PIPE, "stdout": subprocess.PIPE, "text": True}
        self.program = subprocess.Popen([program, *wads], **pipes)
        self.do(f"number {number}", "map MAP01")

    def write(self, *commands: str) -> None:
        """Send commands to the game.

        Args:
            commands: Commands of ``game_dump.c``.
        """
        self.program.stdin.write("\n".join([*self.inbox, *commands, "done", ""]))
        self.program.stdin.flush()
        self.inbox = []

    def read(self) -> list[str]:
        """Read until all commands are done. Packets are put aside.

        Returns:
            All other lines.
        """
        lines = []
        for line in iter(lambda: self.program.stdout.readline().rstrip("\n"), "done"):
            if not line and self.program.poll() is not None:
                raise AssertionError(f"player {self.number} crashed with {self.program.returncode:#x}")
            self.keep(line) if line.startswith("packet|") else lines.append(line)
        return lines

    def keep(self, line: str) -> None:
        """Put a packet aside.

        Args:
            line: Line of the game.
        """
        _, to, data = line.split("|")
        self.packets.append((self.number, int(to), data))

    def do(self, *commands: str) -> list[str]:
        """Run commands and wait for them.

        Args:
            commands: Commands of ``game_dump.c``.

        Returns:
            What the game printed.
        """
        self.write(*commands)
        return self.read()

    def look(self) -> View:
        """Look at the game.

        Returns:
            Everything that the player knows.
        """
        return View(self.do("show", "mates"))


class View:
    """What one game knows.

    Attributes:
        game: The rules, see ``test_game.Shown``.
        role: Role of the game.
        player: Number of the player.
        count: Number of players.
        items: Number of things.
        message: Message for the player.
        mates: If somebody is there, health, state, X, Y, Z and angle of all players.
        sectors: Floor and ceiling of all rooms.
    """

    def __init__(self, lines: list[str]) -> None:
        """Read the lines of ``show`` and ``mates``.

        Args:
            lines: Lines of the game.
        """
        self.game = test_game.read_shown("\n".join(lines))[0]
        rows = [line.split("|") for line in lines]
        net = next(row for row in rows if row[0] == "net")
        self.role, self.player, _, self.count, _, self.items = map(int, net[1:7])
        self.message = net[7]
        self.mates = [[float(value) for value in row[1:]] for row in rows if row[0] == "mate"]
        self.sectors = [[float(value) for value in row[1:]] for row in rows if row[0] == "sector"]


class Net:
    """All games and the packets between them.

    Attributes:
        players: The games.
        quality: Lost packets, repeated ones, and longest delay.
        change: What happens to every packet, for attacks.
        way: Packets on their way with the step when they arrive.
        time: Number of steps.
        dice: Dice that always fall the same way.
    """

    def __init__(self, program: Path, wads: list[list[Path]], quality: tuple[float, float, int]) -> None:
        """Start all games.

        Args:
            program: The test program.
            wads: WAD files of every game.
            quality: Lost packets, repeated ones, and longest delay.
        """
        self.players = [Player(number, program, files) for number, files in enumerate(wads, 1)]
        self.quality, self.way, self.time, self.dice = quality, [], 0, random.Random(4)
        self.change: Callable[[Packet], list[Packet]] = lambda packet: [packet]

    def post(self, packet: Packet) -> None:
        """Bring a packet on its way.

        Args:
            packet: The packet.
        """
        lost, twice, delay = self.quality
        for copy in self.change(packet) * (1 + (self.dice.random() < twice)):
            if self.dice.random() >= lost:
                self.way.append((self.time + self.dice.randint(0, delay), copy))

    def deliver(self) -> None:
        """Give all packets that arrive now to their games."""
        now = [packet for time, packet in self.way if time <= self.time]
        self.way = [entry for entry in self.way if entry[0] > self.time]
        for sender, to, data in now:
            if 0 < to <= len(self.players):
                self.players[to - 1].inbox.append(f"packet {sender} {data}")

    def step(self) -> None:
        """Run all games for two frames at the same time."""
        self.time += 1
        self.deliver()
        for player in self.players:
            player.write(f"wait {STEP}")
        for player in self.players:
            player.read()
            self.collect(player)

    def collect(self, player: Player) -> None:
        """Bring all packets of a game on their way.

        Args:
            player: The game.
        """
        for packet in player.packets:
            self.post(packet)
        player.packets = []

    def run(self, seconds: float) -> None:
        """Run all games.

        Args:
            seconds: How long.
        """
        for _ in range(round(seconds / STEP)):
            self.step()

    def wait(self, test: Callable[[], bool], seconds: float = 20) -> bool:
        """Run all games until something is true.

        Args:
            test: What to wait for.
            seconds: How long at most.

        Returns:
            True if it happened.
        """
        for _ in range(round(seconds * 3)):
            if test():
                return True
            self.run(1 / 3)
        return test()

    def look(self) -> list[View]:
        """Look at all games.

        Returns:
            One entry for each game.
        """
        return [player.look() for player in self.players]

    def close(self) -> None:
        """End all games."""
        for player in self.players:
            player.program.kill()
            player.program.communicate()


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------


class NetTest(unittest.TestCase):
    """Test what has to work for everybody.

    Attributes:
        folder: Temporary folder with the test program and its files.
    """

    folder: Path

    @classmethod
    def setUpClass(cls) -> None:
        """Build the test program."""
        temporary = tempfile.TemporaryDirectory()
        cls.addClassCleanup(temporary.cleanup)
        cls.folder = Path(temporary.name)
        test_game.build_game(cls.folder / "game.exe")

    def save(self, *plans: Plan) -> Path:
        """Write maps into a WAD file each.

        Args:
            plans: MAP01, MAP02 and so on.

        Returns:
            Path of a WAD file with all maps.
        """
        with tempfile.NamedTemporaryFile(dir=self.folder, suffix=".wad", delete=False) as file:
            file.write(join_maps([plan.write(f"MAP{i:02}") for i, plan in enumerate(plans, 1)]))
        return Path(file.name)

    def start(self, wads: list[Path], quality: tuple[float, float, int] = GOOD) -> Net:
        """Start games that are not connected yet. They stop when the test ends.

        Args:
            wads: WAD file with the maps of every game.
            quality: Lost packets, repeated ones, and longest delay.

        Returns:
            The network.
        """
        net = Net(self.folder / "game.exe", [[test_game.FREEDOOM, wad] for wad in wads], quality)
        self.addCleanup(net.close)
        return net

    def connect(self, count: int, *plans: Plan, quality: tuple[float, float, int] = GOOD) -> Net:
        """Start games and let them join the first one, one after another.

        Args:
            count: Number of games.
            plans: Maps.
            quality: Lost packets, repeated ones, and longest delay.

        Returns:
            The network. Every player has the number of its place in the list.
        """
        net = self.start([self.save(*plans)] * count, quality)
        net.players[0].do("host")
        for number in range(1, count):
            net.players[number].do("join 1")
            self.assertTrue(net.wait(lambda number=number: net.look()[number].count == number + 1))
        self.assertTrue(net.wait(lambda: all(view.count == count for view in net.look())))
        return net

    def check(self, net: Net) -> list[View]:
        """Test that all games are healthy.

        Args:
            net: The network.

        Returns:
            What the games know.
        """
        views = net.look()
        self.assertEqual([view.game.counts[2:] for view in views], [[0, 0]] * len(views))
        return views

    def test_join(self) -> None:
        """Four players find each other, each at the own start, on good and bad lines."""
        for quality in (GOOD, BAD):
            net = self.connect(4, make_hall([(900, 512, 180, 3004)]), quality=quality)
            net.run(2)
            for view in self.check(net):
                there = [mate[4] for mate in view.mates if mate[0]]
                self.assertEqual(there, [200 + 200 * i for i in range(4) if i != view.player])
                self.assertAlmostEqual(view.game.place[1], 200 + 200 * view.player, delta=1)

    def test_join_together(self) -> None:
        """Three players join at the same moment and get different numbers."""
        net = self.start([self.save(make_hall([]))] * 4, BAD)
        net.players[0].do("host")
        for player in net.players[1:]:
            player.do("join 1")
        self.assertTrue(net.wait(lambda: all(view.count == 4 for view in net.look())))
        self.assertEqual({view.player for view in self.check(net)}, {0, 1, 2, 3})

    def test_walk(self) -> None:
        """Everybody sees where the others walk and what they do."""
        net = self.connect(3, make_hall([]), quality=BAD)
        net.players[1].do(f"hold {KEY_W} 1")
        net.run(1)
        self.assertEqual([net.look()[i].mates[1][2] for i in (0, 2)], [1, 1])
        net.players[1].do(f"hold {KEY_W} 0")
        net.run(2)
        places = [view.mates[1][3] for view in self.check(net)[::2]]
        self.assertEqual(places, [net.look()[1].game.place[0]] * 2)

    def test_kill(self) -> None:
        """Every player can kill an enemy, and it dies for everybody. What it lost lies everywhere."""
        hall = make_hall([(500, 200 + 200 * i, 180, 9) for i in range(3)])
        for shooter in range(3):
            net = self.connect(3, hall, quality=BAD)
            net.players[shooter].do("booth 1", "weapon 3", "fire 1")
            net.run(20)
            seen = [[v.game.killed, [[e[0], e[1] > 0] for e in v.game.enemies]] for v in self.check(net)]
            self.assertGreaterEqual(seen[0][0], 1)
            self.assertEqual(seen, [seen[0]] * 3)

    def test_weapons(self) -> None:
        """All weapons of a client hurt at the host."""
        for weapon in range(9):
            net = self.connect(2, make_hall([(130 if weapon < 2 else 300, 400, 180, 2035)]))
            net.players[1].do("booth 1", f"weapon {weapon}", "wait 1", "fire 1")
            gone = net.wait(lambda net=net: [view.game.enemies[0][1] <= 0 for view in net.look()] == [True, True])
            self.assertTrue(gone, weapon)

    def test_first_look(self) -> None:
        """A new client sees all enemies at their places from the first moment on."""
        net = self.start([self.save(make_hall([(700, 700, 0, 3001), (150, 800, 0, 2035)]))] * 2)
        net.players[0].do("host")
        net.players[1].do("join 1")
        for _ in range(60):
            net.step()
            places = [enemy[4:6] for enemy in net.look()[1].game.enemies]
            self.assertEqual(places, [[700, 700], [150, 800]])

    def test_enemies(self) -> None:
        """Enemies stand at the same places in all games while they hunt."""
        net = self.connect(2, make_hall([(700, 200 + 40 * i, 180, 3002) for i in range(12)]))
        for player in net.players:
            player.do("booth 1")
        net.run(8)
        host, client = self.check(net)
        for here, there in zip(host.game.enemies, client.game.enemies):
            self.assertLess(abs(here[4] - there[4]) + abs(here[5] - there[5]), 60)

    def test_hurt(self) -> None:
        """All kinds of enemies hunt a client until it is dead, also after the host died."""
        for kind in test_game.ENEMIES:
            net = self.connect(2, make_hall([(500, 420, 180, kind)]))
            net.players[0].do("wound 200")
            self.assertTrue(net.wait(lambda net=net: net.look()[1].game.dead, 90), kind)
            self.check(net)

    def test_death(self) -> None:
        """A dead client comes back with full health while the map goes on."""
        net = self.connect(2, make_hall([(900, 900, 0, 3001), (900, 100, 0, 2001)]))
        net.players[0].do("hurt 0 999")
        net.players[1].do("weapon 3", "wound 200")
        net.run(2)
        self.assertEqual([self.check(net)[1].game.dead, net.look()[0].mates[1][2]], [1, 5])
        net.players[1].do(f"press {KEY_E}")
        net.run(1)
        self.check_back(*self.check(net))

    def check_back(self, host: View, client: View) -> None:
        """Test that a player came back and the map went on.

        Args:
            host: What the host knows.
            client: What the player knows.
        """
        self.assertEqual([client.game.health, client.game.killed, client.items], [100, 1, 1])
        self.assertEqual([host.mates[1][1:3], client.game.place[1]], [[100, 0], 400])

    def test_all_dead(self) -> None:
        """Enemies rest when all are dead, and hunt again when one comes back."""
        net = self.connect(2, make_hall([(700, 400, 180, 3001)]))
        for player in net.players:
            player.do("wound 200")
        net.run(12)
        self.assertEqual(self.check(net)[0].game.enemies[0][2:4], [0, -2])
        net.players[1].do(f"press {KEY_E}")
        self.assertTrue(net.wait(lambda: net.look()[0].game.enemies[0][3] == -9))

    def test_friends(self) -> None:
        """Shots, rockets and saws do not hurt other players."""
        plan = make_hall([])
        plan.things[:2] = [(64, 512, 0, 1), (120, 512, 0, 2)]
        for weapon in (1, 4, 6, 7, 8):
            net = self.connect(2, plan)
            net.players[0].do(f"weapon {weapon}", "fire 1")
            net.run(4)
            self.assertEqual(self.check(net)[1].game.health, 100, weapon)

    def test_barrel(self) -> None:
        """A barrel hurts all players who are near, no matter who shot it."""
        net = self.connect(3, make_hall([(150, 400, 0, 2035)]))
        net.players[0].do("hurt 0 20")
        net.run(2)
        self.assertEqual([view.game.health < 100 for view in self.check(net)], [False, True, False])

    def test_doors(self) -> None:
        """A client opens doors and lifts for everybody. Late players see them open."""
        for action, height in ((31, 124), (62, 128), (1, 0)):
            net = self.open_door(action)
            sectors = [view.sectors for view in self.check(net)]
            self.assertEqual(sectors, [sectors[0]] * 3)
            self.assertEqual(sectors[0][1][1], height)

    def open_door(self, action: int) -> Net:
        """Let the second player use a line, and the third one join after that.

        Args:
            action: What the line does.

        Returns:
            The network after some time.
        """
        net = self.start([self.save(make_door(action, [(800, 128, 0, 3001)]))] * 3, BAD)
        net.players[0].do("host")
        net.players[1].do("join 1")
        self.assertTrue(net.wait(lambda: net.look()[1].role == CLIENT))
        self.assertTrue(net.wait(lambda: self.use(net)))
        net.players[2].do("join 1")
        net.run(14)
        return net

    def use(self, net: Net) -> bool:
        """Let the second player press the key for doors.

        Args:
            net: The network.

        Returns:
            True if the door or the lift moves at the host.
        """
        before = net.look()[0].sectors
        net.players[1].do(f"press {KEY_E}")
        net.run(1)
        return net.look()[0].sectors != before

    def test_switches(self) -> None:
        """Everybody sees a pressed switch, also a player who joins later."""
        net = self.connect(2, make_door(103, wall="SWITCH1"), quality=BAD)
        self.assertTrue(net.wait(lambda: self.use(net)))
        late = Player(3, self.folder / "game.exe", net.players[0].program.args[1:])
        net.players.append(late)
        late.do("join 1")
        self.assertTrue(net.wait(lambda: late.look().role == CLIENT))
        net.run(2)
        self.assertEqual([player.do("lines")[1] for player in net.players], ["line|0|7", "line|103|7", "line|103|7"])

    def test_own_keys(self) -> None:
        """Every player needs an own key. The key stays for the others."""
        for key, opens in ((64, False), (470, True)):
            net = self.connect(2, make_door(26, [(key, 32 if key == 64 else 128, 0, 5)]))
            net.run(0.5)
            self.assertEqual(self.use(net), opens)
            self.assertEqual([player.do("lines")[0][:6] for player in net.players], ["keys|0", "keys|1"][:: 1 if opens else -1])
            self.check(net)

    def test_exit(self) -> None:
        """Any player ends the map and starts the next one for everybody, with the weapons."""
        net = self.connect(3, make_door(11), make_hall([(900, 512, 180, 3004)]), quality=BAD)
        net.players[1].do("weapon 6", "wait 1", f"press {KEY_E}")
        self.assertTrue(net.wait(lambda: all(view.game.done for view in net.look())))
        net.players[2].do(f"press {KEY_E}")
        self.assertTrue(net.wait(lambda: all(view.game.total == 1 for view in net.look())))
        net.run(1)
        views = [[view.game.done, view.count, view.game.weapon[0]] for view in self.check(net)]
        self.assertEqual(views, [[0, 3, 2], [0, 3, 6], [0, 3, 2]])

    def test_leave(self) -> None:
        """A player who leaves disappears. Without the host everybody plays alone."""
        net = self.connect(3, make_hall([(900, 512, 180, 3004)]))
        net.players[1].do("close")
        net.run(1)
        self.assertEqual([view.count for view in self.check(net)], [2, 1, 2])
        self.assertEqual(net.look()[2].message, "Player 2 left")
        net.players[0].do("close")
        net.run(1)
        self.assertEqual([[v.role, v.message] for v in self.check(net)[2:]], [[ALONE, "The host ended the game"]])

    def test_silence(self) -> None:
        """A player whose line is cut is removed, and can come back."""
        net = self.connect(3, make_hall([]))
        net.change = lambda packet: [] if 2 in packet[:2] else [packet]
        net.run(17)
        self.assertEqual([[view.role, view.count] for view in self.check(net)], [[HOST, 2], [ALONE, 1], [CLIENT, 2]])
        net.change = lambda packet: [packet]
        net.players[1].do("join 1")
        self.assertTrue(net.wait(lambda: all(view.count == 3 for view in net.look())))

    def test_full(self) -> None:
        """The fifth player is told that the game is full and goes on alone."""
        net = self.start([self.save(make_hall([]))] * 5)
        net.players[0].do("host")
        for player in net.players[1:]:
            player.do("join 1")
            net.run(1)
        views = self.check(net)
        self.assertEqual([view.role for view in views], [HOST, CLIENT, CLIENT, CLIENT, ALONE])
        self.assertEqual([views[4].message, views[0].count], ["The game is full", 4])

    def test_nobody(self) -> None:
        """Without a host the own game goes on, and a message tells it."""
        net = self.start([self.save(make_hall([]))])
        net.players[0].do("join 7", f"hold {KEY_W} 1")
        net.run(1)
        self.assertEqual([net.look()[0].role, net.look()[0].game.place[0] > 300], [KNOCKS, True])
        net.run(11)
        self.assertEqual([net.look()[0].role, net.look()[0].message], [ALONE, "No answer from the host"])

    def test_other_map(self) -> None:
        """A client with another map does not play with the host."""
        net = self.start([self.save(make_hall([])), self.save(make_hall([(500, 500, 0, 3004)]))])
        net.players[0].do("host")
        net.players[1].do("join 1")
        net.run(3)
        views = self.check(net)
        self.assertEqual([[view.role, view.count] for view in views], [[HOST, 1], [ALONE, 1]])
        self.assertEqual(views[1].message, "Your game.wad is not the one of the host")

    def test_alone_things(self) -> None:
        """Things that are only for games with others appear there, and only there."""
        plan = make_hall([(900, 500, 180, 3004, 16), (900, 900, 180, 3004)])
        net = self.start([self.save(plan)] * 2)
        self.assertEqual([view.game.total for view in net.look()], [1, 1])
        net.players[0].do("host")
        net.players[1].do("join 1")
        net.run(1)
        self.assertEqual([view.game.total for view in net.look()], [2, 2])

    def test_menu(self) -> None:
        """Behind the menu the map goes on, but the keys do nothing."""
        net = self.connect(2, make_hall([(700, 400, 180, 3001)]))
        net.players[0].do("wound 200")
        net.players[1].do("menu 1", f"hold {KEY_W} 1", "fire 1")
        self.assertTrue(net.wait(lambda: net.look()[1].game.dead, 60))
        view = self.check(net)[1]
        self.assertEqual([view.game.weapon[1], net.look()[0].role], [50, HOST])
        self.assertLess(view.game.place[0], 100)

    def test_liar(self) -> None:
        """Nobody can speak for somebody else, neither from another address nor with another key."""
        net, seen = self.connect(2, make_hall([])), []
        net.change = lambda packet: seen.append(packet) or [packet]
        net.run(0.5)
        bye = [(3, to, data[:8] + "05" + data[10:64]) for _, to, data in seen]
        wrong = [(sender, to, data[:8] + "05" + data[10:16] + "00" * 8 + data[32:64]) for sender, to, data in seen]
        net.way += [(0, packet) for packet in bye + wrong]
        net.run(1)
        self.assertEqual([view.count for view in self.check(net)], [2, 2])

    def test_broken(self) -> None:
        """Broken and invented packets never crash a game."""
        net = self.connect(3, make_door(62, [(300, 100, 0, 3001), (800, 100, 0, 3006)]))
        net.change = lambda packet: [packet, damage(packet, net.dice)]
        for _ in range(6):
            for player in net.players:
                player.do("wait 0.1", f"press {KEY_E}")
            net.run(5)
        self.assertEqual(len(net.look()), 3)

    def test_fuzz(self) -> None:
        """Heavy corruption of every field, authenticated or not, never crashes a game."""
        net = self.connect(3, make_door(62, [(300, 100, 0, 3001), (800, 100, 0, 3006)]))
        net.change = lambda packet: [packet, damage(packet, net.dice), batter(packet, net.dice)]
        for _ in range(8):
            for player in net.players:
                player.do("wait 0.1", f"press {KEY_E}")
            net.run(5)
        self.assertEqual(len(net.look()), 3)

    def test_long_game(self) -> None:
        """Four players play with random keys on a bad line. Nothing impossible happens."""
        kinds = (3004, 9, 3001, 65, 3006)
        things = [(300 + 90 * i, 300 + 90 * j, 180, kind) for i, kind in enumerate(kinds) for j in range(5)]
        net = self.connect(4, make_hall([*things, (500, 100, 0, 2001), (600, 100, 0, 2012)]), quality=BAD)
        for second in range(40):
            self.press_keys(net, second)
        net.run(2)
        self.assertEqual({(view.count, view.game.killed) for view in self.check(net)}, {(4, net.look()[0].game.killed)})

    def press_keys(self, net: Net, second: int) -> None:
        """Let all players press random keys.

        Args:
            net: The network.
            second: Number that starts the dice.
        """
        for player in net.players:
            player.do(f"random 0.1 {second * 4 + player.number}")
        net.run(0.5)


def join_maps(files: list[bytes]) -> bytes:
    """Put the maps of several WAD files into one.

    Args:
        files: Contents of the files.

    Returns:
        Contents of the new file.
    """
    data, table = b"", b""
    for file in files:
        count, place = struct.unpack("<ii", file[4:12])
        for at in range(place, place + 16 * count, 16):
            start, size = struct.unpack("<ii", file[at : at + 8])
            table += struct.pack("<ii", 12 + len(data), size) + file[at + 8 : at + 16]
            data += file[start : start + size]
    return struct.pack("<4sii", b"PWAD", len(table) // 16, 12 + len(data)) + data + table


def damage(packet: Packet, dice: random.Random) -> Packet:
    """Change some bytes behind the key, or cut the packet.

    Args:
        packet: The packet.
        dice: Dice.

    Returns:
        The broken packet.
    """
    data = bytearray.fromhex(packet[2])
    for _ in range(dice.randint(1, 6)):
        place = dice.choice([*range(5, 8), *range(16, len(data))])
        data[place] = dice.choice([0, 1, 127, 128, 255, dice.randrange(256)])
    if dice.random() < 0.1:
        del data[dice.randrange(len(data)) :]
    return *packet[:2], data.hex()


def batter(packet: Packet, dice: random.Random) -> Packet:
    """Corrupt any bytes, the mark, kind and key included, or cut the packet.

    Args:
        packet: The packet.
        dice: Dice.

    Returns:
        The battered packet.
    """
    data = bytearray.fromhex(packet[2])
    edges = [0, 1, 4, 32, 64, 127, 128, 255]
    for _ in range(dice.randint(1, len(data))):
        data[dice.randrange(len(data))] = dice.choice(edges) if dice.random() < 0.5 else dice.randrange(256)
    if dice.random() < 0.3:
        del data[dice.randrange(len(data)) :]
    return *packet[:2], data.hex()


if __name__ == "__main__":
    unittest.main()
