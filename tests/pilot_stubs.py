"""Stand-ins and helpers for the pilot checks of ``stdata360``.

Loaded by pilot_child.py and inside Stata's Python by tests/pilot_get_offline.do and
tests/pilot_get_live.do, with the tests folder put on Python's search path for
the import only. The package itself never uses this file.

- ``StubLibrary`` stands in for py-xcore's client. A test puts its ``factory``
  in the place of ``stdata360_handoff.make_client``. It records every call and
  returns a made-up table or raises an error, as the scenario says.
- ``frame_table`` combines Stata numbers with exact text.
- ``comparison_code`` compares a frame with a reference saved by
  tests/data360_reference.py, and names the reason when they differ.
"""

from __future__ import annotations

import json
import math
import struct
from datetime import datetime, timedelta, timezone
from pathlib import Path
from types import SimpleNamespace
from typing import Any

import data360_reference as reference
import test_data360_reference as reference_tests

LONGEST_TEXT = "é" * 1022 + "a"  # 2045 bytes in UTF-8, the most a text variable holds
TOO_LONG_TEXT = "é" * 1023  # 2046 bytes, but only 1023 characters

# Made-up tables, as (column names, rows). Every value is invented.
TABLES: dict[str, reference.Table] = {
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
    "number_column": (["CODE", "OBS_VALUE"], [["a", 1.5], ["b", 2.0]]),
    "numbers": (
        ["TIME_PERIOD", "OBS_VALUE", "F", "BIG", "TINY", "COUNT", "GAP",
         "UNIT_MULT", "TIME_FORMAT", "LABEL", "CODED", "BLANK", "OTHER"],
        [["2015", "8045311447", .5009, -2.0**127, 2.0**-130, 2**53 + 2, None,
          "01", "602", "007", "01", "", "01"],
         [None, "3.82179661706625", math.nan, .5, None, 0, math.nan,
          "6", "602", "8", "02", None, "02"],
         ["2017", "", None, None, -.5, None, None, None, "", "9", None, "", "03"],
         ["2018", None, 0, 0, 0, -3, None, "0", "602", "1", "01", None, "04"]],
    ),
    "notes": (
        ["TIME_PERIOD", "OBS_VALUE", "SECOND", "GOOD"],
        [["2020-Q1", "1.00", "2", ".5"], ["2020", "<0.1", "{bf:bad}", "1e5"],
         [None, "n/a", None, "007"], ["", None, " 1", "-1."]],
    ),
    "numeric_code": (["UNIT_MULT"], [[1]]),
    "unknown_number": (["OTHER"], [[6]]),
    "unsafe_number": (["COUNT"], [[2**53 + 1]]),
    "no_structure": (["CODE"], [["01"]]),
    "too_long": (["CODE", "LONG"], [["a", TOO_LONG_TEXT]]),
    "invalid_name": (["CODE", "OBS VALUE"], [["a", "1"]]),
    "repeated_name": (["CODE", "NOTE", "CODE"], [["a", "b", "c"]]),
    "nul_cell": (["CODE", "NOTE"], [["a", "x"], ["b", "KEN\x00extra"]]),
    "reserved_name": (["CODE", "_all"], [["a", "b"]]),
}
TABLES["categories"] = (["class", "_se", "NULL"], [["b", "02", "x"], ["a", "01", "y"]])
# Real names equal to the program's temporary names, in the opposite order.
TABLES["swapped_names"] = (["v2", "v1"], [["a", "b"], ["c", "d"]])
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

TABLES["fixture_changed"] = (
    list(FIXTURE_COLUMNS),
    [["123.00000000000001" if v == FIXTURE_VALUE else v for v in row] for row in FIXTURE_ROWS],
)
TABLES["fixture_gap"] = (
    list(FIXTURE_COLUMNS),
    [[None if v == FIXTURE_VALUE else v for v in row] for row in FIXTURE_ROWS],
)

ERRORS = ("unknown_code", "refused_key", "not_found", "bad_request", "forbidden",
          "service_unavailable", "value_error", "key_error")


ARROW = {"F": "float32", "BIG": "float32", "TINY": "float32", "COUNT": "int64",
         "GAP": "float64"}
