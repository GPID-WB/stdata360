// Pilot check: stdata360 check in the tested environment.
// Started by tests/run_pilot_checks.py --case check, which sets the pilot_*
// locals, the throwaway install folder and the tested Python for this session
// only. Not meant to be run by hand.
//   tested          the tested environment passes and returns its versions
//   python_first    Python started before the package was installed
//   source_warning  version 0.7.0 with an unknown or different source
version 16
do `"`pilot_tests'/pilot_common.do"'
assert inlist("`pilot_scenario'", "tested", "python_first", "source_warning")
assert strpos(`"`c(pwd)'/"', `"`pilot_repository'/"') != 1

// What the test expects, written here independently of the package files.
local expected_command "0.2.0"
local expected_pyxcore "0.7.0"
local expected_commit "259d334fe409bf04cf3cab0674b1a3dd42be8ed4"
local expected_url "https://github.com/tonyfujs/py-xcore/archive/refs/tags/v0.7.0.zip"
local expected_endpoint "https://idpms-qa.worldbank.org/disseminate/sdmx"
local message `"`pilot_work'/message.log"'

// ---- 1. Install into the empty throwaway folder ----
quietly python query
assert r(initialized) == 0
if "`pilot_scenario'" == "python_first" {
    // Start Python while the install folder is still empty.
    python: import sys
    quietly python query
    assert r(initialized) == 1
    capture findfile stdata360_handoff.py
    assert _rc == 601
}
net install stdata360, from(`"`pilot_source'"')
pilot_assert_installed, plus(`"`pilot_plus'"') nopython
if "`pilot_scenario'" == "python_first" {
    // This Python does not find the new file by itself, so the scenario is
    // real: the check must refresh Python's file cache to pass.
    capture python: import stdata360_handoff
    assert _rc == 7102
}

// What Stata itself says about its Python, read before the check runs.
quietly python query
local query_version `r(version)'
local query_exec `"`r(execpath)'"'
local started_before = r(initialized)
assert `"`query_exec'"' == `"`pilot_tested_python'"'
// Outside python_first, the check below is the first use of Python.
assert `started_before' == ("`pilot_scenario'" == "python_first")

// Data and a second frame that the check must leave alone.
quietly set obs 3
generate long pilot_id = _n
frame create pilot_other
frame pilot_other {
    quietly set obs 2
    generate str5 pilot_text = "keep"
}

// ---- 2. The check passes and returns the versions ----
pilot_state before
pilot_capture `"`message'"' stdata360 check
foreach name in rc version stata_version python_version python_exec ///
    pyxcore_version pyxcore_commit pyxcore_url endpoint warning note {
    local got_`name' `"`r(`name')'"'
}
assert `got_rc' == 0
pilot_assert_state before
assert "`got_version'" == "`expected_command'"
assert "`got_stata_version'" == "`c(stata_version)'"
assert "`got_python_version'" == "`query_version'"
assert `"`got_python_exec'"' == `"`query_exec'"'
assert "`got_pyxcore_version'" == "`expected_pyxcore'"
// The tested environment has py-xcore from the release zip, which records
// the zip's address and no commit.
assert "`got_pyxcore_commit'" == ""
assert `"`got_pyxcore_url'"' == `"`expected_url'"'
assert "`got_endpoint'" == "`expected_endpoint'"
assert "`got_warning'" == ""
assert "`got_note'" == ""
pilot_assert_message `"`message'"' "Stata `c(stata_version)'"
pilot_assert_message `"`message'"' `"Python `query_version' at `query_exec'"'
pilot_assert_message `"`message'"' "py-xcore `expected_pyxcore' from `expected_url'"
pilot_assert_message `"`message'"' "`expected_endpoint'"
pilot_assert_message `"`message'"' "The setup is ready"

// The check takes no arguments and no options, and a subcommand is needed.
capture noisily stdata360 check, verbose
assert _rc == 198
capture noisily stdata360 check now
assert _rc == 198
capture noisily stdata360
assert _rc == 198

