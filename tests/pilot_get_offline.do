// Pilot check: stdata360 get with a stand-in for the py-xcore client.
// Started by tests/run_pilot_checks.py --case get-offline or get-preserve, which sets the
// pilot_* locals, the throwaway install folder and the tested Python for this
// session only. Not meant to be run by hand. No scenario uses the network.
//   main     a made-up table becomes a frame that mirrors it; edge cases
//   errors   each planned failure and unexpected errors, run once with no
//            data in memory and once with data and a second frame
//   compare  the comparison with a reference rejects each kind of difference
version 16
do `"`pilot_tests'/pilot_common.do"'
assert inlist("`pilot_scenario'", "main", "errors", "errors_data", "compare")
assert strpos(`"`c(pwd)'/"', `"`pilot_repository'/"') != 1

// What the test expects, written here independently of the package files.
local expected_command "0.7.0"
local expected_pyxcore "0.9.0"
local expected_endpoint "https://idpms-qa.worldbank.org/disseminate/sdmx"
local code_syntax 198
local code_frame_exists 110
local code_pyxcore_untested 8365
local code_download_failed 8366
local code_transfer_failed 8367
local code_request_refused 8371
local code_no_data 8372
local code_python_error 8373
local kenya agency(WB.DEC) dataflow(DF_WDI_POPULATION) key(KEN.POP._T._T._T.PS.A) start(2015)
local message `"`pilot_work'/message.log"'

net install stdata360, from(`"`pilot_source'"')
pilot_assert_installed, plus(`"`pilot_plus'"')

// Only the test reads frames inside Stata. The separate child owns the client.
quietly python query
assert r(initialized) == 0
python:
import sys

from sfi import Macro

sys.dont_write_bytecode = True
sys.path.insert(0, Macro.getLocal("pilot_tests"))
try:
    import pilot_stubs
finally:
    sys.path.pop(0)
def _pilot_assert_frame():
    pilot_stubs.assert_frame_matches(Macro.getLocal("frame"), Macro.getLocal("scenario"))


def _pilot_check_quoted_request():
    """Values with both kinds of quote reach the client and r() as typed."""
    expected = {"agency": 'WB "DEC"', "dataflow": "it's", "key": "KEN\"); print('x')#",
                "start": "2015"}
    pilot_stubs.last_call().assert_request("https://idpms-qa.worldbank.org/disseminate/sdmx",
                               expected["agency"], expected["dataflow"], expected["key"],
                               expected["start"])
    for name, value in expected.items():
        if Macro.getLocal("got_" + name) != value:
            raise AssertionError(f"r({name}) is {Macro.getLocal('got_' + name)!r}; expected {value!r}")


def _pilot_check_literal_request():
    """Macro text in option values reaches the client and r() unexpanded.

    The expected values are built with chr() so that nothing in this block
    looks like a Stata macro.
    """
    tick, quote, dollar = chr(96), chr(39), chr(36)
    probe = Macro.getLocal("probe_file")
    expected = {"agency": tick + '=filewrite("' + probe + '","x")' + quote,
                "dataflow": "WB" + dollar + "S_DATE",
                "key": "KEN." + tick + "c(pwd)" + quote, "start": "2015"}
    pilot_stubs.last_call().assert_request("https://idpms-qa.worldbank.org/disseminate/sdmx",
                               expected["agency"], expected["dataflow"], expected["key"],
                               expected["start"])
    for name, value in expected.items():
        found = Macro.getGlobal("r(" + name + ")")
        if found != value:
            raise AssertionError(f"r({name}) is {found!r}; expected {value!r}")


def _pilot_check_literal_message():
    """The dispatcher's message shows the macro text itself, not its value."""
    tick, quote = chr(96), chr(39)
    expected = 'stdata360: "' + tick + "c(pwd)" + quote + '" is not a subcommand.'
    with open(Macro.getLocal("message"), encoding="utf-8") as stream:
        text = stream.read()
    if expected not in text:
        raise AssertionError(f"The message does not show the macro text {expected!r}: {text!r}")


def _pilot_save_references():
    pilot_stubs.save_fixture_reference(Macro.getLocal("base"))
    pilot_stubs.save_fixture_reference(Macro.getLocal("for_other"),
                                       request=pilot_stubs.other_request())
    pilot_stubs.save_fixture_reference(Macro.getLocal("stale"),
                                       retrieved_at=pilot_stubs.stale_time())


