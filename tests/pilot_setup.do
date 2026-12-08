// Pilot check: stdata360 setup, run from a net install copy, with a stand-in uv.
// Started by tests/run_pilot_checks.py --case setup-offline, one fresh Stata
// session per scenario. The runner sets the pilot_* locals, the throwaway
// install folder, the session's Python and STDATA360_HOME (pilot_home), always
// inside the run folder. Not meant to be run by hand. No scenario downloads.
//   main            ready, then "already set up"; then check switches to the
//                   private Python; then setup refuses (8370) and changes nothing
//   python_started  Python already started with another Python: ready, restart
//                   note; check then gives 8370
//   uv_unavailable  no uv and the installer cannot be downloaded: 8369 and the
//                   one-line command
//   verify_fails    py-xcore does not load after the install: 8369 with the step
//   unsafe_folder   STDATA360_HOME holds a dollar sign: 8369, nothing created
//   messages        the 8368 message for other systems, and the code itself
version 16
do `"`pilot_tests'/pilot_common.do"'
assert inlist("`pilot_scenario'", "main", "python_started", "uv_unavailable", ///
    "verify_fails", "unsafe_folder", "messages")
assert strpos(`"`c(pwd)'/"', `"`pilot_repository'/"') != 1

// What the test expects, written here independently of the package files.
local code_setup_unavailable 8368
local code_setup_failed 8369
local code_python_other_started 8370
local expected_pyxcore "0.7.0"
local archive "https://github.com/tonyfujs/py-xcore/archive/refs/tags/v0.7.0.zip"
local private `"`pilot_home'/python/bin/python"'
local ready `"`pilot_home'/python/stdata360-ready"'
local log `"`pilot_home'/setup.log"'
local message `"`pilot_work'/message.log"'

// ---- Isolation (R12, C3): STDATA360_HOME is set, inside the run folder, and
// is not the user's real folder. The setup case refuses to run otherwise.
local env_home : environment STDATA360_HOME
local env_user : environment HOME
if `"`env_home'"' == "" pilot_fail stdata360_home_not_set
if "`pilot_scenario'" != "unsafe_folder" {
    if `"`env_home'"' != `"`pilot_home'"' pilot_fail stdata360_home_not_the_session_home
}
if strpos(`"`env_home'"', `"`pilot_run_dir'/"') != 1 pilot_fail stdata360_home_outside_run_folder
if strpos(`"`env_home'"', `"`env_user'/.local/share"') == 1 pilot_fail stdata360_home_is_real

// ---- Install into the empty throwaway folder; setup runs from this copy ----
net install stdata360, from(`"`pilot_source'"')
pilot_assert_installed, plus(`"`pilot_plus'"') nopython
// net install copies no .sh file: the ado-file writes the script itself (F8).
local scripts : dir `"`pilot_plus'/s"' files "*.sh"
assert `"`scripts'"' == ""

// Data and a second frame that setup must leave alone.
quietly set obs 3
generate long pilot_id = _n
frame create pilot_other
frame pilot_other {
    quietly set obs 2
    generate str5 pilot_text = "keep"
}

