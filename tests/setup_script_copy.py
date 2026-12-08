"""Keep the setup script's two copies identical.

``stdata360_setup.sh`` is the reference copy: people read it and the unit
tests run it. ``net install`` does not copy ``.sh`` files, so the copy that
users run lives in ``stdata360.ado``: the program ``stdata360_setup_script``
writes it, one ``file write`` command per line, between the comment lines
``// BEGIN stdata360_setup.sh`` and ``// END stdata360_setup.sh``. Each dollar
sign is written as ``\\$`` there, so that Stata does not read it as a global.

Usage, after editing ``stdata360_setup.sh``:
    python tests/setup_script_copy.py --update   # rewrite the ado-file copy
    python tests/setup_script_copy.py            # check only; exit 1 if they differ
"""

from __future__ import annotations

import sys
from pathlib import Path

REPOSITORY = Path(__file__).resolve().parents[1]
SCRIPT = REPOSITORY / "stdata360_setup.sh"
COMMAND = REPOSITORY / "stdata360.ado"
BEGIN = "// BEGIN stdata360_setup.sh"
END = "// END stdata360_setup.sh"
PREFIX = "file write `fh' `\""
SUFFIX = "\"' _n"
INDENT = "    "


def forbidden_in_script(script: str) -> list[str]:
    """Characters Stata would read as its own syntax inside compound quotes."""
    problems = []
    if "`" in script:
        problems.append("a backtick")
    if "\"'" in script:
        problems.append("a double quote followed by an apostrophe")
    if "\\$" in script:
        problems.append("a backslash before a dollar sign")
    return problems


def ado_lines(script: str) -> list[str]:
    """The ``file write`` lines that write ``script``, indented as in the program."""
    return [INDENT + PREFIX + line.replace("$", "\\$") + SUFFIX
            for line in script.split("\n")[:-1]]


def block_bounds(lines: list[str]) -> tuple[int, int]:
    """Index of the BEGIN line and of the END line in the ado-file."""
    marks = [line.strip() for line in lines]
    if marks.count(BEGIN) != 1 or marks.count(END) != 1:
        raise ValueError("stdata360.ado must hold exactly one BEGIN and one END line")
    begin, end = marks.index(BEGIN), marks.index(END)
    if end < begin:
        raise ValueError("END comes before BEGIN in stdata360.ado")
    return begin, end


def script_from_ado(command: str) -> str:
    """Rebuild the script from the ado-file lines between BEGIN and END."""
    lines = command.split("\n")
    begin, end = block_bounds(lines)
    rebuilt = []
    for line in lines[begin + 1:end]:
        text = line.strip()
        if not (text.startswith(PREFIX) and text.endswith(SUFFIX)):
            raise ValueError(f"Unexpected line in the script block: {line!r}")
        rebuilt.append(line.lstrip()[len(PREFIX):-len(SUFFIX)].replace("\\$", "$"))
    return "\n".join(rebuilt) + "\n"


def updated_command(command: str, script: str) -> str:
    lines = command.split("\n")
    begin, end = block_bounds(lines)
    return "\n".join(lines[:begin + 1] + ado_lines(script) + lines[end:])


def main(arguments: list[str]) -> int:
    script = SCRIPT.read_text(encoding="utf-8")
    problems = forbidden_in_script(script)
    if problems:
        sys.stderr.write(f"stdata360_setup.sh holds {', '.join(problems)}.\n")
        return 1
    command = COMMAND.read_text(encoding="utf-8")
    if "--update" in arguments:
        COMMAND.write_text(updated_command(command, script), encoding="utf-8")
        command = COMMAND.read_text(encoding="utf-8")
    if script_from_ado(command) != script:
        sys.stderr.write("The copy in stdata360.ado differs from stdata360_setup.sh. "
                         "Run: python tests/setup_script_copy.py --update\n")
        return 1
    sys.stdout.write("The two copies of the setup script are identical.\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
