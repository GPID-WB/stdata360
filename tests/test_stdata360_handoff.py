"""Offline tests for the pure-Python parts of the stdata360 package.

These tests need neither Stata nor the Data360 service. Stata's Python tools
(``sfi``) exist only inside Stata, so the tests put a small stand-in in their
place.
"""

import ast
import re
import sys
import unittest
from importlib.metadata import PackageNotFoundError
from importlib.util import find_spec
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

PACKAGE_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(PACKAGE_ROOT))
try:
    import stdata360_handoff as handoff
finally:
    sys.path.pop(0)

TESTED = {
    "tested_python": "3.13",
    "tested_pyxcore_version": "0.9.0",
    "tested_pyxcore_commit": "0c43e68c18578df5fde3b866a4aa9dc46110d86b",
    "tested_pyxcore_archive": "https://github.com/tonyfujs/py-xcore/archive/refs/tags/v0.9.0.zip",
}
COMMAND_FILE = PACKAGE_ROOT / "stdata360.ado"


def assess(python_version: str = "3.13.13", pyxcore_version: str = "0.9.0",
           pyxcore_commit: str = "", pyxcore_url: str = TESTED["tested_pyxcore_archive"]):
    return handoff.assess_setup(
        python_version=python_version, pyxcore_version=pyxcore_version,
        pyxcore_commit=pyxcore_commit, pyxcore_url=pyxcore_url, **TESTED,
    )


class FakeMacro:
    """Stand-in for ``sfi.Macro``: Stata locals kept in a dictionary."""

    values: dict[str, str] = {}

    @classmethod
    def getLocal(cls, name: str) -> str:
        return cls.values.get(name, "")

    @classmethod
    def setLocal(cls, name: str, value: str) -> None:
        cls.values[name] = value


def report_with(reader, python_version: str = "3.13.13") -> dict[str, str]:
    """Run ``report_setup`` as Stata would, with a replaced version reader."""
    FakeMacro.values = {"python_version": python_version, **TESTED}
    with (
        patch.dict(sys.modules, {"sfi": SimpleNamespace(Macro=FakeMacro)}),
        patch.object(handoff, "read_pyxcore_install", reader),
    ):
        handoff.report_setup()
    return FakeMacro.values


def command_code_lines(*, with_script: bool = False) -> list[str]:
    """Lines of the command that Stata runs: no comments and no messages.

    The setup script's lines (``file write`` lines between the BEGIN and END
    comments) are left out unless ``with_script`` is true: they are shell
    text that the command writes to a file, not Stata commands.
    """
    lines = []
    in_script = False
    for raw in COMMAND_FILE.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if line == "// BEGIN stdata360_setup.sh":
            in_script = True
        elif line == "// END stdata360_setup.sh":
            in_script = False
        if in_script and not with_script:
            continue
        if line and not line.startswith(("//", "*", "display ")):
            lines.append(line)
    return lines


class TestedOrNotTests(unittest.TestCase):
    def test_tested_setup_has_no_failure_warning_or_note(self) -> None:
        result = assess()
        self.assertEqual((result.failure, result.warning, result.note), ("", "", ""))

    def test_supported_but_untested_python_gets_a_note(self) -> None:
        for version in ("3.11.9", "3.12.4", "3.14.0", "3.11", "3.14.2"):
            with self.subTest(version=version):
                result = assess(python_version=version)
                self.assertEqual(result.note, "python_untested")
                self.assertEqual((result.failure, result.warning), ("", ""))

    def test_tested_python_gets_no_note(self) -> None:
        for version in ("3.13.13", "3.13.0", "3.13"):
            with self.subTest(version=version):
                self.assertEqual(assess(python_version=version).note, "")

    def test_tested_archive_address_is_accepted(self) -> None:
        result = assess(pyxcore_commit="", pyxcore_url=TESTED["tested_pyxcore_archive"])
        self.assertEqual((result.failure, result.warning), ("", ""))

    def test_tested_commit_is_accepted(self) -> None:
        result = assess(pyxcore_commit=TESTED["tested_pyxcore_commit"], pyxcore_url="")
        self.assertEqual((result.failure, result.warning), ("", ""))

    def test_unknown_source_passes_with_a_warning(self) -> None:
        result = assess(pyxcore_commit="", pyxcore_url="")
        self.assertEqual((result.failure, result.warning), ("", "source_unknown"))

    def test_empty_tested_values_match_nothing(self) -> None:
        result = handoff.assess_setup(
            python_version="3.13.13", pyxcore_version="0.9.0", pyxcore_commit="",
            pyxcore_url="", tested_python="3.13", tested_pyxcore_version="0.9.0",
            tested_pyxcore_commit="", tested_pyxcore_archive="")
        self.assertEqual((result.failure, result.warning), ("", "source_unknown"))

    def test_different_commit_passes_with_a_warning(self) -> None:
        result = assess(pyxcore_commit="0" * 40, pyxcore_url="")
        self.assertEqual((result.failure, result.warning), ("", "source_differs"))

    def test_different_archive_passes_with_a_warning(self) -> None:
        for url in ("https://github.com/tonyfujs/py-xcore/archive/refs/tags/v0.7.0.zip",
                    "https://example.org/py-xcore-0.9.0.zip",
                    TESTED["tested_pyxcore_archive"] + "/"):
            with self.subTest(url=url):
                result = assess(pyxcore_commit="", pyxcore_url=url)
                self.assertEqual((result.failure, result.warning), ("", "source_differs"))

    def test_old_warning_names_are_gone(self) -> None:
        source = (PACKAGE_ROOT / "stdata360_handoff.py").read_text(encoding="utf-8")
        command = COMMAND_FILE.read_text(encoding="utf-8")
        for name in ("commit_unknown", "commit_differs"):
            self.assertNotIn(name, source)
            self.assertNotIn(name, command)

    def test_other_library_version_is_a_failure(self) -> None:
        for version in ("0.7.0", "0.9.1", "0.9", "1.0.0", ""):
            with self.subTest(version=version):
                result = assess(pyxcore_version=version)
                self.assertEqual(result.failure, "pyxcore_untested")


