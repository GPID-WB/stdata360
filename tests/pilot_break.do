version 16
// The runner sends Ctrl-C only after the stand-in enters get_data().
do `"`pilot_tests'/pilot_common.do"'
net install stdata360, from(`"`pilot_source'"')
pilot_assert_installed, plus(`"`pilot_plus'"')
quietly set obs 3
generate long id = _n
frame create other
mata: mata clear
pilot_state before

program define pilot_resume
    version 16
    args code
    display "Break returned `code'"
    assert `code' == 1
    confirm new frame interrupted
    pilot_assert_state before
    pilot_assert_mata_empty
    pilot_child text
    stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) ///
        key(KEN.POP._T._T._T.PS.A) start(2015) frame(retried)
    assert r(N) == 3 & r(k) == 4
    frame retried: assert REF_AREA == "KEN" & OBS_VALUE == real(word("1001 1002.5 1003", _n))
    frame drop retried
    pilot_assert_state before
    pilot_assert_mata_empty
    pilot_pass, marker("marker.txt") token($pilot_break_token) scenario(interrupt)
end
global pilot_break_token "`pilot_token'"
pilot_child interrupt
