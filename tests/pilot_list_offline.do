version 16
// Each ticket tells the runner which calls to expect. A dash forbids a launch.
do `"`pilot_tests'/pilot_common.do"'
net install stdata360, from(`"`pilot_source'"')
pilot_assert_installed, plus(`"`pilot_plus'"')
set linesize 200
quietly set obs 2
generate long id = _n
frame create busy
frame change busy
quietly set obs 3
generate str4 keep_me = "keep"
mata: mata clear
pilot_state before

program define listing, rclass
    version 16
    gettoken ticket 0 : 0
    gettoken expected 0 : 0
    pilot_state prior
    if "`ticket'" != "-" pilot_child "`ticket'"
    quietly log using "shown.smcl", smcl name(markup) replace
    pilot_capture "shown.log" stdata360 `macval(0)'
    local rc = r(rc)
    return add
    quietly log close markup
    scalar markup = fileread("shown.smcl")
    scalar shown = fileread("shown.log")
    if `rc' != `expected' {
        display as error "`ticket' expected `expected', received `rc'"
        pilot_fail unexpected_code
    }
    if `rc' {
        assert strpos(shown, "key() or filters()") == 0
        assert strpos(shown, "Select a dataset") == 0 & strpos(shown, "Columns in key order") == 0
        assert strpos(shown, "Codes for ") == 0
        pilot_assert_state prior
    }
    else {
        assert strpos(markup, `"{stata "stdata360 get"') == 0
    }
end

if "`pilot_scenario'" == "list_interrupt" {
    // The runner presses Break inside get_availability, after get_schema.
    program define pilot_resume
        version 16
        args code
        display "Break returned `code'"
        assert `code' == 1
        confirm new frame interrupted
        pilot_assert_state before
        pilot_assert_mata_empty
        pilot_child "describe:known"
        stdata360 describe, agency(A) dataflow(F) frame(interrupted)
        assert r(N) == 5 & "`r(frame)'" == "interrupted"
        frame interrupted: assert column[1] == "AREA" & codes_with_data[1] == 2
        frame drop interrupted
        pilot_assert_state before
        pilot_assert_mata_empty
        pilot_pass, marker("marker.txt") token($pilot_break_token) scenario(list_interrupt)
    end
    global pilot_break_token "`pilot_token'"
    pilot_child "describe:interrupt"
    exit
}

