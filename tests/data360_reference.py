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


class SeriesValidationError(ValueError):
    """A specific rejection of a returned series."""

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


def retrieve(client: Any) -> Rows:
    """Use the supplied client to fetch and validate the labeled series."""
    try:
        if not any(flow.id == FLOW for flow in client.get_dataflows(AGENCY)):
            raise ValueError(f"{FLOW} missing from {AGENCY} dataflows")
        data = client.get_data(AGENCY, FLOW, key=KEY, start_period=str(FIRST_YEAR)).data
    finally:
        client.close()

    missing = set(SERIES) - set(data.columns)
    if missing:
        raise SeriesValidationError("missing_label", f"Missing series labels: {', '.join(sorted(missing))}")
    for column, expected in SERIES.items():
        if not data[column].fillna("").eq(expected).all():
            raise SeriesValidationError("wrong_label", f"Unexpected series label: {column}")
    return validate_rows(list(zip(data["TIME_PERIOD"], data["OBS_VALUE"], strict=True)))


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


def _check_reference_output(path: Path) -> Path:
    if path.suffix.lower() != ".csv":
        raise ValueError("Reference output must end in .csv")
    if not path.parent.is_dir():
        raise ValueError(f"Create the reference output folder first: {path.parent}")
    if path.exists():
        raise FileExistsError(path)
    manifest = path.with_suffix(".json")
    if manifest.exists():
        raise FileExistsError(manifest)
    return manifest


def save_reference(path: Path, rows: Rows, environment: dict[str, str]) -> None:
    retrieved_at = datetime.now(timezone.utc)
    manifest = _check_reference_output(path)
    write_rows(path, rows)
    with manifest.open("x", encoding="utf-8") as stream:
        json.dump({
            "request": REQUEST,
            "environment": environment,
            "retrieved_at": retrieved_at.isoformat(),
            "csv_sha256": sha256(path.read_bytes()).hexdigest(),
        }, stream, indent=2)


def load_reference(path: Path, environment: dict[str, str]) -> Rows:
    manifest = json.loads(path.with_suffix(".json").read_text(encoding="utf-8"))
    if not isinstance(manifest, dict) or manifest.get("request") != REQUEST:
        raise ValueError("Reference request does not match the Data360 query")
    if manifest.get("environment") != environment:
        raise ValueError("Stata Python and standalone reference environments differ")
    try:
        retrieved_at = datetime.fromisoformat(manifest["retrieved_at"])
        age = datetime.now(timezone.utc) - retrieved_at
    except (KeyError, TypeError, ValueError) as error:
        raise ValueError("Invalid reference retrieval time") from error
    if not timedelta(0) <= age <= MAX_REFERENCE_AGE:
        raise ValueError("Reference is stale or its retrieval time is in the future")
    content = path.read_bytes()
    if sha256(content).hexdigest() != manifest.get("csv_sha256"):
        raise ValueError("Reference CSV checksum does not match")
    reader = csv.reader(StringIO(content.decode("utf-8"), newline=""), strict=True)
    if next(reader, None) != ["year", "population"]:
        raise ValueError("Reference CSV must contain year,population")
    return validate_rows([(year, population) for year, population in reader])


def compare_rows(reference: Rows, retrieved: Rows) -> None:
    """Compare validated, sorted rows before Stata converts them to doubles."""
    if len(reference) != len(retrieved):
        raise ValueError("Population row count does not match the reference")
    for (year, population), (actual_year, actual) in zip(reference, retrieved):
        if year != actual_year or Decimal(population) != Decimal(actual):
            raise SeriesValidationError(
                "different_value", f"Year or exact population differs from the reference at {year}"
            )


def main() -> None:
    parser = ArgumentParser(description="Download the Kenya population reference CSV.")
    parser.add_argument("output", type=Path, help="New reference CSV in a fresh run folder")
    output = parser.parse_args().output
    try:
        _check_reference_output(output)
    except (OSError, ValueError) as error:
        parser.error(str(error))

    from py_xcore import XcoreClient

    save_reference(output, retrieve(XcoreClient(ENDPOINT)), client_identity())


if __name__ == "__main__":
    main()
