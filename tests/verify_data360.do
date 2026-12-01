// Start fresh Stata in the project root and select the same Python used
// for the standalone example: python set exec .venv/bin/python
// Live + offline: do tests/verify_data360.do "<run folder>/reference.csv"
// Use the year,population CSV and adjacent reference.json from the same Python run.
// Reference instructions: .cg-docs/work-reports/2026-12-01-verify-stata-python-data360.md
// Offline only: do tests/verify_data360.do offline
// Expect a visible controlled Python error, then an offline PASS message.
// The live check also reports the number of year/value pairs matched exactly.
version 16
args reference
local first_year 2015
tempfile failed_csv live_csv reference_dta

python query

python:
import json
import sys
from importlib.metadata import version
from pathlib import Path
from types import SimpleNamespace

from sfi import Macro


def _verify_data360_retrieve(output_macro: str, *, offline: bool = False) -> None:
    endpoint = "https://idpms-qa.worldbank.org/disseminate/sdmx"
    agency = "WB.DEC"
    flow_id = "DF_WDI_POPULATION"
    key = "KEN.POP._T._T._T.PS.A"
    first_year = Macro.getLocal("first_year")

    if offline:
        class FailingClient:
            def get_dataflows(self, agency: str) -> list[SimpleNamespace]:
                return [SimpleNamespace(id=flow_id)]

            def get_data(self, *args, **kwargs):
                Macro.setLocal("controlled_failure", "1")
                raise RuntimeError("Controlled Data360 client failure")

            def close(self) -> None:
                Macro.setLocal("controlled_close", "1")

        client = FailingClient()
    else:
        import py_xcore

        identity = {
            "python": sys.version.split()[0],
            "prefix": sys.prefix,
            "client": version("py-xcore"),
            "module": str(Path(py_xcore.__file__).resolve()),
        }
        sys.stdout.write(f"Python executable: {sys.executable}\nClient environment: {identity}\n")
        identity_file = Path(Macro.getLocal("reference")).with_suffix(".json")
        if identity != json.loads(identity_file.read_text(encoding="utf-8")):
            raise ValueError("Stata Python and standalone reference environments differ")
        client = py_xcore.XcoreClient(endpoint)

    try:
        if not any(flow.id == flow_id for flow in client.get_dataflows(agency)):
            raise ValueError(f"{flow_id} missing from {agency} dataflows")
        data = client.get_data(agency, flow_id, key=key, start_period=first_year).data
    finally:
        client.close()

    dimensions = ("REF_AREA", "INDICATOR", "SEX", "AGE", "URBANIZATION", "UNIT_MEASURE", "FREQ")
    for column, expected in zip(dimensions, key.split(".")):
        if column in data and not data[column].fillna("").eq(expected).all():
            raise ValueError(f"Unexpected series dimension: {column}")
    data[["TIME_PERIOD", "OBS_VALUE"]].to_csv(
        Macro.getLocal(output_macro), index=False, header=["year", "population"], mode="x"
    )
end

local controlled_failure 0
local controlled_close 0
capture noisily python: _verify_data360_retrieve("failed_csv", offline=True)
local failure_rc = _rc
assert `controlled_failure' == 1
assert `controlled_close' == 1
assert `failure_rc' != 0
capture confirm file `"`failed_csv'"'
local missing_file_rc = _rc
assert `missing_file_rc' == 601
display as result "PASS: controlled client failure returned r(`failure_rc') and published no CSV."

if `"`reference'"' == "offline" exit
if `"`reference'"' == "" {
    display as error "Pass the same-run Python reference CSV path, or specify offline."
    exit 198
}

preserve
foreach input in reference live_csv {
    if "`input'" == "live_csv" {
        python: _verify_data360_retrieve("live_csv")
    }
    import delimited using `"``input''"', clear varnames(1) asdouble
    // asdouble does not promote columns that Stata imports as integers.
    recast double population
    local population_type : type population
    assert "`population_type'" == "double"
    assert _N > 0
    isid year, sort
    assert year == floor(year)
    assert year == `first_year' + _n - 1
    assert !missing(population) & population > 0
    if "`input'" == "reference" {
        local reference_rows = _N
        quietly save `"`reference_dta'"'
    }
}
assert _N == `reference_rows'
cf year population using `"`reference_dta'"', all
display as result "PASS: Stata matched all " _N " Python reference rows exactly."
restore
