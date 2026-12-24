version 16
// Stata is already running inside Python. No interpreter was selected here.
do `"`pilot_tests'/pilot_common.do"'
net install stdata360, from(`"`pilot_source'"')
pilot_assert_installed, plus(`"`pilot_plus'"')
quietly python query
assert r(initialized) == 1
local before_exec `"`r(execpath)'"'
local private `"`pilot_home'/python/bin/python"'
assert `"`before_exec'"' != `"`private'"'
foreach name in PYTHONHOME PYTHONPATH {
    local value : environment `name'
    assert "`value'" == "/nonexistent"
}

pilot_state before
pilot_child check
capture noisily stdata360 check
local rc = _rc
display "HOSTED check rc=`rc'"
if `rc' exit `rc'
assert `"`r(python_exec)'"' == `"`private'"'
assert "`r(pyxcore_version)'" == "0.9.0"
pilot_assert_state before
pilot_child text
stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) ///
    key(KEN.POP._T._T._T.PS.A) start(2015) frame(kenya)
assert r(N) == 3 & r(k) == 4
frame kenya {
    unab names : _all
    assert "`names'" == "REF_AREA TIME_PERIOD OBS_VALUE OBS_STATUS"
    assert _N == 3 & c(k) == 4
    assert REF_AREA == "KEN" & TIME_PERIOD == string(2014 + _n)
    assert OBS_VALUE == word("1001 1002.5 1003", _n)
    assert OBS_STATUS == word("A E A", _n)
    assert c(filename) == "" & c(changed) == 1
}
frame drop kenya
pilot_assert_state before
quietly python query
assert r(initialized) == 1
assert `"`r(execpath)'"' == `"`before_exec'"'
pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
