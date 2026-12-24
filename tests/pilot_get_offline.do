// Pilot check: stdata360 get with a stand-in for the py-xcore client.
// Started by tests/run_pilot_checks.py --case get-offline, which sets the
// pilot_* locals, the throwaway install folder and the tested Python for this
// session only. Not meant to be run by hand. No scenario uses the network.
//   main     a made-up text table becomes a frame that mirrors it; edge cases
//   errors   each planned failure and unexpected errors, run once with no
//            data in memory and once with data and a second frame
//   compare  the comparison with a reference rejects each kind of difference
version 16
do `"`pilot_tests'/pilot_common.do"'
assert inlist("`pilot_scenario'", "main", "errors", "compare")
assert strpos(`"`c(pwd)'/"', `"`pilot_repository'/"') != 1

// What the test expects, written here independently of the package files.
local expected_command "0.3.0"
local expected_pyxcore "0.9.0"
local expected_endpoint "https://idpms-qa.worldbank.org/disseminate/sdmx"
local code_syntax 198
local code_frame_exists 110
local code_pyxcore_untested 8365
local code_download_failed 8366
local code_transfer_failed 8367
local code_request_refused 8371
local code_no_data 8372
local code_python_error 7102
local kenya agency(WB.DEC) dataflow(DF_WDI_POPULATION) key(KEN.POP._T._T._T.PS.A) start(2015)
local message `"`pilot_work'/message.log"'

net install stdata360, from(`"`pilot_source'"')
pilot_assert_installed, plus(`"`pilot_plus'"')

// Refuse and count every network call and every real client from here on.
do `"`pilot_tests'/pilot_common.do"' python
python: _pilot_set_guards()

// Load the stand-in and put its factory in the place of the handoff's.
python:
import sys

from sfi import Macro

sys.dont_write_bytecode = True
sys.path.insert(0, Macro.getLocal("pilot_tests"))
try:
    import pilot_stubs
finally:
    sys.path.pop(0)
import stdata360_handoff

_pilot_stub = pilot_stubs.StubLibrary()
stdata360_handoff.make_client = _pilot_stub.factory
_pilot_copy = []


def _pilot_reset():
    _pilot_stub.reset(Macro.getLocal("scenario"))


def _pilot_assert_calls():
    _pilot_stub.assert_calls(clients=int(Macro.getLocal("clients")),
                             requests=int(Macro.getLocal("requests")),
                             closed=int(Macro.getLocal("closed")))


def _pilot_assert_frame():
    pilot_stubs.assert_frame_matches(Macro.getLocal("frame"), Macro.getLocal("scenario"))


