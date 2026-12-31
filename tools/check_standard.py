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
# File:    check_standard.py
# Desc:    Check every source file against the strict Kevin Thomas standard.
# Created: 2026
r"""Check every source file against the strict Kevin Thomas standard.

Assembler files need a header block, a documented header on every function and
a comment on every instruction. Python files need the MIT header, docstrings,
full type annotations and functions of at most eight lines. Scripts need the
header with FILE, DESCRIPTION and BRIEF, and a comment above every section. No file may name
a folder of another project, because FighterVex stands alone.

    python tools/check_standard.py

See Also:
--------
* ``format_asm.py`` -- repairs the columns that this program checks.
"""

from __future__ import annotations

import ast
import re
import sys
from collections.abc import Iterator
from pathlib import Path

from format_asm import COMMENT_WIDTH, format_text, split_comment

# ---------------------------------------------------------------------------
# Rules
# ---------------------------------------------------------------------------

#: Folder of the project.
ROOT = Path(__file__).resolve().parent.parent
#: Folders that hold our own files.
FOLDERS = ("src", "tools", "tests")
#: Most lines that the body of a Python function may have.
MAX_BODY = 8
#: Fields of the header block of an assembler file.
ASM_FIELDS = ("FILE:", "DESCRIPTION:", "AUTHOR: Kevin Thomas", "CREATION DATE:", "UPDATE DATE:")
#: Fields of the header of an assembler function.
DOC_FIELDS = ("@brief", "@details", "@param", "@retval")
#: Fields of the header of a script, in their order.
SCRIPT_FIELDS = ("# ====", "# FILE:", "# DESCRIPTION:", "# BRIEF:", "# AUTHOR: Kevin Thomas", "# CREATION DATE:", "# UPDATE DATE:")
#: Names of other projects, written so that this file does not match itself.
FOREIGN = re.compile("A-" + r"1226|A[\\/]" + "ASM", re.IGNORECASE)
#: Matches a label that starts a function.
FUNCTION = re.compile(r"^([A-Za-z]\w*):$")
#: Function node types of Python.
FUNCTIONS = (ast.FunctionDef, ast.AsyncFunctionDef)


# ---------------------------------------------------------------------------
# Assembler
# ---------------------------------------------------------------------------


def doc_above(lines: list[str], index: int) -> str:
    """Collect the comment block above a line.

    Args:
        lines: Lines of the file.
        index: Index of the function label.

    Returns:
        The comment block, joined with line ends.
    """
    start = index
    while start and lines[start - 1].startswith((";", "global", "export")):
        start -= 1
    return "\n".join(lines[start:index])


def code_part(lines: list[str]) -> list[str]:
    """Cut off constants and variables, whose labels are no functions.

    Args:
        lines: Lines of the file.

    Returns:
        The lines in front of the first data section.
    """
    ends = [i for i, line in enumerate(lines) if line.startswith(("section .rdata", "section .data", "section .bss"))]
    return lines[: min(ends, default=len(lines))]


def check_functions(lines: list[str]) -> Iterator[str]:
    """Check the header of every function.

    Args:
        lines: Lines of the file.

    Yields:
        One message for each missing field.
    """
    for index, line in enumerate(code_part(lines)):
        if match := FUNCTION.match(split_comment(line)[0]):
            doc = doc_above(lines, index)
            yield from (f"{index + 1}: {match[1]} has no {f}" for f in DOC_FIELDS if f not in doc)


def check_comments(lines: list[str]) -> Iterator[str]:
    """Check that every instruction and field has a comment.

    Args:
        lines: Lines of the file.

    Yields:
        One message for each line without a comment.
    """
    for index, line in enumerate(lines):
        if line.startswith("  ") and not split_comment(line)[1]:
            yield f"{index + 1}: no comment: {line.strip()}"


