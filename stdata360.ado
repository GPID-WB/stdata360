*! version 0.2.0  08dec2026
// stdata360: download World Bank Data360 data into Stata (pilot).
//
// Only the Python library py-xcore contacts Data360. This file owns the
// command's options, the setup messages and the return codes. It installs
// nothing and changes no setting.
//
// Layout of this file:
//   1. stdata360            the command: sends each subcommand to its program
//   2. stdata360_settings   the pilot placeholders, all in one place
//   3. stdata360_fail       the return codes of planned failures, all in one place
//   4. stdata360_check      the setup check
//   5. stdata360_guidance   the setup messages
//   6. stdata360_get        the download into a new frame
//   7. small helpers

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
    else if `"`macval(subcommand)'"' == "" {
        display as error "stdata360: type stdata360 check or stdata360 get."
        exit 198
    }
    else {
        display as error `"stdata360: "`macval(subcommand)'" is not a subcommand. Type stdata360 check or stdata360 get."'
        exit 198
    }
    return add
end

* ---- 2. Pilot placeholders ---------------------------------------------------
// Values that open decisions will replace. Change them here and nowhere else.
// The third placeholder, which library errors count as a failed download,
// belongs to the Python handoff.

program define stdata360_settings, rclass
    version 16
    // Version of this command. The same number must appear in the *! line at
    // the top of this file, in HANDOFF_VERSION in stdata360_handoff.py, in the
    // *! line of stdata360.sthlp and in the description in stdata360.pkg.
    // A unit test checks all four. Change it whenever either this file or
    // stdata360_handoff.py changes: the setup check compares only the number.
    return local version "0.2.0"
    // Placeholder: installable Python release. The tested py-xcore for now:
    // release 0.7.0, installed from its release-tag zip. An install from the
    // zip records the zip's address; an install from git records the commit.
    // The check accepts either.
    return local pyxcore_version "0.7.0"
    return local pyxcore_commit "259d334fe409bf04cf3cab0674b1a3dd42be8ed4"
    return local pyxcore_archive "https://github.com/tonyfujs/py-xcore/archive/refs/tags/v0.7.0.zip"
    return local pyxcore_source "https://github.com/tonyfujs/py-xcore"
    // Placeholder: service settings. The Data360 test service only for now.
    return local endpoint "https://idpms-qa.worldbank.org/disseminate/sdmx"
    // stdata360's own supported Python range, and the one tested version.
    // py-xcore 0.7.0 also installs on Python 3.14; on 3.15 one of its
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
    return local ready_file "stdata360-ready"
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

program define stdata360_check, rclass
    version 16
    if `"`macval(0)'"' != "" {
        display as error "stdata360 check takes no arguments and no options."
        exit 198
    }
    stdata360_settings
    foreach name in version pyxcore_version pyxcore_commit pyxcore_archive ///
        endpoint python_min python_max python_tested {
        local `name' `"`r(`name')'"'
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

* ---- 5. Setup messages -------------------------------------------------------
// One message per setup failure: what was found, what is needed, and the
// exact next command. Every line is error text. The commands shown here are
// for the user to type; this file never runs them.
// Arguments: the failure, the Python version and path that Stata reports,
// whether Python has started (0 or 1), and what was found: the handoff's
// version, the library's version, or Python's own error text.

program define stdata360_guidance
    version 16
    args failure pyversion pyexec started found
    stdata360_settings
    foreach name in version pyxcore_version pyxcore_commit pyxcore_source ///
        python_min python_max python_tested {
        local `name' `"`r(`name')'"'
    }
    local range "Python `python_min' to `python_max'"
    local tested "Python `python_tested' is the tested version"

    if "`failure'" == "python_unavailable" {
        display as error "stdata360: Stata finds no Python on this computer."
        display as error "  Found:   no Python. Stata's own check (python query) returned code 111."
        display as error "  Needed:  `range' that Stata can find. `tested'."
        display as error "  What to do:"
        display as error "    1. Install `range' yourself. `tested'."
        display as error "    2. Start a new Stata session and type:"
        display as error `"           python set exec "<full path to python>""'
        display as error `"       Add ", permanently" if Stata should remember it."'
        display as error "    3. Type:"
        display as error "           stdata360 check"
        display as error "  A new session is needed because Stata cannot switch Python once Python"
        display as error "  has started in a session."
    }
    else if "`failure'" == "python_unsupported" {
        display as error "stdata360: the Python that Stata uses is outside the supported range."
        display as error `"  Found:   Python `pyversion' at `pyexec'"'
        display as error "  Needed:  `range'. `tested'."
        display as error "  What to do:"
        if `started' {
            display as error "    1. Python has already started in this Stata session. Restart Stata first,"
            display as error "       then type:"
        }
        else {
            display as error "    1. Python has not started in this Stata session, so you can type now:"
        }
        display as error `"           python set exec "<full path to a `range'>""'
        display as error `"       Add ", permanently" if Stata should remember it."'
        display as error "    2. Type:"
        display as error "           stdata360 check"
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
        display as error `"           net install stdata360, replace from("<folder or web address>")"'
        display as error "    2. Restart Stata, then type:"
        display as error "           stdata360 check"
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
        display as error "    1. In a terminal, not in Stata (on Windows, in PowerShell), install the"
        display as error "       tested version into that Python. You need access to the library's"
        display as error "       GitHub repository:"
        display as error `"           uv pip install --python "`pyexec'" 'py-xcore @ git+`pyxcore_source'@`pyxcore_commit''"'
        display as error "    2. Restart Stata, then type:"
        display as error "           stdata360 check"
        display as error "  If py-xcore `pyxcore_version' is in another Python, restart Stata and point Stata to it:"
        display as error `"           python set exec "<full path to that python>""'
        display as error "  Stata must be restarted for that, because Python has already started in"
        display as error "  this session."
    }
    else {
        display as error "stdata360: no message is defined for `failure'."
        exit 197
    }
    display as error "  stdata360 installs nothing and changes no setting. You run these commands"
    display as error "  yourself."
end

* ---- 6. stdata360 get --------------------------------------------------------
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
        display as error "  data, you can drop it first, from another frame: frame drop `frame'"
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

    // 2. The setup check.
    quietly stdata360_check
    foreach name in version endpoint pyxcore_version python_version {
        local `name' `"`r(`name')'"'
    }

    // 3. Download, check and copy, in Python.
    tempname copy_frame
    local handoff_failure
    python: import stdata360_handoff; stdata360_handoff.get_table()
    if "`handoff_failure'" != "" {
        display as error "  Nothing was created (`handoff_failure'). Your data, frames and settings are unchanged."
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
        display as error "  Nothing was created (transfer_failed). Your data, frames and settings are unchanged."
        stdata360_fail transfer_failed
    }
    frame rename `copy_frame' `frame'

    if `rows' > 0 local look "list in 1/`=min(5, `rows')'"
    else local look "describe"
    local rows_word = cond(`rows' == 1, "row", "rows")
    local columns_word = cond(`columns' == 1, "column", "columns")
    display as text "stdata360: frame `frame' created, `rows' `rows_word' and" ///
        " `columns' `columns_word'. Look at it with: frame `frame': `look'"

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

* ---- 7. Small helpers --------------------------------------------------------

// Turn a version such as 3.13.13 into the number 3013: major and minor only.
// The number is missing when the text is not a version.
program define stdata360_version_number, rclass
    version 16
    args text
    tokenize `"`text'"', parse(".")
    return scalar number = real("`1'") * 1000 + real("`3'")
end