// ---- messages: the message for other systems, and the code 8368 ----
if "`pilot_scenario'" == "messages" {
    // c(os) cannot be faked, so the private programs, and the Mata
    // functions they use, are copied from the installed ado-file and called
    // directly.
    pilot_installed_programs, ado(`"`pilot_plus'/s/stdata360.ado"') ///
        copy(`"`pilot_work'/programs.do"') mata ///
        names(stdata360_settings stdata360_fail stdata360_private_python ///
        stdata360_guidance stdata360_guidance_easiest)
    pilot_capture `"`message'"' stdata360_guidance setup_unavailable
    assert r(rc) == 0
    pilot_assert_message `"`message'"' "stdata360 setup works on a Mac only, for now."
    pilot_assert_message `"`message'"' "If setup is not available or fails"
    pilot_assert_message `"`message'"' "Install Python 3.11 to 3.14"
    pilot_assert_message `"`message'"' `"uv pip install --python "<full path to python>" 'py-xcore @ `archive''"'
    pilot_assert_message `"`message'"' `"python set exec "<full path to python>""'
    pilot_assert_message `"`message'"' "stdata360 check"
    pilot_assert_message `"`message'"' "stdata360 never changes your permanent Python setting"
    pilot_assert_message `"`message'"' `"installs only into `pilot_home'"'
    foreach failure in setup_unavailable setup_failed python_other_started {
        capture stdata360_fail `failure'
        assert _rc == `code_`failure''
    }
    // The setup form of the 8370 message.
    pilot_capture `"`message'"' stdata360_guidance python_other_started "3.13.13" ///
        `"`private'"' 1 `"`private'"' setup
    pilot_assert_message `"`message'"' "Stata is using stdata360's private Python. Restart Stata, then type stdata360 setup. Nothing was changed."
    program drop stdata360_settings stdata360_fail stdata360_private_python ///
        stdata360_guidance stdata360_guidance_easiest
    mata: mata drop stdata360_home() stdata360_unsafe()
    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

// ---- unsafe_folder: a dollar sign in the folder name is refused ----
if "`pilot_scenario'" == "unsafe_folder" {
    assert strpos(`"`macval(env_home)'"', char(36)) > 0
    pilot_state before
    pilot_capture `"`message'"' stdata360 setup
    assert r(rc) == `code_setup_failed'
    pilot_assert_state before
    pilot_assert_message `"`message'"' "setup cannot use its folder"
    pilot_assert_message `"`message'"' "a dollar sign"
    pilot_assert_message `"`message'"' "Nothing was changed."
    mata: st_local("exists", strofreal(direxists(st_local("env_home"))))
    assert `exists' == 0
    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

quietly python query
assert r(initialized) == 0
assert `"`r(execpath)'"' == `"`pilot_tested_python'"'

// ---- uv_unavailable: no uv, and the installer download fails ----
if "`pilot_scenario'" == "uv_unavailable" {
    pilot_state before
    pilot_capture `"`message'"' stdata360 setup
    assert r(rc) == `code_setup_failed'
    pilot_assert_state before
    pilot_assert_message `"`message'"' "setup could not install uv"
    pilot_assert_message `"`message'"' "curl -LsSf https://astral.sh/uv/install.sh | sh"
    pilot_assert_message `"`message'"' "stdata360 setup"
    pilot_assert_message `"`message'"' `"Details are in the log: `log'"'
    confirm file `"`log'"'
    capture confirm file `"`private'"'
    assert _rc == 601
    quietly python query
    assert r(initialized) == 0
    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

// ---- verify_fails: the installed py-xcore cannot be loaded ----
if "`pilot_scenario'" == "verify_fails" {
    pilot_state before
    pilot_capture `"`message'"' stdata360 setup
    assert r(rc) == `code_setup_failed'
    pilot_assert_state before
    pilot_assert_message `"`message'"' "setup failed while checking that py-xcore `expected_pyxcore' loads"
    pilot_assert_message `"`message'"' `"Details are in the log: `log'"'
    pilot_assert_message `"`message'"' "Type stdata360 setup again to retry"
    capture confirm file `"`ready'"'
    assert _rc == 601
    // A half-built folder is never used: check does not switch to it.
    pilot_capture `"`message'"' stdata360 check
    assert r(rc) == 0
    assert `"`r(python_exec)'"' == `"`pilot_tested_python'"'
    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

// ---- python_started: Python already runs with another Python ----
if "`pilot_scenario'" == "python_started" {
    python: import sys
    pilot_state before
    pilot_capture `"`message'"' stdata360 setup
    assert r(rc) == 0
    assert "`r(status)'" == "ready"
    assert r(restart_needed) == 1
    pilot_assert_state before
    pilot_assert_message `"`message'"' "Python has already started in this Stata session. Restart Stata before stdata360 check or stdata360 get."
    confirm file `"`ready'"'
    // The Python in use is still the tested one: setup never switches.
    quietly python query
    assert `"`r(execpath)'"' == `"`pilot_tested_python'"'
    // check cannot switch now, so it stops with 8370 and says to restart.
    pilot_capture `"`message'"' stdata360 check
    assert r(rc) == `code_python_other_started'
    pilot_assert_message `"`message'"' "Python has already started in this Stata session"
    pilot_assert_message `"`message'"' `"Needed: stdata360's private Python at `private'"'
    pilot_assert_message `"`message'"' "Restart Stata, then type: stdata360 check"
    pilot_assert_message `"`message'"' "Nothing was changed."
    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

// ---- main ----
assert "`pilot_scenario'" == "main"
capture confirm file `"`ready'"'
assert _rc == 601

// 1. A first setup builds the private Python and does not start Python (C4).
pilot_state before
pilot_capture `"`message'"' stdata360 setup
foreach name in rc status home python_exec python_version pyxcore_version log uv restart_needed {
    local got_`name' `"`r(`name')'"'
}
assert `got_rc' == 0
assert "`got_status'" == "ready"
assert `"`got_home'"' == `"`pilot_home'"'
assert `"`got_python_exec'"' == `"`private'"'
assert "`got_pyxcore_version'" == "`expected_pyxcore'"
assert substr("`got_python_version'", 1, 5) == "3.13."
assert `"`got_log'"' == `"`log'"'
assert strpos(`"`got_uv'"', "/bin/uv") > 0
assert `got_restart_needed' == 0
pilot_assert_state before
quietly python query
assert r(initialized) == 0
confirm file `"`ready'"'
confirm file `"`log'"'
mata: st_local("cache", strofreal(direxists(st_local("pilot_home") + "/cache")))
assert `cache' == 0
pilot_assert_message `"`message'"' `"Setting up a private Python for stdata360 in `pilot_home'."'
pilot_assert_message `"`message'"' "about 100 to 200 MB"
pilot_assert_message `"`message'"' "Stata waits until it is done."
pilot_assert_message `"`message'"' "the private Python is ready"
pilot_assert_message `"`message'"' `"at `private'"'
pilot_assert_message `"`message'"' "py-xcore `expected_pyxcore'"
pilot_assert_message `"`message'"' "Next: type stdata360 check"
// The stand-in uv received the planned calls (the script ran from the
// installed copy, with every argument intact).
pilot_assert_message `"`pilot_uv_calls'"' `"uv venv --no-config --managed-python --python 3.13 `pilot_home'/python"'
pilot_assert_message `"`pilot_uv_calls'"' `"uv pip install --no-config --python `private' py-xcore @ `archive'"'

// 2. A second setup reports "already set up" and changes nothing.
quietly checksum `"`ready'"'
local ready_sum = r(checksum)
pilot_capture `"`message'"' stdata360 setup
assert r(rc) == 0
assert "`r(status)'" == "already"
assert r(restart_needed) == 0
quietly checksum `"`ready'"'
assert r(checksum) == `ready_sum'
pilot_assert_message `"`message'"' "already set up. Nothing was changed."
quietly python query
assert r(initialized) == 0

// 3. Setup takes no arguments and no options.
pilot_capture `"`message'"' stdata360 setup now
assert r(rc) == 198
pilot_capture `"`message'"' stdata360 setup, force
assert r(rc) == 198

// 4. check now switches to the private Python, for this session only.
pilot_capture `"`message'"' stdata360 check
assert r(rc) == 0
assert `"`r(python_exec)'"' == `"`private'"'
assert "`r(pyxcore_version)'" == "`expected_pyxcore'"
assert `"`r(pyxcore_url)'"' == `"`archive'"'
pilot_assert_message `"`message'"' `"Using stdata360's private Python for this session: `private'"'
quietly python query
assert r(initialized) == 1
assert `"`r(execpath)'"' == `"`private'"'

// 5. Setup never rebuilds the Python that Stata is using (C10): 8370, and
// the folder's contents and times are unchanged.
python:
import os
from sfi import Macro


def _pilot_folder_state(name):
    """Names, sizes and times of everything in the private Python's folder."""
    top = Macro.getLocal("pilot_home")
    rows = []
    for folder, folders, files in os.walk(top):
        for entry in sorted(folders + files):
            path = os.path.join(folder, entry)
            status = os.lstat(path)
            rows.append(f"{os.path.relpath(path, top)} {status.st_size} {status.st_mtime_ns}")
    Macro.setLocal(name, str(hash("\n".join(sorted(rows)))) + " " + str(len(rows)))
end
python: _pilot_folder_state("folder_before")
pilot_capture `"`message'"' stdata360 setup
assert r(rc) == `code_python_other_started'
python: _pilot_folder_state("folder_after")
assert "`folder_before'" == "`folder_after'"
pilot_assert_message `"`message'"' "Stata is using stdata360's private Python. Restart Stata, then type stdata360 setup. Nothing was changed."

pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