def check_width(lines: list[str]) -> Iterator[str]:
    """Check that no code is so long that it moves its comment.

    Args:
        lines: Lines of the file.

    Yields:
        One message for each line that is too long.
    """
    for index, line in enumerate(lines):
        code, comment = split_comment(line)
        if code and comment and len(code) > COMMENT_WIDTH:
            yield f"{index + 1}: code is too long for the column of comments, use two lines"


def check_asm(text: str) -> Iterator[str]:
    """Check one assembler file.

    Args:
        text: Contents of the file.

    Yields:
        One message for each fault.
    """
    lines = text.split("\n")
    yield from (f"1: header has no {field}" for field in ASM_FIELDS if field not in text)
    yield from check_functions(lines)
    yield from check_comments(lines)
    yield from check_width(lines)
    if format_text(text) != text:
        yield "1: columns are not lined up, run format_asm.py"


# ---------------------------------------------------------------------------
# Python
# ---------------------------------------------------------------------------


def body_lines(node: ast.FunctionDef) -> int:
    """Count the lines of a function body without its docstring.

    Args:
        node: The function.

    Returns:
        Number of lines from the first statement to the last.
    """
    body = node.body[1:] if ast.get_docstring(node) else node.body
    return body[-1].end_lineno - body[0].lineno + 1 if body else 0


def check_function(node: ast.FunctionDef) -> Iterator[str]:
    """Check one Python function.

    Args:
        node: The function.

    Yields:
        One message for each fault.
    """
    if body_lines(node) > MAX_BODY:
        yield f"{node.lineno}: {node.name} has {body_lines(node)} lines, limit is {MAX_BODY}"
    if not ast.get_docstring(node):
        yield f"{node.lineno}: {node.name} has no docstring"
    if node.returns is None or any(a.annotation is None for a in node.args.args if a.arg not in ("self", "cls")):
        yield f"{node.lineno}: {node.name} is not fully annotated"


def check_python(text: str) -> Iterator[str]:
    """Check one Python file.

    Args:
        text: Contents of the file.

    Yields:
        One message for each fault.
    """
    tree = ast.parse(text)
    if "# MIT License" not in text or not ast.get_docstring(tree):
        yield "1: needs the MIT header and a module docstring"
    for node in ast.walk(tree):
        if isinstance(node, FUNCTIONS):
            yield from check_function(node)


# ---------------------------------------------------------------------------
# Scripts
# ---------------------------------------------------------------------------


def check_script(text: str) -> Iterator[str]:
    """Check one PowerShell script.

    Args:
        text: Contents of the file.

    Yields:
        One message for each fault.
    """
    header, *sections = text.rstrip().split("\n\n")
    places = [header.find(field) for field in SCRIPT_FIELDS]
    if places[0] != 0 or -1 in places or places != sorted(places):
        yield "1: header does not follow the standard"
    yield from (f"1: no comment above: {s.splitlines()[0]}" for s in sections if not s.startswith("# "))


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


#: Check for each kind of file.
CHECKS = {".asm": check_asm, ".inc": check_asm, ".py": check_python, ".ps1": check_script}


def check_file(path: Path) -> list[str]:
    """Check one file with the rules of its language.

    Args:
        path: File to check.

    Returns:
        All messages for the file.
    """
    text = path.read_text(encoding="utf-8")
    faults = [f"{text[: m.start()].count(chr(10)) + 1}: names another project" for m in FOREIGN.finditer(text)]
    if check := CHECKS.get(path.suffix):
        faults += check(text)
    return faults


def main() -> int:
    """Check all files of the project.

    Returns:
        ``0`` if everything follows the standard, else ``1``.
    """
    files = [p for f in FOLDERS for p in sorted((ROOT / f).glob("*.*")) if p.is_file()]
    files += sorted(ROOT.glob("*.ps1"))
    faults = [f"{p.relative_to(ROOT)}:{fault}" for p in files for fault in check_file(p)]
    print("\n".join(faults) or f"Standard: {len(files)} files, no faults")
    return 1 if faults else 0


if __name__ == "__main__":
    sys.exit(main())