local flow agency(A) dataflow(F)
if inlist("`pilot_scenario'", "no_python", "unsupported", "missing") {
    local no_python 8361
    local unsupported 8362
    local missing 8364
    listing - ``pilot_scenario'' datasets, frame(test)
    listing - ``pilot_scenario'' describe, `flow' frame(test)
}
else if "`pilot_scenario'" == "tables" {
    quietly python query
    local py "`r(version)'"
    assert r(initialized) == 0
    // The screen replaces a tab and a line break. The saved names keep both.
    scalar literal = char(36) + "S_DATE " + char(96) + "x' " + char(34) + "é" + char(34) + " {cmd:literal}"
    scalar saved = literal + char(9) + "tab" + char(10) + "end"
    scalar visible = literal + " tab end"
    foreach destination in screen copy {
        local frame
        local save
        if "`destination'" == "copy" {
            local frame result
            local save frame(" result ")
        }
        foreach table in datasets describe codes {
            local n 4
            local agency
            local dataflow
            local column
            if "`table'" == "datasets" {
                listing datasets:known 0 datasets, agency(*) `save'
            }
            else {
                local agency A
                local dataflow F
                local n 5
                if "`table'" == "describe" {
                    listing describe:known 0 describe, `flow' column(" ") `save'
                }
                else {
                    local n 2
                    local column AREA
                    listing describe:known:AREA 0 describe, `flow' column(AREA) `save'
                }
            }
            assert r(N) == `n' & "`r(frame)'" == "`frame'" & "`r(agency)'" == "`agency'"
            assert "`r(dataflow)'" == "`dataflow'" & "`r(column)'" == "`column'"
            assert "`r(endpoint)'" == "https://idpms-qa.worldbank.org/disseminate/sdmx"
            assert "`r(version)'" == "0.6.0" & "`r(pyxcore_version)'" == "0.9.0"
            assert "`r(python_version)'" == "`py'"
            assert strpos(shown, visible) > 0
            if "`table'" == "datasets" {
                assert strpos(markup, `"{stata "stdata360 describe, agency(A) dataflow(F)":F}"') > 0
                assert strpos(shown, "Agency A") > 0 & strpos(shown, "Agency B") > strpos(shown, "Agency A")
                assert strpos(shown, "Second (2.0)") > 0 & strpos(shown, "Another (1.0)") > 0
                local names agency dataflow version name
                local types str1 str2 str3 str38
            }
            if "`table'" == "describe" {
                assert strpos(markup, `"{stata "stdata360 describe, agency(A) dataflow(F) column(AREA)":AREA}"') > 0
                assert strpos(markup, "column(TIME_PERIOD)") == 0
                assert strpos(shown, "dimension, 3 codes, with data: 2, filters(): yes") > 0
                assert strpos(shown, "measure, no code list, filters(): no") > 0
                assert strpos(shown, "attribute, 1 code, with data: not reported, filters(): yes") > 0
                assert strpos(shown, "Period with data (TIME_PERIOD): from 2015-01-01 through 2020-12-31.") > 0
                assert strpos(shown, "AREA=<code> ///") > 0 & strpos(shown, "FREQ=Y ///") > 0
                assert strpos(shown, "TIME_PERIOD is left out.") > 0
                local names column name role in_filters codes codes_with_data
                local types str11 str38 str9 double double double
            }
            if "`table'" == "codes" {
                assert strpos(shown, "Data360 reports 2 codes with data.") > 0
                assert strpos(shown, "South") > 0 & strpos(markup, "{p2col:02}") == 0
                assert strpos(shown, "Example: filters(AREA=01)") > 0
                assert strpos(shown, "A combination of codes may have none.") > 0
                local names code name has_data
                local types str2 str38 double
            }
            if "`frame'" != "" {
                frame result {
                    assert _N == `n'
                    unab actual : _all
                    assert "`actual'" == "`names'"
                    foreach var of local names {
                        gettoken type types : types
                        assert "`:type `var''" == "`type'"
                    }
                    if "`table'" == "datasets" {
                        assert agency == word("A A A B", _n) & dataflow == word("F F Z B1", _n)
                        assert version == word("1.0 2.0 1.0 1.0", _n)
                        assert name[1] == saved & name[2] == "Second" & name[3] == "" & name[4] == "Another"
                    }
                    if "`table'" == "describe" {
                        assert column == word("AREA FREQ TIME_PERIOD VALUE STATUS", _n)
                        assert name == cond(_n == 1, saved, "")
                        assert role == word("dimension dimension dimension measure attribute", _n)
                        assert in_filters == inlist(_n, 1, 2, 5)
                        assert codes == real(word("3 2 . . 1", _n))
                        assert codes_with_data == real(word("2 1 . . .", _n))
                    }
                    if "`table'" == "codes" {
                        assert code == word("01 03", _n) & name == cond(_n == 1, saved, "South")
                        assert has_data == 1
                    }
                }
                frame drop result
            }
            pilot_assert_state before
        }
    }

    listing datasets:known:A 0 datasets, agency(A) frame()
    assert r(N) == 3 & "`r(agency)'" == "A" & "`r(frame)'" == ""
    assert strpos(shown, "Agency B") == 0
    listing datasets:unsafe 0 datasets, agency(" ") frame(" ")
    assert r(N) == 1 & "`r(agency)'`r(frame)'" == ""
    assert strpos(shown, "F}") > 0 & strpos(markup, "{stata ") == 0
    pilot_assert_state before

    foreach kind in known zero unknown {
        if "`kind'" != "known" {
            listing describe:`kind' 0 describe, `flow' frame(cols)
            assert r(N) == 5 & strpos(shown, "stdata360 get") == 0
            frame cols: assert codes_with_data == cond("`kind'" == "zero" & _n <= 2, 0, .)
            frame drop cols
        }
        local all
        local flag
        if "`kind'" == "known" {
            local all all
            local flag ":1"
        }
        listing describe:`kind':AREA`flag' 0 describe, `flow' column(AREA) `all' frame(codes)
        assert r(N) == 3 & "`r(column)'" == "AREA" & "`r(frame)'" == "codes"
        frame codes {
            assert code == word("01 02 03", _n)
            assert name[1] == saved & name[2] == "" & name[3] == "South"
            if "`kind'" == "known" {
                assert has_data == (_n != 2)
                // Each code must carry its own mark, not only show both somewhere.
                assert strpos(markup, "{p2col:02}(no data){p_end}") > 0
                assert strpos(markup, "{p2col:03}South (has data){p_end}") > 0
            }
            else if "`kind'" == "zero" {
                assert has_data == 0 & strpos(shown, "Data360 reports no data for this dataset.") > 0
            }
            else {
                assert has_data == . & strpos(shown, "Availability not known.") > 0
                assert strpos(shown, "The dataset may have none yet.") > 0
            }
        }
        frame drop codes
        pilot_assert_state before
    }
    listing describe:known:STATUS 0 describe, `flow' column(STATUS) frame(codes)
    frame codes: assert _N == 1 & code == "E" & name == "Estimate" & has_data == .
    assert strpos(shown, "Data360 has not reported") > 0
    frame drop codes
    listing describe:outside:AREA 0 describe, `flow' column(AREA) frame(codes)
    frame codes: assert _N == 1 & code == "00" & name == "" & has_data == 1
    assert strpos(shown, "Outside the official list.") > 0 & strpos(shown, "Example:") == 0
    frame drop codes
    listing describe:outside 0 describe, `flow'
    assert strpos(shown, "stdata360 get") == 0
    listing describe:many:AREA 0 describe, `flow' column(AREA) frame(codes)
    assert r(N) == 301 & strpos(shown, "1 more code. Use frame() to keep them all.") > 0
    assert strpos(shown, "Place300") > 0 & strpos(shown, "Place301") == 0
    frame codes: assert _N == 301 & code == string(_n, "%03.0f") & name == "Place" + code & has_data == 1
    frame drop codes
    quietly python query
    assert r(initialized) == 0
}
else {
    assert "`pilot_scenario'" == "errors"
    // Syntax and occupied frames must stop before Python starts.
    listing - 198 describe, dataflow(F)
    listing - 198 describe, agency(A)
    listing - 198 describe, agency(*) dataflow(F)
    listing - 198 describe, agency(" ") dataflow(F)
    listing - 198 describe, agency(A) dataflow()
    listing - 198 describe, `flow' column(" ") all
    assert strpos(shown, "all needs column()") > 0
    listing - 198 datasets, all
    listing - 198 describe, `flow' filters(AREA=01)
    foreach name in "__bad" "two words" "2bad" {
        listing - 198 datasets, frame(`name')
        listing - 198 describe, `flow' frame(`name')
    }
    foreach bad in bad_text long {
        local value = "x" + char(233)
        if "`bad'" == "long" local value = "é" * 2501
        listing - 198 datasets, agency(`value')
        listing - 198 describe, agency(`value') dataflow(F)
        listing - 198 describe, agency(A) dataflow(`value')
        listing - 198 describe, `flow' column(`value')
        if "`bad'" == "long" assert strpos(shown, "5,000 bytes") > 0
        else assert strpos(shown, "not in UTF-8") > 0
    }
    listing - 110 datasets, frame(busy)
    listing - 110 describe, `flow' frame(default)
    forvalues i = 3/100 {
        frame create filler`i'
    }
    pilot_state full
    listing - 8367 datasets, frame(test)
    assert strpos(shown, "no room for another frame") > 0
    listing - 8367 describe, `flow' frame(test)
    listing datasets:known 0 datasets
    assert "`r(frame)'" == "" & r(N) == 4
    listing describe:known 0 describe, `flow'
    assert "`r(frame)'" == "" & r(N) == 5
    pilot_assert_state full
    forvalues i = 3/100 {
        frame drop filler`i'
    }

    listing datasets:untested 8365 datasets, frame(test)
    listing describe:untested 8365 describe, `flow' frame(test)
    listing datasets:not_found:X 8371 datasets, agency(X) frame(test)
    assert strpos(shown, "no such agency (X), or it has no datasets") > 0
    assert strpos(shown, "including capital letters") > 0
    foreach kind in empty not_found {
        listing datasets:`kind' 8372 datasets, frame(test)
        assert strpos(shown, "the service lists no datasets") > 0
    }
    listing datasets:unreadable 8366 datasets
    assert strpos(shown, "py-xcore issue 60") > 0 & strpos(shown, "Try one agency with agency()") > 0
    listing datasets:unreadable:A 8366 datasets, agency(A) frame(test)
    assert strpos(shown, "py-xcore issue 60") > 0 & strpos(shown, "Try a known dataset with stdata360 describe") > 0
    listing datasets:bad_request:A 8371 datasets, agency(A) frame(test)
    assert strpos(shown, "Check agency()") > 0
    listing describe:unknown_column:area 8371 describe, `flow' column(area) frame(test)
    pilot_assert_message "shown.log" "no column named area. Available columns: AREA FREQ TIME_PERIOD VALUE STATUS"
    foreach column in TIME_PERIOD VALUE {
        listing describe:no_codes:`column' 8371 describe, `flow' column(`column') frame(test)
        assert strpos(shown, "`column' has no list of codes") > 0
        assert (strpos(shown, "Use start() and end()") > 0) == ("`column'" == "TIME_PERIOD")
    }
    foreach kind in missing_flow other_404 bad_request {
        listing describe:`kind' 8371 describe, `flow' frame(test)
        if "`kind'" == "bad_request" assert strpos(shown, "Check agency() and dataflow()") > 0
        else assert strpos(shown, "Data360 has no dataset F in agency A") > 0
    }
    listing describe:unavailable 8366 describe, `flow' frame(test)
    assert strpos(shown, "status 503") > 0 & strpos(shown, "Availability not known") == 0
    foreach kind in wrong_flow wrong_answer incomplete {
        listing describe:`kind' 8366 describe, `flow' frame(test)
        assert strpos(shown, "unusable answer") > 0
    }
    listing bad_filters 8371 get, `flow' filters(AREA=<code> FREQ=Y) frame(test)
    assert strpos(shown, "replace each <code>") > 0

    // An incomplete message or wrong table must never be shown, even without a copy.
    foreach save in "" "frame(test)" {
        foreach kind in short_message extra_message wrong_order wrong_kind {
            listing datasets:`kind' 8373 datasets, agency() `save'
            assert strpos(shown, "did not return a usable result") > 0
        }
        listing describe:wrong_number:AREA 8373 describe, `flow' column(AREA) `save'
        listing describe:short_message 8373 describe, `flow' `save'
        listing describe:extra_message:AREA 8373 describe, `flow' column(AREA) `save'
    }
    listing datasets:copy_type 8367 datasets, frame(test)
    assert strpos(shown, "column 1 has type str1, expected str2") > 0
    listing datasets:damaged 8367 datasets, frame(test)
    listing datasets:damaged 0 datasets
    assert r(N) == 4 & "`r(frame)'" == ""
    erase `"`pilot_plus'/py/stdata360_handoff.py"'
    listing - 8363 datasets, frame(test)
    listing - 8363 describe, `flow' frame(test)
}
pilot_assert_state before
pilot_assert_mata_empty
pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
