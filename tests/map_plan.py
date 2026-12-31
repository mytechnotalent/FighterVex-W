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
# File:    map_plan.py
# Desc:    Turn painted rooms into a map for Ultimate Doom Builder.
# Created: 2026
r"""Turn painted rooms into a map for Ultimate Doom Builder.

Rooms are rectangles that are painted over each other, like paper on a table.
What is on top counts. The plan then finds every edge between two rooms and
writes it as a line of a Doom map, so there are no gaps and no overlaps.

    plan = Plan()
    plan.paint((0, 0, 256, 256), Room(0, 128, 160, "FLOOR0_1", "CEIL1_1", "STONE2"))
    Path("test.wad").write_bytes(plan.write("MAP01"))

See Also:
--------
* ``test_movers.py`` -- draws its small test maps with it.
"""

from __future__ import annotations

import struct
from dataclasses import dataclass, field

import numpy as np

# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

#: Lumps of a map in their order. The empty ones are made by the editor.
LUMPS = "THINGS LINEDEFS SIDEDEFS VERTEXES SEGS SSECTORS NODES SECTORS REJECT BLOCKMAP".split()
#: Flags of lines: stops everybody, has two sides, both textures hang from the top.
BLOCKS, TWO_SIDED, FROM_TOP = 1, 4, 24
#: Texture of the sky.
SKY = "F_SKY1"
#: No line may be longer, so the editor stays quick.
LONGEST = 4096

#: West, south, east and north end.
Box = tuple[int, int, int, int]
#: X and Y.
Point = tuple[int, int]


@dataclass(eq=False)
class Room:
    """One sector, or solid ground.

    Attributes:
        floor: Height of the floor.
        ceiling: Height of the ceiling.
        light: Light from 0 to 255.
        below: Texture of the floor.
        above: Texture of the ceiling.
        wall: Texture of the walls around it.
        skin: Texture that its neighbours see on it, or nothing for their own.
        front: Texture that shows on it under the open sky, for buildings.
        tag: Number that lines use to find it.
        solid: No room at all, only its skin shows.
        closed: Nobody may walk in.
    """

    floor: int = 0
    ceiling: int = 0
    light: int = 0
    below: str = "-"
    above: str = "-"
    wall: str = "-"
    skin: str = ""
    front: str = ""
    tag: int = 0
    solid: bool = False
    closed: bool = False


@dataclass
class Rule:
    """What is special about the lines between two rooms.

    Attributes:
        action: Number of the action in the editor.
        tag: Sectors that it changes.
        middle: Texture in the opening.
        wall: Texture of the walls above and below it, or of solid ground.
        lift: How far that texture is above the floor.
        closed: Nobody may walk through.
    """

    action: int = 0
    tag: int = 0
    middle: str = "-"
    wall: str = ""
    lift: int = 0
    closed: bool = False


@dataclass
class Edge:
    """One line of the map. The front room is on its right side.

    Attributes:
        start: First end.
        end: Second end.
        front: Room on the right.
        back: Room on the left.
    """

    start: Point
    end: Point
    front: Room
    back: Room


# ---------------------------------------------------------------------------
# Plan
# ---------------------------------------------------------------------------


