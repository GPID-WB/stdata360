*! version 0.3.0  23dec2026
// stdata360: download World Bank Data360 data into Stata (pilot).
//
// Only the Python library py-xcore contacts Data360. This file owns the
// command's options, the setup messages and the return codes. It never
// changes the user's permanent Python setting. stdata360 setup (Mac) installs
// a private Python with py-xcore into stdata360's own folder and nowhere else;
// check and get then switch to that Python for the session only.
//
// Layout of this file:
//   1. stdata360               the command: sends each subcommand to its program
//   2. stdata360_settings      the pilot placeholders, all in one place
//   3. stdata360_fail          the return codes of planned failures, all in one place
//   4. stdata360_check         the setup check, with the switch to the private Python
//   5. stdata360_setup         the private Python (Mac)
//   6. stdata360_guidance      the setup messages
//   7. stdata360_get           the download into a new frame
//   8. small helpers           version numbers, where the private Python is
//   9. stdata360_setup_script  the setup script, written to a file at run time

* ---- 1. The command ----------------------------------------------------------

program define stdata360, rclass
    version 16
    // macval() passes the user's text on as it is. Without it, Stata would
    // expand macro text inside an option value a second time, here.
    gettoken subcommand rest : 0, parse(" ,")
    if `"`macval(subcommand)'"' == "check" {
        stdata360_check `macval(rest)'
    }
    else if `"`macval(subcommand)'"' == "get" {
        stdata360_get `macval(rest)'
    }
    else if `"`macval(subcommand)'"' == "setup" {
        stdata360_setup `macval(rest)'
    }
    else if `"`macval(subcommand)'"' == "" {
        display as error "stdata360: type {stata stdata360 setup}, {stata stdata360 check} or {cmd:stdata360 get}."
        exit 198
    }
    else {
        display as error `"stdata360: "`macval(subcommand)'" is not a subcommand. Type {stata stdata360 setup}, {stata stdata360 check} or {cmd:stdata360 get}."'
        exit 198
    }
    return add
end

* ---- 2. Pilot placeholders ---------------------------------------------------
// Values that open decisions will replace. Change them here and nowhere else.

program define stdata360_settings, rclass
    version 16
    // Version of this command. The same number must appear in the *! line at
    // the top of this file, in HANDOFF_VERSION in stdata360_handoff.py, in the
    // *! line of stdata360.sthlp and in the description in stdata360.pkg.
    // A unit test checks all four. Change it whenever either this file or
    // stdata360_handoff.py changes: the setup check compares only the number.
    return local version "0.3.0"
    // Placeholder: installable Python release. The tested py-xcore for now:
    // release 0.9.0, installed from its release-tag zip. An install from the
    // zip records the zip's address; an install from git records the commit.
    // The check accepts either.
    return local pyxcore_version "0.9.0"
    return local pyxcore_commit "0c43e68c18578df5fde3b866a4aa9dc46110d86b"
    return local pyxcore_archive "https://github.com/tonyfujs/py-xcore/archive/refs/tags/v0.9.0.zip"
    return local pyxcore_constraints "https://github.com/tonyfujs/py-xcore/releases/download/v0.9.0/constraints.txt"
    return local pyxcore_source "https://github.com/tonyfujs/py-xcore"
    // Placeholder: service settings. The Data360 test service only for now.
    return local endpoint "https://idpms-qa.worldbank.org/disseminate/sdmx"
    // stdata360's own supported Python range, and the one tested version.
    // py-xcore 0.9.0 also installs on Python 3.14; on 3.15 one of its
    // libraries (pyarrow) does not install yet.
    return local python_min "3.11"
    return local python_max "3.14"
    return local python_tested "3.13"
    // stdata360 setup (Mac): the Python version it installs, its folder
    // (inside the user's home folder, unless STDATA360_HOME is set), the
    // official uv installer, and the file that marks a complete private
    // Python. The ready file is written last, so a half-built folder has none.
    return local private_python "3.13"
    return local home_default ".local/share/stdata360"
    return local uv_installer "https://astral.sh/uv/install.sh"
    // Fixed name: the setup script (stdata360_setup.sh and its copy below)
    // and the tests repeat it. Change it in all of them, or not at all.
    return local ready_file "stdata360-ready"
    // Is this a Mac? Stata opened from the Dock says c(os) is MacOSX; Stata
    // started in a terminal or in batch mode says Unix, and its machine type
    // starts with Mac.
    return scalar mac = ("`c(os)'" == "MacOSX" | substr("`c(machine_type)'", 1, 3) == "Mac")
end

* ---- 3. Return codes of planned failures -------------------------------------
// One own code per planned failure. None of them is a code Stata itself uses.
// A syntax error keeps Stata's code 198 and an existing frame keeps code 110.
// Use: stdata360_fail <identifier>, after the message has been shown.

program define stdata360_fail
    version 16
    args failure
    local python_unavailable  8361
    local python_unsupported  8362
    local handoff_unavailable 8363
    local pyxcore_missing     8364
    local pyxcore_untested    8365
    local download_failed     8366
    local transfer_failed     8367
    local setup_unavailable   8368
    local setup_failed        8369
    local python_other_started 8370
    local request_refused     8371
    local no_data             8372
    if "``failure''" == "" {
        display as error "stdata360: no return code is defined for `failure'."
        exit 197
    }
    exit ``failure''
end

* ---- 4. stdata360 check ------------------------------------------------------
// Reports the setup or says exactly what to fix. Contacts no service.
// The guidance is shown as error text, so it also shows when another
// subcommand runs this check quietly.
// When stdata360 setup has made a complete private Python (its ready file
// exists) and Python has not started yet, the check first switches Stata to
// that Python, for this session only (never "permanently").

