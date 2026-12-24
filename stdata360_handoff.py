"""Python handoff for the Stata command stdata360.

Stata runs this file as a separate program. Only py-xcore contacts Data360.
The result file tells Stata when the messages and data are ready to read.
"""

from __future__ import annotations

import json
import math
import re
import sys
import warnings
from decimal import Decimal, InvalidOperation
from pathlib import Path
from platform import python_version
from dataclasses import dataclass
from importlib import import_module
from importlib.metadata import PackageNotFoundError, distribution
from typing import Any

# Must equal the version of stdata360.ado. The command compares the two.
HANDOFF_VERSION = "0.5.0"

PYXCORE_MODULE = "py_xcore"
PYXCORE_DISTRIBUTION = "py-xcore"

# The longest text, in bytes, that a fixed-width Stata text variable holds.
MAX_TEXT_BYTES = 2045

# Names Stata reserves ([U] 11.3). Stata's own name check accepts some of them,
# such as _all, _skip and _cons, but they cannot serve as ordinary variables.
RESERVED_NAMES = frozenset({
    "_all", "_b", "byte", "_coef", "_cons", "double", "float", "if", "in", "int",
    "long", "_n", "_N", "_pi", "_pred", "_rc", "_skip", "strL", "using", "with",
})


# ---- Setup check ------------------------------------------------------------

@dataclass(frozen=True)
class SetupAssessment:
    """Verdict on the Python setup.

    Attributes:
        failure: ``"pyxcore_untested"`` or empty.
        warning: ``"source_unknown"``, ``"source_differs"`` or empty.
        note: ``"python_untested"`` or empty.
    """

    failure: str
    warning: str
    note: str


def read_pyxcore_install() -> tuple[str, str, str]:
    """Return the version, the recorded commit and the archive address of py-xcore.

    An installation from git records a commit; an installation from a zip
    archive records the archive's address instead (``direct_url.json`` holds
    ``url`` and ``archive_info``). Any value is an empty text when the
    installation does not record it. Tests replace this function to stand in
    for other installations.

    Returns:
        The version, the commit and the archive address, for example
        ``("0.9.0", "", "https://github.com/.../v0.9.0.zip")``.

    Raises:
        ImportError: py-xcore cannot be imported in this Python.
    """
    import_module(PYXCORE_MODULE)
    try:
        installed = distribution(PYXCORE_DISTRIBUTION)
    except PackageNotFoundError:
        return "", "", ""
    commit = url = ""
    try:
        record = json.loads(installed.read_text("direct_url.json") or "")
    except ValueError:
        record = None
    if isinstance(record, dict):
        vcs_info = record.get("vcs_info")
        if isinstance(vcs_info, dict) and isinstance(vcs_info.get("commit_id"), str):
            commit = vcs_info["commit_id"]
        if "archive_info" in record and isinstance(record.get("url"), str):
            url = record["url"]
    return installed.version, commit, url


def assess_setup(
    *,
    python_version: str,
    pyxcore_version: str,
    pyxcore_commit: str,
    pyxcore_url: str,
    tested_python: str,
    tested_pyxcore_version: str,
    tested_pyxcore_commit: str,
    tested_pyxcore_archive: str,
) -> SetupAssessment:
    """Decide whether the found versions are the tested ones.

    Args:
        python_version: Version of the running Python, such as ``"3.13.13"``.
        pyxcore_version: Installed py-xcore version, empty when not recorded.
        pyxcore_commit: Commit the installation records, empty when unknown.
        pyxcore_url: Archive address the installation records, empty when unknown.
        tested_python: Tested Python as major and minor, such as ``"3.13"``.
        tested_pyxcore_version: The only py-xcore version the pilot runs with.
        tested_pyxcore_commit: The commit the pilot was tested with.
        tested_pyxcore_archive: The release archive the pilot was tested with.

    Returns:
        A failure when the library version is not the tested one. Otherwise a
        warning when the source is unknown or is neither the tested commit nor
        the tested archive, and a note when the Python version is not the
        tested one.

    Example:
        >>> assess_setup(python_version="3.12.4", pyxcore_version="0.9.0",
        ...              pyxcore_commit="", pyxcore_url="", tested_python="3.13",
        ...              tested_pyxcore_version="0.9.0", tested_pyxcore_commit="0c43",
        ...              tested_pyxcore_archive="https://example.org/v0.9.0.zip")
        SetupAssessment(failure='', warning='source_unknown', note='python_untested')
    """
    if pyxcore_version != tested_pyxcore_version:
        return SetupAssessment(failure="pyxcore_untested", warning="", note="")
    # An empty tested value matches nothing: without it, an install that
    # records no source would pass with no warning.
    same_commit = bool(tested_pyxcore_commit) and pyxcore_commit == tested_pyxcore_commit
    same_archive = bool(tested_pyxcore_archive) and pyxcore_url == tested_pyxcore_archive
    if same_commit or same_archive:
        warning = ""
    elif not pyxcore_commit and not pyxcore_url:
        warning = "source_unknown"
    else:
        warning = "source_differs"
    major_minor = ".".join(python_version.split(".")[:2])
    note = "" if major_minor == tested_python else "python_untested"
    return SetupAssessment(failure="", warning=warning, note=note)


