version 16
// Exercise one failure at the boundary between Stata and the separate program.
if "`pilot_scenario'" == "too_many" set maxvar 5000
do `"`pilot_tests'/pilot_common.do"'
net install stdata360, from(`"`pilot_source'"')
pilot_assert_installed, plus(`"`pilot_plus'"')
local message `"`pilot_work'/message.log"'
local request agency(WB.DEC) dataflow(DF_WDI_POPULATION) key(KEN.POP._T._T._T.PS.A) start(2015)
quietly set obs 3
generate long id = _n
mata: mata clear

if "`pilot_scenario'" == "unsafe_path" {
    mkdir "ado$-test"
    copy `"`pilot_plus'/py/stdata360_handoff.py"' "ado$-test/stdata360_handoff.py"
    adopath ++ "ado$-test"
    findfile stdata360_handoff.py
    mata: st_local("found", st_global("r(fn)"))
    assert strpos("`macval(found)'", char(36)) > 0
    pilot_state before
    pilot_capture `"`message'"' stdata360 check
    assert r(rc) == 8373
    pilot_assert_message `"`message'"' "the path for handoff contains a character that cannot be passed safely"
}
else if "`pilot_scenario'" == "bad_text" {
    pilot_state before
    foreach name in agency dataflow key filters start end {
        local agency WB.DEC
        local dataflow DF_WDI_POPULATION
        local key KEN.POP._T._T._T.PS.A
        local start 2015
        local end 2020
        local filters
        if "`name'" == "filters" local key
        local `name' = "x" + char(233)
        pilot_capture `"`message'"' stdata360 get, agency(`agency') dataflow(`dataflow') ///
            key(`key') filters(`filters') start(`start') end(`end') frame(rejected)
        assert r(rc) == 198
        pilot_assert_message `"`message'"' "the text in `name'() is not in UTF-8"
        pilot_assert_message `"`message'"' "Retype it or convert the do-file with unicode translate"
    }
}
else {
    pilot_state before
    pilot_child `pilot_scenario'
    pilot_capture `"`message'"' stdata360 get, `request' frame(rejected)
    if inlist("`pilot_scenario'", "too_many", "wrong_width", "numeric", "wrong_name", "wrong_float", "wrong_year") {
        assert r(rc) == 8367
        local reason_too_many "maxvar"
        local reason_wrong_width "column 1 has type str4, expected str3"
        local reason_wrong_float "column 3 has type float, expected double"
        local reason_wrong_year "column 2 has type double, expected int"
        local reason_numeric "column 1 has type long, expected str3"
        local reason_wrong_name "column 1 is named other, expected v1"
        pilot_assert_message `"`message'"' "`reason_`pilot_scenario''"
        pilot_assert_message `"`message'"' "Nothing was created (transfer_failed)"
    }
    else {
        assert r(rc) == 8373
        pilot_assert_message `"`message'"' "the separate Python program did not return a usable result."
        if "`pilot_scenario'" == "log_text" {
            assert strpos(fileread(`"`message'"'), "literal {bf:words} " + char(34) + char(39) + " end") > 0
        }
    }
}
confirm new frame rejected
pilot_assert_state before
pilot_assert_mata_empty
pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
