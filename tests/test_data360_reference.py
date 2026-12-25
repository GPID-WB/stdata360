"""Offline tests for the reference query and validation."""

import json
import math
import unittest
from collections.abc import Callable
from contextlib import redirect_stderr
from copy import deepcopy
from datetime import datetime, timedelta, timezone
from hashlib import sha256
from io import StringIO
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
from unittest.mock import patch

import pandas as pd

import data360_reference as check


class FixtureClient:
    """Stand-in for the client; never makes a network request."""

    def __init__(self, records: list[dict[str, str | None]]) -> None:
        self.records = records
        self.closed = False

    def get_dataflows(self, agency: str) -> list[SimpleNamespace]:
        if agency != "WB.DEC":
            raise AssertionError(f"Unexpected dataflow agency: {agency!r}")
        return [SimpleNamespace(id="DF_WDI_POPULATION")]

    def get_data(self, agency: str, flow: str, *, key: str, start_period: str,
                 filters: dict | None, end_period: str | None) -> SimpleNamespace:
        if filters is not None or end_period is not None:
            raise AssertionError("Unexpected filters or end period")
        request = (agency, flow, key, start_period)
        if request != ("WB.DEC", "DF_WDI_POPULATION", "KEN.POP._T._T._T.PS.A", "2015"):
            raise AssertionError(f"Unexpected population query: {request!r}")
        return SimpleNamespace(data=pd.DataFrame.from_records(self.records))

    def close(self) -> None:
        self.closed = True


FIXTURE_ROWS = [("2015", "123"), ("2016", "456.5"), ("2017", "789")]
FIXTURE_ENVIRONMENT = {"source": "synthetic offline test"}
# The complete made-up table that fixture_client("valid") delivers, written out by hand.
FIXTURE_TABLE = (
    ["REF_AREA", "INDICATOR", "SEX", "AGE", "URBANIZATION", "UNIT_MEASURE", "FREQ",
     "TIME_PERIOD", "OBS_VALUE"],
    [
        ["KEN", "POP", "_T", "_T", "_T", "PS", "A", "2017", "789"],
        ["KEN", "POP", "_T", "_T", "_T", "PS", "A", "2016", "456.5"],
        ["KEN", "POP", "_T", "_T", "_T", "PS", "A", "2015", "123"],
    ],
)


def fixture_client(case: str) -> FixtureClient:
    records = [
        {**check.SERIES, "TIME_PERIOD": year, "OBS_VALUE": value}
        for year, value in reversed(FIXTURE_ROWS)
    ]
    records_by_year = {row["TIME_PERIOD"]: row for row in records}
    match case:
        case "valid":
            pass
        case "changed_value":
            records_by_year["2015"]["OBS_VALUE"] = "123.0000000000000001"
        case "missing_year":
            records.remove(records_by_year["2016"])
        case "missing_label":
            for row in records:
                del row["REF_AREA"]
        case "wrong_label":
            records_by_year["2015"]["REF_AREA"] = "UGA"
        case _:
            raise ValueError(f"Unknown synthetic test case: {case}")
    return FixtureClient(records)