MEASURES = {"OBS_VALUE", "F", "BIG", "TINY", "GAP", "SECOND", "GOOD", "BLANK", "CODED"}


def structure(scenario: str, names: list[str]) -> Any:
    """A real schema, deliberately ordered differently from the data."""
    from pysdmx.model import Code, Codelist, Component, Components, Concept, Role, Schema

    if scenario == "no_structure":
        return None
    components = []
    # Filters need columns with codes. "ABSENT" has none and is not in the data.
    for name in dict.fromkeys(["ABSENT", "refAreaCode", "SEX", *reversed(names)]):
        if name == "OTHER":
            continue
        role = Role.DIMENSION
        options = {}
        if name in MEASURES:
            role = Role.MEASURE
        elif name in {"LABEL", "UNIT_MULT", "TIME_FORMAT", "COUNT", "OBS_STATUS"}:
            role = Role.ATTRIBUTE
            options["attachment_level"] = "O"
        if name in {"CODED", "UNIT_MULT", "REF_AREA", "refAreaCode", "SEX"}:
            codes = [Code(id=code) for code in ("01", "02", "0", "6")]
            options["local_codes"] = Codelist(id="C", agency="A", items=codes)
        if name == "TIME_FORMAT":
            options["local_enum_ref"] = "Codelist=A:T(1.0)"
        components.append(Component(id=name, concept=Concept(id=name), role=role,
                                    required=False, **options))
    return Schema(context="dataflow", agency="A", id="F", components=Components(components))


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
    import pandas as pd
    import pyarrow as pa

    names, rows = TABLES[scenario]
    kinds = dict(ARROW)
    if scenario == "number_column":
        kinds["OBS_VALUE"] = "float64"
    if scenario in {"numeric_code", "unknown_number"}:
        kinds[names[0]] = "int64"
    arrays = {}
    for i, name in enumerate(names):
        dtype = pa.type_for_alias(kinds.get(name, "string"))
        array = pa.array([row[i] for row in rows], type=dtype)
        arrays[i] = pd.Series(array, dtype=pd.ArrowDtype(dtype))
    data = pd.DataFrame(arrays)
    data.columns = names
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


SPECIAL = '$S_DATE `x\' "é" {cmd:literal}\ttab\nend'


def listing_error(scenario: str, path: str) -> Exception:
    from py_xcore import ServiceError

    status = {"not_found": 404, "unknown": 404, "unavailable": 503,
              "bad_request": 400, "unreadable": 200}[scenario]
    return ServiceError("stand-in response", url=f"https://stand-in.invalid/{path}/F",
                        status_code=status)


DIALOG_NAME = """$S_DATE ${d} $3.00 (2021 PPP) `x' "' {words}\t日本語\nline\\%09"""


def choice_areas(scenario: str) -> list[tuple[str, str]]:
    if scenario == "wide":
        letters = [(f"L{c}", f"{c} region") for c in "ABCDEFGHIJKLMNOPQRSTUVWXYZ"]
        return [("00001", "Évora"), ("000002", "東京"), *letters,
                *((f"{i:03}", f"Place{i:03}") for i in range(1, 302))]
    return [("01", SPECIAL + " 日本語"), ("02", "Empty"), ("03", "South")]


def choice_rows(scenario: str, options: dict) -> list[dict]:
    """One observation per area, group and year. Area 02 is on the list only."""
    filters = options.get("filters") or {}
    first = int(options.get("start_period") or 2014)
    last = int(options.get("end_period") or 2017)
    rows = []
    for area, _ in choice_areas(scenario):
        if area == "02":
            continue
        for group in ("A", "B"):
            for year in range(2014, 2018):
                row = dict(AREA=area, GROUP=group, FREQ="Y", TIME_PERIOD=str(year),
                           STATUS="E" if year % 2 == 0 else "O")
                if first <= year <= last and all(row[k] in v for k, v in filters.items()):
                    rows.append(row)
    return rows


