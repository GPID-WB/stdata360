"""Reference query and validation for the Data360 integration check."""

from __future__ import annotations

import csv
import json
import re
import sys
from argparse import ArgumentParser
from datetime import datetime, timedelta, timezone
from decimal import Decimal, InvalidOperation
from hashlib import sha256
from importlib.metadata import version
from io import StringIO
from pathlib import Path
from typing import Any

ENDPOINT = "https://idpms-qa.worldbank.org/disseminate/sdmx"
AGENCY = "WB.DEC"
FLOW = "DF_WDI_POPULATION"
SERIES = {
    "REF_AREA": "KEN",
    "INDICATOR": "POP",
    "SEX": "_T",
    "AGE": "_T",
    "URBANIZATION": "_T",
    "UNIT_MEASURE": "PS",
    "FREQ": "A",
}
KEY = ".".join(SERIES.values())
FIRST_YEAR = 2015
MAX_REFERENCE_AGE = timedelta(hours=1)
REQUEST = {"endpoint": ENDPOINT, "agency": AGENCY, "flow": FLOW, "key": KEY,
           "start_year": FIRST_YEAR}
Rows = list[tuple[str, str]]
# The complete table: column names, then rows of exact text. None marks a missing cell.
Table = tuple[list[str], list[list[str | None]]]


class SeriesValidationError(ValueError):
    """A specific rejection of a returned series or of a saved reference."""

    def __init__(self, code: str, message: str) -> None:
        super().__init__(message)
        self.code = code


def validate_rows(rows: Rows) -> Rows:
    """Validate the annual series without rounding its population values."""
    for year, population in rows:
        if not isinstance(year, str) or not re.fullmatch(r"[0-9]{4}", year):
            raise ValueError(f"Invalid year: {year!r}")
        try:
            value = Decimal(population)
        except (InvalidOperation, TypeError) as error:
            raise ValueError(f"Invalid population for {year}") from error
        if not value.is_finite() or value <= 0:
            raise ValueError(f"Invalid population for {year}")
    ordered = sorted(rows)
    if not ordered or any(
        int(year) != expected for expected, (year, _) in enumerate(ordered, FIRST_YEAR)
    ):
        raise SeriesValidationError(
            "nonconsecutive_years", f"Years must be unique and consecutive from {FIRST_YEAR}"
        )
    return ordered


def download(client: Any) -> Any:
    """Use the supplied client for one data request and return the library's table."""
    try:
        if not any(flow.id == FLOW for flow in client.get_dataflows(AGENCY)):
            raise ValueError(f"{FLOW} missing from {AGENCY} dataflows")
        return client.get_data(AGENCY, FLOW, key=KEY, start_period=str(FIRST_YEAR)).data
    finally:
        client.close()


def series_rows(data: Any) -> Rows:
    """Validate the labeled series in the library's table."""
    missing = set(SERIES) - set(data.columns)
    if missing:
        raise SeriesValidationError("missing_label", f"Missing series labels: {', '.join(sorted(missing))}")
    for column, expected in SERIES.items():
        if not data[column].fillna("").eq(expected).all():
            raise SeriesValidationError("wrong_label", f"Unexpected series label: {column}")
    return validate_rows(list(zip(data["TIME_PERIOD"], data["OBS_VALUE"], strict=True)))


def retrieve(client: Any) -> Rows:
    """Use the supplied client to fetch and validate the labeled series."""
    return series_rows(download(client))


def table_text(data: Any) -> Table:
    """Copy the library's complete table, in its own order, without converting any cell."""
    columns = list(data.columns)
    cells = []
    for index, name in enumerate(columns):
        column = data.iloc[:, index]
        values = [
            None if missing else value
            for value, missing in zip(column.tolist(), column.isna().tolist(), strict=True)
        ]
        for row, value in enumerate(values, 1):
            if not isinstance(value, str | None):
                raise SeriesValidationError(
                    "non_text_cell", f"Row {row}, column {name} is not text"
                )
        cells.append(values)
    return columns, [list(row) for row in zip(*cells, strict=True)]