program define stdata360_check, rclass
    version 16
    if `"`macval(0)'"' != "" {
        display as error "{cmd:stdata360 check} takes no arguments and no options."
        exit 198
    }
    stdata360_settings
    foreach name in version pyxcore_version pyxcore_commit pyxcore_archive ///
        endpoint python_min python_max python_tested {
        local `name' `"`r(`name')'"'
    }

    // Switch to stdata360's private Python, if setup made a complete one.
    // Stata can switch only before Python starts, so this comes first.
    stdata360_private_python
    local private `"`r(exec)'"'
    local switched 0
    if `"`private'"' != "" {
        capture python query
        local query_rc = _rc
        local started 0
        local current
        if `query_rc' == 0 {
            local started = r(initialized)
            local current `"`r(execpath)'"'
            local current_version `"`r(version)'"'
        }
        if inlist(`query_rc', 0, 111) & `"`current'"' != `"`private'"' {
            if `started' {
                stdata360_guidance python_other_started `"`current_version'"' ///
                    `"`current'"' 1 `"`private'"' check
                stdata360_fail python_other_started
            }
            python set exec `"`private'"'
            local switched 1
            // get runs this check quietly and shows this line itself, from
            // r(switched): noisily cannot undo a caller's quietly.
            display as text `"Using stdata360's private Python for this session: `private'"'
        }
    }

    // Does Stata find a Python? Code 111 means it finds none.
    capture python query
    local query_rc = _rc
    local python_version `"`r(version)'"'
    local python_exec `"`r(execpath)'"'
    local python_started = r(initialized)
    if `query_rc' == 111 {
        stdata360_guidance python_unavailable
        stdata360_fail python_unavailable
    }
    if `query_rc' {
        // Not a planned failure: show Stata's own message and code.
        quietly python query
    }

    // Is that Python in the supported range? Read before Python starts, so
    // the user can still switch Python in this session.
    stdata360_version_number `python_version'
    local found = r(number)
    stdata360_version_number `python_min'
    local lowest = r(number)
    stdata360_version_number `python_max'
    local highest = r(number)
    if missing(`found') | `found' < `lowest' | `found' > `highest' {
        stdata360_guidance python_unsupported `"`python_version'"' ///
            `"`python_exec'"' `python_started'
        stdata360_fail python_unsupported
    }

    // Start Python and load the package's own Python file. Refreshing the file
    // cache lets a Python that started before the install find the file.
    python: import importlib; importlib.invalidate_caches()
    capture noisily python: import stdata360_handoff
    if _rc {
        stdata360_guidance handoff_unavailable `"`python_version'"' ///
            `"`python_exec'"' 1
        stdata360_fail handoff_unavailable
    }
    python: import sfi, stdata360_handoff; sfi.Macro.setLocal("handoff_version", str(getattr(stdata360_handoff, "HANDOFF_VERSION", "")))
    if "`handoff_version'" != "`version'" {
        stdata360_guidance handoff_unavailable `"`python_version'"' ///
            `"`python_exec'"' 1 `"`handoff_version'"'
        stdata360_fail handoff_unavailable
    }

    // Ask the handoff which py-xcore is installed. It reads the four
    // tested_* locals and python_version, and writes the locals used below.
    local tested_python `python_tested'
    local tested_pyxcore_version `pyxcore_version'
    local tested_pyxcore_commit `pyxcore_commit'
    local tested_pyxcore_archive `"`pyxcore_archive'"'
    python: import stdata360_handoff; stdata360_handoff.report_setup()
    if "`handoff_failure'" == "pyxcore_missing" {
        stdata360_guidance pyxcore_missing `"`python_version'"' ///
            `"`python_exec'"' 1 `"`handoff_detail'"'
        stdata360_fail pyxcore_missing
    }
    if "`handoff_failure'" == "pyxcore_untested" {
        stdata360_guidance pyxcore_untested `"`python_version'"' ///
            `"`python_exec'"' 1 `"`pyxcore_version'"'
        stdata360_fail pyxcore_untested
    }
    if "`handoff_failure'" != "" {
        stdata360_fail `handoff_failure'
    }

    // Report. From here on pyxcore_version, pyxcore_commit and pyxcore_url
    // are the installed ones, written by the handoff.
    display as text "stdata360 check (pilot version `version')"
    display as text "  Stata `c(stata_version)'"
    display as text `"  Python `python_version' at `python_exec'"'
    if `"`pyxcore_url'"' != "" {
        display as text `"  py-xcore `pyxcore_version' from `pyxcore_url'"'
    }
    else if "`pyxcore_commit'" != "" {
        display as text "  py-xcore `pyxcore_version', commit `pyxcore_commit'"
    }
    else {
        display as text "  py-xcore `pyxcore_version', source not recorded"
    }
    display as text "  Service: `endpoint'"
    display as text "           (Data360 test service; this check does not contact it)"
    if "`handoff_warning'" == "source_unknown" {
        display as text "  Warning: this py-xcore installation does not record where it comes from."
    }
    if "`handoff_warning'" == "source_differs" {
        display as text "  Warning: this py-xcore comes from another source than the tested one."
    }
    if "`handoff_warning'" != "" {
        display as text `"           The tested source is `tested_pyxcore_archive'"'
        display as text "           (commit `tested_pyxcore_commit')."
    }
    if "`handoff_note'" == "python_untested" {
        display as text "  Note: Python `python_version' is in the supported range, but only Python `python_tested' has been tested."
    }
    display as text "  The setup is ready."

    return local switched "`switched'"
    return local note "`handoff_note'"
    return local warning "`handoff_warning'"
    return local endpoint "`endpoint'"
    return local pyxcore_url `"`pyxcore_url'"'
    return local pyxcore_commit "`pyxcore_commit'"
    return local pyxcore_version "`pyxcore_version'"
    return local python_exec `"`python_exec'"'
    return local python_version "`python_version'"
    return local stata_version "`c(stata_version)'"
    return local version "`version'"
end

* ---- 5. stdata360 setup -------------------------------------------------------
// Makes a private Python with the tested py-xcore in stdata360's own folder
// (Mac only): <home>/python, with Python itself in <home>/pythons. <home> is
// ~/.local/share/stdata360, or $STDATA360_HOME when that is set (tests).
// The shell steps run in a script that section 9 writes to a temporary file.
// Stata's shell command reports no exit status, so the script's only result
// is a status file that this program reads. All values reach the script as
// quoted arguments, so the shell line holds no dollar sign (Stata would read
// it as a global macro). This program never starts Python: the only Python
// command it runs is python query.

program define stdata360_setup, rclass
    version 16
    if `"`macval(0)'"' != "" {
        display as error "{cmd:stdata360 setup} takes no arguments and no options."
        exit 198
    }
    stdata360_settings
    foreach name in private_python pyxcore_archive pyxcore_version uv_installer pyxcore_constraints {
        local `name' `"`r(`name')'"'
    }
    if !`r(mac)' {
        stdata360_guidance setup_unavailable
        stdata360_fail setup_unavailable
    }

    // The folder. Refuse characters that the shell line cannot carry safely.
    // The unsafe test comes before the name is used in any Stata line.
    stdata360_private_python
    if "`r(unsafe)'" == "1" {
        display as error "stdata360: setup cannot use its folder, because the folder's name holds a"
        display as error "  double quote, a dollar sign, a backtick, a backslash or a line break,"
        display as error "  or is not a full path (one that starts with /)."
        display as error "  The folder is ~/.local/share/stdata360, or STDATA360_HOME when that is set."
        display as error "  Nothing was changed."
        stdata360_fail setup_failed
    }
    local home `"`r(home)'"'
    local private_path `"`r(path)'"'
    if `"`home'"' == "" {
        display as error "stdata360: setup cannot find your home folder (the HOME setting is empty)."
        display as error "  Nothing was changed."
        stdata360_fail setup_failed
    }
    local log `"`home'/setup.log"'

    // Is Python running already? python query does not start it.
    capture python query
    local started 0
    if _rc == 0 {
        local started = r(initialized)
        local current `"`r(execpath)'"'
        local current_version `"`r(version)'"'
    }
    // Any Python inside setup's folder counts, whatever its spelling there.
    if `started' & (`"`current'"' == `"`private_path'"' | strpos(`"`current'"', `"`home'/"') == 1) {
        stdata360_guidance python_other_started `"`current_version'"' ///
            `"`current'"' 1 `"`private_path'"' setup
        stdata360_fail python_other_started
    }

    // Write the script to a temporary file.
    tempfile script status
    capture stdata360_setup_script `"`script'"'
    if _rc {
        display as error "stdata360: setup could not write its script to a temporary file:"
        display as error `"  `script'"'
        display as error "  Nothing was changed."
        stdata360_fail setup_failed
    }

    display as text `"Setting up a private Python for stdata360 in `home'."'
    display as text "The first time, this downloads about 100 to 200 MB and can take a few minutes."
    display as text "Stata waits until it is done."
    shell /bin/sh "`script'" "`status'" "`home'" "`private_python'" "`pyxcore_archive'" "`pyxcore_version'" "`uv_installer'" "`pyxcore_constraints'"

    // Read the status file: key=value lines.
    foreach key in status step uv python_exec python_version pyxcore_version {
        local s_`key'
    }
    capture confirm file `"`status'"'
    if _rc {
        display as error "stdata360: setup did not finish: its script left no result."
        display as error `"  The log, if any, is `log'"'
        stdata360_fail setup_failed
    }
    tempname fh
    file open `fh' using `"`status'"', read text
    file read `fh' line
    while r(eof) == 0 {
        local equals = strpos(`"`macval(line)'"', "=")
        if `equals' > 1 {
            local key = substr(`"`macval(line)'"', 1, `equals' - 1)
            if inlist("`key'", "status", "step", "uv", "python_exec", ///
                "python_version", "pyxcore_version") {
                local s_`key' = substr(`"`macval(line)'"', `equals' + 1, .)
            }
        }
        file read `fh' line
    }
    file close `fh'

    if inlist("`s_status'", "ready", "already") {
        if "`s_status'" == "ready" {
            display as text "stdata360 setup: the private Python is ready."
        }
        else {
            display as text "stdata360 setup: already set up. Nothing was changed."
        }
        display as text `"  Python `s_python_version' at `s_python_exec'"'
        display as text "  py-xcore `s_pyxcore_version'"
        display as text `"  Log: `log'"'
        // Always a restart before the check: the same steps every time. It is
        // required only when Python had already started (r(restart_needed)).
        display as text "  Next: restart Stata, then type {cmd:stdata360 check}"
        if `started' {
            display as text "  The restart is required: Python has already started in this Stata session."
        }
        return scalar restart_needed = `started'
        return local uv `"`s_uv'"'
        return local log `"`log'"'
        return local pyxcore_version "`s_pyxcore_version'"
        return local python_version "`s_python_version'"
        return local python_exec `"`s_python_exec'"'
        return local home `"`home'"'
        return local status "`s_status'"
        exit
    }
    if "`s_status'" == "unsupported_system" {
        stdata360_guidance setup_unavailable
        stdata360_fail setup_unavailable
    }
    if "`s_status'" == "uv_unavailable" {
        display as error "stdata360: setup could not install uv, the tool that installs Python."
        display as error "  What to do:"
        display as error "    1. In Terminal, not in Stata, type this one line:"
        display as error `"           {cmd:curl -LsSf `uv_installer' | sh}"'
        display as error "       This is uv's standard installer. It puts uv in its usual place and"
        display as error "       may add a line to your Terminal startup file; setup itself does not."
        display as error "    2. Then type in Stata:"
        display as error "           {stata stdata360 setup}"
        display as error `"  Details are in the log: `log'"'
    }
    else if "`s_status'" == "failed" {
        local step_python   "making the Python environment"
        local step_pyxcore  "installing py-xcore `pyxcore_version'"
        local step_verify   "checking that py-xcore `pyxcore_version' loads"
        local step_ready    "writing the ready file"
        local step_folder   "creating the folder"
        local step_log      "writing the log"
        local step_arguments "reading its arguments"
        local step_cache    "creating its download folder"
        local step_busy     "starting: another stdata360 setup is running in this folder"
        local step_not_ours "starting: its folder holds files that setup did not make"
        local what "`step_`s_step''"
        if "`what'" == "" local what "step `s_step'"
        display as error "stdata360: setup failed while `what'."
        if "`s_step'" == "busy" {
            display as error `"  If no other setup is running, delete the folder `home'/setup.lock,"'
            display as error "  then type {stata stdata360 setup} again."
        }
        if "`s_step'" == "not_ours" {
            display as error `"  `home'/python or `home'/cache is not setup's own. Setup deleted nothing."'
            display as error "  Move those files, or set STDATA360_HOME to a folder used only by stdata360."
        }
        if inlist("`s_step'", "folder", "log", "arguments") {
            display as error `"  No log could be written in `home'."'
        }
        else {
            display as error `"  Details are in the log: `log'"'
        }
        if !inlist("`s_step'", "busy", "not_ours") {
            display as error "  Type {stata stdata360 setup} again to retry. It starts over and builds the"
            display as error "  private Python again."
        }
    }
    else {
        display as error `"stdata360: setup ended with an unknown result (`s_status')."'
        display as error `"  Details are in the log: `log'"'
    }
    stdata360_fail setup_failed
