// Pilot check: each setup problem gives its own return code and a message
// with the exact next command, and changes nothing.
// Started by tests/run_pilot_checks.py --case guidance, one fresh Stata
// session per scenario. The runner sets the pilot_* locals, the throwaway
// install folder and the session's Python. Not meant to be run by hand.
//   no_python                   Stata finds no Python (started with an empty PATH)
//   unsupported_python          Python outside 3.11 to 3.14, not yet started
//   unsupported_python_started  the same, with Python already started
//   pyxcore_missing             a supported Python without py-xcore
//   pyxcore_untested            a py-xcore version other than 0.9.0
// On a Mac, the four Python and py-xcore messages start with stdata360 setup.
//   handoff_mismatch            the handoff reports another version than the command
//   handoff_missing             the handoff file cannot be loaded
version 16
do `"`pilot_tests'/pilot_common.do"'
assert strpos(`"`c(pwd)'/"', `"`pilot_repository'/"') != 1

// What the test expects, written here independently of the package files.
local code_python_unavailable 8361
local code_python_unsupported 8362
local code_handoff_unavailable 8363
local code_pyxcore_missing 8364
local code_pyxcore_untested 8365
local expected_command "0.5.0"
local range "Python 3.11 to 3.14"
local tested "3.13 is the tested version"
local constraints "https://github.com/tonyfujs/py-xcore/releases/download/v0.9.0/constraints.txt"
local library "py-xcore @ https://github.com/tonyfujs/py-xcore/archive/refs/tags/v0.9.0.zip"
local unchanged "stdata360 never changes your permanent Python setting. stdata360 setup installs only into `pilot_home'."
local easiest "Easiest: type stdata360 setup It makes a private Python with py-xcore 0.9.0 for stdata360."
local by_hand "Or set up Python by hand:"
local message `"`pilot_work'/message.log"'

net install stdata360, from(`"`pilot_source'"')
pilot_assert_installed, plus(`"`pilot_plus'"')

// Data and a second frame that the command must leave alone.
quietly set obs 3
generate long pilot_id = _n
frame create pilot_other
frame pilot_other {
    quietly set obs 2
    generate str5 pilot_text = "keep"
}

// ---- Stata finds no Python ----
if "`pilot_scenario'" == "no_python" {
    // The runner empties PATH for this session, so Stata finds no Python,
    // unless Stata keeps a permanent Python setting of its own.
    capture python query
    local query_rc = _rc
    if `query_rc' != 111 {
        display as error "This check needs a Stata with no permanent Python setting; python query returned `query_rc'."
        pilot_fail precondition_permanent_python_setting
    }
    pilot_state before
    pilot_capture `"`message'"' stdata360 check
    assert r(rc) == `code_python_unavailable'
    pilot_assert_state before
    pilot_assert_message `"`message'"' "Stata finds no Python"
    pilot_assert_message `"`message'"' "`range'"
    pilot_assert_message `"`message'"' "`tested'"
    pilot_assert_message `"`message'"' "In Stata, type:"
    pilot_assert_message `"`message'"' `"python set exec "<full path to python>""'
    pilot_assert_message `"`message'"' "stdata360 check"
    pilot_assert_message `"`message'"' "`unchanged'"
    pilot_assert_message `"`message'"' "`easiest' Then type stdata360 check. `by_hand'"
    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

quietly python query
local found_version `r(version)'
local found_exec `"`r(execpath)'"'
assert r(initialized) == 0

