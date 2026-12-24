"""Python handoff for the Stata command stdata360.

The Stata command calls the functions in this file. The file only asks the
installed py-xcore library and passes results to Stata. It contacts no service
itself, installs no software and holds no Data360 rule (``stdata360 setup``, in
the ado-file, is the part that installs).

Stata and this file talk through Stata locals, read and written with Stata's
Python tools (``sfi``). ``sfi`` exists only inside Stata, so it is imported
inside the functions that Stata calls. The other functions run in plain Python.
"""

from __future__ import annotations

import json
import re
from collections.abc import Callable
from dataclasses import dataclass
from importlib import import_module
from importlib.metadata import PackageNotFoundError, distribution
from typing import Any

# Must equal the version of stdata360.ado. The command compares the two.
HANDOFF_VERSION = "0.3.0"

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


def report_setup() -> None:
    """Tell Stata which py-xcore is installed and whether it is the tested one.

    Called by ``stdata360 check``. Reads the Stata locals ``python_version``,
    ``tested_python``, ``tested_pyxcore_version``, ``tested_pyxcore_commit``
    and ``tested_pyxcore_archive``. Writes the locals ``handoff_failure``
    (``pyxcore_missing``, ``pyxcore_untested`` or empty), ``handoff_detail``,
    ``pyxcore_version``, ``pyxcore_commit``, ``pyxcore_url``,
    ``handoff_warning`` and ``handoff_note``.

    Only a library that cannot be imported is caught here. Any other error is
    a defect and reaches Stata as its own Python error.
    """
    from sfi import Macro

    try:
        version, commit, url = read_pyxcore_install()
    except ImportError as error:
        results = {"handoff_failure": "pyxcore_missing",
                   "handoff_detail": f"{type(error).__name__}: {error}"}
    else:
        assessment = assess_setup(
            python_version=Macro.getLocal("python_version"),
            pyxcore_version=version,
            pyxcore_commit=commit,
            pyxcore_url=url,
            tested_python=Macro.getLocal("tested_python"),
            tested_pyxcore_version=Macro.getLocal("tested_pyxcore_version"),
            tested_pyxcore_commit=Macro.getLocal("tested_pyxcore_commit"),
            tested_pyxcore_archive=Macro.getLocal("tested_pyxcore_archive"),
        )
        results = {"handoff_failure": assessment.failure, "pyxcore_version": version,
                   "pyxcore_commit": commit, "pyxcore_url": url,
                   "handoff_warning": assessment.warning, "handoff_note": assessment.note}
    for name in ("handoff_failure", "handoff_detail", "pyxcore_version", "pyxcore_commit",
                 "pyxcore_url", "handoff_warning", "handoff_note"):
        Macro.setLocal(name, results.get(name, ""))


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
    if isinstance(error, QueryError):
        return GetFailure("request_refused", "query", [
            refused, "  py-xcore refused the request before sending it. "
                     "Check agency(), dataflow(), key() and start().", detail,
        ])
    failed = "stdata360: the download failed."
    retry = "  Your request may be fine. Try again later."
    if not isinstance(error, ServiceError):
        return GetFailure("download_failed", "other", [failed, retry, detail])

    status = error.status_code
    structure = "/structure/" in error.url.partition("?")[0]
    if status == 404:
        message = (f"Data360 has no dataset {dataflow} in agency {agency}." if structure else
                   "The service found nothing for this request. Check key() and start().")
        return GetFailure("request_refused", "not_found", [refused, f"  {message}", detail])
    if status == 400:
        options = "agency() and dataflow()" if structure else "key() and start()"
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


def download(*, endpoint: str, agency: str, dataflow: str, key: str, start: str) -> Any:
    """Pass the request unchanged to py-xcore and close the client on every path."""
    from py_xcore import PyXcoreError

    try:
        client = make_client(endpoint)
        try:
            result = client.get_data(agency, dataflow, key=key, start_period=start)
        finally:
            client.close()
    except PyXcoreError as error:
        raise download_failure(error, agency=agency, dataflow=dataflow) from error
    return result.data


