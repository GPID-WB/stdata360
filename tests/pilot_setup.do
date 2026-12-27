// Pilot check: stdata360 setup, run from a net install copy, with a stand-in uv.
// Started by tests/run_pilot_checks.py --case setup-offline, one fresh Stata
// session per scenario. The runner sets the pilot_* locals, the throwaway
// install folder, the session's Python and STDATA360_HOME (pilot_home), always
// inside the run folder. Not meant to be run by hand. No scenario downloads.
//   main            setup twice, check, then start the private Python in Stata
//                   and verify that setup refuses to rebuild it (8370)
//   python_started  setup and check work while another Python is running
//   uv_unavailable  no uv and the installer cannot be downloaded: 8369 and the
//                   one-line command
//   verify_fails    py-xcore does not load after the install: 8369 with the step
//   unsafe_folder   STDATA360_HOME holds a dollar sign: 8369, nothing created;
//                   the same for each other refused character and for a name
//                   that is not a full path (set from Python in this session)
//   messages        the 8368 message for other systems, and the code itself;
//                   the script the ado-file writes equals stdata360_setup.sh
//   guards          setup refuses a cache or python folder it did not make,
//                   a second setup (lock), another system (8368), a script
//                   that leaves no result, and a failed install; then works
//   compile_fail    setup works without compiled files and retries next time
//   compile_outside setup refuses to compile libraries linked outside its home
//   compile_stop    setup is stopped during compiling, then finishes on retry
version 16
do `"`pilot_tests'/pilot_common.do"'
assert inlist("`pilot_scenario'", "main", "python_started", "uv_unavailable", ///
    "verify_fails", "unsafe_folder", "messages", "guards") | ///
    inlist("`pilot_scenario'", "compile_fail", "compile_outside", "compile_stop")
assert strpos(`"`c(pwd)'/"', `"`pilot_repository'/"') != 1