class StubClient:
    """Stand-in for one py-xcore client."""

    def __init__(self, library: StubLibrary) -> None:
        self.library = library

    def get_data(self, *args: Any, **kwargs: Any) -> SimpleNamespace:
        self.library.requests.append(("get_data", args, kwargs))
        if self.library.scenario in ERRORS:
            raise scenario_error(self.library.scenario)
        scenario = self.library.scenario
        if scenario in ("sample", "wide"):
            import pandas as pd

            schema = StubLibrary()
            schema.scenario = scenario
            return SimpleNamespace(data=pd.DataFrame(choice_rows(scenario, kwargs)),
                                   structure=StubClient(schema).get_schema(*args))
        if scenario == "dialog":
            import pandas as pd

            assert kwargs == dict(key=None, filters={"AREA": ["01", "03"], "FREQ": ["Y"]},
                                  start_period="2015", end_period="2020")
            data = pd.DataFrame({"AREA": ["01", "03"], "FREQ": ["Y", "Y"], "GROUP": ["A", "A"]})
            structure_client = StubLibrary()
            structure_client.scenario = scenario
            return SimpleNamespace(data=data, structure=StubClient(structure_client).get_schema(*args))
        data = scenario_data(scenario)
        return SimpleNamespace(data=data, structure=structure(scenario, list(data.columns)))

    def get_dataflows(self, *args: Any, **kwargs: Any) -> list[Any]:
        from pysdmx.model import Agency, Dataflow

        self.library.requests.append(("get_dataflows", args, kwargs))
        scenario = self.library.scenario
        if scenario in ("not_found", "unreadable", "bad_request"):
            raise listing_error(scenario, "structure")
        if scenario == "empty":
            return []
        if scenario == "many":
            return [Dataflow(id=f"F{i:03}", agency="A") for i in range(1, 302)]
        if scenario == "unsafe":
            return [Dataflow(id="F}", agency="A", name="Plain")]
        flows = [Dataflow(id="Z", agency="A", version="1.0"),
                 Dataflow(id="F", agency=Agency(id="A"), version="2.0", name="Second"),
                 Dataflow(id="F", agency="A", version="1.0", name=SPECIAL)]
        if not args:
            flows.insert(0, Dataflow(id="B1", agency="B", name="Another"))
        return flows

    def get_schema(self, *args: Any, **kwargs: Any) -> Any:
        from pysdmx.model import Code, Codelist, Component, Components, Concept, Role, Schema

        self.library.requests.append(("get_schema", args, kwargs))
        scenario = self.library.scenario
        if scenario == "missing_flow":
            raise listing_error("not_found", "structure")

        def item(name, role, codes=(), label=None, **options):
            if codes:
                entries = [Code(id=key, name=text) for key, text in codes]
                options["local_codes"] = Codelist(id="C", agency="A", items=entries)
            return Component(id=name, concept=Concept(id=name), role=role, required=False,
                             name=label, **options)

        areas = [("03", "South"), ("02", None), ("01", SPECIAL)]
        if scenario in ("dialog", "large", "corrupt", "short_message", "extra_message"):
            areas = [("01", DIALOG_NAME), ("03", "x" * 1995 + "é")]
        if scenario in ("sample", "wide"):
            areas = choice_areas(scenario)
        if scenario == "many":
            areas = [(f"{n:03}", f"Place{n:03}") for n in range(301, 0, -1)]
        return Schema(context="dataflow", agency="A", id="G" if scenario == "wrong_flow" else "F",
                      name="Survey", components=Components([
                          item("STATUS", Role.ATTRIBUTE, [("E", "Estimate")], attachment_level="O"),
                          item("VALUE", Role.MEASURE),
                          item("AREA", Role.DIMENSION, areas, SPECIAL),
                          *([item("GROUP", Role.DIMENSION, [("A", "First"), ("B", "Second")])]
                            if scenario in ("dialog", "large", "corrupt", "short_message",
                                            "extra_message", "sample", "wide") else []),
                          item("FREQ", Role.DIMENSION, [("Y", "Annual"), ("Q", "Quarterly")]),
                          item("TIME_PERIOD", Role.DIMENSION),
                      ]))

    def get_availability(self, *args: Any, **kwargs: Any) -> Any:
        from pysdmx.model import (AvailabilityConstraint, ConstraintAttachment, CubeKeyValue,
                                  CubeRegion, CubeTimeRange, CubeValue, TimePeriodBoundary)

        self.library.requests.append(("get_availability", args, kwargs))
        scenario = self.library.scenario
        if scenario == "interrupt":
            scenario_data("interrupt")
        if scenario in ("unknown", "unavailable", "bad_request"):
            raise listing_error(scenario, "availability")
        if scenario == "other_404":
            raise listing_error("not_found", "structure")
        flow = "G" if scenario == "wrong_answer" else "F"
        reference = f"urn:sdmx:org.sdmx.infomodel.datastructure.Dataflow=A:{flow}(1.0)"
        if scenario in ("sample", "wide"):
            rows = choice_rows(scenario, kwargs)
            keys = [CubeKeyValue(name, [CubeValue(v) for v in sorted({r[name] for r in rows})])
                    for name in ("AREA", "GROUP", "FREQ")] if rows else []
            return AvailabilityConstraint(
                constraint_attachment=ConstraintAttachment(None, dataflows=[reference]),
                cube_region=CubeRegion(keys), obs_count=len(rows))
        period = CubeTimeRange(start_period=TimePeriodBoundary("2015-01-01T00:00:00.000"),
                               end_period=TimePeriodBoundary("2020-12-31"))
        areas = ["03", "01"]
        if scenario == "outside":
            areas = ["00"]
        elif scenario == "many":
            areas = [f"{n:03}" for n in range(1, 302)]
        keys = [CubeKeyValue("FREQ", [CubeValue("Y")]),
                CubeKeyValue("TIME_PERIOD", [], time_range=period),
                CubeKeyValue("AREA", [CubeValue(code) for code in areas])]
        if scenario in ("dialog", "large", "corrupt", "short_message", "extra_message"):
            # C is available but has no entry in the official list.
            keys.append(CubeKeyValue("GROUP", [CubeValue("A"), CubeValue("C")]))
        if scenario == "incomplete":
            keys.pop()
        if scenario == "zero":
            keys.clear()
        return AvailabilityConstraint(
            constraint_attachment=ConstraintAttachment(None, dataflows=[reference]),
            cube_region=CubeRegion(keys),
            obs_count={"zero": 0, "limit": 200000, "large": 200001, "dialog": 2,
                       "missing_count": None}.get(scenario, 400))

    def close(self) -> None:
        self.library.closed += 1