# ---- Download and transfer (stdata360 get) ----------------------------------

class GetFailure(Exception):
    """A planned failure of ``stdata360 get``.

    Attributes:
        failure: The identifier that names the return code in Stata.
        reason: A short fixed name for the cause, for tests.
        lines: The error text to show the user.
    """

    def __init__(self, failure: str, reason: str, lines: list[str]) -> None:
        super().__init__("\n".join(lines))
        self.failure = failure
        self.reason = reason
        self.lines = lines


@dataclass(frozen=True)
class Table:
    """The library's table as plain Python values, column by column.

    ``columns[i]`` holds the cells of column ``names[i]``, in row order;
    ``None`` marks a missing cell. ``rows`` is the number of rows.
    """

    names: list[Any]
    columns: list[list[Any]]
    rows: int
    dtypes: list[Any]


@dataclass(frozen=True)
class Column:
    """Values ready for Stata, with the first reason a measure stayed text."""

    name: str
    kind: str
    cells: list[Any]
    example: str = ""


def make_client(endpoint: str) -> Any:
    """Client factory: the one place where the py-xcore client is created.

    Tests replace this function with a stand-in.
    """
    from py_xcore import XcoreClient

    return XcoreClient(endpoint)


def download_failure(error: Exception, *, agency: str, dataflow: str) -> GetFailure:
    """Classify a PyXcoreError without Stata. Several 4xx answers share a class."""
    from py_xcore import QueryError, ServiceError, UnknownCodeError

    refused = "stdata360: the request has a mistake, so nothing was downloaded."
    detail = f"  py-xcore said: {error}"
    if isinstance(error, UnknownCodeError):
        codes = ", ".join(error.codes)
        return GetFailure("request_refused", "unknown_code", [
            refused, f"  {error.component} has no code {codes} in dataset {dataflow}.",
            "  Codes must match exactly, including capital letters.", detail,
        ])
    selection = "key() or filters(), start() and end()"
    if isinstance(error, QueryError):
        return GetFailure("request_refused", "query", [
            refused, "  py-xcore refused the request before sending it. "
                     f"Check agency(), dataflow(), {selection}. "
                     "Names must match exactly, including capital letters. "
                     "For TIME_PERIOD use start() and end().", detail,
        ])
    failed = "stdata360: the download failed."
    retry = "  Your request may be fine. Try again later."
    if not isinstance(error, ServiceError):
        return GetFailure("download_failed", "other", [failed, retry, detail])

    status = error.status_code
    structure = "/structure/" in error.url.partition("?")[0]
    if status == 404:
        message = (f"Data360 has no dataset {dataflow} in agency {agency}." if structure else
                   f"The service found nothing for this request. Check {selection}.")
        return GetFailure("request_refused", "not_found", [refused, f"  {message}", detail])
    if status == 400:
        options = "agency() and dataflow()" if structure else selection
        return GetFailure("request_refused", "bad_request", [
            refused, f"  The service did not accept the request. Check {options}.", detail,
        ])
    if status == 200:
        return GetFailure("download_failed", "unreadable", [
            failed, "  The service sent an answer that py-xcore could not read.", retry, detail,
        ])
    response = ("The service could not be reached." if status is None
                else f"The service answered with status {status}.")
    return GetFailure("download_failed", "service", [
        failed, f"  {response}",
        "  Your request may be fine. Check your internet connection and try again later.", detail,
    ])


