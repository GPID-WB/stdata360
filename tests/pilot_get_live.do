// Pilot check: the Kenya download from the Data360 test service equals the
// table that standalone Python saved in the same hour (plan row V6).
// Started by tests/run_pilot_checks.py --case get-live --live --reference
// <reference folder>/reference.csv, after tests/data360_reference.py wrote that
// reference with the same Python, in a folder of its own outside the run folder. Not meant to be run by hand. It makes four
// requests to the service, through py-xcore.
version 16
do `"`pilot_tests'/pilot_common.do"'
assert "`pilot_scenario'" == "live"
assert strpos(`"`c(pwd)'/"', `"`pilot_repository'/"') != 1
confirm file `"`pilot_reference'"'

// What the test expects, written here independently of the package files.
local expected_command "0.4.0"
local expected_pyxcore "0.9.0"
local expected_endpoint "https://idpms-qa.worldbank.org/disseminate/sdmx"
local code_frame_exists 110
local message `"`pilot_work'/message.log"'
local reference_numbers `"`pilot_work'/reference-numbers.csv"'
tempfile frame_numbers

net install stdata360, from(`"`pilot_source'"')
pilot_assert_installed, plus(`"`pilot_plus'"')
python:
import json
import sys
from pathlib import Path

from sfi import Macro

sys.dont_write_bytecode = True
sys.path.insert(0, Macro.getLocal("pilot_tests"))
try:
    import pilot_stubs
finally:
    sys.path.pop(0)


def _pilot_compare():
    """Compare the frame with the reference: request, environment, age, cells."""
    path = Path(Macro.getLocal("pilot_reference"))
    request = {name: Macro.getLocal("got_" + name)
               for name in ("endpoint", "agency", "dataflow", "key", "start")}
    Macro.setLocal("code", pilot_stubs.comparison_code("kenya", str(path), request))
    record = json.loads(path.with_suffix(".json").read_text(encoding="utf-8"))
    Macro.setLocal("reference_time", str(record.get("retrieved_at", "")))


def _pilot_reference_numbers():
    """Write the reference's checked year and population rows for Stata to read."""
    reference = pilot_stubs.reference
    rows = reference.load_reference(Path(Macro.getLocal("pilot_reference")),
                                    reference.client_identity())
    reference.write_rows(Path(Macro.getLocal("reference_numbers")), rows)
end

// Data and a second frame that get must leave alone.
quietly set obs 3
generate long pilot_id = _n
frame create pilot_other
frame pilot_other {
    quietly set obs 2
    generate str5 pilot_text = "keep"
}
quietly python query
local python_version `r(version)'
pilot_state before

// ---- 1. The Kenya download into a new frame ----
pilot_capture `"`message'"' stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) key(KEN.POP._T._T._T.PS.A) start(2015) frame(kenya)
local got_rc = r(rc)
foreach name in frame N k agency dataflow key start endpoint pyxcore_version ///
    python_version version {
    local got_`name' `"`r(`name')'"'
}
if `got_rc' != 0 pilot_fail live_get_returned_`got_rc'
assert "`c(frame)'" == "default"
assert "`got_frame'" == "kenya"
assert "`got_agency'" == "WB.DEC"
assert "`got_dataflow'" == "DF_WDI_POPULATION"
assert "`got_key'" == "KEN.POP._T._T._T.PS.A"
assert "`got_start'" == "2015"
assert "`got_endpoint'" == "`expected_endpoint'"
assert "`got_pyxcore_version'" == "`expected_pyxcore'"
assert "`got_python_version'" == "`python_version'"
assert "`got_version'" == "`expected_command'"
assert `got_N' > 0 & `got_k' > 0
frame kenya {
    assert _N == `got_N'
    assert c(k) == `got_k'
}
pilot_assert_message `"`message'"' "frame kenya created, `got_N' rows and `got_k' columns"

// ---- 2. Equal to the same-run reference, as exact text ----
// Same request (r() against the record), same Python environment, reference
// at most one hour old, same columns in the same order, same rows, and every
// cell equal as text.
python: _pilot_compare()
if "`code'" != "" {
    display as error "The Kenya frame differs from the reference: `code'"
    pilot_fail live_`code'
}

// ---- 3. Equal again after conversion to numbers, in a copy ----
python: _pilot_reference_numbers()
frame copy kenya pilot_numbers
frame pilot_numbers {
    keep TIME_PERIOD OBS_VALUE
    destring TIME_PERIOD OBS_VALUE, replace
    rename (TIME_PERIOD OBS_VALUE) (year population)
    recast double year population
    isid year, sort
    quietly save `"`frame_numbers'"'
}
frame create pilot_reference_numbers
frame pilot_reference_numbers {
    import delimited using `"`reference_numbers'"', clear varnames(1) asdouble
    // asdouble does not promote columns that Stata reads as whole numbers.
    recast double year population
    isid year, sort
    assert _N == `got_N'
    assert year == year[1] + _n - 1
    assert !missing(population) & population > 0
    cf year population using `"`frame_numbers'"', all
}
frame drop pilot_numbers
frame drop pilot_reference_numbers

// ---- 4. Refused requests and a valid request with no data ----
pilot_state downloaded
local options agency(WB.DEC) frame(pilot_new)
pilot_capture `"`message'"' stdata360 get, `options' dataflow(DF_WDI_POPULATION) key(XXX.POP._T._T._T.PS.A) start(2015)
assert r(rc) == 8371
pilot_assert_message `"`message'"' "REF_AREA has no code XXX in dataset DF_WDI_POPULATION."
pilot_assert_state downloaded
pilot_capture `"`message'"' stdata360 get, `options' dataflow(DF_DOES_NOT_EXIST) key(KEN.POP._T._T._T.PS.A) start(2015)
assert r(rc) == 8371
pilot_assert_message `"`message'"' "Data360 has no dataset DF_DOES_NOT_EXIST in agency WB.DEC."
pilot_assert_state downloaded
pilot_capture `"`message'"' stdata360 get, `options' dataflow(DF_WDI_POPULATION) key(KEN.POP._T._T._T.PS.A) start(2090)
assert r(rc) == 8372
pilot_assert_message `"`message'"' "Data360 has no data for this request."
pilot_assert_state downloaded

// ---- 5. A second get into the same frame is refused without a request ----
// Enable the guarded child only now. A launch without a ticket fails the run.
tempname ready
file open `ready' using `"`pilot_home'/python/stdata360-ready"', write text
file close `ready'
pilot_capture `"`message'"' stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) key(KEN.POP._T._T._T.PS.A) start(2015) frame(kenya)
assert r(rc) == `code_frame_exists'
pilot_assert_message `"`message'"' "frame kenya already exists"

// ---- 6. Everything else is as it was ----
frame drop kenya
pilot_assert_state before
display as result "LIVE: frame kenya had `got_N' rows and `got_k' columns, equal to the reference made at `reference_time'"
pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