class VersionReaderTests(unittest.TestCase):
    @staticmethod
    def distribution(version: str, direct_url: str | None) -> SimpleNamespace:
        return SimpleNamespace(version=version, read_text=lambda name: direct_url)

    def read_with(self, direct_url: str | None) -> tuple[str, str, str]:
        with (
            patch.object(handoff, "import_module") as importer,
            patch.object(handoff, "distribution",
                         return_value=self.distribution("0.9.0", direct_url)),
        ):
            result = handoff.read_pyxcore_install()
        importer.assert_called_once_with("py_xcore")
        return result

    def test_reads_version_and_recorded_commit(self) -> None:
        record = '{"url": "https://example.org/x", "vcs_info": {"vcs": "git", "commit_id": "abc123"}}'
        self.assertEqual(self.read_with(record), ("0.9.0", "abc123", ""))

    def test_reads_the_archive_address(self) -> None:
        url = TESTED["tested_pyxcore_archive"]
        record = '{"url": "%s", "archive_info": {}}' % url
        self.assertEqual(self.read_with(record), ("0.9.0", "", url))

    def test_address_without_archive_record_is_not_reported(self) -> None:
        # A folder or editable install records a file address, not an archive.
        record = '{"url": "file:///tmp/py-xcore", "dir_info": {"editable": true}}'
        self.assertEqual(self.read_with(record), ("0.9.0", "", ""))

    def test_commit_and_address_are_empty_when_not_recorded(self) -> None:
        for record in (None, "", "not json", "[]", '{"url": "x"}', '{"vcs_info": {"commit_id": 5}}',
                       '{"url": 5, "archive_info": {}}', '{"archive_info": {}}'):
            with self.subTest(record=record):
                self.assertEqual(self.read_with(record), ("0.9.0", "", ""))

    def test_library_that_cannot_be_imported_raises_import_error(self) -> None:
        with (
            patch.object(handoff, "import_module", side_effect=ModuleNotFoundError("No module named 'py_xcore'")),
            patch.object(handoff, "distribution") as records,
            self.assertRaises(ImportError),
        ):
            handoff.read_pyxcore_install()
        records.assert_not_called()

    def test_importable_library_without_install_record_has_empty_version(self) -> None:
        with (
            patch.object(handoff, "import_module"),
            patch.object(handoff, "distribution", side_effect=PackageNotFoundError("py-xcore")),
        ):
            self.assertEqual(handoff.read_pyxcore_install(), ("", "", ""))

    @unittest.skipUnless(find_spec("py_xcore"), "py-xcore is not installed in this Python")
    def test_reads_the_installed_library(self) -> None:
        version, commit, url = handoff.read_pyxcore_install()
        self.assertRegex(version, r"^[0-9]+\.[0-9]+")
        self.assertRegex(commit, r"^([0-9a-f]{40})?$")
        self.assertRegex(url, r"^(https://\S+)?$")