// ---- Python outside the supported range ----
if inlist("`pilot_scenario'", "unsupported_python", "unsupported_python_started") {
    // The session's Python must really be outside the range.
    if "`pilot_old_version'" == "1" {
        assert real(word(subinstr("`found_version'", ".", " ", .), 1)) == 3
        assert real(word(subinstr("`found_version'", ".", " ", .), 2)) < 11
    }
    assert !inlist(substr("`found_version'", 1, 5), "3.11.", "3.12.", "3.13.", "3.14.")
    local started = ("`pilot_scenario'" == "unsupported_python_started")
    if `started' {
        python: import sys
    }
    pilot_state before
    pilot_capture `"`message'"' stdata360 check
    assert r(rc) == `code_python_unsupported'
    pilot_assert_state before
    // The check itself never starts a Python it cannot use.
    quietly python query
    assert r(initialized) == `started'
    pilot_assert_message `"`message'"' `"Python `found_version' at `found_exec'"'
    pilot_assert_message `"`message'"' "`range'"
    pilot_assert_message `"`message'"' "`tested'"
    pilot_assert_message `"`message'"' `"python set exec "<full path to a Python 3.11 to 3.14>""'
    pilot_assert_message `"`message'"' "stdata360 check"
    pilot_assert_message `"`message'"' "Stata cannot switch Python once Python has started"
    pilot_assert_message `"`message'"' "`unchanged'"
    if `started' {
        pilot_assert_message `"`message'"' "`easiest' Then type stdata360 check. `by_hand'"
        pilot_assert_message `"`message'"' "Python has already started in this Stata session. Restart Stata first"
        // Stata refuses to switch now, as the message says.
        capture python set exec `"`pilot_tested_python'"'
        assert _rc == 7101
    }
    else {
        pilot_assert_message `"`message'"' "`easiest' Then type stdata360 check. `by_hand'"
        pilot_assert_message `"`message'"' "Python has not started in this Stata session, so you can type now"
        // Follow the message in this same session: switch, then check again.
        python set exec `"`pilot_tested_python'"'
        pilot_capture `"`message'"' stdata360 check
        assert r(rc) == 0
        pilot_assert_installed, plus(`"`pilot_plus'"')
    }
    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

// ---- Library and package files ----
assert inlist("`pilot_scenario'", "pyxcore_missing", "pyxcore_untested", ///
    "handoff_mismatch", "handoff_missing")
assert inlist(substr("`found_version'", 1, 5), "3.11.", "3.12.", "3.13.", "3.14.")
local install_command `"uv pip install --python "`found_exec'" '`library'' -c `constraints'"'
if "`pilot_scenario'" == "pyxcore_missing" {
    local expected_code `code_pyxcore_missing'
}
if "`pilot_scenario'" == "pyxcore_untested" {
    local found_exec `"`pilot_home'/python/bin/python"'
    pilot_child untested
    local expected_code `code_pyxcore_untested'
}
if "`pilot_scenario'" == "handoff_mismatch" {
    copy `"`pilot_old'"' `"`pilot_plus'/py/stdata360_handoff.py"', replace
    local expected_code `code_handoff_unavailable'
}
if "`pilot_scenario'" == "handoff_missing" {
    erase `"`pilot_plus'/py/stdata360_handoff.py"'
    local expected_code `code_handoff_unavailable'
}

pilot_state before
pilot_capture `"`message'"' stdata360 check
assert r(rc) == `expected_code'
pilot_assert_state before
quietly python query
assert r(initialized) == 0
if inlist("`pilot_scenario'", "pyxcore_missing", "pyxcore_untested") {
    pilot_assert_message `"`message'"' `"Python `found_version' at `found_exec'"'
}
pilot_assert_message `"`message'"' "stdata360 check"
pilot_assert_message `"`message'"' "`unchanged'"

if "`pilot_scenario'" == "pyxcore_missing" {
    pilot_assert_message `"`message'"' "the selected Python could not load the Python library py-xcore"
    pilot_assert_message `"`message'"' "No module named 'py_xcore'"
    pilot_assert_message `"`message'"' "py-xcore 0.9.0"
    pilot_assert_message `"`message'"' `"`install_command'"'
}
if "`pilot_scenario'" == "pyxcore_untested" {
    pilot_assert_message `"`message'"' "py-xcore version: 0.7.0"
    pilot_assert_message `"`message'"' "py-xcore 0.9.0"
    pilot_assert_message `"`message'"' "Type stdata360 setup to rebuild the private Python."
    pilot_assert_message `"`message'"' "If Stata is running that Python, restart Stata before setup."
}
if "`pilot_scenario'" == "pyxcore_missing" {
    pilot_assert_message `"`message'"' "`easiest' Then type stdata360 check. `by_hand'"
    python: import importlib.util; assert importlib.util.find_spec("py_xcore") is None
}
if inlist("`pilot_scenario'", "pyxcore_missing", "pyxcore_untested") {
    tempname text
    scalar `text' = fileread(`"`message'"')
    assert strpos(`text', "access to the library") == 0
}
if inlist("`pilot_scenario'", "handoff_missing", "handoff_mismatch") {
    pilot_assert_message `"`message'"' "stdata360_handoff.py is missing, unreadable or a different version."
    pilot_assert_message `"`message'"' "version `expected_command'"
    pilot_assert_message `"`message'"' "net install stdata360, replace"
}

pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