class ReferenceTests(unittest.TestCase):
    def test_saved_request_matches_client_call(self) -> None:
        client = fixture_client("valid")
        with TemporaryDirectory() as directory:
            path = Path(directory) / "reference.csv"
            with (
                patch("sys.argv", ["data360_reference.py", str(path)]),
                patch("py_xcore.XcoreClient", return_value=client) as connect,
                patch.object(client, "get_data", wraps=client.get_data) as fetch,
            ):
                check.main()
            connect.assert_called_once()
            fetch.assert_called_once()
            (endpoint,) = connect.call_args.args
            agency, flow = fetch.call_args.args
            received = {
                "endpoint": endpoint, "agency": agency, "flow": flow,
                **fetch.call_args.kwargs,
            }
            self.assertEqual(received, {
                "endpoint": "https://idpms-qa.worldbank.org/disseminate/sdmx",
                "agency": "WB.DEC", "flow": "DF_WDI_POPULATION",
                "key": "KEN.POP._T._T._T.PS.A", "start_period": "2015",
                "filters": None, "end_period": None,
            })
            saved = json.loads(path.with_suffix(".json").read_text(encoding="utf-8"))
            self.assertEqual(saved["request"], received)
            self.assertEqual(check.recorded_request(path), received)

            table_file = Path(directory) / "reference.table.json"
            columns, rows = FIXTURE_TABLE
            self.assertEqual(
                json.loads(table_file.read_text(encoding="utf-8")),
                {"columns": columns, "rows": rows,
                 "types": list(map(str, pd.DataFrame(client.records).dtypes))},
            )
            self.assertEqual(
                path.read_text(encoding="utf-8").splitlines(),
                ["year,population", "2015,123", "2016,456.5", "2017,789"],
            )
            self.assertEqual(saved["csv_sha256"], sha256(path.read_bytes()).hexdigest())
            self.assertEqual(saved["table_sha256"], sha256(table_file.read_bytes()).hexdigest())

    def test_each_pilot_record_matches_its_own_request_and_raw_types(self) -> None:
        import pyarrow as pa
        from unittest.mock import Mock

        clients = [Mock() for _ in range(4)]
        for client in clients:
            client.get_dataflows.return_value = [SimpleNamespace(id=check.FLOW),
                                                SimpleNamespace(id="MILLED_RICE")]
            client.get_data.return_value.data = pd.DataFrame([
                {**check.SERIES, "TIME_PERIOD": str(y), "OBS_VALUE": str(y * 10)}
                for y in range(2015, 2021)])
        clients[-1].get_data.return_value.data = pd.DataFrame({
            "NOTE": ["", None, "source"],
            "OBS_VALUE": pd.Series(pa.array([1.25, None, math.nan]), dtype=pd.ArrowDtype(pa.float64())),
        })
        with TemporaryDirectory() as directory:
            base = Path(directory) / "reference.csv"
            with (patch("sys.argv", ["data360_reference.py", "--pilot", str(base)]),
                  patch("py_xcore.XcoreClient", side_effect=clients) as connect):
                check.main()
            for case, client, call in zip(("kenya", "named", "range", "rice"), clients,
                                          connect.call_args_list, strict=True):
                path = check.case_path(base, case)
                args, options = client.get_data.call_args
                self.assertEqual(check.recorded_request(path), {
                    "endpoint": call.args[0], "agency": args[0], "flow": args[1], **options})
                self.assertEqual(options["end_period"], "2020" if case == "range" else None)
                self.assertEqual(options["start_period"], None if case == "rice" else "2015")
                if case in ("named", "range"):
                    self.assertEqual(options["filters"], {k: [v] for k, v in check.SERIES.items()})
                    self.assertIsNone(options["key"])
                elif case == "rice":
                    self.assertEqual(args, ("TN1", "MILLED_RICE"))
                    self.assertEqual(options["key"], "*")
                    self.assertIsNone(options["filters"])
                client.close.assert_called_once()
                (_, rows), types = check.load_typed_table(path, check.client_identity(), case)
                if case == "rice":
                    self.assertEqual(types[1], "double[pyarrow]")
                    self.assertEqual(rows[:2], [["", 1.25], [None, None]])
                    self.assertTrue(math.isnan(rows[2][1]))
                wrong = "range" if case == "named" else "named"
                with self.assertRaisesRegex(ValueError, "request does not match"):
                    check.load_typed_table(path, check.client_identity(), wrong)
                path.write_bytes(b"changed")
                with self.assertRaisesRegex(ValueError, "checksum"):
                    check.load_typed_table(path, check.client_identity(), case)

    def test_retrieves_expected_query(self) -> None:
        self.assertEqual(check.retrieve(fixture_client("valid")), FIXTURE_ROWS)

    def test_cli_checks_output_folder_before_starting_client(self) -> None:
        with TemporaryDirectory() as directory:
            path = Path(directory) / "missing" / "reference.csv"
            with (
                patch("sys.argv", ["data360_reference.py", str(path)]),
                patch("py_xcore.XcoreClient") as client,
                redirect_stderr(StringIO()) as stderr,
                self.assertRaises(SystemExit) as failure,
            ):
                check.main()
            client.assert_not_called()
            self.assertEqual(failure.exception.code, 2)
            self.assertIn("Create the reference output folder first", stderr.getvalue())

    def test_requires_labels(self) -> None:
        row = {**check.SERIES, "TIME_PERIOD": "2015", "OBS_VALUE": "123"}
        for label in check.SERIES:
            with self.subTest(label=label):
                client = FixtureClient([{key: value for key, value in row.items() if key != label}])
                with self.assertRaisesRegex(ValueError, f"Missing series labels: {label}"):
                    check.retrieve(client)
        self.assertTrue(client.closed)

    def test_compares_decimals_before_rounding(self) -> None:
        expected, changed = "123", "123.0000000000000001"
        self.assertEqual(float(expected), float(changed))
        check.compare_rows([("2015", expected)], [("2015", "123.0")])
        with self.assertRaisesRegex(ValueError, "exact population differs.*2015"):
            check.compare_rows([("2015", expected)], [("2015", changed)])

    def test_reference_is_bound_to_request_environment_time_and_csv(self) -> None:
        environment = {"test": "synthetic"}
        rows = [("2015", "123")]
        with TemporaryDirectory() as directory:
            path = Path(directory) / "reference.csv"
            check.save_reference(path, rows, environment)
            self.assertEqual(check.load_reference(path, environment), rows)
            with self.assertRaisesRegex(ValueError, "environments differ"):
                check.load_reference(path, {"test": "other"})

            manifest_path = path.with_suffix(".json")
            original = json.loads(manifest_path.read_text(encoding="utf-8"))
            now = datetime.now(timezone.utc)
            cases = (
                ({"request": {**check.REQUEST, "start_period": "2016"}}, "request does not match"),
                ({"retrieved_at": "invalid"}, "Invalid reference retrieval time"),
                ({"retrieved_at": (now - timedelta(hours=2)).isoformat()}, "stale"),
                ({"retrieved_at": (now + timedelta(hours=1)).isoformat()}, "future"),
            )
            for changes, message in cases:
                with self.subTest(changes=changes):
                    manifest_path.write_text(json.dumps({**original, **changes}), encoding="utf-8")
                    with self.assertRaisesRegex(ValueError, message):
                        check.load_reference(path, environment)

            manifest_path.write_text(json.dumps(original), encoding="utf-8")
            path.write_text("year,population\n2015,124\n", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "checksum does not match"):
                check.load_reference(path, environment)

    def test_rejects_wrong_and_null_labels(self) -> None:
        for invalid in ("UGA", None):
            with self.subTest(label=invalid):
                client = FixtureClient([
                    {**check.SERIES, "REF_AREA": invalid, "TIME_PERIOD": "2015", "OBS_VALUE": "123"}
                ])
                with self.assertRaisesRegex(ValueError, "Unexpected series label: REF_AREA"):
                    check.retrieve(client)
                self.assertTrue(client.closed)