// What the test expects, written here independently of the package files.
local code_setup_unavailable 8368
local code_setup_failed 8369
local code_python_other_started 8370
local expected_pyxcore "0.9.0"
local constraints "https://github.com/tonyfujs/py-xcore/releases/download/v0.9.0/constraints.txt"
local archive "https://github.com/tonyfujs/py-xcore/archive/refs/tags/v0.9.0.zip"
local private `"`pilot_home'/python/bin/python"'
local ready `"`pilot_home'/python/stdata360-ready"'
local log `"`pilot_home'/setup.log"'
local message `"`pilot_work'/message.log"'
// The chip type in uv's name for it, from Stata's own report.
local uv_machine = cond(strpos("`c(machine_type)'", "Apple Silicon"), "aarch64", "x86_64")
local uv_request "cpython-3.13-macos-`uv_machine'-none"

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
pilot_assert_installed, plus(`"`pilot_plus'"')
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
    // c(os) cannot be faked, so the private programs are copied from the
    // installed ado-file and called directly.
    pilot_installed_programs, ado(`"`pilot_plus'/s/stdata360.ado"') ///
        copy(`"`pilot_work'/programs.do"') ///
        names(stdata360_settings stdata360_fail stdata360_private_python ///
        stdata360_guidance stdata360_guidance_easiest stdata360_text stdata360_setup_script)
    // The script that Stata itself writes equals the reference copy, byte for
    // byte: Stata's own reading of the escaped lines, not a re-implementation.
    stdata360_setup_script `"`pilot_work'/written_setup.sh"'
    assert fileread(`"`pilot_work'/written_setup.sh"') == fileread(`"`pilot_repository'/stdata360_setup.sh"')
    pilot_capture `"`message'"' stdata360_guidance setup_unavailable
    assert r(rc) == 0
    pilot_assert_message `"`message'"' "stdata360 setup works on a Mac only, for now."
    pilot_assert_message `"`message'"' "If setup is not available or fails"
    pilot_assert_message `"`message'"' "Install Python 3.11 to 3.14"
    pilot_assert_message `"`message'"' `"uv pip install --python "<full path to python>" 'py-xcore @ `archive'' -c `constraints'"'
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
    // When the private Python itself, already started, holds another py-xcore
    // (after a new stdata360 needs a new py-xcore), the advice is restart,
    // then setup: setup refuses to rebuild a Python that Stata is using. Two
    // empty files stand in for the private Python; nothing runs them.
    mkdir `"`pilot_home'"'
    mkdir `"`pilot_home'/python"'
    mkdir `"`pilot_home'/python/bin"'
    tempname fh
    foreach file in `"`private'"' `"`ready'"' {
        file open `fh' using `"`file'"', write text replace
        file close `fh'
    }
    pilot_capture `"`message'"' stdata360_guidance pyxcore_untested "3.13.13" ///
        `"`private'"' 1 "0.7.0"
    pilot_assert_message `"`message'"' "Type stdata360 setup to rebuild the private Python."
    pilot_assert_message `"`message'"' "If Stata is running that Python, restart Stata before setup."
    pilot_assert_message `"`message'"' "2. Type stdata360 check."
    tempname text
    scalar `text' = fileread(`"`message'"')
    assert strpos(`text', "uv pip install") == 0
    assert strpos(`text', "Easiest:") == 0
    // Another Python with the wrong py-xcore keeps the usual advice.
    pilot_capture `"`message'"' stdata360_guidance pyxcore_untested "3.13.13" ///
        "/opt/other/bin/python" 1 "0.7.0"
    pilot_assert_message `"`message'"' "Easiest: type stdata360 setup"
    pilot_assert_message `"`message'"' `"uv pip install --python "/opt/other/bin/python" 'py-xcore @ `archive'' -c `constraints'"'
    program drop stdata360_settings stdata360_fail stdata360_private_python ///
        stdata360_guidance stdata360_guidance_easiest stdata360_text stdata360_setup_script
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
    // Each other refused character, and names that are not a full path. The
    // name is set from Python, for this Stata process only, because the
    // runner cannot write these characters into a do-file.
    python: import os; from sfi import Macro; _pilot_base = Macro.getLocal("pilot_work") + "/refused"
    python: _pilot_names = [_pilot_base + "/a" + chr(code) + "b" for code in (34, 96, 92, 10, 13)] + ["relative/stdata", "~/stdata360-pilot-tilde", "./stdata"]
    python: Macro.setLocal("n_names", str(len(_pilot_names)))
    forvalues i = 1/`n_names' {
        python: os.environ["STDATA360_HOME"] = _pilot_names[`i' - 1]
        pilot_capture `"`message'"' stdata360 setup
        assert r(rc) == `code_setup_failed'
        pilot_assert_message `"`message'"' "setup cannot use its folder"
        pilot_assert_message `"`message'"' "or is not a full path (one that starts with /)."
        pilot_assert_message `"`message'"' "Nothing was changed."
    }
    pilot_assert_state before
    // Nothing was created for any of them.
    python: Macro.setLocal("made", str(int(os.path.exists(_pilot_base) or os.path.exists("relative") or os.path.exists("~") or os.path.exists("stdata") or os.path.exists(os.path.expanduser("~/stdata360-pilot-tilde")))))
    assert `made' == 0
    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

// ---- guards: setup deletes only what it made, one setup at a time ----
if "`pilot_scenario'" == "guards" {
    // Settings of this Stata process, changed from Python: the setup script
    // inherits them.
    python: import os; from sfi import Macro
    python: _pilot_setenv = lambda name, value: os.environ.__setitem__(name, value) if value else os.environ.pop(name, None)
    local not_ours "setup failed while starting: its folder holds files that setup did not make."
    tempname fh
    mkdir `"`pilot_home'"'

    // 1. A cache folder setup did not make: refused, kept, nothing deleted.
    mkdir `"`pilot_home'/cache"'
    file open `fh' using `"`pilot_home'/cache/data.csv"', write text replace
    file write `fh' "keep" _n
    file close `fh'
    pilot_capture `"`message'"' stdata360 setup
    assert r(rc) == `code_setup_failed'
    pilot_assert_message `"`message'"' "`not_ours'"
    pilot_assert_message `"`message'"' "Setup deleted nothing."
    pilot_assert_message `"`message'"' "set STDATA360_HOME to a folder used only by stdata360"
    confirm file `"`pilot_home'/cache/data.csv"'
    erase `"`pilot_home'/cache/data.csv"'
    rmdir `"`pilot_home'/cache"'

    // 2. A python folder that holds no Python environment: refused, kept.
    mkdir `"`pilot_home'/python"'
    file open `fh' using `"`pilot_home'/python/analysis.py"', write text replace
    file write `fh' "print(1)" _n
    file close `fh'
    pilot_capture `"`message'"' stdata360 setup
    assert r(rc) == `code_setup_failed'
    pilot_assert_message `"`message'"' "`not_ours'"
    confirm file `"`pilot_home'/python/analysis.py"'
    erase `"`pilot_home'/python/analysis.py"'
    rmdir `"`pilot_home'/python"'

    // 3. Another setup holds the lock: refused, and its lock stays.
    mkdir `"`pilot_home'/setup.lock"'
    pilot_capture `"`message'"' stdata360 setup
    assert r(rc) == `code_setup_failed'
    pilot_assert_message `"`message'"' "another stdata360 setup is running in this folder"
    pilot_assert_message `"`message'"' `"delete the folder `pilot_home'/setup.lock,"'
    mata: st_local("exists", strofreal(direxists(st_local("pilot_home") + "/setup.lock")))
    assert `exists' == 1
    rmdir `"`pilot_home'/setup.lock"'

    // 4. The script finds another system: 8368 and the manual steps.
    mkdir `"`pilot_work'/fake bin"'
    file open `fh' using `"`pilot_work'/fake bin/uname"', write text replace
    file write `fh' "#!/bin/sh" _n "echo Linux" _n
    file close `fh'
    shell chmod +x "`pilot_work'/fake bin/uname"
    python: _pilot_setenv("STDATA360_SETUP_PATH", Macro.getLocal("pilot_work") + "/fake bin:" + Macro.getLocal("pilot_standin") + ":" + Macro.getLocal("pilot_system_path"))
    pilot_capture `"`message'"' stdata360 setup
    assert r(rc) == `code_setup_unavailable'
    pilot_assert_message `"`message'"' "stdata360 setup works on a Mac only, for now."

    // 5. The script cannot run its programs and leaves no result: 8369.
    python: _pilot_setenv("STDATA360_SETUP_PATH", "/nonexistent")
    pilot_capture `"`message'"' stdata360 setup
    assert r(rc) == `code_setup_failed'
    pilot_assert_message `"`message'"' "setup did not finish: its script left no result."

    // 6. The install step fails: 8369 names the step, and no ready file.
    python: _pilot_setenv("STDATA360_SETUP_PATH", Macro.getLocal("pilot_standin") + ":" + Macro.getLocal("pilot_system_path"))
    python: _pilot_setenv("STANDIN_MODE", "pip_fail")
    pilot_capture `"`message'"' stdata360 setup
    assert r(rc) == `code_setup_failed'
    pilot_assert_message `"`message'"' "setup failed while installing py-xcore `expected_pyxcore'."
    pilot_assert_message `"`message'"' "Type stdata360 setup again to retry"
    capture confirm file `"`ready'"'
    assert _rc == 601

    // 7. With nothing in the way, setup works, and leaves no lock or cache.
    python: _pilot_setenv("STANDIN_MODE", "")
    pilot_capture `"`message'"' stdata360 setup
    assert r(rc) == 0
    assert "`r(status)'" == "ready"
    assert "`r(restart_needed)'" == ""
    confirm file `"`ready'"'
    foreach folder in setup.lock cache {
        mata: st_local("exists", strofreal(direxists(st_local("pilot_home") + "/`folder'")))
        assert `exists' == 0
    }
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
    assert "`r(restart_needed)'" == ""
    pilot_assert_state before
    pilot_assert_message `"`message'"' "Next, type stdata360 check."
    confirm file `"`ready'"'
    // The Python in use is still the tested one: setup never switches.
    quietly python query
    assert `"`r(execpath)'"' == `"`pilot_tested_python'"'
    pilot_capture `"`message'"' stdata360 check
    assert r(rc) == 0
    assert `"`r(python_exec)'"' == `"`private'"'
    pilot_assert_state before
    quietly python query
    assert r(initialized) == 1
    assert `"`r(execpath)'"' == `"`pilot_tested_python'"'
    pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
    exit
}

if strpos("`pilot_scenario'", "compile_") == 1 {
    pilot_capture `"`message'"' stdata360 setup
    assert r(rc) == 0
    assert "`r(status)'" == "ready"
    pilot_assert_message `"`message'"' "stdata360 works as usual. Setup could not prepare the faster start. See the log below."
    pilot_assert_message `"`message'"' `"Log: `log'"'
    tempname text
    scalar `text' = fileread(`"`message'"')
    if "`pilot_scenario'" == "compile_outside" {
        assert strpos(`text', "Preparing files so stdata360 starts faster.") == 0
    }
    else {
        pilot_assert_message `"`message'"' "Preparing files so stdata360 starts faster."
    }
    if "`pilot_scenario'" == "compile_stop" {
        pilot_assert_message `"`log'"' "Setup interrupted."
    }
    // Both a failed compile and a killed setup leave a usable old ready file.
    scalar `text' = fileread(`"`ready'"')
    assert strpos(`text', "compiled=") == 0
    assert strpos(`text', "pyxcore_constraints=`constraints'") > 0
    pilot_capture `"`message'"' stdata360 check
    assert r(rc) == 0
    assert `"`r(python_exec)'"' == `"`private'"'
    if "`pilot_scenario'" == "compile_outside" {
        pilot_assert_message `"`log'"' "No files compiled:"
        pilot_assert_message `"`log'"' "is outside"
        // The second attempt still cannot compile the linked libraries.
        pilot_capture `"`message'"' stdata360 setup
        assert r(rc) == 0 & "`r(status)'" == "already"
        pilot_assert_message `"`message'"' "Setup could not prepare the faster start."
        assert strpos(fileread(`"`message'"'), "Nothing was changed") == 0
    }
    else {
        if "`pilot_scenario'" == "compile_fail" {
            rmdir `"`pilot_home'/python/lib/python3.13/site-packages/py_xcore/__pycache__/__init__.cpython-313.pyc"'
        }
        pilot_capture `"`message'"' stdata360 setup
        assert r(rc) == 0
        assert "`r(status)'" == "already"
        pilot_assert_message `"`message'"' "Preparing files so stdata360 starts faster."
        pilot_assert_message `"`message'"' "stdata360 now starts faster."
        scalar `text' = fileread(`"`message'"')
        assert strpos(`text', "Nothing was changed") == 0
        pilot_assert_message `"`ready'"' "compiled=checked-hash"
    }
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
assert "`got_restart_needed'" == ""
pilot_assert_state before
quietly python query
assert r(initialized) == 0
confirm file `"`ready'"'
confirm file `"`log'"'
pilot_assert_message `"`ready'"' "compiled=checked-hash"
mata: st_local("cache", strofreal(direxists(st_local("pilot_home") + "/cache")))
assert `cache' == 0
pilot_assert_message `"`message'"' `"Setting up a private Python for stdata360 in `pilot_home'."'
pilot_assert_message `"`message'"' "about 100 to 200 MB"
pilot_assert_message `"`message'"' "Stata waits until it is done."
pilot_assert_message `"`message'"' "Preparing files so stdata360 starts faster."
pilot_assert_message `"`message'"' "the private Python is ready"
pilot_assert_message `"`message'"' `"at `private'"'
pilot_assert_message `"`message'"' "py-xcore `expected_pyxcore'"
pilot_assert_message `"`message'"' "Next, type stdata360 check."
// Setup needs no restart.
tempname text
scalar `text' = fileread(`"`message'"')
assert strpos(lower(`text'), "restart") == 0
// The stand-in uv received the planned calls (the script ran from the
// installed copy, with every argument intact).
pilot_assert_message `"`pilot_uv_calls'"' `"uv venv --no-config --managed-python --python `uv_request' `pilot_home'/python"'
pilot_assert_message `"`pilot_uv_calls'"' `"uv pip install --no-config --python `private' py-xcore @ `archive' -c `constraints'"'

// 2. A second setup reports "already set up" and changes nothing. A marker
// file in the private Python would be gone after a rebuild, and the stand-in
// uv is asked to build exactly once.
tempname fh text
file open `fh' using `"`pilot_home'/python/pilot-marker"', write text replace
file close `fh'
quietly checksum `"`ready'"'
local ready_sum = r(checksum)
pilot_setup_snapshot `"`pilot_home'"' `"`pilot_work'/before.txt"'
pilot_capture `"`message'"' stdata360 setup
assert r(rc) == 0
assert "`r(status)'" == "already"
confirm file `"`pilot_home'/python/pilot-marker"'
scalar `text' = fileread(`"`pilot_uv_calls'"')
local venv_call "uv venv --no-config"
assert (strlen(`text') - strlen(subinstr(`text', "`venv_call'", "", .))) / strlen("`venv_call'") == 1
assert "`r(restart_needed)'" == ""
quietly checksum `"`ready'"'
assert r(checksum) == `ready_sum'
pilot_setup_snapshot `"`pilot_home'"' `"`pilot_work'/after.txt"'
assert fileread(`"`pilot_work'/before.txt"') == fileread(`"`pilot_work'/after.txt"')
pilot_assert_message `"`message'"' "already set up. Nothing was changed."
scalar `text' = fileread(`"`message'"')
assert strpos(`text', "Preparing files so stdata360 starts faster.") == 0
quietly python query
assert r(initialized) == 0

// 3. Setup takes no arguments and no options.
pilot_capture `"`message'"' stdata360 setup now
assert r(rc) == 198
pilot_capture `"`message'"' stdata360 setup, force
assert r(rc) == 198

// 4. check uses the private Python while leaving Stata alone.
pilot_capture `"`message'"' stdata360 check
assert r(rc) == 0
assert `"`r(python_exec)'"' == `"`private'"'
assert "`r(pyxcore_version)'" == "`expected_pyxcore'"
assert `"`r(pyxcore_url)'"' == `"`archive'"'
pilot_assert_message `"`message'"' `"at `private'"'
quietly python query
assert r(initialized) == 0
assert `"`r(execpath)'"' == `"`pilot_tested_python'"'

// Start it explicitly, only in this session, to exercise setup's safety check.
python set exec `"`private'"'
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