class ReportSetupTests(unittest.TestCase):
    def test_tested_library_is_reported_to_stata(self) -> None:
        values = report_with(lambda: ("0.9.0", "", TESTED["tested_pyxcore_archive"]))
        self.assertEqual(values["handoff_failure"], "")
        self.assertEqual(values["pyxcore_version"], "0.9.0")
        self.assertEqual(values["pyxcore_commit"], "")
        self.assertEqual(values["pyxcore_url"], TESTED["tested_pyxcore_archive"])
        self.assertEqual((values["handoff_warning"], values["handoff_note"]), ("", ""))

    def test_tested_commit_is_reported_to_stata(self) -> None:
        values = report_with(lambda: ("0.9.0", TESTED["tested_pyxcore_commit"], ""))
        self.assertEqual(values["pyxcore_commit"], TESTED["tested_pyxcore_commit"])
        self.assertEqual((values["handoff_failure"], values["handoff_warning"]), ("", ""))

    def test_missing_library_is_reported_with_the_python_error(self) -> None:
        def reader() -> tuple[str, str, str]:
            raise ModuleNotFoundError("No module named 'py_xcore'")

        values = report_with(reader)
        self.assertEqual(values["handoff_failure"], "pyxcore_missing")
        self.assertEqual(values["handoff_detail"], "ModuleNotFoundError: No module named 'py_xcore'")
        self.assertEqual((values["pyxcore_version"], values["pyxcore_commit"],
                          values["pyxcore_url"]), ("", "", ""))

    def test_other_version_is_reported_as_untested(self) -> None:
        values = report_with(lambda: ("0.7.0", "abc", ""))
        self.assertEqual(values["handoff_failure"], "pyxcore_untested")
        self.assertEqual(values["pyxcore_version"], "0.7.0")

    def test_warning_and_note_reach_stata(self) -> None:
        values = report_with(lambda: ("0.9.0", "", ""), python_version="3.12.4")
        self.assertEqual(values["handoff_failure"], "")
        self.assertEqual(values["handoff_warning"], "source_unknown")
        self.assertEqual(values["handoff_note"], "python_untested")

    def test_unexpected_error_is_not_reported_as_a_planned_failure(self) -> None:
        def reader() -> tuple[str, str, str]:
            raise KeyError("defect")

        with self.assertRaises(KeyError):
            report_with(reader)
        self.assertNotIn("handoff_failure", FakeMacro.values)


