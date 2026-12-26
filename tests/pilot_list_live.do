version 16
// The runner just made these tables from separate py-xcore requests.
do `"`pilot_tests'/pilot_common.do"'
assert "`pilot_scenario'" == "live"
net install stdata360, from(`"`pilot_source'"')
pilot_assert_installed, plus(`"`pilot_plus'"')
set linesize 255
quietly set obs 3
generate long id = _n
frame create busy
pilot_state before

// Check row and column counts before cf, which compares cells by name.
program define compare_listing
    version 16
    args path rows
    frame result {
        unab names : _all
        quietly describe using `"`path'"', varlist
        assert _N == `rows' & _N == r(N) & c(k) == r(k)
        assert "`names'" == "`r(varlist)'"
        cf _all using `"`path'"', all
    }
    display as result "Matched `rows' rows in `path'"
end

foreach agency in WB.DEC TN1 global {
    local options agency(`agency')
    if "`agency'" == "global" local options
    pilot_capture "flows.log" stdata360 datasets, `options' frame(result)
    local rc = r(rc)
    local n = r(N)
    local owner "`r(agency)'"
    local destination "`r(frame)'"
    if "`agency'" == "global" & fileexists("`pilot_reference'/global-error.txt") {
        assert `rc' == 8366
        pilot_assert_message "flows.log" "py-xcore could not read the list of datasets"
        pilot_assert_message "flows.log" "py-xcore issue 60"
        pilot_assert_message "flows.log" "Try one agency with agency()"
        scalar detail = fileread("`pilot_reference'/global-error.txt")
        scalar message = subinstr(fileread("flows.log"), char(10) + "> ", "", .)
        assert strlen(detail) > 0 & strpos(message, "py-xcore said: " + detail) > 0
    }
    else {
        assert `rc' == 0 & "`destination'" == "result"
        assert "`owner'" == cond("`agency'" == "global", "", "`agency'")
        compare_listing "`pilot_reference'/`agency'.dta" `n'
        frame drop result
    }
    pilot_assert_state before
}

foreach flow in MILLED_RICE DF_WDI_LABOR DF_BREADY {
    local agency = cond("`flow'" == "MILLED_RICE", "TN1", cond("`flow'" == "DF_BREADY", "WB.DEC.IG", "WB.DEC"))
    local options agency(`agency') dataflow(`flow') frame(result)
    local base "`pilot_reference'/`flow'"
    pilot_capture "`flow'.log" stdata360 describe, `options'
    assert r(rc) == 0 & "`r(agency)'" == "`agency'" & "`r(dataflow)'" == "`flow'"
    assert "`r(column)'" == "" & "`r(frame)'" == "result"
    compare_listing "`base'.dta" `r(N)'
    frame drop result
    pilot_assert_state before
    if "`flow'" == "DF_BREADY" {
        pilot_assert_message "`flow'.log" "Availability not known. Data360 does not say which codes hold data."
        assert strpos(fileread("`flow'.log"), "stdata360 get") == 0
        continue
    }

    // The dimension names and period come from the independent download.
    assert strpos(fileread("`flow'.log"), fileread("`base'-period.txt")) > 0
    local dimensions = fileread("`base'-dimensions.txt")
    assert "`dimensions'" != ""
    foreach column of local dimensions {
        pilot_capture "`flow'-`column'.log" stdata360 describe, `options' column(`column')
        assert r(rc) == 0 & "`r(agency)'" == "`agency'" & "`r(dataflow)'" == "`flow'"
        assert "`r(column)'" == "`column'" & "`r(frame)'" == "result"
        compare_listing "`base'-`column'.dta" `r(N)'
        if "`flow'" == "MILLED_RICE" {
            frame result: assert regexm(code, "^[A-Za-z0-9_.-]+$")
            if "`column'" != "REF_AREA" {
                frame result: assert _N == 1
            }
            frame result: local `column' = code[1]
        }
        frame drop result
        pilot_assert_state before
    }
}

// Extract the displayed example. Only run it after matching every line,
// including the continuation marks, against a known safe command.
scalar nl = char(10)
scalar expected = "stdata360 get, ///" + nl + "    agency(TN1) ///" + nl ///
    + "    dataflow(MILLED_RICE) ///" + nl + "    filters( ///" + nl ///
    + "        REF_AREA=<code> ///" + nl + "        UNIT_MEASURE=`UNIT_MEASURE' ///" + nl ///
    + "        FREQ=`FREQ' ///" + nl + "    )" + nl
scalar screen = fileread("MILLED_RICE.log")
scalar pos = strpos(screen, "stdata360 get, ///")
assert pos > 0
scalar example = substr(screen, pos, strlen(expected))
assert example == expected
scalar completed = subinstr(example, "<code>", "`REF_AREA'", 1)
scalar written = filewrite("example.do", completed)
assert written == strlen(completed)
do "example.do"
frame data360_1 {
    assert _N > 0
    assert REF_AREA == "`REF_AREA'" & UNIT_MEASURE == "`UNIT_MEASURE'" & FREQ == "`FREQ'"
    display as result "Completed example returned " _N " rows"
}
frame drop data360_1
pilot_assert_state before
pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