class StubLibrary:
    """Stand-in for py-xcore: its ``factory`` replaces the handoff's client factory."""

    def __init__(self) -> None:
        self.reset("text")

    def reset(self, scenario: str) -> None:
        """Choose what the next client returns, and forget earlier calls."""
        if scenario not in ERRORS and scenario not in TABLES and scenario not in ("too_many", "interrupt"):
            raise ValueError(f"Unknown scenario: {scenario}")
        self.scenario = scenario
        self.factory_calls: list[tuple[tuple, dict]] = []
        self.requests: list[tuple[str, tuple, dict]] = []
        self.closed = 0

    @property
    def data_calls(self) -> list[tuple[tuple, dict]]:
        return [(args, kwargs) for method, args, kwargs in self.requests if method == "get_data"]

    def factory(self, *args: Any, **kwargs: Any) -> StubClient:
        self.factory_calls.append((args, kwargs))
        return StubClient(self)

    def assert_calls(self, *, clients: int, requests: int, closed: int) -> None:
        found = (len(self.factory_calls), len(self.data_calls), self.closed)
        if found != (clients, requests, closed):
            raise AssertionError(f"Stand-in saw (clients, requests, closed) = {found}; "
                                 f"expected {(clients, requests, closed)}")

    def assert_request(self, endpoint: str, agency: str, dataflow: str, key: str | None,
                       start: str | None, filters: dict | None = None, end: str | None = None) -> None:
        """Compare the recorded calls with the values the test writes out itself."""
        expected_factory = [((endpoint,), {})]
        expected_data = [((agency, dataflow), {"key": key, "filters": filters,
                                              "start_period": start, "end_period": end})]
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
    stub.requests = [(method, tuple(args), kwargs) for method, args, kwargs in call["requests"]]
    stub.closed = call["closed"]
    return stub