class PackageFileTests(unittest.TestCase):
    def test_command_and_handoff_share_one_version(self) -> None:
        command = COMMAND_FILE.read_text(encoding="utf-8")
        header = re.search(r"^\*! version ([0-9.]+)", command, re.MULTILINE)
        constant = re.search(r'return local version "([0-9.]+)"', command)
        self.assertIsNotNone(header)
        self.assertIsNotNone(constant)
        self.assertEqual(header.group(1), handoff.HANDOFF_VERSION)
        self.assertEqual(constant.group(1), handoff.HANDOFF_VERSION)

    def test_help_file_and_manifest_name_the_same_version(self) -> None:
        help_file = (PACKAGE_ROOT / "stdata360.sthlp").read_text(encoding="utf-8")
        manifest = (PACKAGE_ROOT / "stdata360.pkg").read_text(encoding="utf-8")
        help_version = re.search(r"^\{\* \*! version ([0-9.]+)", help_file, re.MULTILINE)
        manifest_version = re.search(r"^d Pilot version ([0-9.]+)\.", manifest, re.MULTILINE)
        self.assertIsNotNone(help_version)
        self.assertIsNotNone(manifest_version)
        self.assertEqual(help_version.group(1), handoff.HANDOFF_VERSION)
        self.assertEqual(manifest_version.group(1), handoff.HANDOFF_VERSION)

    def test_command_passes_user_text_on_without_expanding_it(self) -> None:
        command = COMMAND_FILE.read_text(encoding="utf-8")
        self.assertIn("stdata360_check `macval(rest)'", command)
        self.assertIn("stdata360_get `macval(rest)'", command)
        self.assertIn("stdata360_setup `macval(rest)'", command)
        self.assertIn("confirm new frame `macval(frame)'", command)
        self.assertNotRegex(command, r"stdata360_(check|get|setup) `rest'")
        # Every use of the subcommand word goes through macval().
        self.assertNotIn("`subcommand'", command)
        self.assertEqual(command.count("`macval(subcommand)'"), 5)

    def test_manifest_installs_the_three_package_files(self) -> None:
        manifest = (PACKAGE_ROOT / "stdata360.pkg").read_text(encoding="utf-8")
        installed = re.findall(r"^f (\S+)$", manifest, re.MULTILINE)
        self.assertEqual(installed, ["stdata360.ado", "stdata360.sthlp", "stdata360_handoff.py"])
        # net install skips .sh files, so the setup script is never listed (plan F8).
        self.assertNotIn("stdata360_setup.sh", manifest)

    def test_version_is_0_3_0_in_all_four_places(self) -> None:
        self.assertEqual(handoff.HANDOFF_VERSION, "0.3.0")
        command = COMMAND_FILE.read_text(encoding="utf-8")
        self.assertRegex(command, r"^\*! version 0\.3\.0 ")

    def test_own_return_codes_are_distinct_and_outside_stata_ranges(self) -> None:
        command = COMMAND_FILE.read_text(encoding="utf-8")
        codes = dict(re.findall(r"^\s*local (\w+)\s+(8[0-9]{3})$", command, re.MULTILINE))
        self.assertEqual(sorted(codes), sorted([
            "python_unavailable", "python_unsupported", "handoff_unavailable",
            "pyxcore_missing", "pyxcore_untested", "download_failed", "transfer_failed",
            "setup_unavailable", "setup_failed", "python_other_started",
            "request_refused", "no_data",
        ]))
        self.assertEqual(len(set(codes.values())), len(codes))
        # Existing codes keep their meaning; the setup codes follow them.
        self.assertEqual(codes, {
            "python_unavailable": "8361", "python_unsupported": "8362",
            "handoff_unavailable": "8363", "pyxcore_missing": "8364",
            "pyxcore_untested": "8365", "download_failed": "8366", "transfer_failed": "8367",
            "setup_unavailable": "8368", "setup_failed": "8369", "python_other_started": "8370",
            "request_refused": "8371", "no_data": "8372",
        })

    def test_command_changes_no_permanent_setting(self) -> None:
        # The only setting the command changes is Python, for the session, in
        # one place (the switch to the private Python). The only outside
        # program it runs is the setup script, in one place.
        forbidden = re.compile(
            r"^(capture\s+|quietly\s+|noisily\s+)*"
            r"(set\s|python\s+set|sysdir\s|adopath\s|shell\b|xshell\b|winexec\b|!|net\s|ssc\s|"
            r"ado\s|copy\s|import\s|use\s+http)"
        )
        offending = [line for line in command_code_lines() if forbidden.search(line)]
        self.assertEqual(offending, [
            "python set exec `\"`private'\"'",
            'shell /bin/sh "`script\'" "`status\'" "`home\'" "`private_python\'" '
            '"`pyxcore_archive\'" "`pyxcore_version\'" "`uv_installer\'" "`pyxcore_constraints\'"',
        ])
        # pip appears only in message text, which is shown and never run.
        for line in command_code_lines():
            if not line.startswith("local manual_install "):
                self.assertNotIn("pip", line)
        # Never "permanently", anywhere in the file: code, messages or script.
        for line in command_code_lines(with_script=True):
            self.assertNotIn("permanently", line)
        source = COMMAND_FILE.read_text(encoding="utf-8")
        code_permanently = [line for line in source.splitlines()
                            if "permanently" in line and not line.strip().startswith(
                                ("//", "display as error"))]
        self.assertEqual(code_permanently, [])

    def test_handoff_imports_no_network_or_installer_library(self) -> None:
        tree = ast.parse((PACKAGE_ROOT / "stdata360_handoff.py").read_text(encoding="utf-8"))
        imported: set[str] = set()
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                imported.update(alias.name.split(".")[0] for alias in node.names)
            elif isinstance(node, ast.ImportFrom) and node.module:
                imported.add(node.module.split(".")[0])
        refused = {"socket", "ssl", "http", "urllib", "urllib3", "requests", "httpx", "aiohttp",
                   "ftplib", "smtplib", "subprocess", "pip", "ensurepip", "venv", "os"}
        self.assertEqual(imported & refused, set())

    def test_command_pastes_no_value_into_python_code(self) -> None:
        # Values reach Python through locals that Python reads; a Python line
        # in the command never expands a macro.
        runs_python = re.compile(r"^((capture|noisily|quietly)\s+)*python\s*:")
        python_lines = [line for line in command_code_lines() if runs_python.match(line)]
        self.assertTrue(any("get_table()" in line for line in python_lines))
        for line in python_lines:
            self.assertNotIn("`", line)


# ---- stdata360 get ----------------------------------------------------------

REQUEST = {
    "endpoint": "https://idpms-qa.worldbank.org/disseminate/sdmx",
    "agency": "WB.DEC",
    "dataflow": "DF_WDI_POPULATION",
    "key": "KEN.POP._T._T._T.PS.A",
    "start": "2015",
}
NAME_PATTERN = re.compile(r"[A-Za-z_][A-Za-z0-9_]{0,31}")


def valid_name(name: str) -> bool:
    """Stand-in for Stata's own judgement of a variable name, for plain words."""
    return bool(NAME_PATTERN.fullmatch(name)) and name not in {"_N", "_n", "byte", "if", "in"}


def table(names: list, rows: list[list]) -> "handoff.Table":
    columns = [[row[index] for row in rows] for index in range(len(names))]
    return handoff.Table(names=names, columns=columns, rows=len(rows))


class StubClient:
    """Stand-in for a py-xcore client: records calls, returns a table or raises."""

    def __init__(self, data: object = None, error: BaseException | None = None) -> None:
        self.data = data
        self.error = error
        self.calls: list[tuple[tuple, dict]] = []
        self.closed = 0

    def get_data(self, *args: object, **kwargs: object) -> SimpleNamespace:
        self.calls.append((args, kwargs))
        if self.error is not None:
            raise self.error
        return SimpleNamespace(data=self.data)

    def close(self) -> None:
        self.closed += 1