def _pilot_check_quoted_request():
    """Values with both kinds of quote reach the client and r() as typed."""
    expected = {"agency": 'WB "DEC"', "dataflow": "it's", "key": "KEN\"); print('x')#",
                "start": "2015"}
    _pilot_stub.assert_request("https://idpms-qa.worldbank.org/disseminate/sdmx",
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
    _pilot_stub.assert_request("https://idpms-qa.worldbank.org/disseminate/sdmx",
                               expected["agency"], expected["dataflow"], expected["key"],
                               expected["start"])
    for name, value in expected.items():
        found = Macro.getGlobal("r(" + name + ")")
        if found != value:
            raise AssertionError(f"r({name}) is {found!r}; expected {value!r}")


def _pilot_break_count(short_of):
    _pilot_copy[:] = [pilot_stubs.break_count_after_copy(short_of)]


def _pilot_restore_count():
    pilot_stubs.restore_count(_pilot_copy[0])


def _pilot_check_literal_message():
    """The dispatcher's message shows the macro text itself, not its value."""
    tick, quote = chr(96), chr(39)
    expected = 'stdata360: "' + tick + "c(pwd)" + quote + '" is not a subcommand.'
    with open(Macro.getLocal("message"), encoding="utf-8") as stream:
        text = stream.read()
    if expected not in text:
        raise AssertionError(f"The message does not show the macro text {expected!r}: {text!r}")


def _pilot_break_copy():
    _pilot_copy[:] = pilot_stubs.break_copy_after_first_column()


def _pilot_restore_copy():
    original, stored = _pilot_copy
    pilot_stubs.restore_copy(original)
    if stored != [0, 1]:
        raise AssertionError(f"The copy stored {stored}; expected the first column, then a failure")


def _pilot_save_references():
    pilot_stubs.save_fixture_reference(Macro.getLocal("base"))
    pilot_stubs.save_fixture_reference(Macro.getLocal("for_other"),
                                       request=pilot_stubs.other_request())
    pilot_stubs.save_fixture_reference(Macro.getLocal("stale"),
                                       retrieved_at=pilot_stubs.stale_time())


def _pilot_compare():
    request = {name: Macro.getLocal("request_" + name)
               for name in ("endpoint", "agency", "dataflow", "key", "start")}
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
    python: import __main__; __main__._pilot_reset()
    pilot_capture `"`file'"' stdata360 get `0'
    return add
end

// A get that must fail with <code>. It must leave no requested frame and no
// other new frame, and leave the data, the current frame and the settings as
// they were. The stand-in must have seen the given numbers of clients,
// requests and closed clients.
program define pilot_get_fails
    version 16
    syntax , scenario(string) code(integer) file(string) ///
        [clients(integer 1) requests(integer 1) closed(integer 1)]
    local frame pilot_new
    pilot_state get_fails
    python: import __main__; __main__._pilot_reset()
    pilot_capture `"`file'"' stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) ///
        key(KEN.POP._T._T._T.PS.A) start(2015) frame(`frame')
    if r(rc) != `code' {
        display as error "Scenario `scenario' returned `r(rc)'; expected `code'."
        pilot_fail wrong_code_`scenario'
    }
    capture confirm new frame `frame'
    if _rc pilot_fail frame_left_by_`scenario'
    pilot_assert_state get_fails
    python: import __main__; __main__._pilot_assert_calls()
end

// Get a frame from the stand-in and compare it with a reference. The reason
// code comes back in r(code); it is empty when the two are equal.
program define pilot_compare, rclass
    version 16
    syntax , scenario(string) reference(string) file(string) [key(string) environment(string)]
    if "`key'" == "" local key KEN.POP._T._T._T.PS.A
    python: import __main__; __main__._pilot_reset()
    pilot_capture `"`file'"' stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) ///
        key(`key') start(2015) frame(pilot_compared)
    if r(rc) != 0 pilot_fail get_failed_in_`scenario'
    foreach name in endpoint agency dataflow key start {
        local request_`name' `"`r(`name')'"'
    }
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

    // Happy path. The request, the counts and the versions come back in r().
    pilot_get text `"`message'"' , `kenya' frame(made_up)
    assert r(rc) == 0
    foreach name in frame N k agency dataflow key start endpoint pyxcore_version ///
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
    assert "`got_endpoint'" == "`expected_endpoint'"
    assert "`got_pyxcore_version'" == "`expected_pyxcore'"
    assert "`got_python_version'" == "`python_version'"
    assert "`got_version'" == "`expected_command'"
    python: _pilot_stub.assert_request("https://idpms-qa.worldbank.org/disseminate/sdmx", "WB.DEC", "DF_WDI_POPULATION", "KEN.POP._T._T._T.PS.A", "2015")
    python: _pilot_stub.assert_calls(clients=1, requests=1, closed=1)
    python: pilot_stubs.assert_frame_matches("made_up", "text")
    pilot_assert_message `"`message'"' "frame made_up created, 3 rows and 4 columns"
    pilot_assert_message `"`message'"' "frame made_up: list in 1/3"
    frame drop made_up
    pilot_assert_state before

    // Edge cases that must still mirror the table exactly. Rows and columns
    // expected for each, written out here.
    local shape_accents "3 2"
    local shape_empty_cell "2 3"
    local shape_longest_text "1 2"
    local shape_tricky_text "12 2"
    foreach scenario in accents empty_cell longest_text tricky_text {
        local frame `scenario'
        pilot_get `scenario' `"`message'"' , `kenya' frame(`frame')
        assert r(rc) == 0
        assert "`r(N)' `r(k)'" == "`shape_`scenario''"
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
    python: _pilot_stub.reset("text")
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
    python: _pilot_stub.reset("macro_text")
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
    python: _pilot_stub.reset("text")
    capture noisily stdata360 get, agency(`long_value') dataflow(DF_WDI_POPULATION) key(KEN.POP._T._T._T.PS.A) start(2015) frame(long_value)
    assert _rc == 0
    python: assert _pilot_stub.data_calls[0][0][0] == "a" * 5000, "The 5,000-character value changed"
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
    python: _pilot_stub.reset("text")
    foreach bad in "2bad" "a b" "abcdefghijabcdefghijabcdefghijabc" "x,y" {
        capture noisily stdata360 get, `kenya' frame(`bad')
        assert _rc == `code_syntax'
    }
    capture noisily stdata360 get, `kenya'
    assert _rc == `code_syntax'
    capture noisily stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) key(KEN.POP._T._T._T.PS.A) frame(no_start)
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
    // The limit counts bytes: 2,501 accented letters take 5,002 bytes.
    local too_long_value = "é" * 2501
    capture noisily stdata360 get, agency(`too_long_value') dataflow(DF_WDI_POPULATION) key(KEN.POP._T._T._T.PS.A) start(2015) frame(too_long_value)
    assert _rc == `code_syntax'
    pilot_capture `"`message'"' stdata360
    assert r(rc) == `code_syntax'
    pilot_assert_message `"`message'"' "stdata360: type stdata360 setup, stdata360 check or stdata360 get."
    python: _pilot_stub.assert_calls(clients=0, requests=0, closed=0)
    pilot_assert_state before

    // In Stata's own markup (SMCL), the commands to type are marked, and the
    // ones that work right away are links the user can click.
    tempfile smcl_log
    quietly log using `"`smcl_log'"', smcl name(pilot_smcl) replace
    capture noisily stdata360
    python: _pilot_stub.reset("text")
    capture noisily stdata360 get, `kenya' frame(smcl_link)
    local smcl_rc = _rc
    quietly log close pilot_smcl
    assert `smcl_rc' == 0
    frame drop smcl_link
    tempname smcl_text
    scalar `smcl_text' = fileread(`"`smcl_log'"')
    assert strpos(`smcl_text', "{stata stdata360 setup}, {stata stdata360 check} or {cmd:stdata360 get}") > 0
    assert strpos(`smcl_text', `"Look at it with: {stata "frame smcl_link: list in 1/"') > 0
    pilot_assert_state before

    // An existing frame is refused with 110 before any client exists.
    foreach existing in pilot_other default {
        pilot_get text `"`message'"' , `kenya' frame(`existing')
        assert r(rc) == `code_frame_exists'
        pilot_assert_message `"`message'"' "frame `existing' already exists"
        pilot_assert_message `"`message'"' "Nothing was downloaded"
    }
    python: _pilot_stub.assert_calls(clients=0, requests=0, closed=0)
    pilot_assert_no_client
    pilot_assert_state before

    // The frame is checked before the setup, and a failed setup stops get
    // with the check's own code and message. The
    // test replaces the handoff's version reader for these two calls.
    python: _pilot_reader = stdata360_handoff.read_pyxcore_install
    python: stdata360_handoff.read_pyxcore_install = lambda: ("0.7.0", "abc", "")
    pilot_get text `"`message'"' , `kenya' frame(pilot_other)
    assert r(rc) == `code_frame_exists'
    pilot_get text `"`message'"' , `kenya' frame(untested)
    assert r(rc) == `code_pyxcore_untested'
    pilot_assert_message `"`message'"' "py-xcore 0.7.0"
    pilot_assert_message `"`message'"' "stdata360 check"
    python: stdata360_handoff.read_pyxcore_install = _pilot_reader
    python: _pilot_stub.assert_calls(clients=0, requests=0, closed=0)
    pilot_assert_state before

    pilot_assert_no_client
    python: _pilot_prove_guards()
    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

// ---- errors: nothing is left behind, and each failure has its own code -------
if "`pilot_scenario'" == "errors" {
    local phrase_number_column "is not text"
    local phrase_missing_cell "missing cell"
    local phrase_too_long "2046 bytes"
    local phrase_invalid_name "not a valid Stata variable name"
    local phrase_repeated_name "more than once"
    local phrase_nul_cell "NUL character"
    local phrase_reserved_name "not a valid Stata variable name"
    local phrase_row_labels "row labels"
    foreach memory in none data {
        if "`memory'" == "data" {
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
        local phrase_refused_key "Check agency(), dataflow(), key() and start()."
        local phrase_not_found "Data360 has no dataset DF_WDI_POPULATION in agency WB.DEC."
        local phrase_bad_request "The service did not accept the request. Check key() and start()."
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
        pilot_assert_message `"`message'"' "The request is valid. Try other years in start(), or another key()."

        local status_forbidden 403
        local status_service_unavailable 503
        foreach scenario in forbidden service_unavailable {
            pilot_get_fails, scenario(`scenario') code(`code_download_failed') file(`"`message'"')
            pilot_assert_message `"`message'"' "The service answered with status `status_`scenario''."
            pilot_assert_message `"`message'"' "Your request may be fine. Check your internet connection and try again later."
        }
        pilot_assert_message `"`message'"' "py-xcore said: Service unavailable: stand-in outage"

        // A table that cannot be copied exactly: transfer_failed, no frame made.
        foreach scenario in number_column missing_cell too_long invalid_name repeated_name ///
            nul_cell reserved_name row_labels {
            pilot_get_fails, scenario(`scenario') code(`code_transfer_failed') file(`"`message'"')
            pilot_assert_message `"`message'"' "`phrase_`scenario''"
            pilot_assert_message `"`message'"' "Nothing was created"
        }

        // Stata's own copy tool fails after the first column.
        python: import __main__; __main__._pilot_break_copy()
        pilot_get_fails, scenario(halfway) code(`code_transfer_failed') file(`"`message'"')
        python: import __main__; __main__._pilot_restore_copy()
        pilot_assert_message `"`message'"' "failed to store the string value"
        pilot_assert_message `"`message'"' "Nothing was created"

        // The copy ends without error but one column short: the command's own
        // count check refuses to name the frame.
        python: import __main__; __main__._pilot_break_count("column")
        pilot_get_fails, scenario(incomplete) code(`code_transfer_failed') file(`"`message'"')
        python: import __main__; __main__._pilot_restore_count()
        pilot_assert_message `"`message'"' "the copy is incomplete"
        pilot_assert_message `"`message'"' "3 rows and 3 columns"
        python: import __main__; __main__._pilot_break_count("row")
        pilot_get_fails, scenario(incomplete) code(`code_transfer_failed') file(`"`message'"')
        python: import __main__; __main__._pilot_restore_count()
        pilot_assert_message `"`message'"' "the copy is incomplete"
        pilot_assert_message `"`message'"' "2 rows and 4 columns"

        // Unexpected errors reach Stata as 7102.
        pilot_get_fails, scenario(value_error) code(`code_python_error') file(`"`message'"')
        pilot_assert_message `"`message'"' "ValueError: stand-in: the key is not valid"
        pilot_get_fails, scenario(key_error) code(`code_python_error') file(`"`message'"')
        pilot_assert_message `"`message'"' "KeyError"
    }
    pilot_assert_no_client
    python: _pilot_prove_guards()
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
assert "`r(code)'" == "different_cell"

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
pilot_assert_no_client
pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
