// Pilot check: check switches to stdata360's private Python by itself, for the
// session only, and only when that is safe.
// Started by tests/run_pilot_checks.py --case switch, one fresh Stata session
// per scenario. The runner sets the pilot_* locals, the throwaway install
// folder, the session's Python and STDATA360_HOME (pilot_home, inside the run
// folder). Where a scenario needs a private Python, the runner builds a
// stand-in of links to the tested Python, with or without the ready file.
//   private_used       complete private Python, another Python chosen but not
//                      started: check switches and passes
//   other_started      the same, but the other Python has started: 8370
//   no_private         no private Python, Python 3.15: 8362 as before, and the
//                      message suggests stdata360 setup
//   half_built         private Python without the ready file: never used (C9)
//   no_exec            the ready file, but no bin/python: never used
//   default_home       STDATA360_HOME empty: the private Python is found in
//                      HOME/.local/share/stdata360 (HOME ends in "/"), and used
//   already_private    the private Python is already the chosen one: no switch
//   no_python          Stata finds no Python at all: the switch still applies
//   nothing_permanent  a new session with no private Python: Stata's own
//                      Python setting is not the private Python (C2)
//   get_switch         get switches through its quiet check and shows the
//                      switch line; the runner sends web traffic to a closed
//                      local port, so the download fails without the network
version 16
do `"`pilot_tests'/pilot_common.do"'
assert inlist("`pilot_scenario'", "private_used", "other_started", "no_private", ///
    "half_built", "already_private", "no_python", "nothing_permanent", "get_switch") ///
    | inlist("`pilot_scenario'", "no_exec", "default_home")
assert strpos(`"`c(pwd)'/"', `"`pilot_repository'/"') != 1

// What the test expects, written here independently of the package files.
local code_python_unsupported 8362
local code_python_other_started 8370
local expected_pyxcore "0.7.0"
local private `"`pilot_home'/python/bin/python"'
local switched "Using stdata360's private Python for this session"
local message `"`pilot_work'/message.log"'

local env_home : environment STDATA360_HOME
if "`pilot_scenario'" == "default_home" {
    // No STDATA360_HOME: the folder is HOME/.local/share/stdata360. HOME ends
    // in "/" here, which must not give a double slash.
    local env_user : environment HOME
    assert `"`env_home'"' == ""
    assert substr(`"`env_user'"', -1, 1) == "/"
    assert `"`pilot_home'"' == substr(`"`env_user'"', 1, strlen(`"`env_user'"') - 1) + "/.local/share/stdata360"
    assert strpos(`"`pilot_home'"', `"`pilot_run_dir'/"') == 1
}
else {
    assert `"`env_home'"' == `"`pilot_home'"'
    assert strpos(`"`env_home'"', `"`pilot_run_dir'/"') == 1
}

net install stdata360, from(`"`pilot_source'"')
pilot_assert_installed, plus(`"`pilot_plus'"') nopython

// Data and a second frame that check must leave alone.
quietly set obs 3
generate long pilot_id = _n
frame create pilot_other
frame pilot_other {
    quietly set obs 2
    generate str5 pilot_text = "keep"
}

// What the scenario starts with.
local has_exec = inlist("`pilot_scenario'", "private_used", "other_started", ///
    "already_private", "no_python", "get_switch", "default_home", "half_built")
local has_ready = inlist("`pilot_scenario'", "private_used", "other_started", ///
    "already_private", "no_python", "get_switch", "default_home", "no_exec")
