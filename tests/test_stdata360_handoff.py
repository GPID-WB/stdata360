"""Offline tests for the pure-Python parts of the stdata360 package.

These tests run the file exchange without Stata or the Data360 service.
"""

import ast
import math
import os
import re
import sys
import unittest
from tempfile import TemporaryDirectory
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


def write_request(path, fields):
    path.write_bytes("".join(f"{k}\0{v}\0" for k, v in fields.items()).encode())


def read_result(path):
    return dict(line.split("=", 1) for line in path.read_text().splitlines())


def report_with(reader, python_version: str = "3.13.13") -> dict[str, str]:
    with (
        TemporaryDirectory() as folder,
        patch.object(handoff, "read_pyxcore_install", reader),
        patch.object(handoff, "python_version", return_value=python_version),
    ):
        request, result, message, data = [Path(folder) / f for f in ("req", "res", "msg", "data")]
        write_request(request, TESTED)
        handoff.main(["check", str(request), str(result), str(message), str(data)])
        return {**read_result(result), "detail": message.read_text().strip()}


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
        self.assertEqual(values["failure"], "")
        self.assertEqual(values["pyxcore_version"], "0.9.0")
        self.assertEqual(values["pyxcore_commit"], "")
        self.assertEqual(values["pyxcore_url"], TESTED["tested_pyxcore_archive"])
        self.assertEqual((values["warning"], values["note"]), ("", ""))

    def test_tested_commit_is_reported_to_stata(self) -> None:
        values = report_with(lambda: ("0.9.0", TESTED["tested_pyxcore_commit"], ""))
        self.assertEqual(values["pyxcore_commit"], TESTED["tested_pyxcore_commit"])
        self.assertEqual((values["failure"], values["warning"]), ("", ""))

    def test_missing_library_is_reported_with_the_python_error(self) -> None:
        def reader() -> tuple[str, str, str]:
            raise ModuleNotFoundError("No module named 'py_xcore'")

        values = report_with(reader)
        self.assertEqual(values["failure"], "pyxcore_missing")
        self.assertEqual(values["detail"], "Python said: ModuleNotFoundError: No module named 'py_xcore'")
        self.assertEqual((values["pyxcore_version"], values["pyxcore_commit"],
                          values["pyxcore_url"]), ("", "", ""))

    def test_other_version_is_reported_as_untested(self) -> None:
        values = report_with(lambda: ("0.7.0", "abc", ""))
        self.assertEqual(values["failure"], "pyxcore_untested")
        self.assertEqual(values["pyxcore_version"], "0.7.0")

    def test_warning_and_note_reach_stata(self) -> None:
        values = report_with(lambda: ("0.9.0", "", ""), python_version="3.12.4")
        self.assertEqual(values["failure"], "")
        self.assertEqual(values["warning"], "source_unknown")
        self.assertEqual(values["note"], "python_untested")

    def test_unexpected_error_is_not_reported_as_a_planned_failure(self) -> None:
        def reader() -> tuple[str, str, str]:
            raise KeyError("defect")

        with self.assertRaises(KeyError):
            report_with(reader)