def parse_filters(text: str) -> dict[str, list[str]]:
    """A word followed by = starts a new list, even with spaces around it."""
    invalid = GetFailure("request_refused", "filters", [
        "stdata360: filters() needs each name once, followed by = and one or more codes.",
        "  Use plain codes without quotes or operators. Example: filters(AREA=A B, GROUP=C).",
    ])
    words = text.replace(",", " ").replace("=", " = ").split()
    if not words or '"' in text:
        raise invalid
    filters = {}
    codes = []
    i = 0
    while i < len(words):
        word = words[i]
        if word == "=":
            raise invalid
        if i + 1 < len(words) and words[i + 1] == "=":
            if word in filters or (filters and not codes):
                raise invalid
            codes = []
            filters[word] = codes
            i += 2
        else:
            # Operators can bypass py-xcore's check of codes.
            if not filters or ":" in word:
                raise invalid
            codes.append(word)
            i += 1
    if not codes:
        raise invalid
    return filters


def check_filter_columns(filters: dict[str, list[str]], structure: Any, dataflow: str) -> None:
    """Refuse a filter on a column without a list of codes.

    py-xcore checks codes only against such a list. In any other column, a
    typing mistake (such as a forgotten =) would change the request in silence.
    """
    from pysdmx.model import Codelist, Schema

    if not isinstance(structure, Schema):
        return  # check_table refuses the table.
    listed = {item.id for item in structure.components if isinstance(item.enumeration, Codelist)}
    for name in filters:
        if name not in listed:
            raise GetFailure("request_refused", "uncoded_filter", [
                f"stdata360: filters() cannot be used with {name}, so no frame was made.",
                f"  {name} has no list of codes in dataset {dataflow}, so a typing mistake "
                "would go unnoticed.",
                f"  Leave {name} out and keep the rows you need after the download. "
                "Also check that every name in filters() is followed by =.",
            ])


def download(*, endpoint: str, agency: str, dataflow: str, key: str, filters: str,
             start: str, end: str) -> Any:
    """Keep the structure as well as the data. Close the client on every path."""
    from py_xcore import PyXcoreError

    if bool(key) == bool(filters):
        raise GetFailure("request_refused", "selection", [
            "stdata360: give exactly one of key() or filters().",
        ])
    choices = parse_filters(filters) if filters else None
    try:
        client = make_client(endpoint)
        try:
            dataset = client.get_data(agency, dataflow, key=key or None, filters=choices,
                                      start_period=start or None, end_period=end or None)
        finally:
            client.close()
    except PyXcoreError as error:
        raise download_failure(error, agency=agency, dataflow=dataflow) from error
    if choices:
        check_filter_columns(choices, getattr(dataset, "structure", None), dataflow)
    return dataset


def read_table(data: Any) -> Table:
    """Read names and cells from the library's pandas table, by position.

    Keep the types: both float sizes become Python floats. The row
    labels (the pandas index) are not copied, so they must be plain row
    numbers: no name, one level, whole numbers, each once, in increasing
    order. Gaps are allowed, because pysdmx drops deleted rows without
    numbering the others again. Any other row labels are refused: copying the
    table would drop them.

    Raises:
        GetFailure: ``transfer_failed`` when the row labels carry content.
    """
    labels = data.index
    plain = (labels.nlevels == 1 and labels.name is None and labels.dtype.kind in "iu"
             and labels.is_unique and labels.is_monotonic_increasing)
    if not plain:
        raise _refuse("row_labels", "The table has row labels that are not plain row numbers, "
                                    "and a frame cannot hold them. This pilot copies tables "
                                    "with plain row numbers only.")
    names = list(data.columns)
    columns = []
    for index in range(len(names)):
        column = data.iloc[:, index]
        # Arrow distinguishes NaN from null. Both mean missing in Stata.
        columns.append([None if missing or (isinstance(value, float) and math.isnan(value))
                        else value for value, missing
                        in zip(column.tolist(), column.isna().tolist(), strict=True)])
    return Table(names=names, columns=columns, rows=len(data.index), dtypes=list(data.dtypes))


def _refuse(reason: str, detail: str) -> GetFailure:
    return GetFailure("transfer_failed", reason, [
        "stdata360: the table cannot be copied exactly into a frame, so no frame was made.",
        f"  {detail}",
    ])


NUMBER = re.compile(r"[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?")
FLOAT_MIN, FLOAT_MAX = 2.0 ** -127, (2 - 2.0 ** -23) * 2.0 ** 126
DOUBLE_MIN, DOUBLE_MAX = Decimal("2.3e-308"), Decimal("8.9e307")