def text_data(names: list[str], rows: list[list[str | None]]):
    """A table with Arrow-backed text columns, like the one py-xcore returns."""
    import pandas as pd

    data = pd.DataFrame({
        index: pd.array([row[index] for row in rows], dtype="string[pyarrow]")
        for index in range(len(names))
    })
    data.columns = names
    return data


class FakeFrame:
    """Stand-in for ``sfi.Frame``: frames kept in a dictionary."""

    frames: dict[str, dict] = {}
    fail_on_store = 0
    stores = 0

    def __init__(self, name: str) -> None:
        self.name = name

    @classmethod
    def reset(cls, fail_on_store: int = 0) -> None:
        cls.frames, cls.fail_on_store, cls.stores = {}, fail_on_store, 0

    @classmethod
    def create(cls, name: str) -> "FakeFrame":
        if name in cls.frames:
            raise SystemError("frame exists")
        cls.frames[name] = {"rows": 0, "variables": []}
        return cls(name)

    def setObsTotal(self, rows: int) -> None:
        self.frames[self.name]["rows"] = rows

    def addVarStr(self, name: str, length: int) -> None:
        rows = self.frames[self.name]["rows"]
        self.frames[self.name]["variables"].append([name, length, [""] * rows])

    def store(self, var: int, obs: None, val: list[str], selectvar: None = None) -> None:
        FakeFrame.stores += 1
        if FakeFrame.stores == FakeFrame.fail_on_store:
            raise TypeError("failed to store the string value in the frame")
        self.frames[self.name]["variables"][var][2] = list(val)


class FakeToolkit:
    """Stand-in for ``sfi.SFIToolkit``: keeps the error lines it is asked to show."""

    printed: list[str] = []

    @staticmethod
    def isValidVariableName(name: str) -> bool:
        return valid_name(name)

    @classmethod
    def errprintln(cls, text: str) -> None:
        cls.printed.append(text)


def get_with(client: StubClient, fail_on_store: int = 0) -> dict[str, str]:
    """Run ``get_table`` as Stata would, with stand-ins for sfi and the client."""
    FakeMacro.values = {**REQUEST, "copy_frame": "__000000"}
    FakeToolkit.printed = []
    FakeFrame.reset(fail_on_store)
    sfi = SimpleNamespace(Macro=FakeMacro, Frame=FakeFrame, SFIToolkit=FakeToolkit)
    with (
        patch.dict(sys.modules, {"sfi": sfi}),
        patch.object(handoff, "make_client", return_value=client) as factory,
    ):
        handoff.get_table()
    factory.assert_called_once_with(REQUEST["endpoint"])
    return FakeMacro.values


