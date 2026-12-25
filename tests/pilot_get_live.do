// Compare each successful download with its own same-hour reference.
// Run tests/data360_reference.py --pilot first, then get-live with --reference.
version 16
do `"`pilot_tests'/pilot_common.do"'
assert "`pilot_scenario'" == "live"
assert strpos(`"`c(pwd)'/"', `"`pilot_repository'/"') != 1
confirm file `"`pilot_reference'"'

// What the test expects, written here independently of the package files.
local expected_command "0.5.0"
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
    case = Macro.getLocal("case")
    base = Path(Macro.getLocal("pilot_reference"))
    path = pilot_stubs.reference.case_path(base, case)
    request = {name: Macro.getLocal("got_" + name)
               for name in ("endpoint", "agency", "dataflow", "key", "filters", "start", "end")}
    Macro.setLocal("code", pilot_stubs.comparison_code(case, str(base), request, case=case))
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

// ---- 1. One reference per request, including the end period ----
local flow agency(WB.DEC) dataflow(DF_WDI_POPULATION)
local names REF_AREA=KEN INDICATOR=POP SEX=_T AGE=_T URBANIZATION=_T UNIT_MEASURE=PS FREQ=A
local options_kenya `flow' key(KEN.POP._T._T._T.PS.A) start(2015)
local options_named `flow' filters(`names') start(2015)
local options_range `flow' filters(`names') start(2015) end(2020)
local options_rice agency(TN1) dataflow(MILLED_RICE) key(*)

foreach case in kenya named range rice {
    pilot_capture `"`message'"' stdata360 get, `options_`case'' frame(`case')
    local got_rc = r(rc)
    foreach name in frame N k agency dataflow key filters start end endpoint ///
        pyxcore_version python_version version text_measures {
        local got_`name' `"`r(`name')'"'
    }
    if `got_rc' != 0 pilot_fail live_`case'_returned_`got_rc'
    assert "`c(frame)'" == "default" & "`got_frame'" == "`case'"
    assert "`got_endpoint'" == "`expected_endpoint'"
    assert "`got_pyxcore_version'" == "`expected_pyxcore'"
    assert "`got_python_version'" == "`python_version'"
    assert "`got_version'" == "`expected_command'" & "`got_text_measures'" == ""
    assert `got_N' > 0 & `got_k' > 0
    frame `case' {
        assert _N == `got_N' & c(k) == `got_k'
        assert "`:type TIME_PERIOD'" == "int" & "`:type OBS_VALUE'" == "double"
        if "`case'" == "rice" {
            assert _N == 97
            quietly count if OBS_VALUE == .
            assert r(N) == 3
        }
        else {
            assert REF_AREA == "KEN" & INDICATOR == "POP" & SEX == "_T" & AGE == "_T"
            assert URBANIZATION == "_T" & UNIT_MEASURE == "PS" & FREQ == "A"
            isid TIME_PERIOD
            if "`case'" == "range" {
                assert _N == 6 & inrange(TIME_PERIOD, 2015, 2020)
                quietly summarize TIME_PERIOD, meanonly
                assert r(min) == 2015 & r(max) == 2020
            }
        }
    }
    pilot_assert_message `"`message'"' "frame `case' created, `got_N' rows and `got_k' columns"
    pilot_numbers `case'
    python: _pilot_compare()
    if "`code'" != "" pilot_fail live_`case'_`code'
    display as result "LIVE: `case' matched `got_N' rows, `got_k' columns, reference `reference_time'"
    if "`case'" == "kenya" local kenya_N `got_N'
}

// ---- 2. Compare the two complete Kenya frames directly, in source order ----
tempfile by_key
frame copy kenya key_copy
frame key_copy: quietly save `"`by_key'"'
frame drop key_copy
frame named: cf _all using `"`by_key'"', all

// ---- 3. Keep the independent check against the original Kenya CSV ----
python: _pilot_reference_numbers()
frame copy kenya pilot_numbers
frame pilot_numbers {
    keep TIME_PERIOD OBS_VALUE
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
    assert _N == `kenya_N'
    assert year == year[1] + _n - 1
    assert !missing(population) & population > 0
    cf year population using `"`frame_numbers'"', all
}
frame drop pilot_numbers
frame drop pilot_reference_numbers

// ---- 4. Refused requests and a valid request with no data ----
pilot_state downloaded
local options agency(WB.DEC) frame(pilot_new)
pilot_capture `"`message'"' stdata360 get, `options' dataflow(DF_WDI_POPULATION) filters(WRONG_NAME=KEN)
assert r(rc) == 8371
pilot_assert_message `"`message'"' "Names must match exactly, including capital letters."
pilot_assert_message `"`message'"' "WRONG_NAME"
pilot_assert_message `"`message'"' "REF_AREA"
pilot_assert_state downloaded
pilot_capture `"`message'"' stdata360 get, `options' dataflow(DF_WDI_POPULATION) filters(REF_AREA=XXX)
assert r(rc) == 8371
pilot_assert_message `"`message'"' "REF_AREA has no code XXX in dataset DF_WDI_POPULATION."
pilot_assert_message `"`message'"' "Codes must match exactly, including capital letters."
pilot_assert_state downloaded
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
pilot_assert_state downloaded
foreach case in kenya named range rice {
    frame drop `case'
}
pilot_assert_state before
pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