end

* ---- 6. Setup messages -------------------------------------------------------
// One message per setup failure: what was found, what is needed, and the
// exact next command. Every line is error text. The commands shown here are
// for the user to type; this file never runs them.
// Arguments: the failure, the Python version and path that Stata reports,
// whether Python has started (0 or 1), what was found (the handoff's version,
// the library's version, Python's own error text, or the private Python's
// path), and for python_other_started the form: check or setup.

program define stdata360_guidance
    version 16
    args failure pyversion pyexec started found form
    stdata360_settings
    foreach name in version pyxcore_version pyxcore_archive pyxcore_constraints ///
        python_min python_max python_tested {
        local `name' `"`r(`name')'"'
    }
    local range "Python `python_min' to `python_max'"
    local tested "Python `python_tested' is the tested version"
    // On a Mac, stdata360 setup is the easiest fix for a missing or unusable
    // Python or py-xcore.
    local easiest = r(mac)
    local manual_install `"uv pip install --python "`pyexec'" 'py-xcore @ `pyxcore_archive'' -c `pyxcore_constraints'"'
    stdata360_private_python
    local home "its own folder"
    if "`r(unsafe)'" != "1" & `"`r(home)'"' != "" local home `"`r(home)'"'
    // Is the Python that failed stdata360's own private Python, already
    // started? Then setup must rebuild it, and only after a restart: setup
    // never rebuilds a Python that Stata is using.
    local private_running = "`started'" == "1" & `"`r(exec)'"' != "" & `"`pyexec'"' == `"`r(exec)'"'
    // After setup, always a restart before the check, as setup itself says.
    local after "Then restart Stata and type {cmd:stdata360 check}."

    if "`failure'" == "python_unavailable" {
        display as error "stdata360: Stata finds no Python on this computer."
        display as error "  Found:   no Python. Stata's own check (python query) returned code 111."
        display as error "  Needed:  `range' that Stata can find. `tested'."
        display as error "  What to do:"
        stdata360_guidance_easiest `easiest' `"`after'"' `pyxcore_version'
        display as error "    1. Install `range' yourself. `tested'."
        display as error "    2. Start a new Stata session and type:"
        display as error `"           {cmd:python set exec "<full path to python>"}"'
        display as error `"       Add {cmd:, permanently} if Stata should remember it."'
        display as error "    3. Type:"
        display as error "           {cmd:stdata360 check}"
        display as error "  A new session is needed because Stata cannot switch Python once Python"
        display as error "  has started in a session."
    }
    else if "`failure'" == "python_unsupported" {
        display as error "stdata360: the Python that Stata uses is outside the supported range."
        display as error `"  Found:   Python `pyversion' at `pyexec'"'
        display as error "  Needed:  `range'. `tested'."
        display as error "  What to do:"
        stdata360_guidance_easiest `easiest' `"`after'"' `pyxcore_version'
        if `started' {
            display as error "    1. Python has already started in this Stata session. Restart Stata first,"
            display as error "       then type:"
        }
        else {
            display as error "    1. Python has not started in this Stata session, so you can type now:"
        }
        display as error `"           {cmd:python set exec "<full path to a `range'>"}"'
        display as error `"       Add {cmd:, permanently} if Stata should remember it."'
        display as error "    2. Type:"
        display as error "           {cmd:stdata360 check}"
        display as error "  Stata cannot switch Python once Python has started in a session. If Stata"
        display as error "  answers that Python has been initialized, restart Stata and repeat step 1."
    }
    else if "`failure'" == "handoff_unavailable" {
        display as error "stdata360: the package's own Python file cannot be used."
        if `"`found'"' == "" {
            display as error "  Found:   Python could not load stdata360_handoff.py. The Python error is"
            display as error "           shown above."
        }
        else {
            display as error "  Found:   stdata360_handoff.py is version `found', but the stdata360"
            display as error "           command is version `version'."
        }
        display as error `"           Python `pyversion' at `pyexec'"'
        display as error "  Needed:  the stdata360_handoff.py that was installed together with this"
        display as error "           command (version `version')."
        display as error "  What to do:"
        display as error "    1. Install the package again, from the place you installed it from:"
        display as error `"           {cmd:net install stdata360, replace from("<folder or web address>")}"'
        display as error "    2. Restart Stata, then type:"
        display as error "           {cmd:stdata360 check}"
        display as error "  Stata must be restarted because Python keeps the file it loaded until"
        display as error "  Stata closes."
    }
    else if inlist("`failure'", "pyxcore_missing", "pyxcore_untested") {
        if "`failure'" == "pyxcore_missing" {
            display as error "stdata360: the Python library py-xcore is missing from the Python that Stata uses."
            display as error `"  Found:   Python `pyversion' at `pyexec', without py-xcore."'
            display as error `"           Python said: `found'"'
            display as error "  Needed:  py-xcore `pyxcore_version' in that Python."
        }
        else {
            display as error "stdata360: the installed py-xcore is not the tested version."
            if `"`found'"' == "" {
                display as error `"  Found:   py-xcore with no recorded version, in Python `pyversion' at `pyexec'"'
            }
            else {
                display as error `"  Found:   py-xcore `found' in Python `pyversion' at `pyexec'"'
            }
            display as error "  Needed:  py-xcore `pyxcore_version'. It is the only version this pilot runs with."
        }
        display as error "  What to do:"
        if `private_running' {
            display as error "    1. Restart Stata, then type:"
            display as error "           {cmd:stdata360 setup}"
            display as error "       It builds stdata360's private Python again, with py-xcore `pyxcore_version'."
            display as error "       Setup cannot do this while Stata uses that Python, so restart first."
            display as error "    2. Then type:"
            display as error "           {cmd:stdata360 check}"
        }
        else {
            stdata360_guidance_easiest `easiest' `"`after'"' `pyxcore_version'
            display as error "    1. In a terminal, not in Stata (on Windows, in PowerShell), install the"
            display as error "       tested version into that Python:"
            display as error `"           {cmd:`manual_install'}"'
            display as error "    2. Restart Stata, then type:"
            display as error "           {cmd:stdata360 check}"
            display as error "  If py-xcore `pyxcore_version' is in another Python, restart Stata and point Stata to it:"
            display as error `"           {cmd:python set exec "<full path to that python>"}"'
            display as error "  Stata must be restarted for that, because Python has already started in"
            display as error "  this session."
        }
    }
    else if "`failure'" == "python_other_started" & "`form'" == "setup" {
        display as error "stdata360: Stata is using stdata360's private Python. Restart Stata, then"
        display as error "  type {cmd:stdata360 setup}. Nothing was changed."
        display as error `"  Found:   Python `pyversion' at `pyexec', already started in this session."'
        display as error "  Setup never rebuilds a Python that Stata is using, and Stata cannot stop"
        display as error "  Python once it has started in a session."
    }
    else if "`failure'" == "python_other_started" {
        display as error "stdata360: Python has already started in this Stata session, with a"
        display as error "  different Python than stdata360's private Python."
        display as error `"  Found:   Python `pyversion' at `pyexec'"'
        display as error `"  Needed:  stdata360's private Python at `found'"'
        display as error "  What to do:"
        display as error "    1. Restart Stata, then type:"
        display as error "           {cmd:stdata360 check}"
        display as error "  Stata cannot switch Python once Python has started in a session. In a"
        display as error "  new session, stdata360 switches to its private Python by itself."
        display as error "  Nothing was changed."
    }
    else if "`failure'" == "setup_unavailable" {
        display as error "stdata360: {cmd:stdata360 setup} works on a Mac only, for now."
        display as error "  Found:   `c(os)', `c(machine_type)'"
        display as error "  What to do: set up Python by hand, as the help file ({help stdata360##manual:help stdata360},"
        display as error `"  "If setup is not available or fails") and the README describe:"'
        display as error "    1. Install `range'. `tested'."
        display as error "    2. In a terminal, not in Stata (on Windows, in PowerShell), install"
        display as error "       py-xcore `pyxcore_version' into that Python:"
        display as error `"           {cmd:uv pip install --python "<full path to python>" 'py-xcore @ `pyxcore_archive'' -c `pyxcore_constraints'}"'
        display as error "    3. Start a new Stata session and type:"
        display as error `"           {cmd:python set exec "<full path to python>"}"'
        display as error `"       Add {cmd:, permanently} if Stata should remember it."'
        display as error "    4. Type:"
        display as error "           {cmd:stdata360 check}"
    }
    else {
        display as error "stdata360: no message is defined for `failure'."
        exit 197
    }
    display as error "  {cmd:stdata360} never changes your permanent Python setting. {cmd:stdata360 setup}"
    display as error `"  installs only into `home'."'
end

// The first lines of a setup message on a Mac: stdata360 setup is the
// easiest fix. Arguments: whether to show them (0 or 1), the sentence on what
// to do next, and the py-xcore version.
program define stdata360_guidance_easiest
    version 16
    args show after pyxcore_version
    if `show' {
        display as error "    Easiest: type {stata stdata360 setup}"
        display as error "       It makes a private Python with py-xcore `pyxcore_version' for stdata360."
        display as error "       `after'"
        display as error "    Or set up Python by hand:"
    }