class CheckTableTests(unittest.TestCase):
    def assert_refused(self, reason: str, names: list, rows: list[list]) -> str:
        with self.assertRaises(handoff.GetFailure) as refused:
            handoff.check_table(table(names, rows), valid_name)
        self.assertEqual(refused.exception.failure, "transfer_failed")
        self.assertEqual(refused.exception.reason, reason)
        return "\n".join(refused.exception.lines)

    def test_text_table_is_accepted_with_widths_in_bytes(self) -> None:
        widths = handoff.check_table(
            table(["CODE", "NAME", "EMPTY"], [["KEN", "Kényà", ""], ["A", "São Tomé", ""]]),
            valid_name,
        )
        self.assertEqual(widths, [3, len("São Tomé".encode("utf-8")), 1])

    def test_table_with_columns_and_no_rows_is_accepted(self) -> None:
        self.assertEqual(handoff.check_table(table(["CODE", "NOTE"], []), valid_name), [1, 1])

    def test_longest_text_is_counted_in_bytes(self) -> None:
        longest = "é" * 1022 + "a"
        self.assertEqual(len(longest.encode("utf-8")), handoff.MAX_TEXT_BYTES)
        self.assertEqual(handoff.check_table(table(["LONG"], [[longest]]), valid_name), [2045])
        too_long = "é" * 1023
        self.assertLess(len(too_long), handoff.MAX_TEXT_BYTES)
        message = self.assert_refused("text_too_long", ["LONG"], [[too_long]])
        self.assertIn("2046 bytes", message)
        self.assertIn("2045", message)

    def test_cell_that_is_not_text_is_refused(self) -> None:
        for value in (1.5, 7, True, b"bytes"):
            with self.subTest(value=value):
                message = self.assert_refused("not_text", ["CODE", "VALUE"], [["a", "x"], ["b", value]])
                self.assertIn("VALUE", message)
                self.assertIn("row 2", message)

    def test_missing_cell_is_refused_and_empty_text_is_not(self) -> None:
        message = self.assert_refused("missing_cell", ["CODE", "NOTE"], [["a", ""], ["b", None]])
        self.assertIn("NOTE", message)
        self.assertIn("row 2", message)

    def test_not_text_is_reported_before_missing(self) -> None:
        self.assert_refused("not_text", ["VALUE"], [[None], [2.5]])

    def test_invalid_column_name_is_refused(self) -> None:
        for name in ("OBS VALUE", "2bad", "_N", "", "a" * 33, 5):
            with self.subTest(name=name):
                message = self.assert_refused("invalid_name", ["CODE", name], [["a", "b"]])
                self.assertIn(repr(name), message)

    def test_names_stata_reserves_are_refused(self) -> None:
        # Stata's own name check accepts some of these, such as _all and _cons.
        for name in ("_all", "_skip", "_cons", "_b", "strL", "str5", "str2045", "with"):
            with self.subTest(name=name):
                self.assert_refused("invalid_name", ["CODE", name], [["a", "b"]])
        self.assertEqual(handoff.check_table(table(["string", "str", "withdrawn"], [["a", "b", "c"]]),
                                             valid_name), [1, 1, 1])

    def test_text_with_a_nul_character_is_refused(self) -> None:
        message = self.assert_refused("nul_character", ["CODE", "NOTE"], [["a", "x"], ["b", "KEN\x00extra"]])
        self.assertIn("NOTE", message)
        self.assertIn("row 2", message)

    def test_control_characters_and_spaces_other_than_nul_are_accepted(self) -> None:
        cells = [" lead", "trail ", "   ", "a\tb", "two\nlines", "a\rb", "\x01", "{brace}"]
        widths = handoff.check_table(table(["TEXT"], [[cell] for cell in cells]), valid_name)
        self.assertEqual(widths, [max(len(cell.encode("utf-8")) for cell in cells)])

    def test_repeated_column_name_is_refused(self) -> None:
        message = self.assert_refused("repeated_name", ["CODE", "NOTE", "CODE"], [["a", "b", "c"]])
        self.assertIn("CODE", message)

    def test_names_differing_only_in_case_are_distinct(self) -> None:
        self.assertEqual(handoff.check_table(table(["code", "CODE"], [["a", "b"]]), valid_name), [1, 1])


@unittest.skipUnless(find_spec("pandas") and find_spec("pyarrow"), "pandas with pyarrow is needed")
class ReadTableTests(unittest.TestCase):
    def test_reads_names_cells_and_rows_in_order(self) -> None:
        data = text_data(["B", "A", "B"], [["1", "x", ""], ["2", None, "é"]])
        read = handoff.read_table(data)
        self.assertEqual(read.names, ["B", "A", "B"])
        self.assertEqual(read.columns, [["1", "2"], ["x", None], ["", "é"]])
        self.assertEqual(read.rows, 2)

    def test_numbers_stay_numbers_so_the_check_refuses_them(self) -> None:
        import pandas as pd

        read = handoff.read_table(pd.DataFrame({"VALUE": [1.5, float("nan")]}))
        self.assertEqual(read.columns, [[1.5, None]])
        with self.assertRaises(handoff.GetFailure) as refused:
            handoff.check_table(read, valid_name)
        self.assertEqual(refused.exception.reason, "not_text")

    def test_table_with_no_rows(self) -> None:
        read = handoff.read_table(text_data(["A", "B"], []))
        self.assertEqual((read.names, read.columns, read.rows), (["A", "B"], [[], []], 0))

    def test_table_with_its_own_row_labels_is_refused(self) -> None:
        labelled = text_data(["A"], [["x"], ["y"]])
        labelled.index = ["first", "second"]
        named = text_data(["A"], [["x"], ["y"]])
        named.index.name = "ROW"
        reordered = text_data(["A"], [["x"], ["y"]])
        reordered.index = [1, 0]
        repeated = text_data(["A"], [["x"], ["y"]])
        repeated.index = [0, 0]
        for data in (labelled, named, reordered, repeated):
            with self.subTest(index=list(data.index)):
                with self.assertRaises(handoff.GetFailure) as refused:
                    handoff.read_table(data)
                self.assertEqual(refused.exception.failure, "transfer_failed")
                self.assertEqual(refused.exception.reason, "row_labels")

    def test_row_numbers_with_gaps_are_plain_row_numbers(self) -> None:
        for numbers in ([0, 2], [1, 2]):
            with self.subTest(index=numbers):
                data = text_data(["A"], [["x"], ["y"]])
                data.index = numbers
                read = handoff.read_table(data)
                self.assertEqual((read.columns, read.rows), ([["x", "y"]], 2))

    @unittest.skipUnless(find_spec("pysdmx"), "pysdmx is needed")
    def test_table_after_pysdmx_drops_a_deleted_row(self) -> None:
        # pysdmx's reader drops rows marked D (deleted) and keeps the old row
        # numbers, so the table py-xcore returns can have gaps in them.
        from io import BytesIO

        from pysdmx.io import read_sdmx

        lines = ["STRUCTURE,STRUCTURE_ID,ACTION,REF_AREA,TIME_PERIOD,OBS_VALUE"]
        for action, year in (("I", "2015"), ("D", "2016"), ("I", "2017")):
            lines.append(f"dataflow,WB.DEC:DF_X(1.0),{action},KEN,{year},1")
        data = read_sdmx(BytesIO(("\n".join(lines) + "\n").encode())).data[0].data
        self.assertEqual(list(data.index), [0, 2])
        read = handoff.read_table(data)
        self.assertEqual(read.rows, 2)
        self.assertEqual(read.columns[read.names.index("TIME_PERIOD")], ["2015", "2017"])


