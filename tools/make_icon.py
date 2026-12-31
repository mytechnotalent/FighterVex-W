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
# File:    make_icon.py
# Desc:    Draw the icon of FighterVex and save it in all sizes.
# Created: 2026
r"""Draw the icon of FighterVex and save it in all sizes.

Every line is drawn by this program, so the icon is original work. There are
four designs: ``fv``, ``hood``, ``prompt`` and ``glitch``.

    python tools/make_icon.py fv assets      # writes icon.ico and icon_win.png

See Also:
--------
* ``icon.rc`` -- puts the icon into the exe.
"""

from __future__ import annotations

import sys
from collections.abc import Callable
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

#: Size of the drawing in pixels. All places below are in this size.
SIZE = 1024
#: Sizes of the icon for Windows.
SIZES = [(size, size) for size in (16, 20, 24, 32, 40, 48, 64, 128, 256)]
#: Colors: night, cloth, edge of the cloth, terminal green, alarm red, light.
NIGHT, CLOTH, EDGE, GREEN, RED, LIGHT = "#070b0d", "#1b2529", "#3d5158", "#3dff8b", "#ff2d55", "#eafff3"
#: The letter V, thick enough to be read in 16 pixels.
LETTER = [(190, 230), (375, 230), (512, 610), (649, 230), (834, 230), (590, 830), (434, 830)]
#: The letters F and V. The top of the F runs into the V.
LETTERS = [
    [(110, 235), (520, 235), (556, 355), (240, 355), (240, 470), (440, 470), (440, 585), (240, 585), (240, 790), (110, 790)],
    [(556, 235), (690, 235), (765, 575), (840, 235), (974, 235), (832, 790), (698, 790)],
]
#: Slices of the letters that jump aside: top, height, way.
SLICES = ((390, 46, 44), (640, 60, -52))
#: Outline of the hood, its opening, and the V-shaped light inside.
HOOD = [(512, 90), (690, 170), (800, 360), (830, 600), (930, 790), (960, 960), (64, 960), (94, 790), (194, 600), (224, 360), (334, 170)]
FACE = [(512, 235), (640, 310), (700, 470), (680, 650), (512, 830), (344, 650), (324, 470), (384, 310)]
EYES = [(375, 440), (455, 455), (512, 610), (569, 455), (649, 440), (545, 720), (479, 720)]

#: One corner of a shape.
Point = tuple[int, int]


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------


def make_plate() -> Image.Image:
    """Draw the dark plate with round corners.

    Returns:
        The plate on a clear picture.
    """
    plate = Image.new("RGBA", (SIZE, SIZE))
    ImageDraw.Draw(plate).rounded_rectangle((16, 16, SIZE - 16, SIZE - 16), 190, NIGHT, EDGE, 14)
    return plate


def add_shape(picture: Image.Image, points: list[Point], color: str, glow: int = 0) -> None:
    """Draw a filled shape, with light around it if wanted.

    Args:
        picture: Picture to draw on.
        points: Corners of the shape.
        color: Color of the shape.
        glow: Width of the light, or 0.
    """
    shape = Image.new("RGBA", picture.size)
    ImageDraw.Draw(shape).polygon(points, color)
    if glow:
        picture.alpha_composite(shape.filter(ImageFilter.GaussianBlur(glow)))
    picture.alpha_composite(shape)


def draw_fv() -> Image.Image:
    """Draw FV as a disturbed terminal signal, with a cursor below.

    Returns:
        The finished picture.
    """
    picture = make_plate()
    for shift, color, glow in ((-16, RED, 0), (16, "#1fb6ff", 0), (0, GREEN, 30)):
        for letter in LETTERS:
            add_shape(picture, [(x + shift, y) for x, y in letter], color, glow)
    for top, height, way in SLICES:
        picture.paste(picture.crop((90, top, 934, top + height)), (90 + way, top))
    add_shape(picture, [(110, 850), (440, 850), (440, 905), (110, 905)], LIGHT, 14)
    return ImageChops.multiply(picture, clip_plate())


def draw_badge() -> Image.Image:
    """Draw FV without a plate, for the screen of Booth Mode.

    Returns:
        The letters on a clear picture.
    """
    picture = Image.new("RGBA", (SIZE, SIZE))
    for shift, color, glow in ((-12, "#1c8f52", 0), (0, LIGHT, 22)):
        for letter in LETTERS:
            add_shape(picture, [(x + shift, y) for x, y in letter], color, glow)
    for top, height, way in SLICES:
        picture.paste(picture.crop((90, top, 934, top + height)), (90 + way, top))
    add_shape(picture, [(110, 850), (440, 850), (440, 905), (110, 905)], GREEN, 14)
    return picture


def draw_hood() -> Image.Image:
    """Draw a person in a hood. The light in the dark face is a V.

    Returns:
        The finished picture.
    """
    picture = make_plate()
    add_shape(picture, HOOD, EDGE)
    add_shape(picture, [(512 + (x - 512) * 94 // 100, y + 26) for x, y in HOOD], CLOTH)
    add_shape(picture, FACE, "#020405")
    add_shape(picture, EYES, GREEN, 34)
    return ImageChops.multiply(picture, clip_plate())


def draw_prompt() -> Image.Image:
    """Draw a terminal that shows a V and a cursor.

    Returns:
        The finished picture.
    """
    picture = make_plate()
    add_shape(picture, [(110, 280), (200, 280), (390, 512), (200, 744), (110, 744), (290, 512)], EDGE)
    add_shape(picture, [(400 + (x - 190) * 7 // 9, y) for x, y in LETTER], GREEN, 30)
    add_shape(picture, [(400, 870), (900, 870), (900, 930), (400, 930)], RED, 18)
    return picture


def draw_glitch() -> Image.Image:
    """Draw a large V that is cut into shifted slices.

    Returns:
        The finished picture.
    """
    letters = make_plate()
    for shift, color in ((-34, RED), (34, GREEN), (0, LIGHT)):
        add_shape(letters, [(x + shift, y) for x, y in LETTER], color)
    for top, shift in ((330, 60), (520, -70), (690, 50)):
        letters.paste(letters.crop((170, top, 850, top + 70)), (170 + shift, top))
    return letters


def clip_plate() -> Image.Image:
    """Make a white picture that is clear outside of the plate.

    Returns:
        Picture to multiply with.
    """
    mask = make_plate().getchannel("A")
    white = Image.new("L", mask.size, 255)
    return Image.merge("RGBA", (white, white, white, mask))


#: Designs by name.
DESIGNS: dict[str, Callable[[], Image.Image]] = {"fv": draw_fv, "hood": draw_hood, "prompt": draw_prompt, "glitch": draw_glitch}


# ---------------------------------------------------------------------------
# Program
# ---------------------------------------------------------------------------


def save_icon(picture: Image.Image, folder: Path) -> None:
    """Save the icon for the window and for the file.

    Args:
        picture: Finished design.
        folder: Where it goes.
    """
    small = picture.resize((256, 256), Image.Resampling.LANCZOS)
    small.save(folder / "icon_win.png")
    small.save(folder / "icon.ico", sizes=SIZES)


def main(argv: list[str] | None = None) -> int:
    """Draw one design and save it.

    Args:
        argv: Name of the design and folder, or None for the command line.

    Returns:
        Exit code, 0 for success.
    """
    name, folder = argv or sys.argv[1:]
    if name == "badge":
        draw_badge().save(Path(folder) / "badge.png")
    else:
        save_icon(DESIGNS[name](), Path(folder))
    print(f"Made: {name}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