@dataclass
class Plan:
    """All rooms and things of a map.

    Attributes:
        rooms: Rooms. The first one is the ground around everything.
        boxes: Painted rectangles with the number of their room.
        rules: Special lines by both rooms. No second room means solid ground.
        things: X, Y, angle and type of all things. A fifth number adds flags.
    """

    rooms: list[Room] = field(default_factory=lambda: [Room(solid=True)])
    boxes: list[tuple[Box, int]] = field(default_factory=list)
    rules: dict[tuple[int, int | None], Rule] = field(default_factory=dict)
    things: list[tuple[int, ...]] = field(default_factory=list)

    def paint(self, box: Box, room: Room) -> Room:
        """Put a rectangle on top of everything so far.

        Args:
            box: Rectangle.
            room: Room, may be used for several rectangles.

        Returns:
            The room.
        """
        if room not in self.rooms[-40:]:
            self.rooms.append(room)
        self.boxes.append((box, len(self.rooms) - 1 - self.rooms[::-1].index(room)))
        return room

    def join(self, front: Room, back: Room | None, rule: Rule) -> None:
        """Make all lines between two rooms special.

        Args:
            front: Room from where the line is used.
            back: Room behind it, or None for any solid ground.
            rule: What is special.
        """
        self.rules[id(front), id(back) if back else None] = rule

    def find_edges(self) -> list[Edge]:
        """Find all edges between two different rooms.

        Returns:
            Lines of the map.
        """
        west_east = sorted({value for box, _ in self.boxes for value in box[::2]})
        south_north = sorted({value for box, _ in self.boxes for value in box[1::2]})
        table = self.fill(west_east, south_north)
        upright = [((x, a), (x, b), west, east) for x, a, b, west, east in runs(table, west_east, south_north)]
        level = [((a, y), (b, y), north, south) for y, a, b, south, north in runs(table.T, south_north, west_east)]
        return [self.turn(*edge) for edge in upright + level]

    def fill(self, west_east: list[int], south_north: list[int]) -> np.ndarray:
        """Paint all rectangles into a table.

        Args:
            west_east: All X where something starts or ends.
            south_north: All Y where something starts or ends.

        Returns:
            Numbers of the rooms, columns first, with solid ground around.
        """
        table = np.zeros((len(west_east) + 1, len(south_north) + 1), np.int32)
        columns, rows = ({value: i for i, value in enumerate(values, 1)} for values in (west_east, south_north))
        for (west, south, east, north), room in self.boxes:
            table[columns[west] : columns[east], rows[south] : rows[north]] = room
        return table

    def turn(self, start: Point, end: Point, left: int, right: int) -> Edge:
        """Turn a line so that its front side is the right one.

        Args:
            start: First end.
            end: Second end.
            left: Room on the left.
            right: Room on the right.

        Returns:
            Line that has a room, not ground, on its right.
        """
        front, back = self.rooms[right], self.rooms[left]
        if front.solid or (not back.solid and (id(back), id(front)) in self.rules):
            return Edge(end, start, back, front)
        return Edge(start, end, front, back)

    def rule(self, edge: Edge) -> Rule:
        """Find what is special about a line.

        Args:
            edge: Line.

        Returns:
            Its rule, or one without anything special.
        """
        found = self.rules.get((id(edge.front), id(edge.back)))
        if not found and edge.back.solid:
            found = self.rules.get((id(edge.front), None))
        return found or Rule()

    def write(self, name: str) -> bytes:
        """Write the map as a WAD file.

        Args:
            name: Name of the map.

        Returns:
            Contents of the file.
        """
        lumps = Writer(self).lumps() | {"THINGS": b"".join(struct.pack("<4hH", *thing[:4], 7 | sum(thing[4:])) for thing in self.things)}
        entries = [(name, b""), *((lump, lumps.get(lump, b"")) for lump in LUMPS)]
        data, table = b"", b""
        for lump, content in entries:
            table += struct.pack("<ii8s", 12 + len(data), len(content), lump.encode())
            data += content
        return struct.pack("<4sii", b"PWAD", len(entries), 12 + len(data)) + data + table


def runs(table: np.ndarray, across: list[int], along: list[int]) -> list[tuple[int, int, int, int, int]]:
    """Join small edges to long lines.

    Args:
        table: Numbers of the rooms.
        across: Places of the lines.
        along: Places where a line can start or end.

    Returns:
        Place, start, end, room before and room behind the line.
    """
    result = []
    for i, place in enumerate(across):
        before, behind = table[i], table[i + 1]
        cuts = np.flatnonzero((np.diff(before) != 0) | (np.diff(behind) != 0)) + 1
        for a, b in zip(cuts, cuts[1:]):
            if before[a] != behind[a]:
                result += cut_run(place, along[a - 1], along[b - 1], int(before[a]), int(behind[a]))
    return result


def cut_run(place: int, start: int, end: int, before: int, behind: int) -> list[tuple[int, int, int, int, int]]:
    """Cut very long lines into pieces.

    Args:
        place: Place of the line.
        start: Its start.
        end: Its end.
        before: Room before the line.
        behind: Room behind the line.

    Returns:
        Pieces of the line.
    """
    return [(place, a, min(a + LONGEST, end), before, behind) for a in range(start, end, LONGEST)]