@unittest.skipUnless(find_spec("py_xcore"), "py-xcore is not installed in this Python")
class DownloadTests(unittest.TestCase):
    def download(self, client: StubClient):
        with patch.object(handoff, "make_client", return_value=client) as factory:
            result = handoff.download(**REQUEST)
        factory.assert_called_once_with(REQUEST["endpoint"])
        return result

    def test_passes_the_request_unchanged_and_closes_the_client(self) -> None:
        client = StubClient(data="table")
        self.assertEqual(self.download(client), "table")
        self.assertEqual(client.calls, [(("WB.DEC", "DF_WDI_POPULATION"),
                                         {"key": "KEN.POP._T._T._T.PS.A", "start_period": "2015"})])
        self.assertEqual(client.closed, 1)

    def test_request_and_service_failures(self) -> None:
        from py_xcore import ServiceBadRequestError, ServiceError, UnknownCodeError

        cases = [
            (UnknownCodeError("check case", component="REF_AREA", codes=(code,)),
             "request_refused", f"REF_AREA has no code {code} in dataset DF_WDI_POPULATION.")
            for code in ("XXX", "ken")
        ]
        for status in (401, 403, 409, 503, None):
            kind = ServiceBadRequestError if status in (401, 403, 409) else ServiceError
            error = kind("answer", url="https://x.invalid", status_code=status)
            detail = ("The service could not be reached." if status is None
                      else f"The service answered with status {status}.")
            cases.append((error, "download_failed", detail))
        for error, failure, detail in cases:
            with self.subTest(error=error, detail=detail):
                client = StubClient(error=error)
                with self.assertRaises(handoff.GetFailure) as failed:
                    self.download(client)
                result = failed.exception
                self.assertEqual(result.failure, failure)
                self.assertIn(detail, str(result))
                self.assertEqual(result.lines[-1], f"  py-xcore said: {error}")
                self.assertIs(result.__cause__, error)
                self.assertEqual(client.closed, 1)

    def assert_refused(self, status, path, message):
        from py_xcore import QueryError, ServiceError

        error = (QueryError("invalid") if status is None else
                 ServiceError("invalid", url=f"https://x.invalid/{path}/flow", status_code=status))
        client = StubClient(error=error)
        with self.assertRaises(handoff.GetFailure) as failed:
            self.download(client)
        self.assertEqual(failed.exception.failure, "request_refused")
        self.assertEqual(failed.exception.lines[1:], [f"  {message}", f"  py-xcore said: {error}"])
        self.assertEqual(client.closed, 1)

    def test_query_names_all_options(self):
        self.assert_refused(None, "", "py-xcore refused the request before sending it. "
                            "Check agency(), dataflow(), key() and start().")

    def test_structure_404(self):
        self.assert_refused(404, "structure", "Data360 has no dataset DF_WDI_POPULATION in agency WB.DEC.")

    def test_data_404(self):
        self.assert_refused(404, "data", "The service found nothing for this request. Check key() and start().")

    def test_structure_400(self):
        self.assert_refused(400, "structure", "The service did not accept the request. Check agency() and dataflow().")

    def test_structure_in_start_is_still_a_data_request(self):
        self.assert_refused(400, "data/flow?c[TIME_PERIOD]=ge:2015/structure/",
                            "The service did not accept the request. Check key() and start().")

    def test_data_400(self):
        self.assert_refused(400, "data", "The service did not accept the request. Check key() and start().")

    def test_unreadable_and_unclassified_answers(self):
        from py_xcore import PyXcoreError, ServiceError

        unreadable = ServiceError("login page", url="https://x.invalid/data", status_code=200)
        for error, explanation in [
            (unreadable, ["  The service sent an answer that py-xcore could not read."]),
            (PyXcoreError("other"), []),
        ]:
            with self.subTest(error=error):
                client = StubClient(error=error)
                with self.assertRaises(handoff.GetFailure) as failed:
                    self.download(client)
                self.assertEqual(failed.exception.failure, "download_failed")
                self.assertEqual(failed.exception.lines, [
                    "stdata360: the download failed.", *explanation,
                    "  Your request may be fine. Try again later.", f"  py-xcore said: {error}",
                ])
                self.assertEqual(client.closed, 1)

    def test_library_error_while_creating_the_client(self) -> None:
        from py_xcore import PyXcoreError

        with (patch.object(handoff, "make_client", side_effect=PyXcoreError("down")),
              self.assertRaises(handoff.GetFailure) as failed):
            handoff.download(**REQUEST)
        self.assertEqual(failed.exception.failure, "download_failed")

    def test_other_errors_are_not_caught(self) -> None:
        for error in (ValueError("defect"), KeyError("defect"), TypeError("defect"), RuntimeError("closed")):
            with self.subTest(error=type(error).__name__):
                client = StubClient(error=error)
                with self.assertRaises(type(error)):
                    self.download(client)
                self.assertEqual(client.closed, 1)
        with (
            patch.object(handoff, "make_client", side_effect=KeyError("defect")),
            self.assertRaises(KeyError),
        ):
            handoff.download(**REQUEST)


