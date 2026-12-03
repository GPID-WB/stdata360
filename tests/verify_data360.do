// Start fresh Stata in the project root and select the same Python used
// for the standalone example: python set exec .venv/bin/python
// Live + offline: do tests/verify_data360.do "<run folder>/reference.csv"
// Use the year,population CSV and adjacent reference.json from the same Python run.
// See README.md for the reference command and full offline regression test.
// Offline only: do tests/verify_data360.do offline
// Expect a visible controlled Python error, then an offline PASS message.
// The live check also reports the number of year/value pairs matched exactly.
version 16
args reference fixture
tempfile failed_csv live_csv checked_csv reference_dta

python query

python:
import sys
from pathlib import Path
from types import SimpleNamespace

from sfi import Macro

sys.path.insert(0, str(Path("tests").resolve()))
try:
    import data360_reference as reference_check
    if Macro.getLocal("fixture"):
        import test_data360_reference as fixture_check
finally:
    sys.path.pop(0)


def _verify_data360_retrieve(output_macro: str, *, offline: bool = False) -> None:
    global _data360_validation_code

    if offline:
        class FailingClient:
            def get_dataflows(self, agency: str) -> list[SimpleNamespace]:
                return [SimpleNamespace(id=reference_check.FLOW)]

            def get_data(self, *args, **kwargs):
                Macro.setLocal("controlled_failure", "1")
                raise RuntimeError("Controlled Data360 client failure")

            def close(self) -> None:
                Macro.setLocal("controlled_close", "1")

        client = FailingClient()
    else:
        fixture = Macro.getLocal("fixture")
        identity = fixture_check.FIXTURE_ENVIRONMENT if fixture else reference_check.client_identity()
        sys.stdout.write(f"Reference environment: {identity}\n")
        reference = reference_check.load_reference(Path(Macro.getLocal("reference")), identity)
        if fixture:
            client = fixture_check.fixture_client(fixture)
        else:
            import py_xcore

            client = py_xcore.XcoreClient(reference_check.ENDPOINT)

    try:
        rows = reference_check.retrieve(client)
        if not offline:
            reference_check.compare_rows(reference, rows)
    except reference_check.SeriesValidationError as error:
        if not offline and fixture:
            _data360_validation_code = error.code
        raise
    if not offline:
        reference_check.write_rows(Path(Macro.getLocal("checked_csv")), reference)
    reference_check.write_rows(Path(Macro.getLocal(output_macro)), rows)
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
python: _verify_data360_retrieve("live_csv")
python: Macro.setLocal("first_year", str(reference_check.FIRST_YEAR))
foreach input in checked_csv live_csv {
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
    if "`input'" == "checked_csv" {
        local reference_rows = _N
        quietly save `"`reference_dta'"'
    }
}
assert _N == `reference_rows'
cf year population using `"`reference_dta'"', all
if `"`fixture'"' == "" local source "live"
else local source "synthetic"
display as result "PASS: All " _N " `source' rows matched before rounding and after Stata import."
restore