capture confirm file `"`private'"'
assert (_rc == 0) == `has_exec'
capture confirm file `"`pilot_home'/python/stdata360-ready"'
assert (_rc == 0) == `has_ready'

capture python query
local query_rc = _rc
local before_exec `"`r(execpath)'"'
local before_version `"`r(version)'"'
if "`pilot_scenario'" == "no_python" {
    if `query_rc' != 111 {
        display as error "This check needs a Stata with no permanent Python setting; python query returned `query_rc'."
        pilot_fail precondition_permanent_python_setting
    }
}
else {
    assert `query_rc' == 0
    assert r(initialized) == 0
}

// ---- nothing_permanent: a new session does not use any private Python ----
if "`pilot_scenario'" == "nothing_permanent" {
    // Stata's own setting, as a new session sees it, points nowhere in the
    // run folder: no earlier session made the private Python permanent.
    assert `"`before_exec'"' != ""
    assert strpos(`"`before_exec'"', `"`pilot_run_dir'/"') != 1
    assert strpos(`"`c(python_exec)'"', `"`pilot_run_dir'/"') != 1
    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

// ---- get_switch: get shows the switch line although it checks quietly ----
if "`pilot_scenario'" == "get_switch" {
    pilot_capture `"`message'"' stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) ///
        key(KEN.POP._T._T._T.PS.A) start(2015) frame(kenya)
    // The download cannot succeed: no connection leaves the computer.
    assert r(rc) != 0
    capture confirm frame kenya
    assert _rc != 0
    pilot_assert_message `"`message'"' `"`switched': `private'"'
    pilot_assert_message `"`message'"' "settings are unchanged, except the switch to stdata360's private Python for this session."
    quietly python query
    assert `"`r(execpath)'"' == `"`private'"'
    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

// ---- other_started: the other Python has started; no switch is possible ----
if "`pilot_scenario'" == "other_started" {
    python: import sys
    pilot_state before
    pilot_capture `"`message'"' stdata360 check
    assert r(rc) == `code_python_other_started'
    pilot_assert_state before
    quietly python query
    assert `"`r(execpath)'"' == `"`before_exec'"'
    pilot_assert_message `"`message'"' "Python has already started in this Stata session"
    pilot_assert_message `"`message'"' `"Found: Python `before_version' at `before_exec'"'
    pilot_assert_message `"`message'"' `"Needed: stdata360's private Python at `private'"'
    pilot_assert_message `"`message'"' "Restart Stata, then type: stdata360 check"
    pilot_assert_message `"`message'"' "Nothing was changed."
    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

// ---- no_private, half_built, no_exec: behave as before, never switch ----
if inlist("`pilot_scenario'", "no_private", "half_built", "no_exec") {
    assert !inlist(substr("`before_version'", 1, 5), "3.11.", "3.12.", "3.13.", "3.14.")
    pilot_state before
    pilot_capture `"`message'"' stdata360 check
    assert r(rc) == `code_python_unsupported'
    pilot_assert_state before
    quietly python query
    assert `"`r(execpath)'"' == `"`before_exec'"'
    assert r(initialized) == 0
    pilot_assert_message `"`message'"' "the Python that Stata uses is outside the supported range"
    pilot_assert_message `"`message'"' "Easiest: type stdata360 setup"
    pilot_assert_message `"`message'"' "Then restart Stata and type stdata360 check."
    pilot_assert_message `"`message'"' "Or set up Python by hand:"
    // The switch line must not appear (C9 for half_built).
    tempname text
    scalar `text' = fileread(`"`message'"')
    assert strpos(`text', "`switched'") == 0
    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

// ---- private_used, already_private, no_python: check passes with the private Python ----
pilot_state before
pilot_capture `"`message'"' stdata360 check
assert r(rc) == 0
assert `"`r(python_exec)'"' == `"`private'"'
assert "`r(pyxcore_version)'" == "`expected_pyxcore'"
assert "`r(warning)'" == ""
assert "`r(switched)'" == cond("`pilot_scenario'" == "already_private", "0", "1")
quietly python query
assert r(initialized) == 1
assert `"`r(execpath)'"' == `"`private'"'
tempname text
scalar `text' = fileread(`"`message'"')
if "`pilot_scenario'" == "already_private" {
    // Already the chosen Python: no switch and no switch line.
    assert strpos(`text', "`switched'") == 0
    pilot_assert_state before
}
else {
    pilot_assert_message `"`message'"' `"`switched': `private'"'
    // The switch is the only change: Python's setting, for this session.
    scalar pilot_state_expected = subinstr(pilot_state_before, ///
        "python_exec=" + `"`before_exec'"' + "|", "python_exec=" + `"`private'"' + "|", 1)
    if "`pilot_scenario'" == "no_python" {
        scalar pilot_state_expected = subinstr(pilot_state_before, ///
            "python_exec=|", "python_exec=" + `"`private'"' + "|", 1)
    }
    pilot_state after
    assert pilot_state_after == pilot_state_expected
}
// A second check does not switch again. "mata clear" first: check must not
// depend on Mata functions, which that command removes.
mata: mata clear
pilot_capture `"`message'"' stdata360 check
assert r(rc) == 0
assert "`r(switched)'" == "0"
scalar `text' = fileread(`"`message'"')
assert strpos(`text', "`switched'") == 0

pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
