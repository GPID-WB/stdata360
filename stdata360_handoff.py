"""Python handoff for the Stata command stdata360.

Stata runs this file as a separate program. Only py-xcore contacts Data360.
Python builds the dataset, column and code listings and checks downloaded
values. The result file tells Stata when the messages and data are ready.
"""

from __future__ import annotations

import json
import math
import re
import sys
import unicodedata
import warnings
import zlib
from decimal import Decimal, InvalidOperation
from pathlib import Path
from platform import python_version
from dataclasses import dataclass, replace
from importlib import import_module
from importlib.metadata import PackageNotFoundError, distribution
from itertools import groupby
from typing import Any

# Must equal the version of stdata360.ado. The command compares the two.
HANDOFF_VERSION = "0.7.0"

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
    """A planned failure while listing or downloading data.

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


def download_failure(error: Exception, *, agency: str, dataflow: str, mode: str = "get") -> GetFailure:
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
    if mode != "get":
        selection = "agency()" if mode == "datasets" else "agency() and dataflow()"
        if mode == "choose":
            selection = "agency(), dataflow(), filters(), start() and end()"
        if isinstance(error, QueryError):
            return GetFailure("request_refused", "query", [
                refused, f"  Check {selection}. Names must match exactly, including capital letters.",
                detail,
            ])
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
    if mode == "datasets":
        if status == 404 and agency:
            return GetFailure("request_refused", "agency", [
                f"stdata360: no such agency ({agency}), or it has no datasets.",
                "  Names must match exactly, including capital letters.", detail,
            ])
        if status == 404:
            return no_datasets()
        if status == 200:
            hint = ("Try a known dataset with stdata360 describe." if agency else
                    "Try one agency with agency().")
            return GetFailure("download_failed", "unreadable", [
                "stdata360: py-xcore could not read the list of datasets.",
                "  One incomplete entry can cause this (py-xcore issue 60).",
                f"  {hint}", detail,
            ])
    if status == 404:
        message = (f"Data360 has no dataset {dataflow} in agency {agency}." if structure else
                   f"The service found nothing for this request. Check {selection}.")
        return GetFailure("request_refused", "not_found", [refused, f"  {message}", detail])
    if status == 400:
        options = "agency() and dataflow()" if structure and mode == "get" else selection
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
    if re.search(r"(?:^|[=,\s])<code>(?:$|[,\s])", text):
        raise GetFailure("request_refused", "placeholder", [
            "stdata360: replace each <code> in filters() with a code from stdata360 describe.",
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


def code_list(item: Any) -> Any:
    """A reference alone gives py-xcore no codes to check."""
    from pysdmx.model import Codelist

    codes = item.enumeration
    return codes if isinstance(codes, Codelist) else None


def in_filters(item: Any) -> bool:
    return item.id != "TIME_PERIOD" and code_list(item) is not None


def check_filter_columns(filters: dict[str, list[str]], structure: Any, dataflow: str) -> None:
    """Refuse a filter on a column without a list of codes.

    py-xcore checks codes only against such a list. In any other column, a
    typing mistake (such as a forgotten =) would change the request in silence.
    """
    from pysdmx.model import Schema

    if not isinstance(structure, Schema):
        return  # check_table refuses the table.
    listed = {item.id for item in structure.components if in_filters(item)}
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


# ---- Datasets, columns and codes --------------------------------------------

def screen(text: str) -> str:
    """Keep the original in the table, but one item per line on screen."""
    return stata_text(re.sub(r"\r\n|[\r\n\t]", " ", text))


def safe(*parts: str) -> bool:
    return all(re.fullmatch(r"[A-Za-z0-9_.-]+", part) for part in parts)


def describe_link(label: str, agency: str, flow: str, column: str = "") -> str:
    parts = [agency, flow] + ([column] if column else [])
    if not safe(*parts):
        return screen(label)
    command = f"stdata360 describe, agency({screen(agency)}) dataflow({screen(flow)})"
    if column:
        command += f" column({screen(column)})"
    return '{stata "' + command + '":' + screen(label) + '}'


def sentence(text: str) -> str:
    """Let Stata wrap a sentence between words. A plain line breaks anywhere."""
    return "{p 0 2 2}" + text + "{p_end}"


def pair(label: str, detail: str) -> str:
    return "{p2col:" + label + "}" + detail + "{p_end}"


TWO_COLUMNS = "{p2colset 3 24 26 2}{...}"
END_COLUMNS = "{p2colreset}{...}"
COMBINATIONS = sentence("Each reported code has data somewhere in the dataset. "
                        "A combination of codes may have none.")


def no_datasets() -> GetFailure:
    return GetFailure("no_data", "no_datasets", ["stdata360: the service lists no datasets."])


def dataset_rows(client: Any, agency: str) -> list[tuple]:
    flows = client.get_dataflows(agency) if agency else client.get_dataflows()
    if not flows:
        raise no_datasets()
    return sorted((getattr(f.agency, "id", f.agency), f.id, f.version, f.name or "")
                  for f in flows)


def datasets(client: Any, agency: str) -> tuple[list[Column], list[str]]:
    rows = dataset_rows(client, agency)
    lines = ["Select a dataset to open stdata360 choose for its latest version.", TWO_COLUMNS]
    previous = None
    for owner, flow, version, name in rows:
        if owner != previous:
            lines.append("Agency " + screen(owner))
            previous = owner
        label = screen(flow)
        if safe(owner, flow):
            command = choice_command(Choice(owner, flow, {}), link=True)
            label = choice_link(flow, command)
        lines.append(pair(label, f"{screen(name)} ({screen(version)})"))
    lines.append(END_COLUMNS)
    return listing_columns(("agency", "dataflow", "version", "name"), rows), lines


def listing_columns(names: tuple[str, ...], rows: list[tuple], numbers: int = 0) -> list[Column]:
    """Only the last 'numbers' columns hold numbers. Keep numeric codes as text."""
    columns = []
    for i, name in enumerate(names):
        cells = [row[i] for row in rows]
        if i < len(names) - numbers:
            columns.append(text_column(name, cells, None, False))
        else:
            columns.append(Column(name, "double", cells))
    return columns


def invalid_answer(reason: str) -> GetFailure:
    return GetFailure("download_failed", "availability", [
        "stdata360: Data360 returned an unusable answer about which codes hold data.",
        "  " + reason,
    ])


def period_line(name: str, period: Any) -> str:
    bounds = []
    for bound, inclusive, exclusive in (
        (period.start_period or period.after_period, "from", "after"),
        (period.end_period or period.before_period, "through", "before"),
    ):
        if bound is not None:
            # A clock time after a full date says nothing about yearly data.
            date = re.sub(r"^(\d{4}-\d{2}-\d{2})T.*$", r"\1", bound.period)
            bounds.append((inclusive if bound.is_inclusive else exclusive) + " " + screen(date))
    hint = " Use start() and end() to select dates." if name == "TIME_PERIOD" else ""
    return sentence(f"Period with data ({screen(name)}): {' '.join(bounds)}.{hint}")


@dataclass(frozen=True)
class Availability:
    # Missing answers have no counts. A confirmed empty dataset has empty sets.
    codes: dict[str, set[str]]
    period: str = ""
    note: str = ""
    rows: int | None = None


def availability(client: Any, schema: Any, filters: dict[str, list[str]] | None = None,
                 start: str = "", end: str = "") -> Availability:
    from py_xcore import ServiceError

    try:
        if filters or start or end:
            answer = client.get_availability(schema.agency, schema.id, filters=filters or None,
                                             start_period=start or None, end_period=end or None)
        else:
            answer = client.get_availability(schema.agency, schema.id)
    except ServiceError as error:
        if error.status_code != 404 or "/availability/" not in error.url.partition("?")[0]:
            raise
        return Availability({}, note="Availability not known. Data360 does not say which codes "
                            "hold data. The dataset may have none yet.")

    reference = ("urn:sdmx:org.sdmx.infomodel.datastructure.Dataflow="
                 f"{schema.agency}:{schema.id}({schema.version})")
    region = answer.cube_region
    if answer.reference != reference or not region.is_included:
        raise invalid_answer("The answer is for another dataset or excludes the listed codes.")
    coded = {c.id for c in schema.components.dimensions if code_list(c) is not None}
    count = answer.obs_count
    if count == 0 and not region.key_values:
        scope = "selection" if filters or start or end else "dataset"
        return Availability({name: set() for name in coded},
                            note=f"Data360 reports no data for this {scope}.", rows=0)
    seen = set()
    codes = {}
    period = ""
    for entry in region.key_values:
        if entry.id in seen or entry.valid_from is not None or entry.valid_to is not None:
            raise invalid_answer("A column is repeated or limited to certain dates.")
        seen.add(entry.id)
        if entry.time_range is not None:
            if period:
                raise invalid_answer("More than one period was reported.")
            period = period_line(entry.id, entry.time_range)
            # Years come back as a period, even when they also have a list of codes.
            if entry.id == "TIME_PERIOD":
                coded.discard(entry.id)
            continue
        values = set()
        for item in entry.values:
            if not item.value.strip() or item.valid_from is not None or item.valid_to is not None:
                raise invalid_answer("A code is blank or limited to certain dates.")
            values.add(item.value)
        if not values or (count is not None and count < len(values)):
            raise invalid_answer("The reported codes are empty or disagree with the row count.")
        codes[entry.id] = values
    if not coded.issubset(codes) or (not codes and not count) or (count is not None and count < 1):
        raise invalid_answer("The codes or row count are missing or inconsistent.")
    return Availability({name: codes[name] for name in coded}, period, rows=count)


def codes_table(item: Any, answer: Availability, show_all: bool) -> tuple[list[Column], list[str]]:
    official = {code.id: code.name or "" for code in code_list(item).codes}
    active = answer.codes.get(item.id)
    selected = set(official) if show_all or not active else set()
    selected.update(active or ())
    if not selected:
        raise GetFailure("no_data", "empty_codes", ["stdata360: the list of codes is empty."])
    rows = [(code, official.get(code, ""), None if active is None else int(code in active))
            for code in sorted(selected)]
    lines = [f"Codes for {screen(item.id)}"]
    if answer.note:
        lines.append(sentence(answer.note))
    if active is None:
        lines.append(sentence("Official list. Data360 has not reported which of these codes "
                              "hold data."))
    elif not active:
        lines.append("Showing the official list.")
    else:
        noun = "code" if len(active) == 1 else "codes"
        lines.append(f"Data360 reports {len(active)} {noun} with data.")
    lines.append(TWO_COLUMNS)
    for code, name, flag in rows[:300]:
        mark = ""
        if code not in official:
            mark = "Outside the official list. filters() refuses this code."
        elif show_all and flag is not None:
            mark = "(has data)" if flag else "(no data)"
        lines.append(pair(screen(code), " ".join(filter(None, (screen(name), mark)))))
    lines.append(END_COLUMNS)
    if len(rows) > 300:
        left = len(rows) - 300
        noun = "code" if left == 1 else "codes"
        lines.append(f"{left} more {noun}. Use frame() to keep them all.")
    if active:
        lines.append(COMBINATIONS)
        example = next((c for c in sorted(active.intersection(official)) if safe(c)), None)
        if in_filters(item) and example and safe(item.id):
            line = f"Example: filters({screen(item.id)}={screen(example)})"
            # Stata breaks a long line, and a broken line cannot be copied.
            if len(line) <= 76:
                lines.append(line)
    return listing_columns(("code", "name", "has_data"), rows, 1), lines


def get_example(schema: Any, answer: Availability) -> list[str]:
    if answer.note or not safe(schema.agency, schema.id):
        return []
    choices, omitted = [], []
    for item in schema.components.dimensions:
        if not in_filters(item):
            omitted.append(item.id)
            continue
        active = answer.codes[item.id]
        if not safe(item.id) or not any(c.id in active for c in code_list(item).codes):
            return []
        code = "<code>"
        if len(active) == 1:
            code = next(iter(active))
            if not safe(code):
                return []
        choice = f"{screen(item.id)}={screen(code)}"
        # As above: 8 spaces, the choice and " ///" must fit in 76 columns.
        if len(choice) > 64:
            choice = f"{screen(item.id)}=<code>"
        choices.append(choice)
    if not choices or len(" ".join(choices)) > 5000:
        return []
    lines = [sentence("Copy into a do-file. Replace each <code> with a code that holds data."),
             "stdata360 get, ///", f"    agency({screen(schema.agency)}) ///",
             f"    dataflow({screen(schema.id)}) ///", "    filters( ///",
             *(f"        {choice} ///" for choice in choices), "    )"]
    for name in omitted:
        back = ("All periods come back, unless you add start() or end()."
                if name == "TIME_PERIOD" else "All its categories come back.")
        lines.append(sentence(f"{screen(name)} is left out. {back}"))
    return lines


def describe(client: Any, agency: str, flow: str, column: str,
             show_all: bool) -> tuple[list[Column], list[str]]:
    schema = client.get_schema(agency, flow)
    if (schema.agency, schema.id) != (agency, flow) or not schema.components:
        raise invalid_answer("The dataset structure is missing or for another dataset.")
    components = schema.components
    ordered = [*components.dimensions, *components.measures, *components.attributes]
    if column:
        item = next((c for c in ordered if c.id == column), None)
        if item is None:
            raise GetFailure("request_refused", "unknown_column", [
                f"stdata360: no column named {column}. Available columns:",
                *(f"  {c.id}" for c in ordered),
            ])
        if code_list(item) is None:
            hint = " Use start() and end() instead." if column == "TIME_PERIOD" else ""
            raise GetFailure("request_refused", "no_codes", [
                f"stdata360: {column} has no list of codes.{hint}",
            ])
    answer = availability(client, schema)
    if column:
        return codes_table(item, answer, show_all)

    rows = []
    lines = [sentence(f"{screen(agency)}  {screen(flow)}  {screen(schema.name or '')}")]
    if answer.note:
        lines.append(sentence(answer.note))
    lines.extend([sentence("Columns in key order, then measures and attributes. "
                           "Counts reported by Data360."), TWO_COLUMNS])
    for item in ordered:
        role = item.role.name.lower()
        official = code_list(item)
        active = answer.codes.get(item.id)
        total = None if official is None else len(official.codes)
        known = None if active is None else len(active)
        rows.append((item.id, item.name or "", role, int(in_filters(item)), total, known))
        label = screen(item.id)
        info = "no code list"
        if official is not None:
            label = describe_link(item.id, agency, flow, item.id)
            count = "not reported" if known is None else str(known)
            info = f"{total} {'code' if total == 1 else 'codes'}, with data: {count}"
            if active and active.difference(c.id for c in official.codes):
                info += ". filters() refuses codes outside the official list"
        accepts = "yes" if in_filters(item) else "no"
        details = f"{role}, {info}, filters(): {accepts}"
        lines.append(pair(label, (screen(item.name) + ". " if item.name else "") + details))
    lines.append(END_COLUMNS)
    if answer.period:
        lines.append(answer.period)
    if answer.codes and not answer.note:
        lines.append(COMBINATIONS)
    lines.extend(get_example(schema, answer))
    return listing_columns(("column", "name", "role", "in_filters", "codes", "codes_with_data"),
                           rows, 3), lines


# ---- Guided choice ----------------------------------------------------------

@dataclass(frozen=True)
class Choice:
    """Only explicit choices travel from one screen to the next."""

    agency: str
    dataflow: str
    filters: dict[str, list[str]]
    keep: tuple[str, ...] = ()
    start: str = ""
    end: str = ""
    column: str = ""
    add: bool = False
    letter: str = ""
    search: str = ""


def change(state: Choice, action: str, column: str = "", code: str = "") -> Choice:
    """A pick, an addition or a keep moves on to the next question."""
    if action == "clear":
        return Choice(state.agency, state.dataflow, {})
    keep = tuple(k for k in state.keep if k != column)
    if action == "open":
        return replace(state, column=column, keep=keep, add=False, letter="", search="")
    filters = state.filters.copy()
    if action == "keep":
        filters.pop(column, None)
        keep += (column,)
    elif action in ("pick", "add"):
        filters[column] = (filters[column] if action == "add" else []) + [code]
    else:
        raise ValueError("Unknown choice")
    return replace(state, filters=filters, keep=keep, column="", add=False, letter="", search="")


def filter_text(filters: dict[str, list[str]]) -> str:
    return " ".join(f"{name}={' '.join(codes)}" for name, codes in filters.items())


def choice_command(state: Choice, mode: str = "choose", *, link: bool = False) -> str:
    """Keep full names in the printed command. Shorten only a link that needs it."""
    options = dict(agency=state.agency, dataflow=state.dataflow)
    if mode != "describe":
        if state.filters:
            options["filters"] = filter_text(state.filters)
        elif mode == "get":
            options["key"] = "*"
        options.update(start=state.start, end=state.end)
    if mode == "choose":
        options.update(column=state.column, keep=" ".join(state.keep), letter=state.letter,
                       search=state.search)
    if any(len(value.encode()) > 5000 for value in options.values()):
        return ""
    for short in (False, True):
        parts = [f"stdata360 {mode},"]
        for name, value in options.items():
            if not value:
                continue
            if short and name != "search":
                name = name[:2] if name == "start" else name[0]
            parts.append(f"{name}({value})")
        if mode == "choose" and state.add:
            parts.append("add")
        command = " ".join(parts)
        if not link or len(command.encode()) <= 253:
            return command
        if mode == "describe":
            break
    return ""


def typed_command(command: str, heading: str) -> list[str]:
    """A line Stata wraps on screen cannot be pasted straight into a do-file."""
    if len(command) <= 76:
        return [heading, command]
    lines = [sentence(heading + " Run in a do-file or editor.")]
    # Commands contain only safe parts. A space separates options or codes.
    words = command.split()
    line = words[0]
    for i, word in enumerate(words[1:], 1):
        limit = 76 if i == len(words) - 1 else 72
        if len(line) + 1 + len(word) > limit:
            lines.append(line + " ///")
            line = "    " + word
        else:
            line += " " + word
    return [*lines, line]


def search_text(text: str) -> str:
    """Use the same plain letters for a search and for the first-letter links."""
    return "".join(c for c in unicodedata.normalize("NFD", text.casefold())
                   if not unicodedata.combining(c))


def initial(name: str) -> str:
    first = search_text(name.strip())[:1].upper()
    return first if re.fullmatch("[A-Z]", first) else "other"


def choice_error(detail: str) -> GetFailure:
    return GetFailure("request_refused", "choice", ["stdata360: " + detail])


def read_choice(request: dict[str, str], schema: Any) -> Choice:
    filters = parse_filters(request["filters"]) if request["filters"] else {}
    keep = tuple(request["keep"].split())
    column = request["column"]
    start, end = request["start"], request["end"]
    parts = [schema.agency, schema.id, *keep, *filters, *(c for v in filters.values() for c in v)]
    if not safe(*parts, *(v for v in (column, start, end) if v)):
        raise choice_error("These names, codes or dates cannot be used in links. Use stdata360 get.")
    if "TIME_PERIOD" in filters:
        raise choice_error("Use start() and end() for TIME_PERIOD.")
    check_filter_columns(filters, schema, schema.id)
    dims = {c.id for c in schema.components.dimensions if in_filters(c)}
    for name in (*keep, column):
        if name and name not in dims:
            raise choice_error(f"Choose a column with codes. {name} cannot be used here.")
    if len(set(keep)) != len(keep) or set(keep).intersection(filters):
        raise choice_error("List each column once, in keep() or in filters().")
    if (request["add"] or request["letter"] or request["search"]) and not column:
        raise choice_error("Use column() with add, letter() or search().")
    if (request["letter"] and request["search"]) or not re.fullmatch(
            r"([A-Za-z]|other)?", request["letter"], re.IGNORECASE | re.ASCII):
        raise choice_error("Use one letter, other or a search term.")
    if request["add"] and column not in filters:
        raise choice_error("To add a code, choose one in this column first.")
    for item in schema.components:
        if item.id in filters:
            official = {c.id for c in code_list(item).codes}
            for code in filters[item.id]:
                if code not in official:
                    raise choice_error(f"{item.id} has no code {code}. Check capital letters.")
    letter = request["letter"]
    return Choice(schema.agency, schema.id, filters, keep, start, end, column,
                  bool(request["add"]), "other" if letter.lower() == "other" else letter.upper(),
                  request["search"])


def link_rows(links: list[tuple[str, str]]) -> list[str]:
    """Stata counts the commands together on each row, regardless of label length."""
    rows = []
    line = "Click a first letter:"
    used = 0
    for label, command in links:
        size = len(command.encode()) + 10 if command else 0
        if used + size > 750:
            rows.append(line)
            line, used = "", 0
        line += "  " + choice_link(label, command)
        used += size
    return [*rows, line]


def choice_link(label: str, command: str) -> str:
    if not command:
        return screen(label)
    return '{stata "' + command + '":' + screen(label) + '}'


@dataclass(frozen=True)
class Selection:
    state: Choice
    answer: Availability
    dims: list[Any]
    names: dict[str, dict[str, str]]
    only: dict[str, list[str]]
    download: Choice
    command: str
    focus: str
    other: Availability
    options: set[str]

    @property
    def can_download(self) -> bool:
        return self.answer.rows is not None and 0 < self.answer.rows <= 200000


def selection(client: Any, schema: Any, state: Choice) -> Selection:
    """Both views count all choices, but offer codes with the open column removed."""
    answer = availability(client, schema, state.filters, state.start, state.end)
    if answer.note and answer.rows is None:
        return Selection(state, answer, [], {}, {}, state, "", "", answer, set())
    dims = list(schema.components.dimensions)
    names = {d.id: {c.id: c.name or "" for c in code_list(d).codes} for d in dims if in_filters(d)}
    only = {}
    pending = []
    for name, official in names.items():
        if name in state.filters or name in state.keep:
            continue
        active = answer.codes[name]
        # A second code outside the official list still contributes rows.
        if len(active) == 1 and active <= official.keys() and safe(name, *active):
            only[name] = list(active)
        elif safe(name):
            pending.append(name)

    full = {**state.filters, **only}
    ordered = {name: full[name] for name in names if name in full}
    ordered.update((k, v) for k, v in state.filters.items() if k not in names)
    download = replace(state, filters=ordered)
    command = choice_command(download, "get")
    if not command:
        raise choice_error("The selection exceeds 5,000 bytes in filters(). Choose fewer codes.")
    focus = state.column or next(iter(pending), "")
    other = answer
    options = set()
    if focus and (answer.rows != 0 or focus in state.filters):
        if focus in state.filters:
            rest = {k: v for k, v in state.filters.items() if k != focus}
            other = availability(client, schema, rest, state.start, state.end)
        selected = state.filters.get(focus, [])
        options = other.codes.get(focus, set())
        if state.add:
            options = options.difference(selected)
    else:
        focus = ""
    return Selection(state, answer, dims, names, only, download, command, focus, other, options)


def dialog_record(kind: str, status: str, value: str, text: str) -> str:
    """The last field is literal text. Never put an unsafe value into a control."""
    def encode(text: str) -> str:
        if "\0" in text:
            raise invalid_answer("A name contains a character that Stata cannot show.")
        return text.replace("%", "%25").replace("\t", "%09").replace("\n", "%0A").replace("\r", "%0D")

    text = text.encode()[:2000].decode(errors="ignore")
    return "\t".join((kind, status, encode(value), encode(text)))


def dialog_result(state: Choice, records: list[str], rows: int | None = None,
                  command: str = "", allowed: bool = False, notice: str = ""):
    fields = dict(agency=state.agency, dataflow=state.dataflow, filters=filter_text(state.filters),
                  keep=" ".join(state.keep), column=state.column, start=state.start, end=state.end,
                  rows="" if rows is None else str(rows), command=command,
                  allowed=str(int(allowed)), notice=notice)
    lines = [f"{key}\t{value}" for key, value in fields.items()] + records
    # Check the complete reply, including the order and the text of the last item.
    check = zlib.adler32("".join(line + "\n" for line in lines).encode())
    lines.append(f"end\t{check}")
    return dict(message_lines=str(len(lines)), rows=fields["rows"],
                filters=fields["filters"], command=command), lines


def dialog_datasets(client: Any, agency: str):
    if not safe(agency):
        raise choice_error("Enter one agency.")
    records = []
    # A click opens the latest version. Keep its label, even for 1.10 after 1.9.
    for (owner, flow), versions in groupby(dataset_rows(client, agency), key=lambda row: row[:2]):
        if owner != agency:
            raise invalid_answer("A dataset is for another agency.")
        _, _, version, name = max(versions, key=lambda row: tuple(map(int, re.findall(r"[0-9]+", row[2]))))
        usable = safe(flow) and len(flow) <= 5000
        label = f"{flow}  {name} ({version})"
        records.append(dialog_record("dataset", str(int(usable)), flow, label))
    return dialog_result(Choice(agency, "", {}), records)


def dialog_choice(state: Choice, request: dict[str, str], schema: Any) -> Choice:
    action, code, column = request["action"], request["code"], state.column
    if not action:
        return change(state, "open", column) if column else state
    if action == "add":
        if column not in state.filters:
            raise choice_error("Choose a code in this column before adding another.")
        if code in state.filters[column]:
            raise choice_error("That code is already chosen.")
    if code:
        item = next(d for d in schema.components.dimensions if d.id == column)
        if not safe(code) or code not in {c.id for c in code_list(item).codes}:
            raise choice_error("Choose a code from this column's list.")
    target = change(state, action, column, code)
    if not choice_command(target):
        raise choice_error("The selection exceeds 5,000 bytes. Choose fewer codes.")
    return target


def code_reason(official: dict, code: str) -> str:
    if code not in official:
        return "outside the official list"
    return "" if safe(code) else "unsafe for a link"


def ordered_codes(options: set[str], official: dict) -> list[str]:
    return sorted(options, key=lambda c: (c != "_T", official.get(c, "").casefold(), c))


def choice_dialog(found: Selection):
    state, answer, focus = found.state, found.answer, found.focus
    records = []
    for dim in found.dims:
        key = dim.id
        label = dim.name or key
        if key not in found.names or not safe(key):
            status, detail = "fixed", "all values"
        elif key in found.download.filters:
            status = "only" if key in found.only else "chosen"
            parts = []
            for code in found.download.filters[key]:
                title = found.names[key][code]
                part = f"{title} ({code})" if title else code
                if answer.rows != 0 and code not in answer.codes[key]:
                    part += " (no data)"
                parts.append(part)
            detail = ", ".join(parts)
            if status == "only":
                detail += " (only option)"
        elif key in state.keep:
            status, detail = "kept", f"all {len(answer.codes[key])}"
        else:
            status, detail = "open", f"{len(answer.codes[key])} options"
        records.append(dialog_record("column", status, key, f"{label}  —  {detail}"))
    if focus:
        official = found.names[focus]
        for code in ordered_codes(found.options, official):
            reason = code_reason(official, code)
            if not reason and not choice_command(change(state, "pick", focus, code)):
                reason = "selection too long"
            text = f"{code}  {official.get(code, '')}"
            if reason:
                text = f"({reason})  {text}"
            records.append(dialog_record("code", "0" if reason else "1", code, text))
    if answer.rows is None:
        notice = "Rows not known."
        if answer.note:
            notice += " Data360 does not list codes here. Try stdata360 describe."
    elif answer.rows == 0:
        notice = "0 rows. Change a choice or the years, or start again."
    else:
        notice = f"{answer.rows:,} {'row' if answer.rows == 1 else 'rows'}."
        if not found.can_download:
            notice += " Make one more choice to download here."
    if focus and found.other.note and found.other.rows is None:
        notice += " Other codes are not known."
    return dialog_result(replace(state, column=focus), records, answer.rows, found.command,
                         found.can_download, notice)


def choose(client: Any, request: dict[str, str]) -> tuple[dict[str, str], list[str]]:
    agency, flow = request["agency"], request["dataflow"]
    dialog = request["view"] == "dialog"
    if dialog and not flow:
        return dialog_datasets(client, agency)
    schema = client.get_schema(agency, flow)
    if (schema.agency, schema.id) != (agency, flow) or not schema.components:
        raise invalid_answer("The dataset structure is missing or for another dataset.")
    state = read_choice(request, schema)
    if dialog:
        state = dialog_choice(state, request, schema)
    found = selection(client, schema, state)
    if dialog:
        return choice_dialog(found)
    return choice_screen(found, schema.name or flow)


def choice_screen(found: Selection, dataset: str) -> tuple[dict[str, str], list[str]]:
    state, answer = found.state, found.answer
    dims, names, only = found.dims, found.names, found.only
    download, focus, other, options = found.download, found.focus, found.other, found.options
    full = download.filters
    result = dict(rows="" if answer.rows is None else str(answer.rows),
                  filters=filter_text(state.filters), command=found.command)
    restart = change(state, "clear")
    no_link = False

    def link_command(target: Choice, mode: str = "choose") -> str:
        nonlocal no_link
        command = choice_command(target, mode, link=True)
        if not command:
            no_link = True
        return command

    def link(label: str, target: Choice, mode: str = "choose") -> str:
        return choice_link(label, link_command(target, mode))

    describe = link("describe", restart, "describe")
    if answer.note and answer.rows is None:
        # Some editors drop the link, so the command stands there too.
        lines = typed_command(choice_command(restart, "describe"),
                              "Data360 does not say which codes hold data here. Try " + describe + ".")
        return dict(result, message_lines=str(len(lines))), lines

    lines = []
    next_command = ""
    instruction = ""
    if focus:
        official = names[focus]
        label = next(d.name or d.id for d in dims if d.id == focus)
        action = "add" if state.add else "pick"
        opened = replace(change(state, "open", focus), add=state.add)
        prompt = "Add another code for" if state.add else "Choose"
        title = label if label == focus else f"{label} ({focus})"
        lines.append(f"{prompt} {screen(title)}.")
        if other.rows is None and other.note:
            lines.append("Data360 does not say which other codes hold data.")
        elif state.add and not options:
            lines.append("No other code has data with these choices.")
        else:
            noun = "code has" if len(options) == 1 else "codes have"
            lines.append(f"{len(options)} {noun} data with the other choices.")
        instruction = f"Click a code for {screen(focus)}"
        shown = options
        if len(options) > 40:
            letters = sorted({initial(official.get(c, "")) for c in options})
            # All other rows have at most two commands of at most 253 bytes each.
            lines.extend(link_rows([(letter, link_command(replace(opened, letter=letter)))
                                    for letter in letters]))
            search = choice_command(replace(opened, search="words"))
            lines.extend(typed_command(search, "To find a name or code, replace words below."))
            if not state.letter and not state.search:
                shown = options.intersection({"_T"})
                instruction = f"Click a letter for {screen(focus)}"
        if state.letter:
            shown = {c for c in options if initial(official.get(c, "")) == state.letter}
        if state.search:
            query = search_text(state.search)
            shown = {c for c in options if query in search_text(c)
                     or query in search_text(official.get(c, ""))}
        if options and (state.letter or state.search):
            if not shown:
                instruction = "Click Back to all choices above"
            lines.append(("No matches. " if not shown else "") + link("Back to all choices", opened))
        codes = ordered_codes(shown, official)
        for code in codes[:300]:
            reason = code_reason(official, code)
            if reason:
                item = screen(code) + f"  ({reason})"
            else:
                target = change(state, action, focus, code)
                if not choice_command(target):
                    item = screen(code) + "  (filters() would exceed 5,000 bytes)"
                else:
                    item = link(code, target)
            lines.append("  " + item + "  " + screen(official.get(code, "")))
        if len(codes) > 300:
            lines.append(f"{len(codes) - 300} more. Narrow the list with search().")
        if state.add and not options:
            back = replace(state, column="", add=False, letter="", search="")
            lines.append(link("Back to my choices", back))
        else:
            lines.append("  " + link("keep all of them", change(state, "keep", focus)))
            if options:
                next_command = choice_command(change(state, action, focus, "<code>"))

    lines.extend(["{hline}", screen(dataset)])
    for dim in dims:
        name = dim.id
        label = screen(dim.name or name)
        if name not in names:
            detail = ("All years unless dates are given." if name == "TIME_PERIOD"
                      else "All values come back.")
        elif name in full:
            values = []
            for code in full[name]:
                title = names[name][code]
                value = f"{screen(title)} ({screen(code)})" if title else screen(code)
                if answer.rows != 0 and code not in answer.codes[name]:
                    value += " (no data)"
                values.append(value)
            detail = ", ".join(values)
            if name in only:
                detail += "{space 1} only option"
            else:
                target = change(state, "open", name)
                detail += "{space 1} " + link("change", target)
                detail += "{space 1} " + link("add another", replace(target, add=True))
        else:
            n = len(answer.codes[name])
            detail = f"all {n}" if name in state.keep else f"{n} options"
            if n and safe(name):
                detail += "{space 1} " + link("choose", change(state, "open", name))
            elif n:
                detail += "{space 1} (unsafe for a link)"
        # The real blank in "{space 1} " matters: two links in one word show only the first.
        lines.append(f"{{p 2 6 2}}{label}{{space 4}}{detail}{{p_end}}")

    # Search text can contain arbitrary punctuation. Never put that in a link.
    base = state if re.fullmatch(r"[A-Za-z0-9_. -]*", state.search) else replace(state, search="")
    if state.start or state.end:
        dates = " ".join(f"{k}({v})" for k, v in (("start", state.start), ("end", state.end)) if v)
        lines.append("Dates requested: " + dates + "  " + link("remove", replace(base, start="", end="")))
    if answer.period:
        lines.append(answer.period)
    elif any(d.id == "TIME_PERIOD" for d in dims):
        lines.append("Use start() and end() to select dates.")
    extra = {k: v for k, v in state.filters.items() if k not in names}
    for name, values in extra.items():
        rest = {k: v for k, v in state.filters.items() if k != name}
        lines.append(filter_text({name: values}) + "  " + link("remove", replace(base, filters=rest)))
    if extra:
        lines.append("Data360 does not say which codes in these filters hold data.")
    lines.append("{hline}")
    if answer.rows is None:
        lines.append("Data360 did not report the number of rows.")
    else:
        noun = "row" if answer.rows == 1 else "rows"
        summary = f"This selection has {answer.rows:,} {noun}."
        if found.can_download:
            command = link_command(download, "get")
            if command:
                summary += "  " + choice_link("Download", command)
            else:
                summary += "  Use the command below to download."
        lines.append(summary)
        if answer.rows > 200000:
            lines.append("Choose fewer rows to download here (up to 200,000).")
        if answer.rows == 0:
            advice = " Change a choice or start again." if state.filters else ""
            lines.append(answer.note + advice)
    lines.append(link("Start again", restart) + "    " + describe)
    lines.extend(typed_command(result["command"], "{bf:Command to download.}"))
    if no_link:
        lines.append("Some commands are too long for links. Type the command or use db stdata360.")
    if next_command:
        lines.extend(typed_command(next_command, instruction + " or replace <code>."))
    elif no_link:
        current = choice_command(replace(state, search=""))
        lines.extend(typed_command(current, "column(NAME) opens a column and add selects one more code."))
    return dict(result, message_lines=str(len(lines))), lines


def listing(mode: str, request: dict[str, str], path: Path) -> tuple[dict[str, str], list[str]]:
    from py_xcore import PyXcoreError

    agency = request["agency"]
    flow = request.get("dataflow", "")
    if mode == "datasets" and agency == "*":
        agency = ""
    try:
        client = make_client(request["endpoint"])
        try:
            if mode == "choose":
                return choose(client, request)
            if mode == "datasets":
                columns, lines = datasets(client, agency)
            else:
                columns, lines = describe(client, agency, flow, request["column"], bool(request["all"]))
        finally:
            client.close()
    except PyXcoreError as error:
        if mode == "choose" and not flow:
            mode = "datasets"
        raise download_failure(error, agency=agency, dataflow=flow, mode=mode) from error
    write_table(path, columns)
    result = {"table_rows": str(len(columns[0].cells)), "table_columns": str(len(columns)),
              "message_lines": str(len(lines))}
    for i, column in enumerate(columns, 1):
        result[f"name_{i}"] = column.name
        result[f"type_{i}"] = column.kind
    return result, lines


SETTINGS = ("tested_python", "tested_pyxcore_version", "tested_pyxcore_commit",
            "tested_pyxcore_archive")
OPTIONS = ("endpoint", "agency", "dataflow", "key", "filters", "start", "end")


def read_request(mode: str, path: Path) -> dict[str, str]:
    """Require the exact fields, including a terminator after the last value."""
    names = SETTINGS + {
        "check": (), "get": OPTIONS, "datasets": ("endpoint", "agency"),
        "choose": ("endpoint", "agency", "dataflow", "filters", "start", "end", "column",
                   "keep", "add", "letter", "search", "view", "action", "code"),
        "describe": ("endpoint", "agency", "dataflow", "column", "all"),
    }[mode]
    parts = path.read_bytes().decode("utf-8").split("\0")
    if parts.pop() != "" or len(parts) != 2 * len(names) or tuple(parts[::2]) != names:
        raise ValueError("Incomplete or invalid stdata360 request")
    request = dict(zip(names, parts[1::2], strict=True))
    if mode == "describe" and request["all"] not in ("", "1"):
        raise ValueError("Invalid all flag")
    if mode == "choose":
        action, code = request["action"], request["code"]
        if request["view"] == "dialog":
            if (action not in ("", "pick", "add", "keep") or
                    bool(code) != (action in ("pick", "add")) or
                    (action and not request["column"]) or
                    any(request[k] for k in ("add", "letter", "search")) or
                    (not request["dataflow"] and any(request[k] for k in
                     ("filters", "keep", "start", "end", "column")))):
                raise ValueError("Invalid dialog request")
        elif request["view"] != "screen" or action or code or request["add"] not in ("", "1"):
            raise ValueError("Invalid choose request")
    return request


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
        if mode != "check" and not assessment.failure:
            try:
                if mode == "get":
                    fields, lines = get_table(request, Path(data_file))
                else:
                    fields, lines = listing(mode, request, Path(data_file))
                result.update(fields)
            except GetFailure as error:
                result["failure"] = error.failure
                lines = error.lines

    if result["failure"]:
        result["status"] = "error"
    # Successful listings already separate literal text from Stata formatting.
    if mode == "get" or result["failure"]:
        escape = screen if mode in ("datasets", "describe", "choose") else stata_text
        lines = [escape(line) for line in lines]
    Path(message_file).write_text("".join(line + "\n" for line in lines),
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