// The version the check reports is the version of the running Python.
python: import platform, sfi; sfi.Macro.setLocal("running_python", platform.python_version())
assert "`got_python_version'" == "`running_python'"

// The check used the installed handoff, not a copy from somewhere else.
pilot_assert_installed, plus(`"`pilot_plus'"')

// ---- 3. The check creates no client and makes no network call ----
do `"`pilot_tests'/pilot_common.do"' python
python: _pilot_set_guards()
pilot_state guarded
pilot_capture `"`message'"' stdata360 check
assert r(rc) == 0
pilot_assert_no_client
pilot_assert_state guarded

if "`pilot_scenario'" == "source_warning" {
    // No other release exists, so the test replaces the handoff's version reader.
    python: import stdata360_handoff
    python: _pilot_reader = stdata360_handoff.read_pyxcore_install

    // Neither an address nor a commit recorded.
    python: stdata360_handoff.read_pyxcore_install = lambda: ("0.7.0", "", "")
    pilot_capture `"`message'"' stdata360 check
    assert r(rc) == 0
    assert "`r(warning)'" == "source_unknown"
    assert "`r(pyxcore_version)'" == "`expected_pyxcore'"
    assert "`r(pyxcore_commit)'" == ""
    assert `"`r(pyxcore_url)'"' == ""
    pilot_assert_message `"`message'"' "py-xcore `expected_pyxcore', source not recorded"
    pilot_assert_message `"`message'"' "does not record where it comes from"
    pilot_assert_message `"`message'"' "The tested source is `expected_url'"
    pilot_assert_message `"`message'"' "(commit `expected_commit')"
    pilot_assert_message `"`message'"' "The setup is ready"

    // Another commit.
    local other_commit "0000000000000000000000000000000000000000"
    python: stdata360_handoff.read_pyxcore_install = lambda: ("0.7.0", "0000000000000000000000000000000000000000", "")
    pilot_capture `"`message'"' stdata360 check
    assert r(rc) == 0
    assert "`r(warning)'" == "source_differs"
    assert "`r(pyxcore_commit)'" == "`other_commit'"
    pilot_assert_message `"`message'"' "py-xcore `expected_pyxcore', commit `other_commit'"
    pilot_assert_message `"`message'"' "comes from another source than the tested one"
    pilot_assert_message `"`message'"' "`expected_commit'"

    // Another archive address.
    local other_url "https://example.org/py-xcore-0.7.0.zip"
    python: stdata360_handoff.read_pyxcore_install = lambda: ("0.7.0", "", "https://example.org/py-xcore-0.7.0.zip")
    pilot_capture `"`message'"' stdata360 check
    assert r(rc) == 0
    assert "`r(warning)'" == "source_differs"
    assert `"`r(pyxcore_url)'"' == `"`other_url'"'
    pilot_assert_message `"`message'"' "py-xcore `expected_pyxcore' from `other_url'"
    pilot_assert_message `"`message'"' "The tested source is `expected_url'"

    // The tested commit, from a git install: accepted with no warning.
    python: stdata360_handoff.read_pyxcore_install = lambda: ("0.7.0", "259d334fe409bf04cf3cab0674b1a3dd42be8ed4", "")
    pilot_capture `"`message'"' stdata360 check
    assert r(rc) == 0
    assert "`r(warning)'" == ""
    assert "`r(pyxcore_commit)'" == "`expected_commit'"
    pilot_assert_message `"`message'"' "py-xcore `expected_pyxcore', commit `expected_commit'"
    tempname text
    scalar `text' = fileread(`"`message'"')
    assert strpos(`text', "Warning") == 0

    python: stdata360_handoff.read_pyxcore_install = _pilot_reader
    pilot_assert_no_client
    pilot_assert_state guarded
}

// The guards can see a client and a network call when there is one.
python: _pilot_prove_guards()

pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
