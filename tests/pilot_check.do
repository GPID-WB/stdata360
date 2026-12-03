// Pilot check: stdata360 check in the tested environment.
// Started by tests/run_pilot_checks.py --case check, which sets the pilot_*
// locals, the throwaway install folder and the tested Python for this session
// only. Not meant to be run by hand.
//   tested          the tested environment passes and returns its versions
//   python_first    Python started before the package was installed
//   commit_warning  version 0.6.0 with an unknown or different commit
version 16
do `"`pilot_tests'/pilot_common.do"'
assert inlist("`pilot_scenario'", "tested", "python_first", "commit_warning")
assert strpos(`"`c(pwd)'/"', `"`pilot_repository'/"') != 1

// What the test expects, written here independently of the package files.
local expected_command "0.1.0"
local expected_pyxcore "0.6.0"
local expected_commit "02d7589659aec550492b39661c94b267f1db6f85"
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
    pyxcore_version pyxcore_commit endpoint warning note {
    local got_`name' `"`r(`name')'"'
}
assert `got_rc' == 0
pilot_assert_state before
assert "`got_version'" == "`expected_command'"
assert "`got_stata_version'" == "`c(stata_version)'"
assert "`got_python_version'" == "`query_version'"
assert `"`got_python_exec'"' == `"`query_exec'"'
assert "`got_pyxcore_version'" == "`expected_pyxcore'"
assert "`got_pyxcore_commit'" == "`expected_commit'"
assert "`got_endpoint'" == "`expected_endpoint'"
assert "`got_warning'" == ""
assert "`got_note'" == ""
pilot_assert_message `"`message'"' "Stata `c(stata_version)'"
pilot_assert_message `"`message'"' `"Python `query_version' at `query_exec'"'
pilot_assert_message `"`message'"' "py-xcore `expected_pyxcore'"
pilot_assert_message `"`message'"' "`expected_commit'"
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

if "`pilot_scenario'" == "commit_warning" {
    // No other release exists, so the test replaces the handoff's version reader.
    python: import stdata360_handoff
    python: stdata360_handoff.read_pyxcore_install = lambda: ("0.6.0", "")
    pilot_capture `"`message'"' stdata360 check
    assert r(rc) == 0
    assert "`r(warning)'" == "commit_unknown"
    assert "`r(pyxcore_version)'" == "`expected_pyxcore'"
    assert "`r(pyxcore_commit)'" == ""
    pilot_assert_message `"`message'"' "Warning"
    pilot_assert_message `"`message'"' "does not record which commit"
    pilot_assert_message `"`message'"' "`expected_commit'"
    pilot_assert_message `"`message'"' "The setup is ready"

    local other_commit "0000000000000000000000000000000000000000"
    python: stdata360_handoff.read_pyxcore_install = lambda: ("0.6.0", "0000000000000000000000000000000000000000")
    pilot_capture `"`message'"' stdata360 check
    assert r(rc) == 0
    assert "`r(warning)'" == "commit_differs"
    assert "`r(pyxcore_commit)'" == "`other_commit'"
    pilot_assert_message `"`message'"' "Warning"
    pilot_assert_message `"`message'"' "`other_commit'"
    pilot_assert_message `"`message'"' "`expected_commit'"
    pilot_assert_no_client
    pilot_assert_state guarded
}

// The guards can see a client and a network call when there is one.
python: _pilot_prove_guards()

pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
