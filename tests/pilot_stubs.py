"""Stand-ins and helpers for the pilot checks of ``stdata360 get``.

Loaded by pilot_child.py and inside Stata's Python by tests/pilot_get_offline.do and
tests/pilot_get_live.do, with the tests folder put on Python's search path for
the import only. The package itself never uses this file.

- ``StubLibrary`` stands in for py-xcore's client. A test puts its ``factory``
  in the place of ``stdata360_handoff.make_client``. It records every call and
  returns a made-up table or raises an error, as the scenario says.
- ``frame_table`` reads a Stata frame back as exact text.
- ``comparison_code`` compares a frame with a reference saved by
  tests/data360_reference.py, and names the reason when they differ.
"""

from __future__ import annotations

import json
from datetime import datetime, timedelta, timezone
from pathlib import Path
from types import SimpleNamespace
from typing import Any

import data360_reference as reference
import test_data360_reference as reference_tests

LONGEST_TEXT = "é" * 1022 + "a"  # 2045 bytes in UTF-8, the most a text variable holds
TOO_LONG_TEXT = "é" * 1023  # 2046 bytes, but only 1023 characters

# Made-up tables, as (column names, rows). Every value is invented.
TABLES: dict[str, tuple[list[str], list[list[str | None]]]] = {
    "text": (
        ["REF_AREA", "TIME_PERIOD", "OBS_VALUE", "OBS_STATUS"],
        [["KEN", "2015", "1001", "A"], ["KEN", "2016", "1002.5", "E"],
         ["KEN", "2017", "1003", "A"]],
    ),
    "accents": (
        ["NAME", "NOTE"],
        [["Kényà", "São Tomé"], ["Côte d’Ivoire", "Zürich – Ærø"], ["日本語", "Ελλάδα"]],
    ),
    "empty_cell": (["CODE", "NOTE", "EMPTY"], [["a", "", ""], ["b", "note", ""]]),
    "no_rows": (["CODE", "NOTE"], []),
    "longest_text": (["CODE", "LONG"], [["a", LONGEST_TEXT]]),
    "missing_cell": (["CODE", "NOTE"], [["a", "x"], ["b", None]]),
    "too_long": (["CODE", "LONG"], [["a", TOO_LONG_TEXT]]),
    "invalid_name": (["CODE", "OBS VALUE"], [["a", "1"]]),
    "repeated_name": (["CODE", "NOTE", "CODE"], [["a", "b", "c"]]),
    "nul_cell": (["CODE", "NOTE"], [["a", "x"], ["b", "KEN\x00extra"]]),
    "reserved_name": (["CODE", "_all"], [["a", "b"]]),
}
TABLES["categories"] = (["class", "_se", "NULL"], [["b", "02", "x"], ["a", "01", "y"]])
TABLES["row_labels"] = TABLES["text"]
TABLES["macro_text"] = TABLES["text"]

# Text a careless copy could change without notice: spaces at either end,
# only spaces, tab, line breaks, a control character, and Stata's own macro,
# quote and brace characters. Built with chr() so no editor or tool alters it.
TRICKY_CELLS = [" lead", "trail ", "   ", "a\tb", "two\nlines", "a\rb", "x\x01y", "{brace}",
                chr(96) + "tick" + chr(39), '"dq"', chr(36) + "S_DATE", "back\\slash"]
TABLES["tricky_text"] = (["TEXT", "ROW"],
                         [[cell, str(number)] for number, cell in enumerate(TRICKY_CELLS, 1)])

# Made-up tables for the comparison with a reference, from the fixture of
# tests/test_data360_reference.py.
FIXTURE_COLUMNS, FIXTURE_ROWS = reference_tests.FIXTURE_TABLE
FIXTURE_VALUE, BEYOND_DOUBLE = "123", "123.0000000000000001"
TABLES["fixture"] = (list(FIXTURE_COLUMNS), [list(row) for row in FIXTURE_ROWS])
TABLES["fixture_beyond_double"] = (
    list(FIXTURE_COLUMNS),
    [[BEYOND_DOUBLE if cell == FIXTURE_VALUE else cell for cell in row] for row in FIXTURE_ROWS],
)
TABLES["fixture_missing_row"] = (list(FIXTURE_COLUMNS), [list(row) for row in FIXTURE_ROWS[:-1]])
TABLES["fixture_renamed_column"] = (
    [name.lower() if name == "OBS_VALUE" else name for name in FIXTURE_COLUMNS],
    [list(row) for row in FIXTURE_ROWS],
)

