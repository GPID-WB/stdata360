// Run check with or without a usable private Python. Stata's own Python
// stays as it was, whether already running, available, or absent.
version 16
do `"`pilot_tests'/pilot_common.do"'
assert inlist("`pilot_scenario'", "private_used", "other_started", "no_private", ///
    "half_built", "already_private", "no_python", "nothing_permanent", "failed_get") ///
    | inlist("`pilot_scenario'", "no_exec", "default_home", "manual", "tilde")
assert strpos(`"`c(pwd)'/"', `"`pilot_repository'/"') != 1

// What the test expects, written here independently of the package files.
local code_python_unsupported 8362
local expected_pyxcore "0.9.0"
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
pilot_assert_installed, plus(`"`pilot_plus'"')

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
    "already_private", "no_python", "failed_get", "default_home", "tilde", "half_built")
local has_ready = inlist("`pilot_scenario'", "private_used", "other_started", ///
    "already_private", "no_python", "failed_get", "default_home", "tilde", "no_exec")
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

if "`pilot_scenario'" == "failed_get" {
    pilot_state before
    pilot_child service_unavailable
    pilot_capture `"`message'"' stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) ///
        key(KEN.POP._T._T._T.PS.A) start(2015) frame(kenya)
    assert r(rc) == 8366
    confirm new frame kenya
    pilot_assert_message `"`message'"' "Your data, frames and settings are unchanged."
    pilot_assert_message `"`message'"' "status 503"
    pilot_assert_state before
    quietly python query
    assert r(initialized) == 0
    assert `"`r(execpath)'"' == `"`before_exec'"'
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
    pilot_assert_message `"`message'"' "Then type stdata360 check."
    pilot_assert_message `"`message'"' "Or set up Python by hand:"
    // The switch line must not appear (C9 for half_built).
    tempname text
    scalar `text' = fileread(`"`message'"')
    assert strpos(`text', "`switched'") == 0
    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

if "`pilot_scenario'" == "tilde" {
    adopath ++ "~/plus/py"
    findfile stdata360_handoff.py
    assert substr(`"`r(fn)'"', 1, 2) == "~/"
}
local started = "`pilot_scenario'" == "other_started"
if `started' {
    python: import sys
}
local selected `"`private'"'
if "`pilot_scenario'" == "manual" local selected `"`pilot_tested_python'"'
pilot_state before
tempname text
// Repeat after removing all Mata objects. No object may survive either call.
forvalues attempt = 1/2 {
    mata: mata clear
    if !inlist("`pilot_scenario'", "already_private", "manual") pilot_child check
    pilot_capture `"`message'"' stdata360 check
    assert r(rc) == 0
    assert `"`r(python_exec)'"' == `"`selected'"'
    assert "`r(pyxcore_version)'" == "`expected_pyxcore'"
    assert "`r(warning)'" == "" & "`r(switched)'" == ""
    scalar `text' = fileread(`"`message'"')
    assert strpos(`text', "`switched'") == 0
    pilot_assert_state before
    capture python query
    assert _rc == `query_rc'
    if !`query_rc' {
        assert r(initialized) == `started'
        assert `"`r(execpath)'"' == `"`before_exec'"'
    }
    pilot_assert_mata_empty
}

pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