def measure_number(text: str) -> float | None:
    """Check the written value before rounding can hide a lost digit or a gap."""
    if not NUMBER.fullmatch(text):
        return None
    try:
        value = Decimal(text)
    except InvalidOperation:
        return None
    if value and not DOUBLE_MIN <= value.copy_abs() <= DOUBLE_MAX:
        return None
    number = float(value)
    if value == value.to_integral_value() and value != number:
        return None
    return number


def numeric_column(name: str, cells: list, dtype: Any) -> Column:
    """Widen a float column if Stata's append would lose even one value."""
    kind = "float" if dtype.kind == "f" and dtype.itemsize == 4 else "double"
    for row, value in enumerate(cells, 1):
        if value is None or value == 0:
            continue
        if not float(DOUBLE_MIN) <= abs(value) <= float(DOUBLE_MAX) or value != float(value):
            raise _refuse("unsafe_number", f"Column {name}, row {row}: Stata cannot store "
                                           f"{value} exactly as a double.")
        if kind == "float" and not FLOAT_MIN <= abs(value) <= FLOAT_MAX:
            kind = "double"
    return Column(name, kind, cells)


def text_column(name: str, cells: list, component: Any, coded: bool) -> Column:
    """Only an uncoded measure or a column of years can change from text."""
    from pysdmx.model import Role

    text = []
    width = 1
    for row, value in enumerate(cells, 1):
        if value is None:
            value = ""
        if not isinstance(value, str):
            raise _refuse("not_text", f"Column {name} is not text: row {row} holds a "
                                      f"{type(value).__name__}.")
        if "\x00" in value:
            raise _refuse("nul_character", f"Column {name}, row {row}: the text holds a NUL "
                                           "character, which a Stata text variable cannot hold.")
        try:
            size = len(value.encode("utf-8"))
        except UnicodeEncodeError as error:
            raise _refuse("broken_unicode", f"Column {name}, row {row}: the text contains "
                                            "invalid Unicode.") from error
        if size > MAX_TEXT_BYTES:
            raise _refuse("text_too_long", f"Column {name}, row {row}: the text is {size} bytes "
                                           f"long. A Stata text variable holds at most {MAX_TEXT_BYTES} bytes.")
        width = max(width, size)
        text.append(value)

    if component is not None and not coded and any(text):
        if component.role == Role.MEASURE:
            numbers = []
            for value in text:
                number = measure_number(value) if value else None
                if value and number is None:
                    return Column(name, f"str{width}", text, value)
                numbers.append(number)
            return Column(name, "double", numbers)
        if name == "TIME_PERIOD" and all(not v or re.fullmatch("[0-9]{4}", v) for v in text):
            return Column(name, "int", [int(v) if v else None for v in text])
    return Column(name, f"str{width}", text)


def check_table(table: Table, structure: Any) -> list[Column]:
    """Match the roles by exact name, preserving the order of the data."""
    from pysdmx.model import Schema

    if not 1 <= len(table.names) <= 32767:
        raise _refuse("column_count", "The table must have between 1 and 32,767 columns.")
    seen: set[str] = set()
    for name in table.names:
        if (not isinstance(name, str) or not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]{0,31}", name)
                or name in RESERVED_NAMES or re.fullmatch(r"str[0-9]+", name)):
            raise _refuse("invalid_name",
                          f"The column name {name!r} is not a valid Stata variable name.")
        if name in seen:
            raise _refuse("repeated_name", f"The column name {name} appears more than once.")
        seen.add(name)
    if not isinstance(structure, Schema) or not structure.components:
        raise _refuse("structure", "The dataset has no usable column definitions.")
    components = {item.id: item for item in structure.components}
    columns = []
    for name, cells, dtype in zip(table.names, table.columns, table.dtypes, strict=True):
        component = components.get(name)
        coded = component is not None and (component.enumeration is not None
                                           or component.enum_ref is not None)
        if dtype.kind in "iu" or (dtype.kind == "f" and dtype.itemsize in (4, 8)):
            if component is None:
                raise _refuse("unknown_number", f"Number column {name} has no definition.")
            if coded:
                raise _refuse("numeric_code", f"Column {name} contains numeric codes. "
                                             "A leading zero may already have been lost.")
            columns.append(numeric_column(name, cells, dtype))
        elif dtype.kind in "OU":
            columns.append(text_column(name, cells, component, coded))
        else:
            raise _refuse("unsupported_type", f"Column {name} has unsupported type {dtype}.")
    return columns