ERRORS = ("unknown_code", "refused_key", "not_found", "bad_request", "forbidden",
          "service_unavailable", "value_error", "key_error")


def text_data(names: list[str], rows: list[list[str | None]]) -> Any:
    """A pandas table with Arrow-backed text columns, like the one py-xcore returns."""
    import pandas as pd

    data = pd.DataFrame({
        index: pd.array([row[index] for row in rows], dtype="string[pyarrow]")
        for index in range(len(names))
    })
    data.columns = names
    return data


def scenario_data(scenario: str) -> Any:
    """The made-up table the stand-in returns for a scenario."""
    if scenario == "interrupt":
        import os
        import time

        Path("download.pid").write_text(str(os.getpid()), encoding="ascii")
        time.sleep(120)
        raise AssertionError("The test did not interrupt the download")
    if scenario == "too_many":
        import pandas as pd

        return pd.DataFrame([["a"] * 6000], columns=[f"col{i}" for i in range(6000)])
    if scenario == "number_column":
        import pandas as pd

        return pd.DataFrame({"CODE": pd.array(["a", "b"], dtype="string[pyarrow]"),
                             "OBS_VALUE": [1.5, 2.0]})
    data = text_data(*TABLES[scenario])
    if scenario == "categories":
        data = data.astype("category")
    if scenario == "row_labels":
        # Row labels that carry content, which a frame cannot hold.
        data.index = ["first", "second", "third"]
    return data


def scenario_error(scenario: str) -> BaseException:
    """The real error class the stand-in raises for an error scenario."""
    from py_xcore import (QueryError, ServiceBadRequestError, ServiceForbiddenError,
                          ServiceNotFoundError, UnknownCodeError)

    if scenario == "unknown_code":
        return UnknownCodeError("try KEN", component="REF_AREA", codes=("XXX",))
    if scenario == "refused_key":
        return QueryError("too many key parts")
    service_errors = {"not_found": (ServiceNotFoundError, 404),
                      "bad_request": (ServiceBadRequestError, 400),
                      "forbidden": (ServiceForbiddenError, 403)}
    if scenario in service_errors:
        kind, status = service_errors[scenario]
        path = "structure" if scenario == "not_found" else "data"
        return kind("stand-in response", url=f"https://stand-in.invalid/{path}/flow", status_code=status)
    if scenario == "service_unavailable":
        from py_xcore import ServiceUnavailableError

        return ServiceUnavailableError("Service unavailable", url="https://stand-in.invalid/data",
                                       status_code=503, server_message="stand-in outage")
    if scenario == "value_error":
        return ValueError("stand-in: the key is not valid")
    if scenario == "key_error":
        return KeyError("stand-in defect")
    raise ValueError(f"Unknown error scenario: {scenario}")


class StubClient:
    """Stand-in for one py-xcore client."""

    def __init__(self, library: StubLibrary) -> None:
        self.library = library

    def get_data(self, *args: Any, **kwargs: Any) -> SimpleNamespace:
        self.library.data_calls.append((args, kwargs))
        if self.library.scenario in ERRORS:
            raise scenario_error(self.library.scenario)
        return SimpleNamespace(data=scenario_data(self.library.scenario))

    def close(self) -> None:
        self.library.closed += 1


class StubLibrary:
    """Stand-in for py-xcore: its ``factory`` replaces the handoff's client factory."""

    def __init__(self) -> None:
        self.reset("text")

    def reset(self, scenario: str) -> None:
        """Choose what the next client returns, and forget earlier calls."""
        if scenario not in ERRORS and scenario not in TABLES and scenario not in ("number_column", "too_many", "interrupt"):
            raise ValueError(f"Unknown scenario: {scenario}")
        self.scenario = scenario
        self.factory_calls: list[tuple[tuple, dict]] = []
        self.data_calls: list[tuple[tuple, dict]] = []
        self.closed = 0

    def factory(self, *args: Any, **kwargs: Any) -> StubClient:
        self.factory_calls.append((args, kwargs))
        return StubClient(self)

    def assert_calls(self, *, clients: int, requests: int, closed: int) -> None:
        found = (len(self.factory_calls), len(self.data_calls), self.closed)
        if found != (clients, requests, closed):
            raise AssertionError(f"Stand-in saw (clients, requests, closed) = {found}; "
                                 f"expected {(clients, requests, closed)}")

    def assert_request(self, endpoint: str, agency: str, dataflow: str, key: str,
                       start: str) -> None:
        """Compare the recorded calls with the values the test writes out itself."""
        expected_factory = [((endpoint,), {})]
        expected_data = [((agency, dataflow), {"key": key, "start_period": start})]
        if self.factory_calls != expected_factory:
            raise AssertionError(f"Client created with {self.factory_calls}; "
                                 f"expected {expected_factory}")
        if self.data_calls != expected_data:
            raise AssertionError(f"Data asked with {self.data_calls}; expected {expected_data}")