def write_rows(path: Path, rows: Rows) -> None:
    """Write validated rows without replacing an existing file."""
    with path.open("x", encoding="utf-8", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(("year", "population"))
        writer.writerows(rows)


def client_identity() -> dict[str, str]:
    import py_xcore

    return {
        "python": sys.version.split()[0],
        "executable": str(Path(sys.executable).absolute()),
        "prefix": str(Path(sys.prefix).resolve()),
        "client": version("py-xcore"),
        "module": str(Path(py_xcore.__file__).resolve()),
    }


def table_path(path: Path) -> Path:
    """Return the complete-table file that sits beside the reference CSV."""
    return path.with_suffix(".table.json")


def _check_reference_output(path: Path) -> Path:
    if path.suffix.lower() != ".csv":
        raise ValueError("Reference output must end in .csv")
    if not path.parent.is_dir():
        raise ValueError(f"Create the reference output folder first: {path.parent}")
    manifest = path.with_suffix(".json")
    for output in (path, table_path(path), manifest):
        if output.exists():
            raise FileExistsError(output)
    return manifest


def save_reference(
    path: Path, rows: Rows, environment: dict[str, str], table: Table | None = None
) -> None:
    """Save the series, the complete table when given, and the record that binds them."""
    retrieved_at = datetime.now(timezone.utc)
    manifest = _check_reference_output(path)
    write_rows(path, rows)
    record = {
        "request": REQUEST,
        "environment": environment,
        "retrieved_at": retrieved_at.isoformat(),
        "csv_sha256": sha256(path.read_bytes()).hexdigest(),
    }
    if table is not None:
        columns, table_rows = table
        with table_path(path).open("x", encoding="utf-8") as stream:
            json.dump({"columns": columns, "rows": table_rows}, stream)
        record["table_sha256"] = sha256(table_path(path).read_bytes()).hexdigest()
    with manifest.open("x", encoding="utf-8") as stream:
        json.dump(record, stream, indent=2)


def _read_record(path: Path) -> dict[str, Any]:
    record = json.loads(path.with_suffix(".json").read_text(encoding="utf-8"))
    if not isinstance(record, dict):
        raise SeriesValidationError("invalid_record", "Reference record must be a JSON object")
    return record


def recorded_request(path: Path) -> dict[str, Any]:
    """Return the request exactly as the record beside the reference stores it."""
    request = _read_record(path).get("request")
    if not isinstance(request, dict):
        raise SeriesValidationError("invalid_record", "Reference record holds no request")
    return request


def _checked_content(
    path: Path, environment: dict[str, str], content_path: Path, checksum: str, label: str
) -> bytes:
    record = _read_record(path)
    if record.get("request") != REQUEST:
        raise SeriesValidationError(
            "different_request", "Reference request does not match the Data360 query"
        )
    if record.get("environment") != environment:
        raise SeriesValidationError(
            "different_environment", "Stata Python and standalone reference environments differ"
        )
    try:
        retrieved_at = datetime.fromisoformat(record["retrieved_at"])
        age = datetime.now(timezone.utc) - retrieved_at
    except (KeyError, TypeError, ValueError) as error:
        raise SeriesValidationError("invalid_time", "Invalid reference retrieval time") from error
    if not timedelta(0) <= age <= MAX_REFERENCE_AGE:
        raise SeriesValidationError(
            "stale_reference", "Reference is stale or its retrieval time is in the future"
        )
    content = content_path.read_bytes()
    if sha256(content).hexdigest() != record.get(checksum):
        raise SeriesValidationError(
            "different_checksum", f"Reference {label} checksum does not match"
        )
    return content


def load_reference(path: Path, environment: dict[str, str]) -> Rows:
    content = _checked_content(path, environment, path, "csv_sha256", "CSV")
    reader = csv.reader(StringIO(content.decode("utf-8"), newline=""), strict=True)
    if next(reader, None) != ["year", "population"]:
        raise ValueError("Reference CSV must contain year,population")
    return validate_rows([(year, population) for year, population in reader])


def load_table(path: Path, environment: dict[str, str]) -> Table:
    """Load the complete table saved beside the reference CSV at `path`."""
    content = _checked_content(path, environment, table_path(path), "table_sha256", "table")
    table = json.loads(content)
    return table["columns"], table["rows"]


def compare_rows(reference: Rows, retrieved: Rows) -> None:
    """Compare validated, sorted rows before Stata converts them to doubles."""
    if len(reference) != len(retrieved):
        raise ValueError("Population row count does not match the reference")
    for (year, population), (actual_year, actual) in zip(reference, retrieved):
        if year != actual_year or Decimal(population) != Decimal(actual):
            raise SeriesValidationError(
                "different_value", f"Year or exact population differs from the reference at {year}"
            )


def compare_tables(reference: Table, retrieved: Table) -> None:
    """Compare two complete tables as exact text, with no rounding or conversion."""
    (columns, rows), (actual_columns, actual_rows) = reference, retrieved
    columns, actual_columns = list(columns), list(actual_columns)
    if columns != actual_columns:
        reordered = sorted(columns) == sorted(actual_columns)
        raise SeriesValidationError(
            "different_column_order" if reordered else "different_column_names",
            f"Columns {actual_columns} do not match the reference columns {columns}",
        )
    if len(rows) != len(actual_rows):
        raise SeriesValidationError(
            "different_row_count",
            f"Table has {len(actual_rows)} rows; the reference has {len(rows)}",
        )
    for number, (row, actual_row) in enumerate(zip(rows, actual_rows, strict=True), 1):
        for name, cell, actual in zip(columns, row, actual_row, strict=True):
            if cell != actual:
                raise SeriesValidationError(
                    "different_cell",
                    f"Row {number}, column {name} differs from the reference: "
                    f"{actual!r} is not {cell!r}",
                )


def main() -> None:
    parser = ArgumentParser(description="Download the Kenya population reference files.")
    parser.add_argument("output", type=Path,
                        help="New reference CSV, in a new folder of its own outside the "
                             "repository and outside the pilot run folder")
    output = parser.parse_args().output
    try:
        _check_reference_output(output)
    except (OSError, ValueError) as error:
        parser.error(str(error))

    from py_xcore import XcoreClient

    data = download(XcoreClient(ENDPOINT))
    save_reference(output, series_rows(data), client_identity(), table_text(data))


if __name__ == "__main__":
    main()