# ---------------------------------------------------------------------------
# File
# ---------------------------------------------------------------------------


@dataclass
class Writer:
    """Numbers all parts of a map and writes them.

    Attributes:
        plan: Rooms and rules.
        vertices: Numbers of all corners.
        sides: Numbers of all sides. Equal sides are written once.
        sectors: Numbers of all rooms that are used.
    """

    plan: Plan
    vertices: dict[Point, int] = field(default_factory=dict)
    sides: dict[bytes, int] = field(default_factory=dict)
    sectors: dict[int, int] = field(default_factory=dict)

    def lumps(self) -> dict[str, bytes]:
        """Write all lumps but the things.

        Returns:
            Contents by the name of the lump.
        """
        edges = [edge for edge in self.plan.find_edges() if not edge.front.solid]
        lines = b"".join(self.line(edge) for edge in edges)
        rooms = {id(room): room for room in self.plan.rooms}
        sectors = b"".join(pack_sector(rooms[number]) for number in self.sectors)
        corners = b"".join(struct.pack("<2h", *corner) for corner in self.vertices)
        return {"LINEDEFS": lines, "SIDEDEFS": b"".join(self.sides), "SECTORS": sectors, "VERTEXES": corners}

    def line(self, edge: Edge) -> bytes:
        """Write one line and number its corners and sides.

        Args:
            edge: Line.

        Returns:
            Entry of the line.
        """
        rule = self.plan.rule(edge)
        ends = [self.vertices.setdefault(corner, len(self.vertices)) for corner in (edge.start, edge.end)]
        front = self.side(edge.start, edge.end, edge.front, edge.back, rule)
        back = 0xFFFF if edge.back.solid else self.side(edge.end, edge.start, edge.back, edge.front, rule)
        return struct.pack("<7H", *ends, find_flags(edge, rule), rule.action, rule.tag, front, back)

    def side(self, left: Point, right: Point, room: Room, other: Room, rule: Rule) -> int:
        """Number one side of a line.

        Args:
            left: Left end, seen from the room.
            right: Right end, seen from the room.
            room: Room of this side.
            other: Room behind the line.
            rule: What is special about the line.

        Returns:
            Number of the side.
        """
        sector = self.sectors.setdefault(id(room), len(self.sectors))
        fixed = rule.wall or other.skin
        wall = fixed or (room.above == SKY and other.front) or room.wall
        wall, middle = ("-", wall) if other.solid else (wall, rule.middle)
        shift = 0 if fixed or rule.middle != "-" else find_shift(left, right)
        entry = struct.pack("<2h8s8s8sH", shift, rule.lift, wall.encode(), wall.encode(), middle.encode(), sector)
        return self.sides.setdefault(entry, len(self.sides))


def find_shift(left: Point, right: Point) -> int:
    """Find the texture offset that lines up neighbouring walls.

    Args:
        left: Left end of the wall.
        right: Right end of the wall.

    Returns:
        Offset in units.
    """
    axis = 0 if left[0] != right[0] else 1
    return left[axis] * sign(right[axis] - left[axis]) % 256


def sign(number: int) -> int:
    """Find the direction of a number.

    Args:
        number: Any number.

    Returns:
        1, 0 or -1.
    """
    return (number > 0) - (number < 0)


def find_flags(edge: Edge, rule: Rule) -> int:
    """Find the flags of a line.

    Fronts of buildings hang from the roof, so their windows line up.

    Args:
        edge: Line.
        rule: What is special about it.

    Returns:
        Flags of the line.
    """
    closed = edge.back.solid or edge.front.closed or edge.back.closed or rule.closed
    flags = BLOCKS * closed | TWO_SIDED * (not edge.back.solid)
    hangs = SKY in (edge.front.above, edge.back.above) or rule.middle != "-"
    return flags | FROM_TOP * (hangs and not edge.back.solid)


def pack_sector(room: Room) -> bytes:
    """Write one sector.

    Args:
        room: Room.

    Returns:
        Entry of the sector.
    """
    names = (room.below.encode(), room.above.encode())
    return struct.pack("<2h8s8s3H", room.floor, room.ceiling, *names, room.light, 0, room.tag)
