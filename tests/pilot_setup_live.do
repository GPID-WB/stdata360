// Pilot check: the real stdata360 setup, then its use in new sessions.
// Started by tests/run_pilot_checks.py --case setup-live --live. All three
// sessions share one STDATA360_HOME (pilot_home) inside the run folder, and no
// session chooses a Python: none types python set exec. Not meant to be run by
// hand. The first session downloads uv's Python 3.13 and py-xcore 0.9.0 (and
// uv itself, if no usable uv is found); the second makes one request to the
// Data360 test service, through py-xcore.
//   setup  the real setup: ready, Python not started
//   use    a new session: get, then check, use the private Python by themselves
//   check  the same check without a request to Data360
//   again  a new session: setup reports "already set up" and changes nothing
// The session "installer" runs the scenario setup in a folder of its own with
// no uv to be found (pilot_expect_uv is "installed"): setup installs uv into
// that folder with uv's installer, and uses it.
version 16
do `"`pilot_tests'/pilot_common.do"'
assert inlist("`pilot_scenario'", "setup", "use", "check", "again")
assert strpos(`"`c(pwd)'/"', `"`pilot_repository'/"') != 1

// What the test expects, written here independently of the package files.
local expected_pyxcore "0.9.0"
local constraints "https://github.com/tonyfujs/py-xcore/releases/download/v0.9.0/constraints.txt"
local archive "https://github.com/tonyfujs/py-xcore/archive/refs/tags/v0.9.0.zip"
local private `"`pilot_home'/python/bin/python"'
local ready `"`pilot_home'/python/stdata360-ready"'
local kenya agency(WB.DEC) dataflow(DF_WDI_POPULATION) key(KEN.POP._T._T._T.PS.A) start(2015)
local message `"`pilot_work'/message.log"'

local env_home : environment STDATA360_HOME
local env_user : environment HOME
assert `"`env_home'"' == `"`pilot_home'"'
assert strpos(`"`env_home'"', `"`pilot_run_dir'/"') == 1
assert strpos(`"`env_home'"', `"`env_user'/.local/share"') != 1

net install stdata360, from(`"`pilot_source'"')
pilot_assert_installed, plus(`"`pilot_plus'"')
quietly python query
assert r(initialized) == 0
local default_exec `"`r(execpath)'"'
assert `"`default_exec'"' != `"`private'"'

if "`pilot_scenario'" == "setup" {
    capture confirm file `"`ready'"'
    assert _rc == 601
    pilot_capture `"`message'"' stdata360 setup
    assert r(rc) == 0
    assert "`r(status)'" == "ready"
    assert `"`r(python_exec)'"' == `"`private'"'
    assert "`r(pyxcore_version)'" == "`expected_pyxcore'"
    assert substr("`r(python_version)'", 1, 5) == "3.13."
    assert "`r(restart_needed)'" == ""
    pilot_assert_message `"`message'"' "Preparing files so stdata360 starts faster."
    display as text `"uv used: `r(uv)'"'
    if "`pilot_expect_uv'" == "installed" {
        assert `"`r(uv)'"' == `"`pilot_home'/uv/uv"'
        confirm file `"`pilot_home'/uv/uv"'
        capture confirm file `"`pilot_home'/uv-installer.sh"'
        assert _rc == 601
    }
    // A marker in the private Python: "again" checks that it was not rebuilt.
    tempname fh
    file open `fh' using `"`pilot_home'/python/pilot-marker"', write text replace
    file close `fh'
    confirm file `"`ready'"'
    pilot_assert_message `"`ready'"' "pyxcore_constraints=`constraints'"
    pilot_assert_message `"`ready'"' "compiled=checked-hash"
    mata: st_local("cache", strofreal(direxists(st_local("pilot_home") + "/cache")))
    assert `cache' == 0
    // Setup never starts Python and never changes Stata's Python setting.
    quietly python query
    assert r(initialized) == 0
    assert `"`r(execpath)'"' == `"`default_exec'"'
    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

if "`pilot_scenario'" == "use" {
    confirm file `"`ready'"'
    // get first, without selecting or starting Stata's own Python.
    pilot_capture `"`message'"' stdata360 get, `kenya' frame(kenya)
    assert r(rc) == 0
    local rows = r(N)
    assert `rows' > 0
    assert "`r(pyxcore_version)'" == "`expected_pyxcore'"
    quietly python query
    assert r(initialized) == 0
    assert `"`r(execpath)'"' == `"`default_exec'"'
    pilot_assert_message `"`message'"' "frame kenya created"
    frame kenya {
        confirm numeric variable TIME_PERIOD OBS_VALUE
        assert _N == `rows'
    }
}

if inlist("`pilot_scenario'", "use", "check") {
    pilot_capture `"`message'"' stdata360 check
    assert r(rc) == 0
    assert `"`r(python_exec)'"' == `"`private'"'
    assert `"`r(pyxcore_url)'"' == `"`archive'"'
    assert "`r(warning)'" == ""
    assert substr("`r(python_version)'", 1, 5) == "3.13."
    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

// again
quietly checksum `"`ready'"'
local ready_sum = r(checksum)
pilot_setup_snapshot `"`pilot_home'"' `"`pilot_work'/before.txt"'
pilot_capture `"`message'"' stdata360 setup
assert r(rc) == 0
assert "`r(status)'" == "already"
pilot_assert_message `"`message'"' "already set up. Nothing was changed."
quietly checksum `"`ready'"'
assert r(checksum) == `ready_sum'
pilot_setup_snapshot `"`pilot_home'"' `"`pilot_work'/after.txt"'
assert fileread(`"`pilot_work'/before.txt"') == fileread(`"`pilot_work'/after.txt"')
confirm file `"`pilot_home'/python/pilot-marker"'
quietly python query
assert r(initialized) == 0
pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