end

* ---- 7. stdata360 get --------------------------------------------------------
// Downloads one table through py-xcore and copies it into a new frame.
// Order of work:
//   1. read the options; check the frame name and that the frame does not
//      exist yet. No Python and no network before this point.
//   2. run the setup check quietly; its guidance is error text and still shows.
//   3. the handoff downloads the table, checks that it can be copied exactly,
//      and copies it into a frame with a temporary name.
//   4. confirm the row and column counts, and only then rename the frame.
// Stata drops a frame with a temporary name when this program ends, so any
// failure, planned or not, leaves no frame behind. The four query values go
// to Python unchanged, through locals that Python reads. The current frame
// never changes.

program define stdata360_get, rclass
    version 16
    // Every syntax error gives code 198, as the help file says.
    capture noisily syntax , agency(string) dataflow(string) key(string) ///
        start(string) frame(string)
    if _rc exit 198

    // Stata's syntax command adds spaces inside very long unquoted values, so
    // such values would not reach py-xcore unchanged. Refuse them.
    foreach option in agency dataflow key start {
        local length : length local `option'
        if `length' > 5000 {
            display as error "stdata360: the value in `option'() is longer than 5,000 bytes."
            display as error "  A plain letter takes one byte; a letter with an accent takes two or more."
            display as error "  Values this long are not supported in the pilot. Nothing was downloaded."
            exit 198
        }
    }

    // 1. One valid name, of a frame that does not exist yet.
    capture confirm new frame `macval(frame)'
    if _rc == 110 {
        display as error "stdata360: frame `frame' already exists. Nothing was downloaded."
        display as error "  Choose another name in frame(). If you no longer need that frame and its"
        display as error "  data, you can drop it first, from another frame: {cmd:frame drop `frame'}"
        exit 110
    }
    if _rc {
        display as error "stdata360: frame() must hold one valid Stata name, such as frame(kenya)."
        exit 198
    }
    // Stata uses names that start with two underscores for temporary frames,
    // and drops such frames when a program ends.
    if substr("`frame'", 1, 2) == "__" {
        display as error "stdata360: frame() must not start with two underscores (__)."
        display as error "  Stata keeps such names for temporary frames. Nothing was downloaded."
        exit 198
    }

    // 2. The setup check. Its messages on failure are error text, so they
    // show; the line on a switch to the private Python is shown here.
    quietly stdata360_check
    foreach name in version endpoint pyxcore_version python_version python_exec switched {
        local `name' `"`r(`name')'"'
    }
    local after_switch
    if "`switched'" == "1" {
        display as text `"Using stdata360's private Python for this session: `python_exec'"'
        local after_switch ", except the switch to stdata360's private Python for this session"
    }

    // 3. Download, check and copy, in Python.
    tempname copy_frame
    local handoff_failure
    python: import stdata360_handoff; stdata360_handoff.get_table()
    if "`handoff_failure'" != "" {
        display as error "  Nothing was created (`handoff_failure'). Your data, frames and settings are unchanged`after_switch'."
        stdata360_fail `handoff_failure'
    }

    // 4. The counts must match before the frame gets its name.
    frame `copy_frame' {
        local rows = _N
        local columns = c(k)
    }
    if "`rows' `columns'" != "`table_rows' `table_columns'" {
        display as error "stdata360: the copy is incomplete: the frame has `rows' rows and `columns' columns,"
        display as error "  but the table has `table_rows' rows and `table_columns' columns."
        display as error "  Nothing was created (transfer_failed). Your data, frames and settings are unchanged`after_switch'."
        stdata360_fail transfer_failed
    }
    frame rename `copy_frame' `frame'

    local look "list in 1/`=min(5, `rows')'"
    local rows_word = cond(`rows' == 1, "row", "rows")
    local columns_word = cond(`columns' == 1, "column", "columns")
    display as text "stdata360: frame `frame' created, `rows' `rows_word' and" ///
        " `columns' `columns_word'. Look at it with: " ///
        `"{stata "frame `frame': `look'":frame `frame': `look'}"'

    return local version "`version'"
    return local python_version "`python_version'"
    return local pyxcore_version "`pyxcore_version'"
    return local endpoint "`endpoint'"
    return local start : copy local start
    return local key : copy local key
    return local dataflow : copy local dataflow
    return local agency : copy local agency
    return scalar k = `columns'
    return scalar N = `rows'
    return local frame "`frame'"
end

* ---- 8. Small helpers --------------------------------------------------------

// Turn a version such as 3.13.13 into the number 3013: major and minor only.
// The number is missing when the text is not a version.
program define stdata360_version_number, rclass
    version 16
    args text
    tokenize `"`text'"', parse(".")
    return scalar number = real("`1'") * 1000 + real("`3'")
end

// Where stdata360's private Python is. Returns:
//   r(home)    the folder: $STDATA360_HOME if set, else ~/.local/share/stdata360
//              (without a trailing slash); empty if neither can be found
//   r(path)    <home>/python/bin/python, whether or not it exists; empty
//              when r(home) is empty or r(unsafe) is 1
//   r(exec)    the same path, but only when that file and the ready file both
//              exist, on a Mac, in a folder whose name is safe; otherwise empty.
//              A half-built folder has no ready file, so it is never used.
//   r(unsafe)  1 when the folder's name holds a character that the setup
//              script's shell line cannot carry safely
// The environment values are only stored and then read by Mata, so no
// macro text inside them is expanded.
program define stdata360_private_python, rclass
    version 16
    stdata360_settings
    local home_default `"`r(home_default)'"'
    local ready_file `"`r(ready_file)'"'
    local mac = r(mac)
    local env_home : environment STDATA360_HOME
    local env_user : environment HOME
    // One-line Mata statements, not Mata functions: a function defined in an
    // ado-file is lost after "mata clear", while the programs stay loaded.
    // The folder: STDATA360_HOME, else HOME/<home_default>, no trailing "/".
    // Not a full path (one that starts with /) counts as unsafe too.
    mata: st_local("env_user", ustrregexra(st_local("env_user"), "(?<=.)/+\z", ""))
    mata: st_local("home", st_local("env_home") != "" ? st_local("env_home") : (st_local("env_user") == "" ? "" : st_local("env_user") + "/" + st_local("home_default")))
    mata: st_local("home", ustrregexra(st_local("home"), "(?<=.)/+\z", ""))
    // Refused: double quote, dollar sign, backtick, backslash, line breaks.
    mata: st_local("unsafe", strofreal(st_local("home") != "" & (any(strpos(st_local("home"), (char(34), char(36), char(96), char(92), char(10), char(13)))) | substr(st_local("home"), 1, 1) != "/")))
    local path
    local exec
    if `"`macval(home)'"' != "" & !`unsafe' {
        local path `"`home'/python/bin/python"'
        capture confirm file `"`path'"'
        local found_exec = (_rc == 0)
        capture confirm file `"`home'/python/`ready_file'"'
        local found_ready = (_rc == 0)
        if `found_exec' & `found_ready' & `mac' {
            local exec `"`path'"'
        }
    }
    return local unsafe "`unsafe'"
    return local exec `"`exec'"'
    return local path `"`path'"'
    return local home `"`macval(home)'"'