# ---- Reading a frame back ---------------------------------------------------

def frame_table(name: str) -> tuple[reference.Table, list[str]]:
    """Read only text through sfi. Stata recorded each number and its missing flag."""
    from sfi import Frame

    frame = Frame.connect(name)
    count = frame.getVarCount()
    columns = [frame.getVarName(i) for i in range(count)]
    types = [frame.getVarType(i) for i in range(count)]
    rows = [[] for _ in range(frame.getObsTotal())]
    numbers = struct.iter_unpack("=db", Path("numbers.bin").read_bytes())
    for i, kind in enumerate(types):
        for obs, row in enumerate(rows):
            if kind.startswith("str"):
                row.append(frame.getAt(i, obs))
            else:
                value, missing = next(numbers)
                row.append(None if missing else value)
    if next(numbers, None) is not None:
        raise AssertionError("Stata recorded extra numbers")
    return (columns, rows), types


def expected_table(table: reference.Table, numeric: dict[str, str],
                   singles: tuple[str, ...] = ()) -> tuple[reference.Table, list[str]]:
    """Expected types are specified by each test, independently of the handoff."""
    columns, raw = table
    rows = [[] for _ in raw]
    types = []
    for i, name in enumerate(columns):
        width = 1
        for row, source in zip(rows, raw, strict=True):
            value = source[i]
            if name not in numeric:
                value = "" if value is None else value
                width = max(width, len(value.encode("utf-8")))
            elif value is None or value == "" or isinstance(value, float) and math.isnan(value):
                value = None
            elif name in singles:
                value = struct.unpack("f", struct.pack("f", value))[0]
            else:
                value = float(value)
            row.append(value)
        types.append(numeric.get(name, f"str{width}"))
    return (columns, rows), types


ANNUAL = {"TIME_PERIOD": "int", "OBS_VALUE": "double"}


def compare_frame(name: str, expected: tuple[reference.Table, list[str]]) -> None:
    (table, types), (actual, found) = expected, frame_table(name)
    reference.compare_tables(table, actual)
    if types != found:
        raise reference.SeriesValidationError(
            "different_type", f"Frame {name} has storage types {found}; expected {types}")


def assert_frame_matches(name: str, scenario: str) -> None:
    numeric = {
        "text": ANNUAL, "number_column": {"OBS_VALUE": "double"},
        "numbers": {**ANNUAL, "F": "float", "BIG": "double", "TINY": "double",
                    "COUNT": "double", "GAP": "double"},
        "notes": {"GOOD": "double"},
    }
    compare_frame(name, expected_table(TABLES[scenario], numeric.get(scenario, {}),
                                       ("F", "BIG", "TINY")))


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
                    environment: dict[str, str] | None = None, case: str = "kenya") -> str:
    """Check the full request, both saved files, source types and every Stata cell."""
    path = reference.case_path(Path(reference_path), case)
    try:
        raw, types = reference.load_typed_table(path, environment or reference.client_identity(), case)
        recorded = reference.recorded_request(path)
        filters = " ".join(f"{k}={' '.join(v)}" for k, v in (recorded["filters"] or {}).items())
        expected = {"endpoint": recorded["endpoint"], "agency": recorded["agency"],
                    "dataflow": recorded["flow"], "key": recorded["key"] or "",
                    "filters": filters, "start": recorded["start_period"] or "",
                    "end": recorded["end_period"] or ""}
        if request != expected:
            raise reference.SeriesValidationError(
                "different_request", f"Request {request} differs from the recorded {expected}")
        for column, kind in zip(raw[0], types, strict=True):
            if case == "rice" and column == "OBS_VALUE":
                if kind != "double[pyarrow]":
                    raise reference.SeriesValidationError("different_type", kind)
            elif kind not in {"string", "string[pyarrow]"}:
                raise reference.SeriesValidationError("different_type", kind)
        compare_frame(frame, expected_table(raw, ANNUAL))
    except reference.SeriesValidationError as error:
        print(error)
        return error.code
    return ""