class PackageFileTests(unittest.TestCase):
    def test_manual_and_upgrade_notes_explain_library_search_paths(self) -> None:
        for filename, sections in (
            ("README.md", ("### Updating from", "### If setup is not available")),
            ("stdata360.sthlp", ("{marker update}", "{marker manual}")),
        ):
            text = (PACKAGE_ROOT / filename).read_text(encoding="utf-8")
            for heading in sections:
                with self.subTest(filename=filename, heading=heading):
                    section = re.split(r"\n(?:##|\{marker )", text.split(heading, 1)[1])[0]
                    for phrase in ("python set userpath", "PYTHONPATH", "stdata360 setup",
                                   "in the Python itself"):
                        self.assertIn(phrase, " ".join(section.split()))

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
        # Compare with macval() and report the raw word through Mata.
        self.assertNotIn("`subcommand'", command)
        self.assertEqual(command.count("`macval(subcommand)'"), 6)
        for mode in ("datasets", "describe"):
            self.assertIn(f"stdata360_listing {mode} `macval(rest)'", command)
        self.assertIn('st_local("subcommand")', command)

    def test_manifest_installs_the_three_package_files(self) -> None:
        manifest = (PACKAGE_ROOT / "stdata360.pkg").read_text(encoding="utf-8")
        installed = re.findall(r"^f (\S+)$", manifest, re.MULTILINE)
        self.assertEqual(installed, ["stdata360.ado", "stdata360.sthlp", "stdata360_handoff.py"])
        # net install skips .sh files, so the setup script is never listed (plan F8).
        self.assertNotIn("stdata360_setup.sh", manifest)

    def test_version_is_0_6_0_in_all_four_places(self) -> None:
        self.assertEqual(handoff.HANDOFF_VERSION, "0.6.0")
        command = COMMAND_FILE.read_text(encoding="utf-8")
        self.assertRegex(command, r"^\*! version 0\.6\.0 ")
        self.assertIn('return local version "0.6.0"', command)
        help_text = (PACKAGE_ROOT / "stdata360.sthlp").read_text(encoding="utf-8")
        self.assertIn("*! version 0.6.0 ", help_text)
        manifest = (PACKAGE_ROOT / "stdata360.pkg").read_text(encoding="utf-8")
        self.assertIn("Pilot version 0.6.0.", manifest)

    def test_own_return_codes_are_distinct_and_outside_stata_ranges(self) -> None:
        command = COMMAND_FILE.read_text(encoding="utf-8")
        codes = dict(re.findall(r"^\s*local (\w+)\s+(8[0-9]{3})$", command, re.MULTILINE))
        self.assertEqual(sorted(codes), sorted([
            "python_unavailable", "python_unsupported", "handoff_unavailable",
            "pyxcore_missing", "pyxcore_untested", "download_failed", "transfer_failed",
            "setup_unavailable", "setup_failed", "python_other_started",
            "request_refused", "no_data", "program_failed",
        ]))
        self.assertEqual(len(set(codes.values())), len(codes))
        # Existing codes keep their meaning; the setup codes follow them.
        self.assertEqual(codes, {
            "python_unavailable": "8361", "python_unsupported": "8362",
            "handoff_unavailable": "8363", "pyxcore_missing": "8364",
            "pyxcore_untested": "8365", "download_failed": "8366", "transfer_failed": "8367",
            "setup_unavailable": "8368", "setup_failed": "8369", "python_other_started": "8370",
            "request_refused": "8371", "no_data": "8372", "program_failed": "8373",
        })

    def test_command_changes_no_python_setting(self) -> None:
        # Only the two launch lines and the setup script may run outside Stata.
        forbidden = re.compile(
            r"^(capture\s+|quietly\s+|noisily\s+)*"
            r"(set\s|python\s+set|sysdir\s|adopath\s|shell\b|xshell\b|winexec\b|!|net\s|ssc\s|"
            r"ado\s|copy\s|import\s|use\s+http)"
        )
        offending = [line for line in command_code_lines() if forbidden.search(line)]
        self.assertEqual(offending, [
            'shell /bin/sh "`script\'" "`python_exec\'" "`handoff\'" "`mode\'" '
            '"`request\'" "`result\'" "`message\'" "`data\'" "`log\'"',
            'shell "`python_exec\'" -E -P -B -X utf8 "`handoff\'" "`mode\'" '
            '"`request\'" "`result\'" "`message\'" "`data\'" >"`log\'" 2>&1',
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

    def test_command_never_starts_stata_python(self) -> None:
        for line in command_code_lines():
            self.assertNotRegex(line, r"^(?:(?:capture|noisily|quietly)\s+)*python\s*:")


# ---- stdata360 get ----------------------------------------------------------

REQUEST = {
    "endpoint": "https://idpms-qa.worldbank.org/disseminate/sdmx",
    "agency": "WB.DEC",
    "dataflow": "DF_WDI_POPULATION",
    "key": "KEN.POP._T._T._T.PS.A",
    "filters": "",
    "start": "2015",
    "end": "",
}


def schema(*, measures=(), attributes=(), dimensions=(), coded=(), references=()):
    from pysdmx.model import Code, Codelist, Component, Components, Concept, Role, Schema

    columns = []
    for names, role in ((measures, Role.MEASURE), (attributes, Role.ATTRIBUTE),
                        (dimensions, Role.DIMENSION)):
        for name in names:
            options = {"attachment_level": "O"} if role == Role.ATTRIBUTE else {}
            if name in coded:
                options["local_codes"] = Codelist(id="C", agency="A", items=[Code(id="01")])
            if name in references:
                options["local_enum_ref"] = "Codelist=A:C(1.0)"
            columns.append(Component(id=name, concept=Concept(id=name), required=False,
                                     role=role, **options))
    return Schema(context="dataflow", agency="A", id="F", components=Components(columns))


def arrow(values, kind="string"):
    """Build the same arrays as pysdmx, keeping NaN distinct from null."""
    import pandas as pd
    import pyarrow as pa

    dtype = pa.type_for_alias(kind)
    return pd.Series(pa.array(values, type=dtype), dtype=pd.ArrowDtype(dtype))


def checked(data, structure):
    return handoff.check_table(handoff.read_table(data), structure)


class StubClient:
    """Stand-in for a py-xcore client: records calls, returns a table or raises."""

    def __init__(self, data: object = None, error: BaseException | None = None) -> None:
        self.data = data
        self.error = error
        self.structure = schema(dimensions=["CODE"])
        self.calls: list[tuple[tuple, dict]] = []
        self.closed = 0

    def get_data(self, *args: object, **kwargs: object) -> SimpleNamespace:
        self.calls.append((args, kwargs))
        if self.error is not None:
            raise self.error
        return SimpleNamespace(data=self.data, structure=self.structure)

    def close(self) -> None:
        self.closed += 1


def text_data(names: list[str], rows: list[list[str | None]]):
    """A table with Arrow-backed text columns, like the one py-xcore returns."""
    import pandas as pd

    data = pd.DataFrame({
        index: arrow([row[index] for row in rows])
        for index in range(len(names))
    })
    data.columns = names
    return data


@unittest.skipUnless(find_spec("py_xcore"), "py-xcore is needed")
class CheckTableTests(unittest.TestCase):
    def text_types(self, names, rows):
        return [c.kind for c in checked(text_data(names, rows), schema(dimensions=["CODE"]))]

    def assert_refused(self, reason: str, names: list, rows: list[list]) -> str:
        with self.assertRaises(handoff.GetFailure) as refused:
            # Invalid Unicode and mixed cells cannot be put in an Arrow string.
            import pandas as pd

            data = pd.DataFrame(rows, columns=names, dtype=object)
            checked(data, schema(dimensions=["CODE"]))
        self.assertEqual(refused.exception.failure, "transfer_failed")
        self.assertEqual(refused.exception.reason, reason)
        return "\n".join(refused.exception.lines)

    def test_text_table_is_accepted_with_widths_in_bytes(self) -> None:
        types = self.text_types(["CODE", "NAME", "EMPTY"], [["KEN", "Kényà", ""], ["A", "São Tomé", ""]])
        self.assertEqual(types, ["str3", f"str{len('São Tomé'.encode())}", "str1"])

    def test_table_with_columns_and_no_rows_is_accepted(self) -> None:
        self.assertEqual(self.text_types(["CODE", "NOTE"], []), ["str1", "str1"])

    def test_broken_unicode_identifies_the_cell(self) -> None:
        message = self.assert_refused("broken_unicode", ["CODE", "NOTE"],
                                      [["a", "fine"], ["b", "\ud800"]])
        self.assertIn("Column NOTE, row 2", message)

    def test_longest_text_is_counted_in_bytes(self) -> None:
        longest = "é" * 1022 + "a"
        self.assertEqual(len(longest.encode("utf-8")), handoff.MAX_TEXT_BYTES)
        self.assertEqual(self.text_types(["LONG"], [[longest]]), ["str2045"])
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

    def test_mixed_column_is_refused_even_after_a_gap(self):
        self.assert_refused("not_text", ["VALUE"], [[None], [2.5]])

    def test_invalid_column_name_is_refused(self) -> None:
        for name in ("café", "OBS VALUE", "2bad", "_N", "", "a" * 33, 5):
            with self.subTest(name=name):
                message = self.assert_refused("invalid_name", ["CODE", name], [["a", "b"]])
                self.assertIn(repr(name), message)

    def test_names_stata_reserves_are_refused(self) -> None:
        # Stata's own name check accepts some of these, such as _all and _cons.
        for name in ("_all", "_skip", "_cons", "_b", "strL", "str5", "str2045", "with"):
            with self.subTest(name=name):
                self.assert_refused("invalid_name", ["CODE", name], [["a", "b"]])
        self.assertEqual(self.text_types(["string", "str", "withdrawn"], [["a", "b", "c"]]), ["str1"] * 3)

    def test_text_with_a_nul_character_is_refused(self) -> None:
        message = self.assert_refused("nul_character", ["CODE", "NOTE"], [["a", "x"], ["b", "KEN\x00extra"]])
        self.assertIn("NOTE", message)
        self.assertIn("row 2", message)

    def test_control_characters_and_spaces_other_than_nul_are_accepted(self) -> None:
        cells = [" lead", "trail ", "   ", "a\tb", "two\nlines", "a\rb", "\x01", "{brace}"]
        types = self.text_types(["TEXT"], [[cell] for cell in cells])
        self.assertEqual(types, [f"str{max(len(cell.encode()) for cell in cells)}"])

    def test_repeated_column_name_is_refused(self) -> None:
        message = self.assert_refused("repeated_name", ["CODE", "NOTE", "CODE"], [["a", "b", "c"]])
        self.assertIn("CODE", message)

    def test_names_differing_only_in_case_are_distinct(self) -> None:
        self.assertEqual(self.text_types(["code", "CODE"], [["a", "b"]]), ["str1"] * 2)


@unittest.skipUnless(find_spec("pandas") and find_spec("pyarrow"), "pandas with pyarrow is needed")
class ReadTableTests(unittest.TestCase):
    def test_reads_names_cells_and_rows_in_order(self) -> None:
        data = text_data(["B", "A", "B"], [["1", "x", ""], ["2", None, "é"]])
        read = handoff.read_table(data)
        self.assertEqual(read.names, ["B", "A", "B"])
        self.assertEqual(read.columns, [["1", "2"], ["x", None], ["", "é"]])
        self.assertEqual(read.rows, 2)

    def test_numbers_keep_their_type_and_both_kinds_of_missing(self):
        import pandas as pd

        data = pd.DataFrame({t: arrow([1.5, math.nan, None], t) for t in ("float32", "float64")})
        self.assertEqual(data.float32.isna().tolist(), [False, False, True])
        read = handoff.read_table(data)
        self.assertEqual(read.columns, [[1.5, None, None]] * 2)
        self.assertEqual([dtype.itemsize for dtype in read.dtypes], [4, 8])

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
        boolean = text_data(["A"], [["x"], ["y"]])
        boolean.index = [False, True]
        for data in (labelled, named, reordered, repeated, boolean):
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


@unittest.skipUnless(find_spec("py_xcore"), "py-xcore is needed")
class ColumnTests(unittest.TestCase):
    def column(self, values, kind="string", name="VALUE", structure=None):
        import pandas as pd

        if structure is None:
            structure = schema(measures=["VALUE"], dimensions=["TIME_PERIOD"])
        return checked(pd.DataFrame({name: arrow(values, kind)}), structure)[0]

    def refused(self, reason, *args, **kwargs):
        with self.assertRaises(handoff.GetFailure) as error:
            self.column(*args, **kwargs)
        self.assertEqual((error.exception.failure, error.exception.reason), ("transfer_failed", reason))

    def test_text_checks_run_even_on_numeric_measures(self):
        for value, reason in [("0" * 2046, "text_too_long"), ("1\x00", "nul_character")]:
            self.refused(reason, ["n/a", value])

    def test_measure_text(self):
        values = ["007", "1e5", ".5", "1.", "+1.2E-2", "-.5", "-0", "", None,
                  "123.0000000000000001", "9007199254740992", "9007199254740994"]
        column = self.column(values)
        self.assertEqual(column.kind, "double")
        self.assertEqual(column.cells, [7, 100000, .5, 1, .012, -.5, 0, None, None,
                                        123, 2**53, 2**53 + 2])

    def test_bad_measure_keeps_every_cell(self):
        for bad in ["1,000", " 1", "1 ", " ", "٢", "1e٢", "NaN", "Inf", "1e400",
                    "1e-400", "9007199254740993", "90071992547409930e-1",
                    "1e9999999999999999999999", ".", "1.2.3", "1_0", "<0.1", "1\n"]:
            with self.subTest(bad=bad):
                column = self.column(["02", None, bad, "later"])
                self.assertEqual(column.kind, f"str{max(5, len(bad.encode()))}")
                self.assertEqual(column.cells, ["02", "", bad, "later"])
                self.assertEqual(column.example, bad)

    def test_years_and_other_periods(self):
        years = self.column(["0001", "2020", None, ""], name="TIME_PERIOD")
        self.assertEqual((years.kind, years.cells), ("int", [1, 2020, None, None]))
        for other in ["2020-Q1", "2020-01", "٢٠٢٠", "999", "12020", " 2020"]:
            column = self.column(["2019", other, ""], name="TIME_PERIOD")
            self.assertTrue(column.kind.startswith("str"))
            self.assertEqual(column.cells, ["2019", other, ""])
            self.assertFalse(column.example)

    def test_only_blanks(self):
        for name in ("TIME_PERIOD", "VALUE", "EXTRA"):
            column = self.column([None, ""], name=name)
            self.assertEqual((column.kind, column.cells, column.example), ("str1", ["", ""], ""))
        for kind, expected in [("float32", "float"), ("float64", "double"), ("int32", "double")]:
            column = self.column([None, None], kind)
            self.assertEqual((column.kind, column.cells), (expected, [None, None]))

    def test_code_list_overrides_measure_and_year_rules(self):
        for option in ("coded", "references"):
            structure = schema(measures=["VALUE"], dimensions=["TIME_PERIOD"], attributes=["CODE"],
                               **{option: ["VALUE", "TIME_PERIOD", "CODE"]})
            for name, values in [("VALUE", ["01", "602"]), ("CODE", ["01", "602"]),
                                 ("TIME_PERIOD", ["2020", "2021"])]:
                column = self.column(values, name=name, structure=structure)
                self.assertEqual((column.kind, column.cells, column.example),
                                 (f"str{len(values[1])}", values, ""))
                self.refused("numeric_code", [1], "int32", name, structure)

    def test_exact_name_and_declared_role(self):
        structure = schema(measures=["value", "ABSENT"], attributes=["CODE"], dimensions=["ID"])
        for name in ("VALUE", "CODE", "ID", "TIME_PERIOD"):
            column = self.column(["2020", None], name=name, structure=structure)
            self.assertEqual((column.kind, column.cells), ("str4", ["2020", ""]))
        self.assertEqual(self.column([7], "int32", "CODE", structure).kind, "double")
        self.refused("unknown_number", [None], "float64", "VALUE", structure)

    def test_missing_or_unusable_structure(self):
        data = text_data(["VALUE"], [["12"]])
        for structure in (None, "dataflow=A:F(1.0)", schema()):
            with self.subTest(structure=structure), self.assertRaises(handoff.GetFailure) as error:
                checked(data, structure)
            self.assertEqual(error.exception.reason, "structure")

    def test_dates_and_booleans_are_never_text_or_numbers(self):
        from datetime import date

        for values, kind in [([True], "bool"), ([date(2020, 1, 1)], "date32"),
                             ([None], "bool"), ([None], "date32")]:
            self.refused("unsupported_type", values, kind)

    def test_whole_numbers_must_survive_as_doubles(self):
        for sign in (-1, 1):
            exact = sign * (2**53 + 2)
            column = self.column([exact, None], "int64")
            self.assertEqual((column.kind, column.cells), ("double", [exact, None]))
            self.refused("unsafe_number", [sign * (2**53 + 1)], "int64")
        self.refused("unsafe_number", [2**64 - 1], "uint64")

    def test_float_limits_and_whole_column_widening(self):
        low, high = 2.0**-127, (2 - 2.0**-23) * 2.0**126
        for sign in (-1, 1):
            values = [sign * low, sign * high, 0, None]
            column = self.column(values, "float32")
            self.assertEqual((column.kind, column.cells), ("float", values))
            for value in (low - 2.0**-149, 2.0**127):
                values = [0.5, sign * value, None]
                column = self.column(values, "float32")
                self.assertEqual((column.kind, column.cells), ("double", values))

    def test_double_limits(self):
        for sign in (-1, 1):
            large = sign * 2**1022
            self.assertEqual(self.column([str(large)]).cells, [large])
            for text in (str(sign * 2**1023), str(sign * 2.2e-308)):
                self.assertEqual(self.column([text]).example, text)
            values = [0, sign * 2.3e-308, sign * 8.9e307]
            column = self.column(values, "float64")
            self.assertEqual((column.kind, column.cells), ("double", values))
            self.assertEqual(self.column([str(values[1])]).cells, [values[1]])
            for value in (math.nextafter(2.3e-308, 0), math.nextafter(8.9e307, math.inf), math.inf):
                self.refused("unsafe_number", [sign * value], "float64")
                text = str(sign * value)
                self.assertEqual(self.column([text]).example, text)


@unittest.skipUnless(find_spec("py_xcore"), "py-xcore is not installed in this Python")
class DownloadTests(unittest.TestCase):
    def download(self, client: StubClient):
        with patch.object(handoff, "make_client", return_value=client) as factory:
            result = handoff.download(**REQUEST)
        factory.assert_called_once_with(REQUEST["endpoint"])
        return result

    def test_passes_the_request_unchanged_and_closes_the_client(self) -> None:
        client = StubClient(data="table")
        result = self.download(client)
        self.assertEqual(result.data, "table")
        self.assertIs(result.structure, client.structure)
        self.assertEqual(client.calls, [(("WB.DEC", "DF_WDI_POPULATION"),
                                         {"key": "KEN.POP._T._T._T.PS.A", "filters": None,
                                          "start_period": "2015", "end_period": None})])
        self.assertEqual(client.closed, 1)

    def test_filters_and_optional_years(self):
        choices = {"refAreaCode": ["01", "CoL"], "GROUP": ["a", "B"], "group": ["x"]}
        for start, end in (("", ""), ("", "2020"), ("2015", "2020")):
            client = StubClient()
            client.structure = schema(dimensions=list(choices), coded=list(choices))
            options = dict(REQUEST, key="", filters="refAreaCode = 01, CoL GROUP=a B, group=x",
                           start=start, end=end)
            with patch.object(handoff, "make_client", return_value=client):
                handoff.download(**options)
            self.assertEqual(client.calls, [(("WB.DEC", "DF_WDI_POPULATION"),
                                             dict(key=None, filters=choices, start_period=start or None,
                                                  end_period=end or None))])
            self.assertEqual(list(client.calls[0][1]["filters"]), list(choices))
            self.assertEqual(client.closed, 1)

    def test_filters_need_columns_with_codes(self):
        structure = schema(dimensions=["AREA", "SERIES"], attributes=["SOURCE", "LINKED"],
                           coded=["AREA"], references=["LINKED"])
        for filters, name in (("SOURCE=World Bank", "SOURCE"), ("SERIES=a, AREA KEN", "SERIES"),
                              ("AREA=01 SOURCE=x", "SOURCE"), ("LINKED=01", "LINKED")):
            client = StubClient(data=text_data(["AREA"], []))
            client.structure = structure
            with self.subTest(filters=filters), \
                    patch.object(handoff, "make_client", return_value=client), \
                    self.assertRaises(handoff.GetFailure) as caught:
                handoff.download(**dict(REQUEST, key="", filters=filters))
            self.assertEqual(caught.exception.failure, "request_refused")
            self.assertIn(f"{name} has no list of codes", str(caught.exception))
            self.assertIn("followed by =", str(caught.exception))
            self.assertEqual(client.closed, 1)

    def test_filter_check_leaves_other_requests_alone(self):
        client = StubClient()
        client.structure = schema(dimensions=["SERIES"])
        self.assertIs(self.download(client).structure, client.structure)
        client.structure = None
        with patch.object(handoff, "make_client", return_value=client):
            self.assertIsNone(handoff.download(**dict(REQUEST, key="", filters="A=1")).structure)

    def test_explicit_wildcard_and_no_years(self):
        client = StubClient()
        with patch.object(handoff, "make_client", return_value=client):
            handoff.download(**dict(REQUEST, key="*", start=""))
        self.assertEqual(client.calls[0][1], dict(key="*", filters=None, start_period=None, end_period=None))

    def test_invalid_selection_stops_before_client_creation(self):
        for key, filters in (("", ""), ("K", "A=1")):
            with patch.object(handoff, "make_client") as factory, self.assertRaises(handoff.GetFailure) as caught:
                handoff.download(**dict(REQUEST, key=key, filters=filters))
            factory.assert_not_called()
            self.assertEqual(caught.exception.failure, "request_refused")

    def test_bad_filters_never_make_a_client(self):
        for filters in (" , , ", "before A=1", "A=", "A= B=x", "A=1 B=", "A=1 A=2", "A==1",
                        "A=1 = =2", "=1", 'A="1"', 'A=1 B=x"', "A=ne:BAD", "A=x foo:bar"):
            with self.subTest(filters=filters), patch.object(handoff, "make_client") as factory:
                with self.assertRaises(handoff.GetFailure) as caught:
                    handoff.download(**dict(REQUEST, key="", filters=filters))
                factory.assert_not_called()
                self.assertEqual(caught.exception.failure, "request_refused")
                self.assertIn("Example: filters(", str(caught.exception))

    def test_time_filter_goes_to_the_library(self):
        from py_xcore import QueryError

        client = StubClient(error=QueryError("TIME_PERIOD requires an operator"))
        with patch.object(handoff, "make_client", return_value=client), self.assertRaises(handoff.GetFailure) as error:
            handoff.download(**dict(REQUEST, key="", filters="TIME_PERIOD=2015"))
        self.assertEqual(client.calls[0][1]["filters"], {"TIME_PERIOD": ["2015"]})
        self.assertIn("For TIME_PERIOD use start() and end()", str(error.exception))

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
                            "Check agency(), dataflow(), key() or filters(), start() and end(). "
                            "Names must match exactly, including capital letters. "
                            "For TIME_PERIOD use start() and end().")

    def test_structure_404(self):
        self.assert_refused(404, "structure", "Data360 has no dataset DF_WDI_POPULATION in agency WB.DEC.")

    def test_data_404(self):
        self.assert_refused(404, "data", "The service found nothing for this request. Check key() or filters(), start() and end().")

    def test_structure_400(self):
        self.assert_refused(400, "structure", "The service did not accept the request. Check agency() and dataflow().")

    def test_structure_in_start_is_still_a_data_request(self):
        self.assert_refused(400, "data/flow?c[TIME_PERIOD]=ge:2015/structure/",
                            "The service did not accept the request. Check key() or filters(), start() and end().")

    def test_data_400(self):
        self.assert_refused(400, "data", "The service did not accept the request. Check key() or filters(), start() and end().")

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
class ProgramTests(unittest.TestCase):
    def setUp(self):
        folder = TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.request, self.result, self.message, self.data = [
            self.root / f for f in ("req", "res", "msg", "data")]
        self.argv = ["get", str(self.request), str(self.result), str(self.message), str(self.data)]
        write_request(self.request, {**TESTED, **REQUEST})
        self.reader = self.enterContext(patch.object(
            handoff, "read_pyxcore_install", return_value=("0.9.0", "", "x=a\nb")))
        self.client = StubClient()
        self.factory = self.enterContext(patch.object(handoff, "make_client", return_value=self.client))

    def run_get(self, failure=""):
        handoff.main(self.argv)
        result = read_result(self.result)
        self.assertEqual(result["failure"], failure)
        self.assertEqual(result["status"], "error" if failure else "ok")
        self.assertEqual(self.client.closed, 1)
        return result

    def test_text_categories_and_neutral_names(self):
        import pandas as pd

        longest = "é" * 1022 + "a"
        self.client.data = pd.DataFrame({"class": pd.Categorical(["fox", "cat"]),
                                         "NULL": ["", longest], "_se": ["  ", "a\nb"]})
        options = {**REQUEST, "key": "a" * 5000, "agency": "$x\né=\x60'\\"}
        write_request(self.request, {**TESTED, **options})
        result = self.run_get()
        self.assertEqual(result["pyxcore_url"], "x=a b")
        self.assertEqual((result["table_rows"], result["table_columns"]), ("2", "3"))
        self.assertEqual([result[f"name_{i}"] for i in (1, 2, 3)], ["class", "NULL", "_se"])
        self.assertEqual([result[f"type_{i}"] for i in (1, 2, 3)], ["str3", "str2045", "str3"])
        frame = pd.read_stata(self.data, convert_categoricals=False)
        self.assertEqual(list(frame.columns), ["v1", "v2", "v3"])
        self.assertEqual(frame.values.tolist(), self.client.data.values.tolist())
        self.assertEqual(self.client.calls, [((options["agency"], options["dataflow"]),
                                             dict(key=options["key"], filters=None, start_period="2015", end_period=None))])
        self.assertEqual(self.message.read_text(), "")

    def test_failed_setup_prevents_download(self):
        self.reader.return_value = ("0.7.0", "", "")
        handoff.main(self.argv)
        self.factory.assert_not_called()
        self.assertEqual(read_result(self.result)["failure"], "pyxcore_untested")

    def test_no_data_stops_before_copy_checks(self):
        self.client.data = text_data(["invalid name"], [])
        with patch.object(handoff, "read_table") as read:
            self.run_get("no_data")
        read.assert_not_called()
        self.assertIn("Data360 has no data", self.message.read_text())
        for option in ("key()", "filters()", "start()", "end()"):
            self.assertIn(option, self.message.read_text())

    def test_bad_column_counts(self):
        for n in (0, 32768):
            with self.subTest(n=n), self.assertRaises(handoff.GetFailure) as caught:
                handoff.check_table(handoff.Table(["a"] * n, [], 1, []), self.client.structure)
            self.assertEqual(caught.exception.reason, "column_count")

    def test_bad_tables_leave_no_data_file(self):
        import pandas as pd

        self.client.data = pd.DataFrame(index=[0])
        self.run_get("transfer_failed")
        self.assertFalse(self.data.exists())
        self.assertIn("32,767", self.message.read_text())

    def test_writer_sets_dtypes_before_export(self):
        self.client.structure = schema(measures=["D"], dimensions=["TIME_PERIOD"])
        self.client.data = text_data(["D", "TIME_PERIOD", "CODE"], [["1", "2020", "01"], ["", None, None]])
        with patch("pandas.DataFrame.to_stata", autospec=True) as write:
            self.run_get()
        table = write.call_args.args[0]
        self.assertEqual(list(map(str, table.dtypes)), ["float64", "Int16", "object"])
        self.assertEqual(table.v3.tolist(), ["01", ""])

    def test_exact_types_and_gaps_in_the_file(self):
        import pandas as pd

        self.client.structure = schema(measures=["D", "F", "GAP", "BLANK", "N", "BIG"],
                                       dimensions=["TIME_PERIOD"], attributes=["CODE"])
        self.client.data = pd.DataFrame({
            "CODE": arrow(["0001", None, "602"]), "F": arrow([.5009, math.nan, None], "float32"),
            "D": arrow(["8045311447", "", "3.82179661706625"]),
            "TIME_PERIOD": arrow(["2015", "2020", None]), "N": arrow([2**53 + 2, None, 0], "int64"),
            "GAP": arrow([None, math.nan, None], "float64"), "BLANK": arrow([None, "", None]),
            "BIG": arrow([.5, -2.0**127, None], "float32"),
        })
        result = self.run_get()
        self.assertEqual(result["text_measures"], "")
        self.assertEqual(set(result), {"status", "failure", "python_version", "pyxcore_version",
                                       "pyxcore_commit", "pyxcore_url", "warning", "note",
                                       "table_rows", "table_columns", "text_measures",
                                       *(f"{key}_{i}" for key in ("name", "type") for i in range(1, 9))})
        self.assertEqual(self.message.read_text(), "")
        self.assertEqual([result[f"name_{i}"] for i in range(1, 9)], list(self.client.data))
        self.assertEqual([result[f"type_{i}"] for i in range(1, 9)],
                         ["str4", "float", "double", "int", "double", "double", "str1", "double"])
        frame = pd.read_stata(self.data)
        self.assertEqual(frame.v1.tolist(), ["0001", "", "602"])
        self.assertEqual(frame.v7.tolist(), [""] * 3)
        self.assertEqual(frame.v2.dtype, "float32")
        self.assertEqual(frame.v2[0], 0.5008999705314636)
        self.assertTrue(frame.v2[1:].isna().all())
        self.assertEqual(frame.v3.dtype, "float64")
        self.assertEqual(frame.v3.dropna().tolist(), [8045311447, 3.82179661706625])
        self.assertTrue(pd.isna(frame.v3[1]))
        self.assertEqual(frame.v4.dropna().tolist(), [2015, 2020])
        self.assertTrue(pd.isna(frame.v4[2]))
        self.assertEqual(frame.v5.dtype, "float64")
        self.assertEqual(frame.v5.dropna().tolist(), [2**53 + 2, 0])
        self.assertTrue(frame.v6.isna().all())
        self.assertEqual(frame.v8.dtype, "float64")
        self.assertEqual(frame.v8.dropna().tolist(), [.5, -2.0**127])

    def test_notes_in_table_order_show_only_first_bad_value(self):
        import pandas as pd

        self.client.structure = schema(measures=["A", "B", "C", "EMPTY"])
        self.client.data = text_data(["B", "C", "EMPTY", "A"],
                                     [["01", "3", "", None], ["{x}\ny", None, "", " "],
                                      ["later", "5", None, "<0.1"]])
        result = self.run_get()
        self.assertEqual(result["text_measures"], "B A")
        self.assertEqual(self.message.read_text().splitlines(), [
            r'  Note: B stayed text because "{c -(}x{c )-}\ny" is not a safe number.',
            '  Note: A stayed text because " " is not a safe number.',
        ])
        frame = pd.read_stata(self.data)
        self.assertEqual(frame.v1.tolist(), ["01", "{x}\ny", "later"])
        self.assertEqual(frame.v4.tolist(), ["", " ", "<0.1"])

    def test_missing_structure_leaves_no_file(self):
        self.client.data = text_data(["CODE"], [["01"]])
        self.client.structure = None
        self.run_get("transfer_failed")
        self.assertFalse(self.data.exists())

    def test_failed_download(self):
        from py_xcore import ServiceUnavailableError

        self.client.error = ServiceUnavailableError(
            "Service unavailable", url="https://x.invalid", server_message="{down}")
        self.run_get("download_failed")
        self.assertIn("py-xcore said: Service unavailable: {c -(}down{c )-}", self.message.read_text())

    def test_request_refused(self):
        from py_xcore import QueryError

        self.client.error = QueryError("bad request")
        self.run_get("request_refused")

    def test_write_error_or_warning_is_a_failed_transfer(self):
        import warnings

        def warn(*args, **kwargs):
            warnings.warn("changed a name", UserWarning)

        self.client.data = text_data(["CODE"], [["KEN"]])
        for cause in (OSError("full"), warn):
            self.client.closed = 0
            with self.subTest(cause=cause), patch("pandas.DataFrame.to_stata", side_effect=cause):
                self.run_get("transfer_failed")
                self.assertIn("Writing the Stata file failed", self.message.read_text())

    def test_unexpected_error_leaves_no_result(self):
        self.client.error = KeyError("defect")
        with self.assertRaises(KeyError):
            handoff.main(self.argv)
        self.assertFalse(self.result.exists())
        self.assertEqual(self.client.closed, 1)

    def test_invalid_request_never_downloads(self):
        raw = self.request.read_bytes()
        for broken in (raw[:-1], raw + b"\0", raw.replace(b"key", b"bad"), b"\xff"):
            self.request.write_bytes(broken)
            with self.assertRaises(ValueError):
                handoff.main(self.argv)
        self.factory.assert_not_called()
        self.assertFalse(self.result.exists())

    def test_request_order_and_filter_end_values(self):
        options = dict(REQUEST, key="", filters="C=01 02", end="2020")
        self.assertEqual(tuple(options), handoff.OPTIONS)
        write_request(self.request, {**TESTED, **options})
        self.client.data = text_data(["CODE"], [["01"]])
        self.client.structure = schema(dimensions=["C", "CODE"], coded=["C"])
        self.run_get()
        self.assertEqual(self.client.calls[0][1], dict(key=None, filters={"C": ["01", "02"]},
                                                      start_period="2015", end_period="2020"))

    @unittest.skipUnless(Path("/dev/fd").is_dir(), "needs a list of open files")
    def test_result_appears_only_after_data_and_messages_are_closed(self):
        # Stata reads the data once the result exists, so a file that is still
        # open then could reach Stata cut short, with status=ok.
        self.client.data = text_data(["CODE"], [["KEN"]])
        publish, moments = Path.replace, []

        def watch(source, target):
            still_open = []
            for number in os.listdir("/dev/fd"):
                try:
                    found = os.fstat(int(number))
                except OSError:  # the listing's own entry is gone by now
                    continue
                still_open += [path.name for path in (self.data, self.message)
                               if os.path.samestat(found, path.stat())]
            moments.append((Path(target).exists(), still_open))
            return publish(source, target)

        with patch.object(Path, "replace", watch):
            self.run_get()
        self.assertEqual(moments, [(False, [])])

    def test_failed_publication_removes_unfinished_result(self):
        self.result.mkdir()
        self.client.data = text_data(["CODE"], [["KEN"]])
        with self.assertRaises(OSError):
            handoff.main(self.argv)
        self.assertFalse(list(self.root.glob("*.tmp")))


@unittest.skipUnless(find_spec("py_xcore"), "py-xcore is needed")
class ListingTests(unittest.TestCase):
    special = '$3.00 `word\' "quoted" {txt}\tline\nend'
    reference = "urn:sdmx:org.sdmx.infomodel.datastructure.Dataflow=A:F(1.0)"

    def setUp(self):
        from unittest.mock import Mock
        from py_xcore import XcoreClient
        from pysdmx.model import Dataflow

        folder = TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.req, self.res, self.msg, self.data = [
            Path(folder.name) / name for name in ("req", "res", "msg", "data")]
        self.client = Mock(spec=XcoreClient)
        self.factory = self.enterContext(patch.object(handoff, "make_client", return_value=self.client))
        self.enterContext(patch.object(handoff, "read_pyxcore_install", return_value=("0.9.0", "", "")))
        self.client.get_schema.return_value = self.structure()
        self.client.get_availability.return_value = self.answer()
        self.client.get_dataflows.return_value = [Dataflow(id="F", agency="A")]

    def structure(self, ids=("03", "01", "02"), area="AREA", time="TIME_PERIOD",
                  coded_time=False, agency="A", flow="F"):
        from pysdmx.model import Code, Codelist, Component, Components, Concept, Role, Schema

        def item(name, role, codes=None, label=None, **options):
            if codes is not None:
                entries = [Code(id=c, name=self.special if c == "01" else None,
                                description="omit this") for c in codes]
                options["local_codes"] = Codelist(id="C", agency="A", items=entries)
            return Component(id=name, role=role, required=False, name=label,
                             concept=Concept(id=name), **options)

        return Schema(context="dataflow", agency=agency, id=flow, name=self.special,
                      components=Components([
                          item("STATUS", Role.ATTRIBUTE, ["A"], attachment_level="O"),
                          item("VALUE", Role.MEASURE, ["X"]),
                          item(area, Role.DIMENSION, ids, self.special),
                          item("FREQ", Role.DIMENSION, ["Y", "Q"]),
                          item("REF", Role.DIMENSION, local_enum_ref="Codelist=A:C(1.0)"),
                          item(time, Role.DIMENSION, ["2020"] if coded_time else None),
                      ]))

    @staticmethod
    def key(name, *values, **options):
        from pysdmx.model import CubeKeyValue, CubeValue

        return CubeKeyValue(name, [CubeValue(v) if isinstance(v, str) else v for v in values],
                            **options)

    def answer(self, entries=None, count=8, reference=None, included=True):
        from pysdmx.model import (AvailabilityConstraint, ConstraintAttachment, CubeRegion,
                                  CubeTimeRange, TimePeriodBoundary)

        if entries is None:
            period = CubeTimeRange(start_period=TimePeriodBoundary("2018-07-01T00:00:00.000"),
                                   end_period=TimePeriodBoundary("2021-Q2", False))
            entries = [self.key("FREQ", "Y"), self.key("TIME_PERIOD", time_range=period),
                       self.key("AREA", "03", "01", "01")]
        return AvailabilityConstraint(
            constraint_attachment=ConstraintAttachment(None, dataflows=[reference or self.reference]),
            cube_region=CubeRegion(entries, is_included=included), obs_count=count)

    def run_listing(self, mode="describe", agency="A", flow="F", column="", all_codes="", failure=""):
        import pandas as pd

        self.factory.reset_mock()
        self.client.reset_mock()
        self.data.unlink(missing_ok=True)
        fields = dict(TESTED, endpoint="https://x.invalid", agency=agency)
        if mode == "describe":
            fields.update(dataflow=flow, column=column, all=all_codes)
        write_request(self.req, fields)
        handoff.main([mode, *map(str, (self.req, self.res, self.msg, self.data))])
        self.factory.assert_called_once_with(fields["endpoint"])
        self.client.close.assert_called_once_with()
        result = read_result(self.res)
        text = self.msg.read_text()
        self.assertEqual(result["failure"], failure, text)
        self.assertEqual(result["status"], "error" if failure else "ok")
        self.assertNotIn("text_measures", result)
        self.assertNotIn("omit this", text)
        if failure:
            self.assertNotIn("message_lines", result)
            self.assertNotIn("table_rows", result)
            self.assertFalse(self.data.exists())
            self.assertNotIn("key() or filters()", text)
            return text
        self.assertEqual(int(result["message_lines"]), len(text.splitlines()))
        self.assertIn("{p2colset", text)
        self.assertIn("{p2colreset}", text)
        frame = pd.read_stata(self.data)
        self.assertEqual((int(result["table_rows"]), int(result["table_columns"])), frame.shape)
        names = (["agency", "dataflow", "version", "name"] if mode == "datasets" else
                 ["code", "name", "has_data"] if column else
                 ["column", "name", "role", "in_filters", "codes", "codes_with_data"])
        self.assertEqual([result[f"name_{i}"] for i in range(1, len(names) + 1)], names)
        self.assertEqual(list(frame), [f"v{i}" for i in range(1, len(names) + 1)])
        frame.columns = names
        for i, name in enumerate(names, 1):
            if name in ("codes", "codes_with_data", "in_filters", "has_data"):
                self.assertEqual(str(frame[name].dtype), "float64")
                self.assertEqual(result[f"type_{i}"], "double")
            else:
                width = max(1, *(len(v.encode()) for v in frame[name]))
                self.assertEqual(result[f"type_{i}"], f"str{width}")
        self.frame = frame.astype(object).where(frame.notna(), None)
        return text

    def test_datasets_group_order_names_links_and_wildcards(self):
        from pysdmx.model import Agency, Dataflow

        self.client.get_dataflows.return_value = [
            Dataflow(id="D", agency=Agency(id="B")),
            Dataflow(id="Z", agency="A", version="2.0"),
            Dataflow(id="A", agency="A", name=self.special, description="omit this"),
            Dataflow(id="Z", agency="A", version="1.0")]
        for agency in ("", "*", "A,B"):
            text = self.run_listing("datasets", agency)
            self.client.get_dataflows.assert_called_once_with(*(["A,B"] if agency == "A,B" else []))
            self.client.get_schema.assert_not_called()
            self.assertEqual(self.frame.values.tolist(), [["A", "A", "1.0", self.special],
                             ["A", "Z", "1.0", ""], ["A", "Z", "2.0", ""], ["B", "D", "1.0", ""]])
            self.assertEqual(text.count("Agency A"), 1)
            self.assertLess(text.index("Agency A"), text.index("Agency B"))
            self.assertIn('{stata "stdata360 describe, agency(A) dataflow(A)":A}', text)
            self.assertIn('$3.00 `word\' "quoted" {c -(}txt{c )-} line end', text)
            self.assertNotIn("stdata360 get", text)

    def test_structure_and_get_example(self):
        from unittest.mock import call

        text = self.run_listing()
        self.assertEqual(self.client.method_calls,
                         [call.get_schema("A", "F"), call.get_availability("A", "F"), call.close()])
        self.assertEqual(self.frame.values.tolist(), [
            ["AREA", self.special, "dimension", 1, 3, 2], ["FREQ", "", "dimension", 1, 2, 1],
            ["REF", "", "dimension", 0, None, None], ["TIME_PERIOD", "", "dimension", 0, None, None],
            ["VALUE", "", "measure", 1, 1, None], ["STATUS", "", "attribute", 1, 1, None]])
        self.assertIn("3 codes, with data: 2, filters(): yes", text)
        self.assertIn("no code list, filters(): no", text)
        self.assertIn("attribute", text)
        self.assertIn("measure", text)
        self.assertIn("not reported", text)
        self.assertIn("from 2018-07-01 before 2021-Q2", text)
        self.assertIn("start() and end()", text)
        for name in ("AREA", "FREQ", "VALUE", "STATUS"):
            self.assertIn('{stata "stdata360 describe, agency(A) dataflow(F) column('
                          + name + ')":' + name + '}', text)
        self.assertEqual(text.count("{stata "), 4)
        self.assertIn("do-file", text)
        self.assertIn("stdata360 get, ///\n    agency(A) ///\n    dataflow(F) ///\n"
                      "    filters( ///\n        AREA=<code> ///\n        FREQ=Y ///\n    )\n", text)
        self.assertIn("REF is left out. All its categories come back.", text)
        self.assertIn("TIME_PERIOD is left out. All periods come back, unless you add start() or end().", text)
        # Stata breaks a long plain line anywhere, so every sentence must wrap.
        for line in text.splitlines():
            if ". " in line and "{p2col" not in line:
                self.assertRegex(line, r"^\{p 0 2 2\}.*\{p_end\}$")
        self.assertIn("measure, 1 code, with data", text)
        self.assertIn("combination of codes may have none", text)
        for filters in ("AREA=<code> FREQ=Y", "FREQ=Y AREA=<code>"):
            with self.assertRaisesRegex(handoff.GetFailure, "replace each <code>"):
                handoff.download(**dict(REQUEST, key="", filters=filters))
        self.client.get_data.assert_not_called()

    def test_filter_rule_shared_for_all_roles_and_coded_time(self):
        structure = self.structure(coded_time=True)
        self.client.get_schema.return_value = structure
        self.client.get_availability.return_value = self.answer([
            self.key("AREA", "01"), self.key("FREQ", "Y"), self.key("TIME_PERIOD", "2020")])
        self.run_listing()
        self.assertEqual(self.frame.in_filters.tolist(), [1, 1, 0, 0, 1, 1])
        for name, allowed in zip(self.frame.column, self.frame.in_filters, strict=True):
            if allowed:
                handoff.check_filter_columns({name: ["X"]}, structure, "F")
            else:
                with self.assertRaises(handoff.GetFailure):
                    handoff.check_filter_columns({name: ["X"]}, structure, "F")
        self.assertNotIn("filters(TIME_PERIOD=", self.run_listing(column="TIME_PERIOD"))
        # The service answers with a period, not with codes, for this column.
        self.client.get_availability.return_value = self.answer()
        self.assertIn("Period with data (TIME_PERIOD): from 2018-07-01", self.run_listing())
        self.assertEqual(self.frame.codes_with_data.tolist(), [2, 1, None, None, None, None])
        self.run_listing(column="TIME_PERIOD")
        self.assertEqual(self.frame.values.tolist(), [["2020", "", None]])

    def test_only_a_real_code_list_counts(self):
        from pysdmx.model import Codelist, Hierarchy

        for kind, listed in ((Codelist, True), (Hierarchy, False)):
            item = SimpleNamespace(id="AREA", enumeration=kind(id="C", agency="A"))
            self.assertEqual(handoff.in_filters(item), listed)

    def test_codes_reported_for_other_columns_stay_unknown(self):
        self.client.get_availability.return_value = self.answer([
            self.key("AREA", "01"), self.key("FREQ", "Y"), self.key("REF", "R"),
            self.key("VALUE", "X"), self.key("STATUS", "A")])
        self.run_listing()
        self.assertEqual(self.frame.codes_with_data.tolist(), [1, 1, None, None, None, None])

    def test_screen_keeps_one_item_on_one_line(self):
        self.assertEqual(handoff.screen("a\rb\r\nc\td\ne"), "a b c d e")

    def test_long_code_never_breaks_the_example(self):
        for width, shown in ((59, True), (60, False)):
            code = "C" * width
            self.client.get_schema.return_value = self.structure(ids=[code])
            self.client.get_availability.return_value = self.answer([
                self.key("AREA", code), self.key("FREQ", "Y")])
            text = self.run_listing()
            self.assertIn(f"        AREA={code if shown else '<code>'} ///\n", text)
            example = text[text.index("stdata360 get"):text.index("\n    )")]
            self.assertLessEqual(max(map(len, example.splitlines())), 76)
        for width, shown in ((53, True), (54, False)):
            code = "C" * width
            self.client.get_schema.return_value = self.structure(ids=[code])
            self.client.get_availability.return_value = self.answer([
                self.key("AREA", code), self.key("FREQ", "Y")])
            self.assertEqual(f"Example: filters(AREA={code})" in self.run_listing(column="AREA"), shown)

    def test_codes_default_all_and_unknown_for_other_roles(self):
        self.client.get_availability.return_value = self.answer(count=None)
        text = self.run_listing(column="AREA")
        self.assertEqual(self.frame.values.tolist(), [["01", self.special, 1], ["03", "", 1]])
        self.assertIn('$3.00 `word\' "quoted" {c -(}txt{c )-} line end', text)
        self.assertIn("filters(AREA=01)", text)
        self.assertIn("combination of codes may have none", text)
        text = self.run_listing(column="AREA", all_codes="1")
        self.assertEqual(self.frame.values.tolist(), [["01", self.special, 1], ["02", "", 0],
                                                     ["03", "", 1]])
        self.assertIn("{p2col:02}(no data){p_end}", text)
        self.assertIn("{p2col:03}(has data){p_end}", text)
        for name in ("VALUE", "STATUS"):
            text = self.run_listing(column=name)
            self.assertEqual(self.frame.has_data.tolist(), [None])
            self.assertIn("not reported", text)
            self.assertNotIn("Example:", text)

    def test_unknown_column_or_no_list_precedes_availability(self):
        for name in ("area", "REF", "TIME_PERIOD"):
            text = self.run_listing(column=name, failure="request_refused")
            self.client.get_availability.assert_not_called()
            if name == "area":
                for existing in ("AREA", "FREQ", "REF", "TIME_PERIOD", "VALUE", "STATUS"):
                    self.assertIn(existing, text)
            else:
                self.assertIn("no list of codes", text)
            self.assertEqual("start() and end()" in text, name == "TIME_PERIOD")

    def test_count_zero_and_unavailable_are_distinct(self):
        from py_xcore import ServiceError

        for unknown in (False, True):
            self.client.get_availability.return_value = self.answer([], count=0)
            self.client.get_availability.side_effect = (
                ServiceError("down", url="https://x.invalid/availability/F", status_code=404)
                if unknown else None)
            for column in ("", "AREA"):
                text = self.run_listing(column=column)
                expected = None if unknown else 0
                if column:
                    self.assertEqual(self.frame.code.tolist(), ["01", "02", "03"])
                    self.assertEqual(self.frame.has_data.tolist(), [expected] * 3)
                else:
                    self.assertEqual(self.frame.codes_with_data.tolist(), [expected] * 2 + [None] * 4)
                self.assertIn("not known" if unknown else "reports no data", text)
                if unknown:
                    self.assertIn("may have none yet", text)
                self.assertNotIn("stdata360 get", text)
                self.assertNotIn("Example:", text)

    def test_other_errors_are_failures(self):
        from py_xcore import QueryError, ServiceError

        for method, path, status, failure in [
            ("get_schema", "availability/F", 404, "request_refused"),
            ("get_availability", "structure/F?x=/availability/", 404, "request_refused"),
            ("get_availability", "availability/F", 503, "download_failed"),
            ("get_availability", "availability/F", 400, "request_refused"),
            ("get_schema", "structure/F", 200, "download_failed"),
            ("get_schema", "structure/F", None, "request_refused"),
        ]:
            target = getattr(self.client, method)
            target.side_effect = (ServiceError("{bad}", url="https://x.invalid/" + path,
                                               status_code=status) if status else QueryError("{bad}"))
            text = self.run_listing(failure=failure)
            self.assertNotIn("issue 60", text)
            self.assertIn("{c -(}bad{c )-}", text)
            target.side_effect = None

    def test_list_failures_with_and_without_agency(self):
        from py_xcore import QueryError, ServiceError

        for agency in ("", "*", "X"):
            for status in (404, 200, 400, None):
                self.client.get_dataflows.side_effect = (
                    ServiceError("unrelated login page", url="https://x.invalid/structure/dataflow",
                                 status_code=status) if status else QueryError("invalid agency"))
                failure = ("download_failed" if status == 200 else "no_data"
                           if status == 404 and agency != "X" else "request_refused")
                text = self.run_listing("datasets", agency, failure=failure)
                self.assertNotIn("dataflow()", text)
                if status == 404 and agency == "X":
                    self.assertIn("no such agency", text)
                    self.assertIn("or it has no datasets", text)
                    self.assertIn("capital letters", text)
                elif status == 404:
                    self.assertIn("service lists no datasets", text)
                elif status == 200:
                    self.assertIn("py-xcore could not read the list", text)
                    self.assertIn("One incomplete entry can cause this (py-xcore issue 60)", text)
                    self.assertIn("stdata360 describe" if agency == "X" else "one agency with agency()", text)
                else:
                    self.assertIn("agency()", text)
            self.client.get_dataflows.side_effect = None
            self.client.get_dataflows.return_value = []
            self.assertIn("service lists no datasets", self.run_listing("datasets", agency, failure="no_data"))

    def test_bad_availability_never_becomes_unknown_or_zero(self):
        from datetime import datetime
        from pysdmx.model import Components, CubeTimeRange, CubeValue, Schema, TimePeriodBoundary

        area, freq = self.key("AREA", "01"), self.key("FREQ", "Y")
        valid = [area, freq]
        bad = [self.answer(valid, included=False), self.answer([], count=0, included=False),
               self.answer(valid, count=0), self.answer(valid, count=-1),
               self.answer([self.key("AREA", "01", "02"), freq], count=1),
               self.answer([], count=1), self.answer([], count=None), self.answer([area]),
               self.answer([area, freq, area]), self.answer([self.key("AREA"), freq]),
               self.answer([self.key("AREA", " "), freq])]
        period = CubeTimeRange(start_period=TimePeriodBoundary("2020"),
                               end_period=TimePeriodBoundary("2021"))
        bad.append(self.answer([*valid, self.key("REF", time_range=period),
                                self.key("TIME_PERIOD", time_range=period)]))
        # Only TIME_PERIOD may give a period instead of codes.
        bad.append(self.answer([freq, self.key("AREA", time_range=period)]))
        for ref in ("B:F(1.0)", "A:G(1.0)", "A:F(2.0)"):
            bad.append(self.answer(reference=self.reference.replace("A:F(1.0)", ref)))
        for key in ("valid_from", "valid_to"):
            date = {key: datetime(2020, 1, 1)}
            bad.extend([self.answer([self.key("AREA", "01", **date), freq]),
                        self.answer([self.key("AREA", CubeValue("01", **date)), freq])])
        for answer in bad:
            with self.subTest(answer=answer):
                self.client.get_availability.return_value = answer
                self.assertIn("unusable answer", self.run_listing(failure="download_failed"))
        # Without any coded dimension, an answer with no codes and no count says nothing.
        uncoded = Components([c for c in self.structure().components if c.id not in ("AREA", "FREQ")])
        self.client.get_schema.return_value = Schema(context="dataflow", agency="A", id="F",
                                                     components=uncoded)
        self.client.get_availability.return_value = self.answer([], count=None)
        self.assertIn("unusable answer", self.run_listing(failure="download_failed"))

    def test_single_bound_other_time_column(self):
        from pysdmx.model import CubeTimeRange, TimePeriodBoundary

        for keyword, inclusive, expected in [("before_period", True, "through"),
                                             ("before_period", False, "before"),
                                             ("after_period", True, "from"),
                                             ("after_period", False, "after")]:
            self.client.get_schema.return_value = self.structure(time="DATE")
            period = CubeTimeRange(**{keyword: TimePeriodBoundary("2020-03", inclusive)})
            self.client.get_availability.return_value = self.answer([
                self.key("AREA", "01"), self.key("FREQ", "Y"), self.key("DATE", time_range=period)])
            text = self.run_listing()
            self.assertIn(f"Period with data (DATE): {expected} 2020-03.", text)
            self.assertNotIn("start()", text)
            self.assertNotIn("end()", text)

    def test_outside_codes_are_shown_but_never_suggested(self):
        for codes in (("00",), ("00", "01")):
            self.client.get_availability.return_value = self.answer([
                self.key("AREA", *codes), self.key("FREQ", "Y")])
            text = self.run_listing()
            self.assertNotIn("AREA=00", text)
            self.assertIn("outside the official list", text)
            for flag in ("", "1"):
                text = self.run_listing(column="AREA", all_codes=flag)
                self.assertEqual(self.frame.values.tolist()[0], ["00", "", 1])
                self.assertIn("filters() refuses this code", text)
                self.assertNotIn("AREA=00", text)
                if len(codes) > 1:
                    self.assertIn("filters(AREA=01)", text)

    def test_unsafe_parts_are_plain_text(self):
        from pysdmx.model import Dataflow

        for part in ("x}", "A B", "é", "A\n", "A$"):
            for agency, flow in ((part, "F"), ("A", part)):
                self.client.get_dataflows.return_value = [Dataflow(id=flow, agency=agency)]
                self.assertNotIn("{stata ", self.run_listing("datasets"))
                self.client.get_schema.return_value = self.structure(agency=agency, flow=flow)
                self.client.get_availability.return_value = self.answer(
                    reference=self.reference.replace("A:F", f"{agency}:{flow}"))
                text = self.run_listing(agency=agency, flow=flow)
                self.assertNotIn("{stata ", text)
                self.assertNotIn("stdata360 get", text)
            self.client.get_schema.return_value = self.structure(ids=[part])
            self.client.get_availability.return_value = self.answer([
                self.key("AREA", part), self.key("FREQ", "Y")])
            self.assertNotIn("stdata360 get", self.run_listing())
            self.assertNotIn("Example:", self.run_listing(column="AREA"))
            self.client.get_schema.return_value = self.structure(area=part)
            self.client.get_availability.return_value = self.answer([
                self.key(part, "01"), self.key("FREQ", "Y")])
            text = self.run_listing()
            self.assertNotIn("Example:", self.run_listing(column=part))
            self.assertNotIn("column(" + part, text)
            self.assertNotIn("stdata360 get", text)

    def test_screen_cap_does_not_shorten_the_table(self):
        for n in (300, 301):
            ids = [f"C{i:03}" for i in range(n)]
            self.client.get_schema.return_value = self.structure(ids=ids)
            self.client.get_availability.return_value = self.answer([
                self.key("AREA", *ids), self.key("FREQ", "Y")], count=n)
            text = self.run_listing(column="AREA")
            self.assertEqual(self.frame.code.tolist(), ids)
            self.assertEqual(text.count("{p2col:"), 300)
            self.assertEqual("1 more code. Use frame() to keep them all." in text, n == 301)

    def test_missing_setup_and_unexpected_failure(self):
        with patch.object(handoff, "read_pyxcore_install", return_value=("0.8.0", "", "")):
            write_request(self.req, dict(TESTED, endpoint="x", agency="A"))
            handoff.main(["datasets", *map(str, (self.req, self.res, self.msg, self.data))])
            self.assertEqual(read_result(self.res)["failure"], "pyxcore_untested")
            self.factory.assert_not_called()
        self.client.get_schema.side_effect = KeyError("defect")
        with self.assertRaises(KeyError):
            self.run_listing()
        self.client.close.assert_called_once_with()

    def test_unusable_structure_and_impossible_copy(self):
        from pysdmx.model import Dataflow

        for bad in (schema(), self.structure(agency="wrong")):
            self.client.get_schema.return_value = bad
            self.run_listing(failure="download_failed")
            self.client.get_availability.assert_not_called()
        self.client.get_dataflows.return_value = [Dataflow(id="X", agency="A", name="x" * 2046)]
        self.run_listing("datasets", failure="transfer_failed")

    def test_bad_requests_never_start_a_client(self):
        fields = dict(TESTED, endpoint="x", agency="A", dataflow="F", column="AREA", all="1")
        for mode, invalid in [("describe", dict(fields, all="all")),
                              ("describe", dict(fields, extra="")),
                              ("datasets", fields), ("describe", TESTED)]:
            write_request(self.req, invalid)
            with self.assertRaises(ValueError):
                handoff.main([mode, *map(str, (self.req, self.res, self.msg, self.data))])
        self.factory.assert_not_called()


class StataTextTests(unittest.TestCase):
    def test_braces_are_escaped_and_other_text_is_kept(self) -> None:
        self.assertEqual(handoff.stata_text('a {b} "c" `d\' é'),
                         'a {c -(}b{c )-} "c" `d\' é')


if __name__ == "__main__":
    unittest.main()