@unittest.skipUnless(find_spec("py_xcore") and find_spec("pyarrow"), "py-xcore with pyarrow is needed")
class GetTableTests(unittest.TestCase):
    def test_copies_the_table_and_reports_the_counts(self) -> None:
        client = StubClient(data=text_data(["CODE", "NAME"], [["KEN", "Kényà"], ["A", ""]]))
        values = get_with(client)
        self.assertEqual(values["handoff_failure"], "")
        self.assertEqual((values["table_rows"], values["table_columns"]), ("2", "2"))
        self.assertEqual(FakeFrame.frames, {"__000000": {"rows": 2, "variables": [
            ["CODE", 3, ["KEN", "A"]], ["NAME", 7, ["Kényà", ""]]]}})
        self.assertEqual(client.calls[0][0], ("WB.DEC", "DF_WDI_POPULATION"))
        self.assertEqual(client.closed, 1)
        self.assertEqual(FakeToolkit.printed, [])

    def test_no_data_stops_before_copy_checks(self) -> None:
        data = text_data(["invalid name"], [])
        data.index.name = "would fail the row label check"
        client = StubClient(data=data)
        with patch.object(handoff, "read_table") as read:
            values = get_with(client)
        read.assert_not_called()
        self.assertEqual(values["handoff_failure"], "no_data")
        self.assertEqual(FakeFrame.frames, {})
        self.assertEqual(client.closed, 1)
        self.assertEqual(FakeToolkit.printed, [
            "stdata360: Data360 has no data for this request.",
            "  The request is valid. Try other years in start(), or another key().",
        ])

    def test_failed_download_is_reported_with_the_library_error(self) -> None:
        from py_xcore import ServiceUnavailableError

        client = StubClient(error=ServiceUnavailableError(
            "Service unavailable", url="https://x.invalid", server_message="{down}"))
        values = get_with(client)
        self.assertEqual(values["handoff_failure"], "download_failed")
        self.assertEqual(FakeFrame.frames, {})
        self.assertEqual(client.closed, 1)
        # Braces are shown as braces, not read as Stata display codes.
        self.assertIn("  py-xcore said: Service unavailable: {c -(}down{c )-}",
                      FakeToolkit.printed)

    def test_refused_table_is_refused_before_any_frame_exists(self) -> None:
        values = get_with(StubClient(data=text_data(["CODE", "NOTE"], [["a", None]])))
        self.assertEqual(values["handoff_failure"], "transfer_failed")
        self.assertEqual(FakeFrame.frames, {})
        self.assertTrue(any("missing" in line for line in FakeToolkit.printed))

    def test_copy_that_fails_part_way_is_a_failed_transfer(self) -> None:
        client = StubClient(data=text_data(["CODE", "NOTE"], [["a", "x"]]))
        values = get_with(client, fail_on_store=2)
        self.assertEqual(values["handoff_failure"], "transfer_failed")
        self.assertTrue(any("TypeError: failed to store" in line for line in FakeToolkit.printed))

    def test_unexpected_error_reaches_stata_as_a_python_error(self) -> None:
        client = StubClient(error=KeyError("defect"))
        with self.assertRaises(KeyError):
            get_with(client)
        self.assertNotIn("handoff_failure", FakeMacro.values)
        self.assertEqual(FakeFrame.frames, {})
        self.assertEqual(client.closed, 1)


class StataTextTests(unittest.TestCase):
    def test_braces_are_escaped_and_other_text_is_kept(self) -> None:
        self.assertEqual(handoff.stata_text('a {b} "c" `d\' é'),
                         'a {c -(}b{c )-} "c" `d\' é')


if __name__ == "__main__":
    unittest.main()