def last_call() -> StubLibrary:
    """Read the last child record back into the same request assertions."""
    call = json.loads(Path("calls.jsonl").read_text(encoding="utf-8").splitlines()[-1])
    stub = StubLibrary()
    stub.factory_calls = [(tuple(args), kwargs) for args, kwargs in call["factory"]]
    stub.data_calls = [(tuple(args), kwargs) for args, kwargs in call["requests"]]
    stub.closed = call["closed"]
    return stub


# ---- Reading a frame back ---------------------------------------------------

def frame_table(name: str) -> tuple[list[str], list[list[str]], list[str]]:
    """Read a frame cell by cell: column names, rows of text, storage types."""
    from sfi import Frame

    frame = Frame.connect(name)
    count = frame.getVarCount()
    columns = [frame.getVarName(index) for index in range(count)]
    types = [frame.getVarType(index) for index in range(count)]
    rows = [[frame.getAt(index, obs) for index in range(count)]
            for obs in range(frame.getObsTotal())]
    return columns, rows, types


def assert_frame_matches(name: str, scenario: str) -> None:
    """The frame mirrors the made-up table: names, order, rows, exact text."""
    columns, rows = TABLES[scenario]
    found_columns, found_rows, types = frame_table(name)
    if found_columns != columns:
        raise AssertionError(f"Frame {name} has columns {found_columns}; expected {columns}")
    if found_rows != rows:
        raise AssertionError(f"Frame {name} rows differ from the made-up table: {found_rows!r}")
    expected = [f"str{max(1, max(len(row[i].encode('utf-8')) for row in rows))}"
                for i in range(len(columns))]
    if types != expected:
        raise AssertionError(f"Frame {name} has storage types {types}; expected {expected}")


# ---- Comparison with a reference --------------------------------------------

def save_fixture_reference(path: str, environment: dict[str, str] | None = None,
                           **record_changes: Any) -> None:
    """Save a made-up reference, then change fields of its record if asked."""
    target = Path(path)
    target.parent.mkdir(parents=True, exist_ok=True)
    reference.save_reference(target, reference_tests.FIXTURE_ROWS,
                             environment or reference.client_identity(),
                             reference_tests.FIXTURE_TABLE)
    if record_changes:
        record_path = target.with_suffix(".json")
        record = json.loads(record_path.read_text(encoding="utf-8"))
        record_path.write_text(json.dumps({**record, **record_changes}), encoding="utf-8")


def stale_time() -> str:
    return (datetime.now(timezone.utc) - timedelta(hours=2)).isoformat()


def other_request() -> dict[str, Any]:
    return {**reference.REQUEST, "key": "UGA.POP._T._T._T.PS.A"}


def comparison_code(frame: str, reference_path: str, request: dict[str, str],
                    environment: dict[str, str] | None = None) -> str:
    """Compare a frame with a saved reference; return "" or the reason code.

    The request is what ``stdata360 get`` returned in ``r()``. Checked in
    order: the reference itself (its request, Python environment, age and
    checksum), the request against the one the reference records, then the
    columns, rows and every cell as exact text.
    """
    path = Path(reference_path)
    try:
        expected = reference.load_table(path, environment or reference.client_identity())
        recorded = reference.recorded_request(path)
        sent = {"endpoint": request["endpoint"], "agency": request["agency"],
                "flow": request["dataflow"], "key": request["key"],
                "start_year": request["start"]}
        if {**recorded, "start_year": str(recorded.get("start_year"))} != sent:
            raise reference.SeriesValidationError(
                "different_request", f"Request {sent} differs from the recorded {recorded}")
        columns, rows, _ = frame_table(frame)
        reference.compare_tables(expected, (columns, rows))
    except reference.SeriesValidationError as error:
        return error.code
    return ""