class CompleteTableTests(unittest.TestCase):
    def assert_rejected(self, code: str, call: Callable[..., object], *arguments: object) -> str:
        with self.assertRaises(check.SeriesValidationError) as failure:
            call(*arguments)
        self.assertEqual(failure.exception.code, code)
        return str(failure.exception)

    def test_copies_library_table_as_exact_text(self) -> None:
        data = pd.DataFrame({
            "TIME_PERIOD": ["2016", "2015"],
            "OBS_VALUE": ["456.50", "123.0000000000000001"],
            "NOTE": pd.array(["", pd.NA], dtype="string"),
            "COMMENT": ["é", None],
        })
        self.assertEqual(check.raw_table(data), (
            ["TIME_PERIOD", "OBS_VALUE", "NOTE", "COMMENT"],
            [["2016", "456.50", "", "é"], ["2015", "123.0000000000000001", None, None]],
        ))
        self.assertEqual(check.raw_table(data.iloc[:0]), (
            ["TIME_PERIOD", "OBS_VALUE", "NOTE", "COMMENT"], [],
        ))
        data["OBS_VALUE"] = [456.5, 123.0]
        self.assertEqual([r[1] for r in check.raw_table(data)[1]], [456.5, 123.0])
        data["OBS_VALUE"] = [True, False]
        message = self.assert_rejected("unsupported_cell", check.raw_table, data)
        self.assertRegex(message, "Row 1.*OBS_VALUE")

    def test_complete_table_round_trip(self) -> None:
        with TemporaryDirectory() as directory:
            path = Path(directory) / "run folder" / "reference.csv"
            path.parent.mkdir()
            check.save_reference(path, FIXTURE_ROWS, FIXTURE_ENVIRONMENT, FIXTURE_TABLE)
            self.assertEqual(
                sorted(file.name for file in path.parent.iterdir()),
                ["reference.csv", "reference.json", "reference.table.json"],
            )
            loaded = check.load_table(path, FIXTURE_ENVIRONMENT)
            self.assertEqual(loaded, FIXTURE_TABLE)
            check.compare_tables(loaded, deepcopy(FIXTURE_TABLE))
            self.assertEqual(check.load_reference(path, FIXTURE_ENVIRONMENT), FIXTURE_ROWS)
            self.assert_rejected(
                "different_environment", check.load_table, path, {"source": "other"}
            )

    def test_rejects_cell_that_differs_beyond_double_precision(self) -> None:
        expected, changed = "123", "123.0000000000000001"
        self.assertEqual(float(expected), float(changed))
        retrieved = deepcopy(FIXTURE_TABLE)
        self.assertEqual(retrieved[1][2][8], expected)
        retrieved[1][2][8] = changed
        message = self.assert_rejected(
            "different_cell", check.compare_tables, FIXTURE_TABLE, retrieved
        )
        self.assertRegex(message, "Row 3, column OBS_VALUE")
        retrieved[1][2][8] = "123.0"
        self.assert_rejected("different_cell", check.compare_tables, FIXTURE_TABLE, retrieved)

    def test_rejects_missing_row(self) -> None:
        columns, rows = deepcopy(FIXTURE_TABLE)
        self.assert_rejected(
            "different_row_count", check.compare_tables, FIXTURE_TABLE, (columns, rows[:2])
        )

    def test_rejects_renamed_column(self) -> None:
        columns, rows = deepcopy(FIXTURE_TABLE)
        columns[8] = "obs_value"
        self.assert_rejected(
            "different_column_names", check.compare_tables, FIXTURE_TABLE, (columns, rows)
        )
        self.assert_rejected(
            "different_column_names", check.compare_tables, FIXTURE_TABLE,
            (columns[:8], [row[:8] for row in rows]),
        )

    def test_rejects_reordered_columns(self) -> None:
        columns, rows = deepcopy(FIXTURE_TABLE)
        columns[7], columns[8] = columns[8], columns[7]
        for row in rows:
            row[7], row[8] = row[8], row[7]
        self.assert_rejected(
            "different_column_order", check.compare_tables, FIXTURE_TABLE, (columns, rows)
        )

    def test_tells_empty_text_from_missing_cell(self) -> None:
        table = (["CODE", "NOTE"], [["a", ""], ["b", None]])
        with TemporaryDirectory() as directory:
            path = Path(directory) / "reference.csv"
            check.save_reference(path, FIXTURE_ROWS, FIXTURE_ENVIRONMENT, table)
            _, rows = check.load_table(path, FIXTURE_ENVIRONMENT)
        self.assertEqual(rows[0][1], "")
        self.assertIsNone(rows[1][1])
        for changed_row, replacement in ((0, None), (1, "")):
            with self.subTest(row=changed_row):
                retrieved = deepcopy(table)
                retrieved[1][changed_row][1] = replacement
                message = self.assert_rejected(
                    "different_cell", check.compare_tables, table, retrieved
                )
                self.assertRegex(message, f"Row {changed_row + 1}, column NOTE")

    def test_table_reference_is_bound_to_request_time_and_checksum(self) -> None:
        with TemporaryDirectory() as directory:
            path = Path(directory) / "reference.csv"
            check.save_reference(path, FIXTURE_ROWS, FIXTURE_ENVIRONMENT, FIXTURE_TABLE)
            record_path = Path(directory) / "reference.json"
            original = json.loads(record_path.read_text(encoding="utf-8"))
            now = datetime.now(timezone.utc)
            other_request = {
                "endpoint": "https://idpms-qa.worldbank.org/disseminate/sdmx",
                "agency": "WB.DEC", "flow": "DF_WDI_POPULATION",
                "key": "UGA.POP._T._T._T.PS.A", "start_year": 2015,
            }
            cases = (
                ({"request": other_request}, "different_request"),
                ({"retrieved_at": "invalid"}, "invalid_time"),
                ({"retrieved_at": (now - timedelta(hours=2)).isoformat()}, "stale_reference"),
                ({"retrieved_at": (now + timedelta(hours=1)).isoformat()}, "stale_reference"),
            )
            for changes, code in cases:
                with self.subTest(changes=changes):
                    record_path.write_text(json.dumps({**original, **changes}), encoding="utf-8")
                    self.assert_rejected(code, check.load_table, path, FIXTURE_ENVIRONMENT)
            record_path.write_text(json.dumps({**original, "request": other_request}),
                                   encoding="utf-8")
            self.assertEqual(check.recorded_request(path), other_request)

            record_path.write_text(json.dumps(original), encoding="utf-8")
            self.assertEqual(check.load_table(path, FIXTURE_ENVIRONMENT), FIXTURE_TABLE)
            table_file = Path(directory) / "reference.table.json"
            content = table_file.read_text(encoding="utf-8")
            self.assertEqual(content.count('"789"'), 1)
            table_file.write_text(content.replace('"789"', '"788"'), encoding="utf-8")
            self.assert_rejected(
                "different_checksum", check.load_table, path, FIXTURE_ENVIRONMENT
            )
            self.assertEqual(check.load_reference(path, FIXTURE_ENVIRONMENT), FIXTURE_ROWS)

    def test_reference_without_table_has_no_table_to_load(self) -> None:
        with TemporaryDirectory() as directory:
            path = Path(directory) / "reference.csv"
            check.save_reference(path, FIXTURE_ROWS, FIXTURE_ENVIRONMENT)
            self.assertEqual(
                sorted(file.name for file in Path(directory).iterdir()),
                ["reference.csv", "reference.json"],
            )
            with self.assertRaises(FileNotFoundError):
                check.load_table(path, FIXTURE_ENVIRONMENT)
