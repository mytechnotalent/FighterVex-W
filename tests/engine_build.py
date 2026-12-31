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
# File:    engine_build.py
# Desc:    Link a test program with modules of the engine.
# Created: 2026
"""Link a test program with modules of the engine.

The object files come from ``build.ps1``.
"""

from __future__ import annotations

import os
import subprocess
from collections.abc import Iterable
from pathlib import Path

# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

#: Folder of the project.
ROOT = Path(__file__).resolve().parent.parent
#: Folder of the compiler.
COMPILER = Path(r"C:\msys64\mingw64\bin")
#: Folder of the object files.
OBJECTS = ROOT / "build" / "engine"
#: Options of the compiler. A test program may replace functions of raylib.
OPTIONS = ("-O2", "-Wall", "-Werror", "-static", "-Wl,--allow-multiple-definition")
#: Folder of raylib, and the libraries of the system that it needs.
LIBRARIES = (f"-L{ROOT / 'lib'}", "-lraylib", "-lopengl32", "-lgdi32", "-lwinmm")


# ---------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------


def link_program(program: Path, source: str, modules: Iterable[str]) -> None:
    """Compile a test program and link it with modules of the engine.

    Args:
        program: Where to write it.
        source: Name of the C file in ``tests``.
        modules: Names of the modules.
    """
    parts = [OBJECTS / f"{name}.o" for name in modules]
    command = [COMPILER / "gcc", *OPTIONS, ROOT / "tests" / source, *parts, *LIBRARIES, "-o", program]
    path = os.environ | {"PATH": f"{COMPILER}{os.pathsep}{os.environ['PATH']}"}
    subprocess.run(command, check=True, env=path)
