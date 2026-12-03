"""Offline tests for the reference query and validation."""

import json
import unittest
from contextlib import redirect_stderr
from datetime import datetime, timedelta, timezone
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

    def get_data(self, agency: str, flow: str, *, key: str, start_period: str) -> SimpleNamespace:
        request = (agency, flow, key, start_period)
        if request != ("WB.DEC", "DF_WDI_POPULATION", "KEN.POP._T._T._T.PS.A", "2015"):
            raise AssertionError(f"Unexpected population query: {request!r}")
        return SimpleNamespace(data=pd.DataFrame.from_records(self.records))

    def close(self) -> None:
        self.closed = True


FIXTURE_ROWS = [("2015", "123"), ("2016", "456.5"), ("2017", "789")]
FIXTURE_ENVIRONMENT = {"source": "synthetic offline test"}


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
            saved = json.loads(path.with_suffix(".json").read_text(encoding="utf-8"))
            self.assertEqual(saved["request"], {
                "endpoint": endpoint, "agency": agency, "flow": flow,
                "key": fetch.call_args.kwargs["key"],
                "start_year": int(fetch.call_args.kwargs["start_period"]),
            })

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
                ({"request": {**check.REQUEST, "start_year": 2016}}, "request does not match"),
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