def write_table(path: Path, columns: list[Column]) -> None:
    """Keep categories as text and protect names that pandas would change."""
    import pandas as pd

    types = {"float": "float32", "double": "float64", "int": "Int16"}
    try:
        with warnings.catch_warnings():
            warnings.simplefilter("error")
            data = pd.DataFrame({
                f"v{i}": pd.Series(column.cells, dtype=types.get(column.kind, object))
                for i, column in enumerate(columns, 1)
            })
            data.to_stata(path, write_index=False, version=118)
    except Exception as error:
        raise _refuse("write_failed", f"Writing the Stata file failed: {error}") from error


def stata_text(text: str) -> str:
    """Escape braces, so that Stata shows text as typed and not as display codes."""
    return text.translate({ord("{"): "{c -(}", ord("}"): "{c )-}"})


SETTINGS = ("tested_python", "tested_pyxcore_version", "tested_pyxcore_commit",
            "tested_pyxcore_archive")
OPTIONS = ("endpoint", "agency", "dataflow", "key", "filters", "start", "end")


def read_request(mode: str, path: Path) -> dict[str, str]:
    """Require the exact fields, including a terminator after the last value."""
    names = {"check": SETTINGS, "get": SETTINGS + OPTIONS}[mode]
    parts = path.read_bytes().decode("utf-8").split("\0")
    if parts.pop() != "" or len(parts) != 2 * len(names) or tuple(parts[::2]) != names:
        raise ValueError("Incomplete or invalid stdata360 request")
    return dict(zip(names, parts[1::2], strict=True))


def get_table(request: dict[str, str], path: Path) -> tuple[dict[str, str], list[str]]:
    dataset = download(**{name: request[name] for name in OPTIONS})
    if len(dataset.data.index) == 0:
        raise GetFailure("no_data", "no_rows", [
            "stdata360: Data360 has no data for this request.",
            "  Try other years in start() and end(), or change key() or filters().",
        ])
    table = read_table(dataset.data)
    columns = check_table(table, getattr(dataset, "structure", None))
    write_table(path, columns)
    result = {"table_rows": str(table.rows), "table_columns": str(len(columns)),
              "text_measures": " ".join(c.name for c in columns if c.example)}
    lines = []
    for i, column in enumerate(columns, 1):
        result[f"name_{i}"] = column.name
        result[f"type_{i}"] = column.kind
        if column.example:
            example = column.example.replace("\r", "\\r").replace("\n", "\\n")
            lines.append(f'  Note: {column.name} stayed text because "{example}" is not a safe number.')
    return result, lines


def main(argv: list[str]) -> None:
    """Publish a result only after closing every file that Stata will read."""
    mode, request_file, result_file, message_file, data_file = argv
    request = read_request(mode, Path(request_file))
    result = dict(status="ok", failure="", python_version=python_version(),
                  pyxcore_version="", pyxcore_commit="", pyxcore_url="", warning="", note="")
    lines = []
    try:
        version, commit, url = read_pyxcore_install()
    except ImportError as error:
        result["failure"] = "pyxcore_missing"
        lines = [f"  Python said: {type(error).__name__}: {error}"]
    else:
        result.update(pyxcore_version=version, pyxcore_commit=commit, pyxcore_url=url)
        assessment = assess_setup(
            python_version=result["python_version"], pyxcore_version=version,
            pyxcore_commit=commit, pyxcore_url=url, **{key: request[key] for key in SETTINGS},
        )
        result.update(failure=assessment.failure, warning=assessment.warning, note=assessment.note)
        if mode == "get" and not assessment.failure:
            try:
                fields, lines = get_table(request, Path(data_file))
                result.update(fields)
            except GetFailure as error:
                result["failure"] = error.failure
                lines = error.lines

    if result["failure"]:
        result["status"] = "error"
    Path(message_file).write_text("".join(stata_text(line) + "\n" for line in lines),
                                  encoding="utf-8")
    path = Path(result_file)
    pending = path.with_name(path.name + ".tmp")
    try:
        with pending.open("w", encoding="utf-8") as output:
            for key, value in result.items():
                output.write(key + "=" + re.sub(r"[\r\n]", " ", value) + "\n")
        pending.replace(path)
    except BaseException:
        pending.unlink(missing_ok=True)
        raise


if __name__ == "__main__":
    main(sys.argv[1:])