end

* ---- 9. The setup script (Mac) ----------------------------------------------
// stdata360_setup_script <file>: write the setup script to <file>.
// net install does not copy .sh files, so the script travels inside this
// file. The reference copy is stdata360_setup.sh in the project, which is
// not installed. Each line between BEGIN and END writes one line of it.
// Every dollar sign is written as \$, so that Stata does not read it as a
// global macro; the script holds no backtick and no double quote followed by
// an apostrophe, which Stata would read as its own syntax.
// Do not edit these lines by hand: edit stdata360_setup.sh, then run
//     python tests/setup_script_copy.py --update
// A unit test checks that the two copies are identical.

program define stdata360_setup_script
    version 16
    args file
    tempname fh
    file open `fh' using `"`file'"', write text replace
    // BEGIN stdata360_setup.sh
    file write `fh' `"#!/bin/sh"' _n
    file write `fh' `"# stdata360 setup (Mac): make a private Python with py-xcore for stdata360."' _n
    file write `fh' `"#"' _n
    file write `fh' `"# This is the reference copy, kept in the project and not installed."' _n
    file write `fh' `"# stdata360.ado holds the copy that users run (program stdata360_setup_script),"' _n
    file write `fh' `"# because net install does not copy .sh files. A unit test keeps the two"' _n
    file write `fh' `"# copies identical. Rules for this file: no backtick character, and no double"' _n
    file write `fh' `"# quote followed by an apostrophe, because Stata would read either as its own"' _n
    file write `fh' `"# syntax. In the ado-file copy, every dollar sign is written with a backslash."' _n
    file write `fh' `"#"' _n
    file write `fh' `"# Usage:"' _n
    file write `fh' `"#   /bin/sh stdata360_setup.sh <status file> <home> <python version>"' _n
    file write `fh' `"#       <py-xcore address> <py-xcore version> <uv installer address> <constraints address>"' _n
    file write `fh' `"#"' _n
    file write `fh' `"# The only result is the status file: key=value lines, written under a"' _n
    file write `fh' `"# temporary name and renamed at the end. The script always exits 0, because"' _n
    file write `fh' `"# Stata's shell command does not report an exit status."' _n
    file write `fh' `"# Everything is written inside <home>; no shell profile and no Stata setting"' _n
    file write `fh' `"# is changed. Setup deletes only what it made: <home>/python only when it holds"' _n
    file write `fh' `"# a Python environment (or is a link or empty), and <home>/cache only when it"' _n
    file write `fh' `"# holds setup's own marker file. A lock folder, <home>/setup.lock, stops a"' _n
    file write `fh' `"# second setup from running in the same folder at the same time. Contacts: uv's installer site (only when no usable uv is found),"' _n
    file write `fh' `"# uv's Python downloads, PyPI and the py-xcore address."' _n
    file write `fh' `""' _n
    file write `fh' `"set -u"' _n
    file write `fh' `""' _n
    file write `fh' `"status_file=\${1:-}"' _n
    file write `fh' `"home=\${2:-}"' _n
    file write `fh' `"python_version=\${3:-}"' _n
    file write `fh' `"pyxcore_url=\${4:-}"' _n
    file write `fh' `"pyxcore_version=\${5:-}"' _n
    file write `fh' `"installer_url=\${6:-}"' _n
    file write `fh' `"constraints=\${7:-}"' _n
    file write `fh' `""' _n
    file write `fh' `"# Stata opened from the Dock does not get Terminal's PATH, so the places where"' _n
    file write `fh' `"# uv usually lives are listed here. For tests only: STDATA360_SETUP_PATH, when"' _n
    file write `fh' `"# set and not empty, replaces this whole PATH (it must still hold the system"' _n
    file write `fh' `"# folders), so the tests can hide the uv of the computer they run on. An empty"' _n
    file write `fh' `"# value is ignored."' _n
    file write `fh' `"PATH=\${STDATA360_SETUP_PATH:-/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin:\${HOME:-/nonexistent}/.local/bin:\${HOME:-/nonexistent}/.cargo/bin}"' _n
    file write `fh' `"export PATH"' _n
    file write `fh' `""' _n
    file write `fh' `"log="""' _n
    file write `fh' `"locked=0"' _n
    file write `fh' `"uv="""' _n
    file write `fh' `"python_exec="""' _n
    file write `fh' `"found_python="""' _n
    file write `fh' `"found_pyxcore="""' _n
    file write `fh' `""' _n
    file write `fh' `"# finish <status> [<step>]: write the status file and stop. Always exit 0."' _n
    file write `fh' `"finish() {"' _n
    file write `fh' `"    if [ "\$locked" = 1 ]; then"' _n
    file write `fh' `"        remove_cache"' _n
    file write `fh' `"        rmdir -- "\$home/setup.lock" 2>/dev/null"' _n
    file write `fh' `"    fi"' _n
    file write `fh' `"    {"' _n
    file write `fh' `"        printf 'status=%s\n' "\$1""' _n
    file write `fh' `"        printf 'step=%s\n' "\${2:-}""' _n
    file write `fh' `"        printf 'uv=%s\n' "\$uv""' _n
    file write `fh' `"        printf 'python_exec=%s\n' "\$python_exec""' _n
    file write `fh' `"        printf 'python_version=%s\n' "\$found_python""' _n
    file write `fh' `"        printf 'pyxcore_version=%s\n' "\$found_pyxcore""' _n
    file write `fh' `"        printf 'log=%s\n' "\$log""' _n
    file write `fh' `"        printf 'home=%s\n' "\$home""' _n
    file write `fh' `"    } > "\$status_file.tmp" 2>/dev/null"' _n
    file write `fh' `"    mv -f -- "\$status_file.tmp" "\$status_file" 2>/dev/null"' _n
    file write `fh' `"    exit 0"' _n
    file write `fh' `"}"' _n
    file write `fh' `""' _n
    file write `fh' `"# remove_cache: delete <home>/cache, but only if setup made it."' _n
    file write `fh' `"remove_cache() {"' _n
    file write `fh' `"    if [ -f "\$home/cache/stdata360-cache" ]; then rm -rf -- "\$home/cache"; fi"' _n
    file write `fh' `"}"' _n
    file write `fh' `""' _n
    file write `fh' `"# usable_uv <program>: can this uv make an environment with its own Python?"' _n
    file write `fh' `"# Tested by asking for the option, not by comparing version numbers."' _n
    file write `fh' `"usable_uv() {"' _n
    file write `fh' `"    [ -n "\$1" ] && [ -x "\$1" ] && "\$1" venv --help 2>/dev/null | grep -q -e --managed-python"' _n
    file write `fh' `"}"' _n
    file write `fh' `""' _n
    file write `fh' `"# describe <python>: print the Python version, its chip type, the py-xcore"' _n
    file write `fh' `"# version and the address py-xcore was installed from (empty unless it came"' _n
    file write `fh' `"# from an archive). -B: write no compiled files while doing so."' _n
    file write `fh' `"# matches <found>: is the found environment the one needed? Same Python"' _n
    file write `fh' `"# major.minor as asked for, same chip type as this computer runs Stata with,"' _n
    file write `fh' `"# same py-xcore version and same address."' _n
    file write `fh' `"describe() {"' _n
    file write `fh' `"    "\$1" -I -B -c 'import importlib.metadata as m, json, platform, py_xcore; d = m.distribution("py-xcore"); r = json.loads(d.read_text("direct_url.json") or "{}"); print(platform.python_version(), platform.machine(), d.version, r.get("url", "") if "archive_info" in r else "")'"' _n
    file write `fh' `"}"' _n
    file write `fh' `""' _n
    file write `fh' `"matches() {"' _n
    file write `fh' `"    found_minor=\$(printf '%s' "\${1%% *}" | cut -d. -f1-2)"' _n
    file write `fh' `"    [ -n "\$1" ] && [ "\$found_minor" = "\$python_version" ] && [ "\${1#* }" = "\$expected" ]"' _n
    file write `fh' `"}"' _n
    file write `fh' `""' _n
    file write `fh' `"# ---- Arguments, folder and log ----"' _n
    file write `fh' `"if [ -z "\$status_file" ]; then exit 0; fi"' _n
    file write `fh' `"if [ "\$#" -ne 7 ]; then finish failed arguments; fi"' _n
    file write `fh' `"for value in "\$home" "\$python_version" "\$pyxcore_url" "\$pyxcore_version" "\$installer_url" "\$constraints"; do"' _n
    file write `fh' `"    if [ -z "\$value" ]; then finish failed arguments; fi"' _n
    file write `fh' `"done"' _n
    file write `fh' `"# Only a full path: a relative one, or one starting with ~, would point"' _n
    file write `fh' `"# somewhere else than the user meant."' _n
    file write `fh' `"case "\$home" in"' _n
    file write `fh' `"    /*) ;;"' _n
    file write `fh' `"    *) finish failed arguments ;;"' _n
    file write `fh' `"esac"' _n
    file write `fh' `"mkdir -p -- "\$home" 2>/dev/null || finish failed folder"' _n
    file write `fh' `"log=\$home/setup.log"' _n
    file write `fh' `"{"' _n
    file write `fh' `"    printf '\n==== stdata360 setup, %s\n' "\$(date '+%Y-%m-%d %H:%M:%S %z')""' _n
    file write `fh' `"    printf 'home=%s\npython=%s\npy-xcore=%s %s\nPATH=%s\n' "\$home" "\$python_version" "\$pyxcore_version" "\$pyxcore_url" "\$PATH""' _n
    file write `fh' `"} >> "\$log" 2>/dev/null || { log=""; finish failed log; }"' _n
    file write `fh' `"exec >> "\$log" 2>&1"' _n
    file write `fh' `""' _n
    file write `fh' `"# ---- One setup at a time ----"' _n
    file write `fh' `"if ! mkdir -- "\$home/setup.lock" 2>/dev/null; then"' _n
    file write `fh' `"    echo "Another setup is using this folder (\$home/setup.lock exists).""' _n
    file write `fh' `"    finish failed busy"' _n
    file write `fh' `"fi"' _n
    file write `fh' `"locked=1"' _n
    file write `fh' `""' _n
    file write `fh' `"# ---- System ----"' _n
    file write `fh' `"if [ "\$(uname -s)" != "Darwin" ]; then finish unsupported_system system; fi"' _n
    file write `fh' `"# The chip type Stata runs with (a child process runs with the same one). The"' _n
    file write `fh' `"# Python must match it, whatever chip type the uv program found was built for."' _n
    file write `fh' `"case "\$(uname -m)" in"' _n
    file write `fh' `"    arm64) machine=arm64; uv_machine=aarch64 ;;"' _n
    file write `fh' `"    x86_64) machine=x86_64; uv_machine=x86_64 ;;"' _n
    file write `fh' `"    *) finish unsupported_system system ;;"' _n
    file write `fh' `"esac"' _n
    file write `fh' `""' _n
    file write `fh' `"# ---- Setup's own folders ----"' _n
    file write `fh' `"env=\$home/python"' _n
    file write `fh' `"ready=\$env/stdata360-ready"' _n
    file write `fh' `"if [ -e "\$home/cache" ] && [ ! -f "\$home/cache/stdata360-cache" ]; then"' _n
    file write `fh' `"    echo "\$home/cache exists and was not made by setup. Nothing was deleted.""' _n
    file write `fh' `"    finish failed not_ours"' _n
    file write `fh' `"fi"' _n
    file write `fh' `"if [ -d "\$env" ] && [ ! -L "\$env" ] && [ ! -f "\$env/pyvenv.cfg" ] && [ ! -f "\$ready" ] && [ -n "\$(ls -A -- "\$env" 2>/dev/null)" ]; then"' _n
    file write `fh' `"    echo "\$env exists and does not hold a Python environment. Nothing was deleted.""' _n
    file write `fh' `"    finish failed not_ours"' _n
    file write `fh' `"fi"' _n
    file write `fh' `"if [ -e "\$env" ] && [ ! -d "\$env" ] && [ ! -L "\$env" ]; then"' _n
    file write `fh' `"    echo "\$env exists and is not a folder. Nothing was deleted.""' _n
    file write `fh' `"    finish failed not_ours"' _n
    file write `fh' `"fi"' _n
    file write `fh' `"mkdir -p -- "\$home/cache" && : > "\$home/cache/stdata360-cache" || finish failed cache"' _n
    file write `fh' `"# Every uv call keeps its downloads in setup's cache, its Pythons in setup's"' _n
    file write `fh' `"# folder, and copies files instead of linking them into the cache, which setup"' _n
    file write `fh' `"# removes at the end."' _n
    file write `fh' `"UV_CACHE_DIR=\$home/cache"' _n
    file write `fh' `"UV_PYTHON_INSTALL_DIR=\$home/pythons"' _n
    file write `fh' `"UV_LINK_MODE=clone"' _n
    file write `fh' `"export UV_CACHE_DIR UV_PYTHON_INSTALL_DIR UV_LINK_MODE"' _n
    file write `fh' `""' _n
    file write `fh' `"# ---- uv ----"' _n
    file write `fh' `"for candidate in "\$home/uv/uv" "\$(command -v uv 2>/dev/null)"; do"' _n
    file write `fh' `"    if usable_uv "\$candidate"; then uv=\$candidate; break; fi"' _n
    file write `fh' `"done"' _n
    file write `fh' `"if [ -z "\$uv" ]; then"' _n
    file write `fh' `"    echo "No usable uv found. Installing uv into \$home/uv with the official installer.""' _n
    file write `fh' `"    installer=\$home/uv-installer.sh"' _n
    file write `fh' `"    if ! /usr/bin/curl -fsSL -o "\$installer" "\$installer_url"; then"' _n
    file write `fh' `"        rm -f -- "\$installer""' _n
    file write `fh' `"        finish uv_unavailable uv"' _n
    file write `fh' `"    fi"' _n
    file write `fh' `"    if ! UV_UNMANAGED_INSTALL=\$home/uv UV_NO_MODIFY_PATH=1 /bin/sh "\$installer"; then"' _n
    file write `fh' `"        rm -f -- "\$installer""' _n
    file write `fh' `"        finish uv_unavailable uv"' _n
    file write `fh' `"    fi"' _n
    file write `fh' `"    rm -f -- "\$installer""' _n
    file write `fh' `"    usable_uv "\$home/uv/uv" || finish uv_unavailable uv"' _n
    file write `fh' `"    uv=\$home/uv/uv"' _n
    file write `fh' `"fi"' _n
    file write `fh' `"echo "uv: \$uv""' _n
    file write `fh' `""\$uv" --version"' _n
    file write `fh' `""' _n
    file write `fh' `"# ---- Already set up? ----"' _n
    file write `fh' `"expected="\$machine \$pyxcore_version \$pyxcore_url""' _n
    file write `fh' `"if [ -f "\$ready" ] && [ -x "\$env/bin/python" ]; then"' _n
    file write `fh' `"    found=\$(describe "\$env/bin/python") || found="""' _n
    file write `fh' `"    if matches "\$found" && grep -Fxq "pyxcore_constraints=\$constraints" "\$ready"; then"' _n
    file write `fh' `"        python_exec=\$env/bin/python"' _n
    file write `fh' `"        found_python=\${found%% *}"' _n
    file write `fh' `"        found_pyxcore=\$pyxcore_version"' _n
    file write `fh' `"        echo "Already set up: \$found""' _n
    file write `fh' `"        finish already"' _n
    file write `fh' `"    fi"' _n
    file write `fh' `"    echo "The private Python differs from the one needed (found: \$found). Rebuilding.""' _n
    file write `fh' `"fi"' _n
    file write `fh' `""' _n
    file write `fh' `"# ---- Build ----"' _n
    file write `fh' `"# No trailing slash: if the folder is a link, only the link is removed."' _n
    file write `fh' `"rm -rf -- "\$env" || finish failed python"' _n
    file write `fh' `"if ! "\$uv" venv --no-config --managed-python --python "cpython-\$python_version-macos-\$uv_machine-none" "\$env"; then"' _n
    file write `fh' `"    finish failed python"' _n
    file write `fh' `"fi"' _n
    file write `fh' `"if ! "\$uv" pip install --no-config --python "\$env/bin/python" "py-xcore @ \$pyxcore_url" -c "\$constraints"; then"' _n
    file write `fh' `"    finish failed pyxcore"' _n
    file write `fh' `"fi"' _n
    file write `fh' `"# Record the exact library versions installed, for later comparison."' _n
    file write `fh' `"echo "Installed libraries:""' _n
    file write `fh' `""\$uv" pip list --no-config --python "\$env/bin/python" --format freeze"' _n
    file write `fh' `"# The cache goes before the check, so the check sees the Python as it stays."' _n
    file write `fh' `"remove_cache"' _n
    file write `fh' `"found=\$(describe "\$env/bin/python") || found="""' _n
    file write `fh' `"echo "Installed: \$found""' _n
    file write `fh' `"if ! matches "\$found"; then finish failed verify; fi"' _n
    file write `fh' `"python_exec=\$env/bin/python"' _n
    file write `fh' `"found_python=\${found%% *}"' _n
    file write `fh' `"found_pyxcore=\$pyxcore_version"' _n
    file write `fh' `"# Last step: the ready file marks a complete private Python."' _n
    file write `fh' `"printf 'pyxcore_version=%s\npyxcore_url=%s\npyxcore_constraints=%s\n' "\$pyxcore_version" "\$pyxcore_url" "\$constraints" > "\$ready" || finish failed ready"' _n
    file write `fh' `"finish ready"' _n
    // END stdata360_setup.sh
    file close `fh'
end