def read_table(data: Any) -> Table:
    """Read names and cells from the library's pandas table, by position.

    Cells keep their Python values; a missing cell becomes ``None``. The row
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
        columns.append([None if missing else value for value, missing
                        in zip(column.tolist(), column.isna().tolist(), strict=True)])
    return Table(names=names, columns=columns, rows=len(data.index))


def _refuse(reason: str, detail: str) -> GetFailure:
    return GetFailure("transfer_failed", reason, [
        "stdata360: the table cannot be copied exactly into a frame, so no frame was made.",
        f"  {detail}",
    ])


def check_table(table: Table, is_valid_name: Callable[[str], bool]) -> list[int]:
    """Check that the table can be copied into Stata exactly, as text.

    Pilot rule: complete text columns only. Nothing is renamed or converted.

    Args:
        table: The table from ``read_table``.
        is_valid_name: Stata's own judgement of a new variable name.

    Returns:
        The width of each column in bytes, at least 1: the text variable
        type it needs.

    Raises:
        GetFailure: ``transfer_failed``, with the first reason found.
    """
    seen: set[str] = set()
    for name in table.names:
        if (not isinstance(name, str) or not is_valid_name(name)
                or name in RESERVED_NAMES or re.fullmatch(r"str[0-9]+", name)):
            raise _refuse("invalid_name",
                          f"The column name {name!r} is not a valid Stata variable name.")
        if name in seen:
            raise _refuse("repeated_name", f"The column name {name} appears more than once.")
        seen.add(name)
    widths = []
    for name, cells in zip(table.names, table.columns, strict=True):
        for row, value in enumerate(cells, 1):
            if value is not None and not isinstance(value, str):
                raise _refuse("not_text", f"Column {name} is not text: row {row} holds a "
                                          f"{type(value).__name__}. This pilot copies text only.")
        for row, value in enumerate(cells, 1):
            if value is None:
                raise _refuse("missing_cell", f"Column {name} has a missing cell in row {row}. "
                                              "This pilot copies complete columns only.")
            if "\x00" in value:
                raise _refuse("nul_character", f"Column {name}, row {row}: the text holds a NUL "
                                               "character, which a Stata text variable cannot hold.")
        sizes = [len(value.encode("utf-8")) for value in cells]
        width = max(sizes, default=0)
        if width > MAX_TEXT_BYTES:
            raise _refuse("text_too_long",
                          f"Column {name}, row {sizes.index(width) + 1}: the text is {width} bytes "
                          f"long. A Stata text variable holds at most {MAX_TEXT_BYTES} bytes.")
        widths.append(max(width, 1))
    return widths


def copy_table(frame_name: str, table: Table, widths: list[int]) -> None:
    """Create the frame ``frame_name`` and copy the checked table into it.

    Only errors raised by Stata's own tools (``sfi``) are caught here, and
    they mean a failed transfer. The list of columns is built before, so an
    error in this file's own code is not mistaken for a failed copy.
    """
    from sfi import Frame

    plan = list(enumerate(zip(table.names, widths, table.columns, strict=True)))
    try:
        frame = Frame.create(frame_name)
        frame.setObsTotal(table.rows)
        for index, (name, width, cells) in plan:
            frame.addVarStr(name, width)
            if table.rows:
                frame.store(index, None, cells)
    except Exception as error:  # only Stata's copy calls are inside this block
        raise GetFailure("transfer_failed", "copy_failed", [
            "stdata360: the copy into a frame failed part-way, so no frame was made.",
            f"  Stata's Python tools reported: {type(error).__name__}: {error}",
        ]) from error


def stata_text(text: str) -> str:
    """Escape braces, so that Stata shows text as typed and not as display codes."""
    return text.translate({ord("{"): "{c -(}", ord("}"): "{c )-}"})


def get_table() -> None:
    """Download one table and copy it into a new frame with a temporary name.

    Called by ``stdata360 get``. Reads the Stata locals ``endpoint``,
    ``agency``, ``dataflow``, ``key``, ``start`` and ``copy_frame`` (the
    temporary frame name). Values are read, never pasted into code.

    On success, writes the locals ``handoff_failure`` (empty), ``table_rows``
    and ``table_columns``. On a planned failure, shows the error text and
    writes its name to ``handoff_failure``;
    no frame is made, except a partly filled temporary frame, which Stata
    drops when the command ends. Any other error reaches Stata as its own
    Python error.
    """
    from sfi import Macro, SFIToolkit

    request = {name: Macro.getLocal(name)
               for name in ("endpoint", "agency", "dataflow", "key", "start")}
    try:
        data = download(**request)
        if len(data.index) == 0:
            raise GetFailure("no_data", "no_rows", [
                "stdata360: Data360 has no data for this request.",
                "  The request is valid. Try other years in start(), or another key().",
            ])
        table = read_table(data)
        widths = check_table(table, SFIToolkit.isValidVariableName)
        copy_table(Macro.getLocal("copy_frame"), table, widths)
    except GetFailure as failure:
        for line in failure.lines:
            SFIToolkit.errprintln(stata_text(line))
        Macro.setLocal("handoff_failure", failure.failure)
        return
    Macro.setLocal("handoff_failure", "")
    Macro.setLocal("table_rows", str(table.rows))
    Macro.setLocal("table_columns", str(len(table.names)))