def _pilot_compare():
    request = {name: Macro.getLocal("request_" + name)
               for name in ("endpoint", "agency", "dataflow", "key", "filters", "start", "end")}
    environment = {"source": "another Python"} if Macro.getLocal("environment") else None
    Macro.setLocal("code", pilot_stubs.comparison_code(
        "pilot_compared", Macro.getLocal("reference"), request, environment))
end

capture program drop pilot_get
capture program drop pilot_get_fails
capture program drop pilot_compare

// Run stdata360 get with the stand-in set to <scenario>. The message goes to
// <file>; r(rc) holds the return code, next to the command's own r().
// Use: pilot_get <scenario> "<file>" , <options of stdata360 get>
program define pilot_get, rclass
    version 16
    gettoken scenario 0 : 0
    gettoken file 0 : 0
    pilot_child `scenario'
    pilot_capture `"`file'"' stdata360 get `0'
    return add
end

// A get that must fail with <code>. It must leave no requested frame and no
// other new frame, and leave the data, the current frame and the settings as
// they were. The stand-in must have seen the given numbers of clients,
// requests and closed clients.
program define pilot_get_fails
    version 16
    syntax , scenario(string) code(integer) file(string)
    local frame pilot_new
    mata: mata clear
    pilot_state get_fails
    pilot_child `scenario'
    pilot_capture `"`file'"' stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) ///
        key(KEN.POP._T._T._T.PS.A) start(2015) frame(`frame')
    if r(rc) != `code' {
        display as error "Scenario `scenario' returned `r(rc)'; expected `code'."
        pilot_fail wrong_code_`scenario'
    }
    capture confirm new frame `frame'
    if _rc pilot_fail frame_left_by_`scenario'
    pilot_assert_state get_fails
    pilot_assert_mata_empty
    python: import pilot_stubs; pilot_stubs.last_call().assert_calls(clients=1, requests=1, closed=1)
end

// Get a frame from the stand-in and compare it with a reference. The reason
// code comes back in r(code); it is empty when the two are equal.
program define pilot_compare, rclass
    version 16
    syntax , scenario(string) reference(string) file(string) [key(string) environment(string)]
    if "`key'" == "" local key KEN.POP._T._T._T.PS.A
    pilot_child `scenario'
    pilot_capture `"`file'"' stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) ///
        key(`key') start(2015) frame(pilot_compared)
    if r(rc) != 0 pilot_fail get_failed_in_`scenario'
    foreach name in endpoint agency dataflow key filters start end {
        local request_`name' `"`r(`name')'"'
    }
    pilot_numbers pilot_compared
    python: import __main__; __main__._pilot_compare()
    frame drop pilot_compared
    return local code "`code'"
end

// ---- main: a made-up table becomes a frame that mirrors it -------------------
if "`pilot_scenario'" == "main" {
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

    mata: mata clear
    // Happy path. The request, the counts and the versions come back in r().
    pilot_get text `"`message'"' , `kenya' frame(made_up)
    assert r(rc) == 0
    foreach name in frame N k agency dataflow key filters start end text_measures endpoint pyxcore_version ///
        python_version version {
        local got_`name' `"`r(`name')'"'
    }
    assert "`c(frame)'" == "default"
    assert "`got_frame'" == "made_up"
    assert "`got_N'" == "3"
    assert "`got_k'" == "4"
    assert "`got_agency'" == "WB.DEC"
    assert "`got_dataflow'" == "DF_WDI_POPULATION"
    assert "`got_key'" == "KEN.POP._T._T._T.PS.A"
    assert "`got_start'" == "2015"
    assert "`got_end'`got_filters'`got_text_measures'" == ""
    assert "`got_endpoint'" == "`expected_endpoint'"
    assert "`got_pyxcore_version'" == "`expected_pyxcore'"
    assert "`got_python_version'" == "`python_version'"
    assert "`got_version'" == "`expected_command'"
    python: pilot_stubs.last_call().assert_request("https://idpms-qa.worldbank.org/disseminate/sdmx", "WB.DEC", "DF_WDI_POPULATION", "KEN.POP._T._T._T.PS.A", "2015")
    python: pilot_stubs.last_call().assert_calls(clients=1, requests=1, closed=1)
    pilot_numbers made_up
    python: pilot_stubs.assert_frame_matches("made_up", "text")
    frame made_up {
        assert c(filename) == "" & c(changed) == 1
        assert "`:sortedby'" == "" & "`:data label'" == ""
        foreach var of varlist _all {
            assert "`:variable label `var''" == ""
            if inlist("`var'", "REF_AREA", "OBS_STATUS") assert "`:format `var''" == "%9s"
            if "`var'" == "TIME_PERIOD" assert "`:format `var''" == "%8.0g"
            if "`var'" == "OBS_VALUE" assert "`:format `var''" == "%16.0g"
        }
    }
    pilot_assert_message `"`message'"' "frame made_up created, 3 rows and 4 columns"
    pilot_assert_message `"`message'"' "frame made_up: list in 1/3"
    pilot_assert_mata_empty
    frame drop made_up
    pilot_assert_state before

    // Edge cases that must still mirror the table exactly. Rows and columns
    // expected for each, written out here.
    local shape_accents "3 2"
    local shape_empty_cell "2 3"
    local shape_longest_text "1 2"
    local shape_tricky_text "12 2"
    local shape_categories "2 3"
    local shape_number_column "2 2"
    local shape_missing_cell "2 2"
    local shape_numbers "4 13"
    local shape_notes "4 4"
    local shape_swapped_names "2 2"
    foreach scenario in accents empty_cell longest_text tricky_text categories ///
        number_column missing_cell numbers notes swapped_names {
        local frame `scenario'
        pilot_get `scenario' `"`message'"' , `kenya' frame(`frame')
        assert r(rc) == 0
        assert "`r(N)' `r(k)'" == "`shape_`scenario''"
        if "`scenario'" == "notes" {
            assert "`r(text_measures)'" == "OBS_VALUE SECOND"
            pilot_assert_message `"`message'"' `"OBS_VALUE stayed text because "<0.1" is not a safe number."'
            pilot_assert_message `"`message'"' `"SECOND stayed text because "{bf:bad}" is not a safe number."'
            assert strpos(fileread(`"`message'"'), "n/a") == 0
        }
        else {
            assert "`r(text_measures)'" == ""
            assert strpos(fileread(`"`message'"'), "stayed text") == 0
        }
        pilot_numbers `frame'
        python: import __main__; __main__._pilot_assert_frame()
        frame drop `frame'
        if "`scenario'" == "longest_text" {
            pilot_assert_message `"`message'"' "frame longest_text created, 1 row and 2 columns"
        }
    }
    // The longest text needs the widest fixed text variable, not strL.
    pilot_get longest_text `"`message'"' , `kenya' frame(longest)
    assert r(rc) == 0
    frame longest: confirm str2045 variable LONG
    frame drop longest
    pilot_assert_state before

    // Values with both kinds of quote reach Python unchanged.
    pilot_child text
    capture noisily stdata360 get, agency(`"WB "DEC""') dataflow(`"it's"') key(`"KEN"); print('x')#"') start("2015") frame(quoted)
    assert _rc == 0
    foreach name in agency dataflow key start {
        local got_`name' `"`r(`name')'"'
    }
    python: _pilot_check_quoted_request()
    frame drop quoted

    // Macro text in an option value is passed on as text and never run. The
    // backslash keeps this do-file from expanding it first, so the command
    // receives the macro text itself. Had it run, the probe file would exist.
    local probe_file `"`pilot_work'/macro probe.txt"'
    pilot_child macro_text
    capture noisily stdata360 get, agency(\`=filewrite("`probe_file'","x")') dataflow(WB\$S_DATE) key(KEN.\`c(pwd)') start(2015) frame(macro_text)
    assert _rc == 0
    python: _pilot_check_literal_request()
    frame drop macro_text
    capture noisily stdata360 check \`=filewrite("`probe_file'","x")'
    assert _rc == `code_syntax'
    capture noisily stdata360 get, `kenya' frame(\`=filewrite("`probe_file'","x")')
    assert _rc == `code_syntax'
    capture confirm file `"`probe_file'"'
    assert _rc == 601
    // A subcommand made of macro text with no comma, so that the text is whole
    // when the command reaches it. The message must show the text itself.
    // pilot_capture is not used: it would expand the text first.
    quietly log using `"`message'"', text name(pilot_macro) replace
    capture noisily stdata360 \`c(pwd)'
    local macro_rc = _rc
    quietly log close pilot_macro
    assert `macro_rc' == `code_syntax'
    python: _pilot_check_literal_message()
    pilot_assert_state before

    // A value of 5,000 bytes arrives unchanged; one byte more is refused,
    // because Stata's syntax command adds spaces to very long values.
    local long_value = "a" * 5000
    pilot_child text
    capture noisily stdata360 get, agency(`long_value') dataflow(DF_WDI_POPULATION) key(KEN.POP._T._T._T.PS.A) start(2015) frame(long_value)
    assert _rc == 0
    python: assert pilot_stubs.last_call().data_calls[0][0][0] == "a" * 5000, "The 5,000-character value changed"
    frame drop long_value

    // The user stays in whatever frame is current.
    frame change pilot_other
    pilot_get text `"`message'"' , `kenya' frame(from_other)
    assert r(rc) == 0
    assert "`c(frame)'" == "pilot_other"
    frame change default
    frame drop from_other
    pilot_assert_state before

    // An invalid frame name or a missing or unknown option: Stata's 198,
    // before any client exists.
    foreach bad in "2bad" "a b" "abcdefghijabcdefghijabcdefghijabc" "x,y" {
        capture noisily stdata360 get, `kenya' frame(`bad')
        assert _rc == `code_syntax'
    }
    local flow agency(WB.DEC) dataflow(DF_WDI_POPULATION)
    pilot_capture `"`message'"' stdata360 get, `flow'
    assert r(rc) == `code_syntax'
    pilot_assert_message `"`message'"' "specify key() or filters()"
    pilot_capture `"`message'"' stdata360 get, `kenya' filters(REF_AREA=COL)
    assert r(rc) == `code_syntax'
    pilot_assert_message `"`message'"' "With both, Data360 ignores filters()"
    capture noisily stdata360 get, `flow' key() filters()
    assert _rc == `code_syntax'
    capture noisily stdata360 get, `kenya' frame(" __pilot ")
    assert _rc == `code_syntax'
    capture noisily stdata360 get, `kenya' frame(extra) replace
    assert _rc == `code_syntax'
    capture noisily stdata360 get stray, `kenya' frame(stray)
    assert _rc == `code_syntax'
    capture noisily stdata360 get, `kenya' frame(__pilot)
    assert _rc == `code_syntax'
    local too_long_value = "a" * 5001
    capture noisily stdata360 get, agency(`too_long_value') dataflow(DF_WDI_POPULATION) key(KEN.POP._T._T._T.PS.A) start(2015) frame(too_long_value)
    assert _rc == `code_syntax'
    capture noisily stdata360 get, `flow' filters(REF_AREA=`too_long_value')
    assert _rc == `code_syntax'
    capture noisily stdata360 get, `kenya' end(`too_long_value')
    assert _rc == `code_syntax'
    // The limit counts bytes: 2,501 accented letters take 5,002 bytes.
    local too_long_value = "é" * 2501
    capture noisily stdata360 get, agency(`too_long_value') dataflow(DF_WDI_POPULATION) key(KEN.POP._T._T._T.PS.A) start(2015) frame(too_long_value)
    assert _rc == `code_syntax'
    pilot_capture `"`message'"' stdata360
    assert r(rc) == `code_syntax'
    pilot_assert_message `"`message'"' "stdata360: type stdata360 setup, stdata360 check, stdata360 choose, stdata360 datasets, stdata360 describe or stdata360 get."
    pilot_assert_state before

    // The lowest free number is reused, including after a failed download.
    pilot_get text `"`message'"' , `kenya'
    assert r(rc) == 0 & "`r(frame)'" == "data360_1"
    pilot_assert_message `"`message'"' "frame data360_1 created"
    pilot_get text `"`message'"' , `flow' key(*) start() end() frame()
    assert r(rc) == 0 & "`r(frame)'" == "data360_2"
    assert "`r(key)'" == "*" & "`r(filters)'`r(start)'`r(end)'" == ""
    python: pilot_stubs.last_call().assert_request("`expected_endpoint'", "WB.DEC", "DF_WDI_POPULATION", "*", None)
    frame drop data360_2
    frame create data360_3
    frame data360_3: set obs 1
    frame data360_3: generate long keep_me = 123
    pilot_state occupied
    pilot_get service_unavailable `"`message'"' , `kenya'
    assert r(rc) == `code_download_failed'
    pilot_assert_state occupied
    pilot_get text `"`message'"' , `flow' filters("refAreaCode = KEN COL, SEX=F") end(2020)
    assert r(rc) == 0 & "`r(frame)'" == "data360_2"
    assert "`r(filters)'" == "refAreaCode = KEN COL, SEX=F"
    assert "`r(key)'`r(start)'" == "" & "`r(end)'" == "2020"
    python: pilot_stubs.last_call().assert_request("`expected_endpoint'", "WB.DEC", "DF_WDI_POPULATION", None, None, {"refAreaCode": ["KEN", "COL"], "SEX": ["F"]}, "2020")
    pilot_assert_message `"`message'"' "frame data360_2 created"
    frame drop data360_2
    pilot_assert_state occupied
    pilot_get text `"`message'"' , `flow' key() filters(REF_AREA=KEN ///
        COL, SEX=F) start(2015) end(2020) frame(" chosen ")
    assert r(rc) == 0 & "`r(frame)'" == "chosen"
    assert "`r(key)'" == "" & "`r(start)' `r(end)'" == "2015 2020"
    assert stritrim("`r(filters)'") == "REF_AREA=KEN COL, SEX=F"
    python: pilot_stubs.last_call().assert_request("`expected_endpoint'", "WB.DEC", "DF_WDI_POPULATION", None, "2015", {"REF_AREA": ["KEN", "COL"], "SEX": ["F"]}, "2020")
    frame drop chosen
    pilot_get text `"`message'"' , `flow' key(KEN.POP._T._T._T.PS.A) frame(no_start)
    assert r(rc) == 0 & "`r(frame)'" == "no_start"
    python: pilot_stubs.last_call().assert_request("`expected_endpoint'", "WB.DEC", "DF_WDI_POPULATION", "KEN.POP._T._T._T.PS.A", None)
    frame drop no_start
    pilot_assert_state occupied
    frame drop data360_1
    frame drop data360_3
    pilot_assert_state before

    // A column without codes cannot be checked, so a forgotten = stops too.
    foreach bad in "REF_AREA=KEN ABSENT=World Bank" "ABSENT=a, REF_AREA KEN" {
        pilot_get text `"`message'"' , `flow' filters(`bad')
        assert r(rc) == `code_request_refused'
        pilot_assert_message `"`message'"' "ABSENT has no list of codes in dataset DF_WDI_POPULATION"
        pilot_assert_state before
    }

    // Invalid filters must stop before the client is even created.
    foreach bad in ", ," "stray AREA=A" "AREA=" "AREA=A AREA=B" "AREA==A" ///
        "AREA=ne:BAD" `"AREA="A""' {
        pilot_get bad_filters `"`message'"' , `flow' filters(`macval(bad)')
        assert r(rc) == `code_request_refused'
        pilot_assert_message `"`message'"' "Example: filters(AREA=A B, GROUP=C)"
        python: pilot_stubs.last_call().assert_calls(clients=0, requests=0, closed=0)
        pilot_assert_state before
    }

    // Fill remaining slots. No ticket means even a child launch fails this test.
    forvalues i = 3/100 {
        frame create filler`i'
    }
    pilot_state full
    pilot_capture `"`message'"' stdata360 get, `kenya'
    assert r(rc) == `code_transfer_failed'
    pilot_assert_message `"`message'"' "Stata has no room for another frame. Nothing was downloaded."
    pilot_assert_state full
    forvalues i = 3/100 {
        frame drop filler`i'
    }
    pilot_assert_state before

    // In Stata's own markup (SMCL), the commands to type are marked, and the
    // ones that work right away are links the user can click.
    tempfile smcl_log
    quietly log using `"`smcl_log'"', smcl name(pilot_smcl) replace
    capture noisily stdata360
    pilot_child text
    capture noisily stdata360 get, `kenya' frame(smcl_link)
    local smcl_rc = _rc
    quietly log close pilot_smcl
    assert `smcl_rc' == 0
    frame drop smcl_link
    tempname smcl_text
    scalar `smcl_text' = fileread(`"`smcl_log'"')
    assert strpos(`smcl_text', "{stata stdata360 setup}, {stata stdata360 check}, {cmd:stdata360 choose}, {cmd:stdata360 datasets}, {cmd:stdata360 describe} or {cmd:stdata360 get}") > 0
    assert strpos(`smcl_text', `"Look at it with: {stata "frame smcl_link: list in 1/"') > 0
    pilot_assert_state before

    // An existing frame is refused with 110 before any client exists.
    foreach existing in pilot_other default {
        pilot_capture `"`message'"' stdata360 get, `kenya' frame(`existing')
        assert r(rc) == `code_frame_exists'
        pilot_assert_message `"`message'"' "frame `existing' already exists"
        pilot_assert_message `"`message'"' "Nothing was downloaded"
    }
    pilot_assert_state before

    // Preflight must reject an existing frame without even starting the child.
    pilot_capture `"`message'"' stdata360 get, `kenya' frame(pilot_other)
    assert r(rc) == `code_frame_exists'
    pilot_get get_untested `"`message'"' , `kenya' frame(untested)
    assert r(rc) == `code_pyxcore_untested'
    pilot_assert_message `"`message'"' "py-xcore version: 0.7.0"
    pilot_assert_message `"`message'"' "stdata360 check"
    pilot_assert_state before

    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

// ---- errors: nothing is left behind, and each failure has its own code -------
if inlist("`pilot_scenario'", "errors", "errors_data") {
    local phrase_numeric_code "Column UNIT_MULT contains numeric codes"
    local phrase_unknown_number "Number column OTHER has no definition"
    local phrase_unsafe_number "Stata cannot store 9007199254740993 exactly as a double"
    local phrase_no_structure "no usable column definitions"
    local phrase_too_long "2046 bytes"
    local phrase_invalid_name "not a valid Stata variable name"
    local phrase_repeated_name "more than once"
    local phrase_nul_cell "NUL character"
    local phrase_reserved_name "not a valid Stata variable name"
    local phrase_row_labels "row labels"
    if "`pilot_scenario'" == "errors_data" {
        // The second round: data in memory and a second frame.
        quietly set obs 3
        generate long pilot_id = _n
        frame create pilot_other
        frame pilot_other {
            quietly set obs 2
            generate str5 pilot_text = "keep"
        }
    }
    else {
        quietly frames dir
        assert "`r(frames)'" == "default" & c(N) == 0 & c(k) == 0
    }

    local phrase_unknown_code "REF_AREA has no code XXX in dataset DF_WDI_POPULATION."
    local phrase_refused_key "Check agency(), dataflow(), key() or filters(), start() and end()."
    local phrase_not_found "Data360 has no dataset DF_WDI_POPULATION in agency WB.DEC."
    local phrase_bad_request "The service did not accept the request. Check key() or filters(), start() and end()."
    foreach scenario in unknown_code refused_key not_found bad_request {
        pilot_get_fails, scenario(`scenario') code(`code_request_refused') file(`"`message'"')
        pilot_assert_message `"`message'"' "the request has a mistake, so nothing was downloaded."
        pilot_assert_message `"`message'"' "`phrase_`scenario''"
        pilot_assert_message `"`message'"' "py-xcore said:"
        if "`scenario'" == "unknown_code" {
            pilot_assert_message `"`message'"' "Codes must match exactly, including capital letters."
        }
    }
    pilot_get_fails, scenario(no_rows) code(`code_no_data') file(`"`message'"')
    pilot_assert_message `"`message'"' "Data360 has no data for this request."
    pilot_assert_message `"`message'"' "Try other years in start() and end(), or change key() or filters()."

    local status_forbidden 403
    local status_service_unavailable 503
    foreach scenario in forbidden service_unavailable {
        pilot_get_fails, scenario(`scenario') code(`code_download_failed') file(`"`message'"')
        pilot_assert_message `"`message'"' "The service answered with status `status_`scenario''."
        pilot_assert_message `"`message'"' "Your request may be fine. Check your internet connection and try again later."
    }
    pilot_assert_message `"`message'"' "py-xcore said: Service unavailable: stand-in outage"

    // A table that cannot be copied exactly: transfer_failed, no frame made.
    foreach scenario in numeric_code unknown_number unsafe_number no_structure ///
        too_long invalid_name repeated_name ///
        nul_cell reserved_name row_labels {
        pilot_get_fails, scenario(`scenario') code(`code_transfer_failed') file(`"`message'"')
        pilot_assert_message `"`message'"' "`phrase_`scenario''"
        pilot_assert_message `"`message'"' "Nothing was created"
    }

    // Damage the actual file or shorten it after the handoff wrote its counts.
    pilot_get_fails, scenario(damaged) code(`code_transfer_failed') file(`"`message'"')
    pilot_assert_message `"`message'"' "the table could not be copied exactly"
    pilot_assert_message `"`message'"' "Nothing was created"
    foreach part in column row {
        pilot_get_fails, scenario(short_`part') code(`code_transfer_failed') file(`"`message'"')
        pilot_assert_message `"`message'"' "the copy is incomplete"
        if "`part'" == "column" pilot_assert_message `"`message'"' "3 rows and 3 columns"
        else pilot_assert_message `"`message'"' "2 rows and 4 columns"
    }

    foreach scenario in bad_status bad_failure no_result {
        pilot_get_fails, scenario(`scenario') code(`code_python_error') file(`"`message'"')
        pilot_assert_message `"`message'"' "the separate Python program did not return a usable result."
    }
    pilot_assert_message `"`message'"' "line two line three line four line five last line"
    assert strpos(fileread(`"`message'"'), "discarded line") == 0

    pilot_get_fails, scenario(value_error) code(`code_python_error') file(`"`message'"')
    pilot_assert_message `"`message'"' "ValueError: stand-in: the key is not valid"
    pilot_get_fails, scenario(key_error) code(`code_python_error') file(`"`message'"')
    pilot_assert_message `"`message'"' "KeyError"
    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

// ---- compare: each kind of difference from a reference is named ------------
assert "`pilot_scenario'" == "compare"
pilot_state before
// Made-up references, saved by tests/data360_reference.py's own functions
// with this Python's environment. The folder names contain spaces.
local base `"`pilot_work'/made-up reference/reference.csv"'
local for_other `"`pilot_work'/other request/reference.csv"'
local stale `"`pilot_work'/stale reference/reference.csv"'
python: _pilot_save_references()

// The same made-up table as the reference: no difference.
pilot_compare, scenario(fixture) reference(`"`base'"') file(`"`message'"')
assert "`r(code)'" == ""

// A value that differs only beyond what Stata can store as a number.
assert real("123.0000000000000001") == real("123")
pilot_compare, scenario(fixture_beyond_double) reference(`"`base'"') file(`"`message'"')
assert "`r(code)'" == ""

// A change of one representable step, or a value lost altogether.
foreach scenario in fixture_changed fixture_gap {
    pilot_compare, scenario(`scenario') reference(`"`base'"') file(`"`message'"')
    assert "`r(code)'" == "different_cell"
}

pilot_compare, scenario(fixture_missing_row) reference(`"`base'"') file(`"`message'"')
assert "`r(code)'" == "different_row_count"

pilot_compare, scenario(fixture_renamed_column) reference(`"`base'"') file(`"`message'"')
assert "`r(code)'" == "different_column_names"

// A frame from another request, and a reference made for another request.
pilot_compare, scenario(fixture) reference(`"`base'"') file(`"`message'"') key(UGA.POP._T._T._T.PS.A)
assert "`r(code)'" == "different_request"
pilot_compare, scenario(fixture) reference(`"`for_other'"') file(`"`message'"')
assert "`r(code)'" == "different_request"

pilot_compare, scenario(fixture) reference(`"`stale'"') file(`"`message'"')
assert "`r(code)'" == "stale_reference"

pilot_compare, scenario(fixture) reference(`"`base'"') file(`"`message'"') environment(other)
assert "`r(code)'" == "different_environment"

pilot_assert_state before
pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
