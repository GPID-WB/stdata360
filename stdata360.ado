*! version 0.7.0  26dec2026
// stdata360: find and download World Bank Data360 data in Stata (pilot).
//
// Only the Python library py-xcore contacts Data360. This file owns the
// command's options, the setup messages and the return codes. It never
// changes the user's permanent Python setting. stdata360 setup (Mac) installs
// a private Python with py-xcore into stdata360's own folder and nowhere else;
// the other commands run Python as a separate program. Python prepares
// listings and checks codes and numbers. Stata checks each requested copy
// before naming the frame.
//
// Layout of this file:
//   1. stdata360               the command: sends each subcommand to its program
//   2. stdata360_settings      the pilot placeholders, all in one place
//   3. stdata360_fail          the return codes of planned failures, all in one place
//   4. stdata360_check         the setup check and separate Python program
//   5. stdata360_setup         the private Python (Mac)
//   6. stdata360_guidance      the setup messages
//   7. stdata360_get           get, datasets, describe, choose and their shared checks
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
    else if `"`macval(subcommand)'"' == "choose" {
        stdata360_listing choose `macval(rest)'
    }
    else if `"`macval(subcommand)'"' == "dialog_fill" {
        stdata360_listing dialog `macval(rest)'
    }
    else if `"`macval(subcommand)'"' == "get" {
        stdata360_get `macval(rest)'
    }
    else if `"`macval(subcommand)'"' == "datasets" {
        stdata360_listing datasets `macval(rest)'
    }
    else if `"`macval(subcommand)'"' == "describe" {
        stdata360_listing describe `macval(rest)'
    }
    else if `"`macval(subcommand)'"' == "setup" {
        stdata360_setup `macval(rest)'
    }
    else if `"`macval(subcommand)'"' == "" {
        display as error "stdata360: type {stata stdata360 setup}, {stata stdata360 check}, {cmd:stdata360 choose}, {cmd:stdata360 datasets}, {cmd:stdata360 describe} or {cmd:stdata360 get}."
        exit 198
    }
    else {
        tempname word
        mata: st_strscalar("`word'", st_local("subcommand"))
        stdata360_text `word' subcommand
        exit 198
    }
    nobreak return add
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
    return local version "0.7.0"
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
    local program_failed      8373
    if "``failure''" == "" {
        display as error "stdata360: no return code is defined for `failure'."
        exit 197
    }
    exit ``failure''
end

* ---- 4. stdata360 check ------------------------------------------------------
// Reports the setup or says exactly what to fix. Contacts no service.
// Choose a program without starting or changing Python inside Stata.
program define stdata360_run, rclass
    version 16
    args mode request result message data log
    stdata360_settings
    local version "`r(version)'"
    local python_min "`r(python_min)'"
    local python_max "`r(python_max)'"
    stdata360_private_python
    local python_exec `"`r(exec)'"'
    local started 0
    if `"`python_exec'"' == "" {
        capture python query
        if _rc == 1 exit 1
        if _rc == 111 {
            stdata360_guidance python_unavailable
            stdata360_fail python_unavailable
        }
        if _rc quietly python query
        local python_version "`r(version)'"
        local python_exec `"`r(execpath)'"'
        local started = r(initialized)
        stdata360_version_number `python_version'
        local found = r(number)
        stdata360_version_number `python_min'
        local lowest = r(number)
        stdata360_version_number `python_max'
        if !inrange(`found', `lowest', r(number)) {
            stdata360_guidance python_unsupported `"`python_version'"' `"`python_exec'"' `started'
            stdata360_fail python_unsupported
        }
    }

    // An older handoff can exit silently when run as a program.
    capture findfile stdata360_handoff.py
    if _rc == 1 exit 1
    if !_rc {
        local handoff `"`r(fn)'"'
        local home : environment HOME
        mata: st_local("handoff", substr(st_local("handoff"),1,2)=="~/" ? st_local("home")+substr(st_local("handoff"),2,.) : st_local("handoff"))
    }
    tempfile script
    local windows = ("`c(os)'" == "Windows")
    foreach path in python_exec handoff request result message data log script {
        mata: st_local("unsafe", strofreal(any(strpos(st_local("`path'"), (char(34), char(36), char(96), char(10), char(13), char(`windows' ? 37 : 92))))))
        if `unsafe' {
            display as error "stdata360: the path for `path' contains a character that cannot be passed safely."
            stdata360_program_failed
        }
    }
    tempname fh
    local matched 0
    capture {
        file open `fh' using "`handoff'", read text
        file read `fh' line
        while !r(eof) & !`matched' {
            mata: st_local("matched", strofreal(st_local("line")=="HANDOFF_VERSION = "+char(34)+st_local("version")+char(34)))
            if !`matched' file read `fh' line
        }
        file close `fh'
    }
    if _rc == 1 exit 1
    if !`matched' {
        stdata360_guidance handoff_unavailable
        stdata360_fail handoff_unavailable
    }

    capture {
        if !`windows' {
            file open `fh' using "`script'", write text
            // On macOS these can redirect Python even with -E.
            file write `fh' "unset __PYVENV_LAUNCHER__ PYTHONEXECUTABLE" _n
            file write `fh' `"exec "\$1" -E -P -B -X utf8 "\$2" "\$3" "\$4" "\$5" "\$6" "\$7" >"\$8" 2>&1"' _n
            file close `fh'
            shell /bin/sh "`script'" "`python_exec'" "`handoff'" "`mode'" "`request'" "`result'" "`message'" "`data'" "`log'"
        }
        else {
            shell "`python_exec'" -E -P -B -X utf8 "`handoff'" "`mode'" "`request'" "`result'" "`message'" "`data'" >"`log'" 2>&1
        }
    }
    if _rc == 1 exit 1
    if _rc stdata360_program_failed "`log'"
    return local python_exec : copy local python_exec
    return scalar started = `started'
end

// Read only the agreed keys. Never expand text from the file as Stata code.
program define stdata360_result, rclass
    version 16
    args fh mode table
    local required status failure python_version pyxcore_version pyxcore_commit pyxcore_url warning note
    local keys `required'
    if "`mode'" == "get" local keys `keys' table_rows table_columns text_measures
    local listing = inlist("`mode'", "datasets", "describe")
    if `listing' local keys `keys' table_rows table_columns message_lines
    if "`mode'" == "choose" local keys `keys' message_lines rows filters command
    local fields 0
    file read `fh' line
    while !r(eof) {
        mata: st_local("field", substr(st_local("line"),1,strpos(st_local("line"),"=")-1))
        mata: st_local("value", substr(st_local("line"),strpos(st_local("line"),"=")+1,.))
        mata: st_local("valid", strofreal(strpos(st_local("line"),"=")>1 & regexm(st_local("field"),"^[a-z_]+[0-9]*$") & strlen(st_local("field"))<=20))
        if !`valid' exit 198
        if !strpos(" `keys' ", " `field' ") & !((`listing' | "`mode'"=="get") & regexm("`field'", "^(name|type)_[1-9][0-9]*$")) exit 198
        if "`seen_`field''" != "" exit 198
        local seen_`field' 1
        local ++fields
        local x_`field' : copy local value
        file read `fh' line
    }
    foreach field of local required {
        if "`seen_`field''" == "" exit 198
    }
    mata: st_local("valid", strofreal(any(st_local("x_status"):==("ok","error")) & any(st_local("x_failure"):==("","pyxcore_missing","pyxcore_untested","download_failed","transfer_failed","request_refused","no_data"))))
    if !`valid' exit 198
    mata: st_local("valid", strofreal(any(st_local("x_warning"):==("","source_unknown","source_differs")) & any(st_local("x_note"):==("","python_untested"))))
    if !`valid' exit 198
    if ("`x_status'"=="ok") != ("`x_failure'"=="") exit 198
    if "`mode'"=="check" & !inlist("`x_failure'", "", "pyxcore_missing", "pyxcore_untested") exit 198
    if "`mode'"=="choose" & "`x_status'"=="ok" {
        // There is no table. Even an empty command or count needs its key.
        if `fields' != `: word count `keys'' exit 198
        mata: st_local("valid", strofreal(regexm(st_local("x_message_lines"),"^[1-9][0-9]*$") & regexm(st_local("x_rows"),"^[0-9]*$")))
        if !`valid' exit 198
    }
    else if "`mode'"!="check" & "`x_status'"=="ok" {
        if `listing' local lines message_lines
        foreach field in table_rows table_columns `lines' {
            mata: st_local("valid", strofreal(regexm(st_local("x_`field'"),"^[1-9][0-9]*$")))
            if !`valid' exit 198
        }
        if `x_table_columns' > 32767 exit 198
        if !`listing' & "`seen_text_measures'" == "" exit 198
        if `fields' != `: word count `keys'' + 2 * `x_table_columns' exit 198
        forvalues i = 1/`x_table_columns' {
            mata: st_local("valid", strofreal(regexm(st_local("x_name_`i'"),"^[a-zA-Z_][a-zA-Z_0-9]*$") & strlen(st_local("x_name_`i'"))<=32))
            if !`valid' exit 198
            mata: st_local("valid", strofreal(regexm(st_local("x_type_`i'"),"^(str[1-9][0-9]*|int|float|double)$")))
            if !`valid' exit 198
            local type `x_type_`i''
            if substr("`type'", 1, 3) == "str" {
                if real(substr("`type'", 4, .)) > 2045 exit 198
                // Rebuild the list in table order, using only checked names.
                mata: st_local("listed", strofreal(strpos(" "+st_local("x_text_measures")+" ", " "+st_local("x_name_`i'")+" ")>0))
                if `listed' local measures `measures' `x_name_`i''
            }
            local names `names' `x_name_`i''
            local types `types' `type'
        }
        local unique : list uniq names
        mata: st_local("valid", strofreal(st_local("unique")==st_local("names") & st_local("measures")==st_local("x_text_measures")))
        if !`valid' exit 198
        // Even a screen-only listing must be the table that was requested.
        if `listing' {
            local expected_datasets agency dataflow version name
            local expected_describe column name role in_filters codes codes_with_data
            local expected_codes code name has_data
            if "`names'" != "`expected_`table''" exit 198
            local text = cond("`table'"=="datasets", 4, cond("`table'"=="codes", 2, 3))
            forvalues i = 1/`x_table_columns' {
                local type : word `i' of `types'
                if `i' <= `text' & substr("`type'",1,3) != "str" exit 198
                if `i' > `text' & "`type'" != "double" exit 198
            }
        }
        return local names : copy local names
        return local types : copy local types
    }
    else if `fields' != `: word count `required'' exit 198
    foreach field of local keys {
        return local `field' : copy local x_`field'
    }
end

// Pass raw text by scalar name. Never expand it as command text or interpret
// its braces as Stata markup. Only the caller chooses the display style.
program define stdata360_text
    version 16
    args line style
    tempname escaped
    mata: st_strscalar("`escaped'", subinstr(subinstr(subinstr(st_strscalar("`line'"), "}", char(0)), "{", "{c -(}"), char(0), "{c )-}"))
    if "`style'" == "error" {
        mata: errprintf("%s\n", st_strscalar("`escaped'"))
    }
    else if "`style'" == "subcommand" {
        mata: errprintf("stdata360: %s%s%s is not a subcommand. Type {stata stdata360 setup}, {stata stdata360 check}, {cmd:stdata360 choose}, {cmd:stdata360 datasets}, {cmd:stdata360 describe} or {cmd:stdata360 get}.\n", char(34), st_strscalar("`escaped'"), char(34))
    }
    else if "`style'" == "command" {
        mata: errprintf("           {cmd:%s}\n", st_strscalar("`escaped'"))
    }
    else {
        mata: printf("%s\n", st_strscalar("`escaped'"))
    }
end

// Python has escaped the message. The log is raw, so escape its braces here.
program define stdata360_messages
    version 16
    args path tail
    tempname fh
    local count 0
    file open `fh' using "`path'", read text
    file read `fh' line
    while !r(eof) {
        if "`tail'" == "" {
            mata: errprintf("%s\n", st_local("line"))
        }
        else {
            forvalues i = 1/4 {
                local next = `i' + 1
                local last`i' : copy local last`next'
            }
            local last5 : copy local line
            local count = min(5, `count' + 1)
        }
        file read `fh' line
    }
    file close `fh'
    if "`tail'" != "" & `count' > 0 {
        tempname raw
        forvalues i = `=6-`count''/5 {
            mata: st_strscalar("`raw'", st_local("last`i'"))
            stdata360_text `raw' error
        }
    }
end

program define stdata360_program_failed
    version 16
    args log
    display as error "stdata360: the separate Python program did not return a usable result."
    if "`log'" != "" {
        capture confirm file "`log'"
        if _rc == 1 exit 1
        if !_rc capture noisily stdata360_messages "`log'" tail
        if _rc == 1 exit 1
    }
    display as error "  On a Mac, type {cmd:stdata360 setup} to check the private Python."
    stdata360_fail program_failed
end

program define stdata360_copy_failed
    version 16
    display as error "stdata360: the table could not be copied exactly."
    display as error "  Nothing was created (transfer_failed). Your data, frames and settings are unchanged."
    stdata360_fail transfer_failed
end

program define stdata360_error
    version 16
    args failure message pyexec started
    capture noisily stdata360_messages "`message'"
    if _rc == 1 exit 1
    if _rc stdata360_program_failed
    if inlist("`failure'", "pyxcore_missing", "pyxcore_untested") {
        stdata360_guidance `failure' "" "`pyexec'" `started'
    }
    else {
        display as error "  Nothing was created (`failure'). Your data, frames and settings are unchanged."
    }
    stdata360_fail `failure'
end

program define stdata360_check, rclass
    version 16
    if `"`macval(0)'"' != "" {
        display as error "{cmd:stdata360 check} takes no arguments and no options."
        exit 198
    }
    stdata360_settings
    local version "`r(version)'"
    local endpoint "`r(endpoint)'"
    local tested_python "`r(python_tested)'"
    foreach name in pyxcore_version pyxcore_commit pyxcore_archive {
        local tested_`name' "`r(`name')'"
    }

    // Keep the files here so they live through the last read.
    tempfile request result message data log
    nobreak {
        capture mata: st_local("out", strofreal(fopen(st_local("request"), "w")))
        if _rc stdata360_program_failed
        capture {
            foreach name in tested_python tested_pyxcore_version tested_pyxcore_commit tested_pyxcore_archive {
                mata: fwrite(strtoreal(st_local("out")), "`name'"+char(0)+st_local("`name'")+char(0))
            }
        }
        local rc = _rc
        capture mata: fclose(strtoreal(st_local("out")))
        if _rc | `rc' stdata360_program_failed
    }
    stdata360_run check "`request'" "`result'" "`message'" "`data'" "`log'"
    local python_exec `"`r(python_exec)'"'
    local started = r(started)
    tempname fh
    capture {
        file open `fh' using "`result'", read text
        stdata360_result `fh' check
        foreach field in failure python_version pyxcore_version pyxcore_commit pyxcore_url warning note {
            mata: st_local("`field'", st_global("r(`field')"))
        }
        file close `fh'
    }
    if _rc == 1 exit 1
    if _rc stdata360_program_failed "`log'"
    tempname report
    if "`failure'" != "" {
        if inlist("`failure'", "pyxcore_missing", "pyxcore_untested") {
            mata: st_strscalar("`report'", "  Python "+st_local("python_version")+" at "+st_local("python_exec")+", py-xcore version: "+st_local("pyxcore_version"))
            stdata360_text `report' error
        }
        stdata360_error `failure' "`message'" "`python_exec'" `started'
    }

    display as text "stdata360 check (pilot version `version')"
    display as text "  Stata `c(stata_version)'"
    mata: st_strscalar("`report'", "  Python "+st_local("python_version")+" at "+st_local("python_exec"))
    stdata360_text `report'
    mata: st_local("source", st_local("pyxcore_url")!="" ? " from "+st_local("pyxcore_url") : (st_local("pyxcore_commit")!="" ? ", commit "+st_local("pyxcore_commit") : ", source not recorded"))
    mata: st_strscalar("`report'", "  py-xcore "+st_local("pyxcore_version")+st_local("source"))
    stdata360_text `report'
    display as text "  Service: `endpoint'"
    display as text "           (Data360 test service; this check does not contact it)"
    if "`warning'" == "source_unknown" {
        display as text "  Warning: this py-xcore installation does not record where it comes from."
    }
    if "`warning'" == "source_differs" {
        display as text "  Warning: this py-xcore comes from another source than the tested one."
    }
    if "`warning'" != "" {
        display as text `"           The tested source is `tested_pyxcore_archive'"'
        display as text "           (commit `tested_pyxcore_commit')."
    }
    if "`note'" == "python_untested" {
        mata: st_strscalar("`report'", "  Note: Python "+st_local("python_version")+" is in the supported range, but only Python "+st_local("tested_python")+" has been tested.")
        stdata360_text `report'
    }
    display as text "  The setup is ready."

    foreach field in note warning endpoint pyxcore_url pyxcore_commit pyxcore_version python_exec python_version {
        return local `field' : copy local `field'
    }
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
    tempname report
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
            `"`current'"' 1
        stdata360_fail python_other_started
    }

    // Write the script to a temporary file.
    tempfile script status compilation
    capture stdata360_setup_script `"`script'"'
    if _rc {
        display as error "stdata360: setup could not write its script to a temporary file:"
        scalar `report' = `"  `script'"'
        stdata360_text `report' error
        display as error "  Nothing was changed."
        stdata360_fail setup_failed
    }

    scalar `report' = `"Setting up a private Python for stdata360 in `home'."'
    stdata360_text `report'
    display as text "The first time, this downloads about 100 to 200 MB and can take a few minutes."
    display as text "Stata waits until it is done."
    capture stdata360_setup_run "`script'" "`status'" "`home'" "`private_python'" "`pyxcore_archive'" "`pyxcore_version'" "`uv_installer'" "`pyxcore_constraints'" prepare

    capture confirm file `"`status'"'
    if _rc {
        display as error "stdata360: setup did not finish: its script left no result."
        scalar `report' = `"  The log, if any, is `log'"'
        stdata360_text `report' error
        stdata360_fail setup_failed
    }
    stdata360_setup_status `"`status'"'
    foreach key in status step uv python_exec python_version pyxcore_version compiled {
        local s_`key' `"`r(`key')'"'
    }
    if "`s_compiled'" == "pending" {
        // The script checked that compiling can proceed. Show progress before
        // Stata starts waiting again, and keep the result of the working setup.
        display as text "Preparing files so stdata360 starts faster."
        capture stdata360_setup_run "`script'" "`compilation'" "`home'" "`private_python'" "`pyxcore_archive'" "`pyxcore_version'" "`uv_installer'" "`pyxcore_constraints'" compile
        local s_compiled failed
        capture confirm file `"`compilation'"'
        if !_rc {
            stdata360_setup_status `"`compilation'"'
            if inlist("`r(compiled)'", "made", "present") local s_compiled "`r(compiled)'"
        }
    }

    if inlist("`s_status'", "ready", "already") {
        if "`s_status'" == "ready" {
            display as text "stdata360 setup: the private Python is ready."
        }
        else if "`s_compiled'" == "made" {
            display as text "stdata360 now starts faster."
        }
        else if "`s_compiled'" == "present" {
            display as text "stdata360 setup: already set up. Nothing was changed."
        }
        if "`s_compiled'" == "failed" {
            display as text "stdata360 works as usual. Setup could not prepare the faster start. See the log below."
        }
        scalar `report' = `"  Python `s_python_version' at `s_python_exec'"'
        stdata360_text `report'
        scalar `report' = "  py-xcore `s_pyxcore_version'"
        stdata360_text `report'
        scalar `report' = `"  Log: `log'"'
        stdata360_text `report'
        display as text "  Next, type {cmd:stdata360 check}."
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
        scalar `report' = `"  Details are in the log: `log'"'
        stdata360_text `report' error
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
        scalar `report' = "stdata360: setup failed while `what'."
        stdata360_text `report' error
        if "`s_step'" == "busy" {
            scalar `report' = `"  If no other setup is running, delete the folder `home'/setup.lock,"'
            stdata360_text `report' error
            display as error "  then type {stata stdata360 setup} again."
        }
        if "`s_step'" == "not_ours" {
            scalar `report' = `"  `home'/python or `home'/cache is not setup's own. Setup deleted nothing."'
            stdata360_text `report' error
            display as error "  Move those files, or set STDATA360_HOME to a folder used only by stdata360."
        }
        if inlist("`s_step'", "folder", "log", "arguments") {
            scalar `report' = `"  No log could be written in `home'."'
            stdata360_text `report' error
        }
        else {
            scalar `report' = `"  Details are in the log: `log'"'
            stdata360_text `report' error
        }
        if !inlist("`s_step'", "busy", "not_ours") {
            display as error "  Type {stata stdata360 setup} again to retry. It starts over and builds the"
            display as error "  private Python again."
        }
    }
    else {
        scalar `report' = `"stdata360: setup ended with an unknown result (`s_status')."'
        stdata360_text `report' error
        scalar `report' = `"  Details are in the log: `log'"'
        stdata360_text `report' error
    }
    stdata360_fail setup_failed
end

// Run either phase through the same shell command.
program define stdata360_setup_run
    version 16
    args script status home private_python pyxcore_archive pyxcore_version uv_installer pyxcore_constraints phase
    tempname fh
    file open `fh' using `"`status'.phase"', write text replace
    file write `fh' "`phase'" _n
    file close `fh'
    shell /bin/sh "`script'" "`status'" "`home'" "`private_python'" "`pyxcore_archive'" "`pyxcore_version'" "`uv_installer'" "`pyxcore_constraints'"
    capture erase `"`status'.phase"'
end

// Read the script result as key=value lines, including paths with spaces.
program define stdata360_setup_status, rclass
    version 16
    args status
    tempname fh
    file open `fh' using `"`status'"', read text
    file read `fh' line
    while r(eof) == 0 {
        local equals = strpos(`"`macval(line)'"', "=")
        if `equals' > 1 {
            local key = substr(`"`macval(line)'"', 1, `equals' - 1)
            if inlist("`key'", "status", "step", "uv", "python_exec", ///
                "python_version", "pyxcore_version", "compiled") {
                return local `key' = substr(`"`macval(line)'"', `equals' + 1, .)
            }
        }
        file read `fh' line
    }
    file close `fh'
end

* ---- 6. Setup messages -------------------------------------------------------
// One message per setup failure: what was found, what is needed, and the
// exact next command. Every line is error text. The commands shown here are
// for the user to type; this file never runs them.
program define stdata360_guidance
    version 16
    args failure pyversion pyexec started
    tempname report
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
    if "`r(unsafe)'" != "1" {
        if `"`r(home)'"' != "" local home `"`r(home)'"'
    }
    local private = `"`r(exec)'"' != "" & `"`pyexec'"' == `"`r(exec)'"'
    local after "Then type {cmd:stdata360 check}."

    if "`failure'" == "python_unavailable" {
        display as error "stdata360: Stata finds no Python on this computer."
        display as error "  Found:   no Python. Stata's own check (python query) returned code 111."
        display as error "  Needed:  `range' that Stata can find. `tested'."
        display as error "  What to do:"
        stdata360_guidance_easiest `easiest' `"`after'"' `pyxcore_version'
        display as error "    1. Install `range' yourself. `tested'."
        display as error "    2. In Stata, type:"
        display as error `"           {cmd:python set exec "<full path to python>"}"'
        display as error `"       Add {cmd:, permanently} if Stata should remember it."'
        display as error "    3. Type:"
        display as error "           {cmd:stdata360 check}"
    }
    else if "`failure'" == "python_unsupported" {
        display as error "stdata360: the Python that Stata uses is outside the supported range."
        scalar `report' = `"  Found:   Python `pyversion' at `pyexec'"'
        stdata360_text `report' error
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
        display as error "  Found:   stdata360_handoff.py is missing, unreadable or a different version."
        display as error "  Needed:  the stdata360_handoff.py that was installed together with this"
        display as error "           command (version `version')."
        display as error "  What to do:"
        display as error "    1. Install the package again, from the place you installed it from:"
        display as error `"           {cmd:net install stdata360, replace from("<folder or web address>")}"'
        display as error "    2. Type {cmd:stdata360 check}."
    }
    else if inlist("`failure'", "pyxcore_missing", "pyxcore_untested") {
        if "`failure'" == "pyxcore_missing" {
            display as error "stdata360: the selected Python could not load the Python library py-xcore."
        }
        else {
            display as error "stdata360: the installed py-xcore is not the tested version."
        }
        display as error "  Needed:  py-xcore `pyxcore_version'. It is the only version this pilot runs with."
        display as error "  What to do:"
        if `private' {
            display as error "    1. Type {cmd:stdata360 setup} to rebuild the private Python."
            display as error "       If Stata is running that Python, restart Stata before setup."
            display as error "    2. Type {cmd:stdata360 check}."
        }
        else {
            stdata360_guidance_easiest `easiest' `"`after'"' `pyxcore_version'
            display as error "    1. In a terminal, not in Stata (on Windows, in PowerShell), install the"
            display as error "       tested version into that Python:"
            mata: st_strscalar("`report'", st_local("manual_install"))
            stdata360_text `report' command
            display as error "    2. Type {cmd:stdata360 check}."
            display as error "  If py-xcore `pyxcore_version' is in another Python, point Stata to it:"
            if `started' display as error "  Restart Stata first because Python has already started."
            display as error `"           {cmd:python set exec "<full path to that python>"}"'
        }
    }
    else if "`failure'" == "python_other_started" {
        display as error "stdata360: Stata is using stdata360's private Python. Restart Stata, then"
        display as error "  type {cmd:stdata360 setup}. Nothing was changed."
        scalar `report' = `"  Found:   Python `pyversion' at `pyexec', already started in this session."'
        stdata360_text `report' error
        display as error "  Setup never rebuilds a Python that Stata is using, and Stata cannot stop"
        display as error "  Python once it has started in a session."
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
        display as error "    3. If Python has started, restart Stata. Then type:"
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
    scalar `report' = `"  installs only into `home'."'
    stdata360_text `report' error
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
// Select by key or by name. Reserve a temporary frame before the download.
// Check every column there so a failed copy leaves the user's frames alone.

program define stdata360_get, rclass
    version 16
    // Every syntax error gives code 198, as the help file says.
    capture noisily syntax , Agency(string) Dataflow(string) [Key(string) ///
        Filters(string) STart(string) End(string) frame(string)]
    if _rc == 1 exit 1
    if _rc exit 198

    // With both, the service silently ignores the filters.
    local has_key : length local key
    local has_filters : length local filters
    if `has_key' & `has_filters' {
        display as error "stdata360: choose either key() or filters(). With both, Data360 ignores filters()."
        exit 198
    }
    if !`has_key' & !`has_filters' {
        display as error "stdata360: specify key() or filters() to choose the data to download."
        exit 198
    }

    // Pass names of scalars, so option text is never run as code.
    local options agency dataflow key filters start end
    foreach option of local options {
        tempname value
        mata: st_strscalar("`value'", st_local("`option'"))
        stdata360_option `option' `value'
        local values `values' `value'
    }
    tempname target copy_frame
    mata: st_strscalar("`target'", st_local("frame"))
    stdata360_frame `target' `copy_frame'
    local frame "`r(frame)'"

    // Keep the files here so they live through the last read.
    tempfile request result message data log
    tempname fh report
    stdata360_request "`request'" "`options'" "`values'"
    local version "`r(version)'"
    local endpoint "`r(endpoint)'"
    stdata360_response get "`request'" "`result'" "`message'" "`data'" "`log'" `fh' `report'
    foreach field in python_version pyxcore_version table_rows table_columns names types text_measures {
        mata: st_local("`field'", st_global("r(`field')"))
    }

    // Read notes before publishing. Display them only after a successful copy.
    capture {
        file open `fh' using "`message'", read text
        local count 0
        foreach name of local text_measures {
            local ++count
            file read `fh' note`count'
            if r(eof) exit 198
        }
        file read `fh' extra
        if !r(eof) exit 198
        file close `fh'
    }
    if _rc == 1 exit 1
    if _rc stdata360_program_failed "`log'"

    stdata360_copy `copy_frame' "`data'" `table_rows' `table_columns' "`names'" "`types'"
    local rows `table_rows'
    local columns `table_columns'

    nobreak {
        capture noisily frame rename `copy_frame' `frame'
        if _rc stdata360_copy_failed
        forvalues i = 1/`count' {
            mata: printf("%s\n", st_local("note`i'"))
        }
        local look "list in 1/`=min(5, `rows')'"
        local rows_word = cond(`rows' == 1, "row", "rows")
        local columns_word = cond(`columns' == 1, "column", "columns")
        display as text "stdata360: frame `frame' created, `rows' `rows_word' and" ///
            " `columns' `columns_word'. Look at it with: " ///
            `"{stata "frame `frame': `look'":frame `frame': `look'}"'

        return local version "`version'"
        return local python_version : copy local python_version
        return local pyxcore_version : copy local pyxcore_version
        return local endpoint "`endpoint'"
        return local text_measures : copy local text_measures
        return local end : copy local end
        return local start : copy local start
        return local filters : copy local filters
        return local key : copy local key
        return local dataflow : copy local dataflow
        return local agency : copy local agency
        return scalar k = `columns'
        return scalar N = `rows'
        return local frame "`frame'"
    }
end

// A listing always goes to Results. Reserve space only for a requested copy.
program define stdata360_listing, rclass
    version 16
    gettoken mode 0 : 0, parse(" ,")
    local table `mode'
    if "`mode'" == "dialog" {
        capture local size = `.stdata360_dlg.column_t.arrnels'
        if _rc == 1 exit 1
        if _rc {
            display as error "Open the dialog with {cmd:db stdata360} first."
            exit 198
        }
        capture noisily syntax , agency(string) [dataflow(string) filters(string) ///
            start(string) end(string) column(string) keep(string) action(string) code(string)]
        local rc = _rc
        local mode choose
        local view dialog
        local options agency dataflow filters start end column keep add letter search view action code
    }
    else if "`mode'" == "datasets" {
        capture noisily syntax [, agency(string) frame(string)]
        local rc = _rc
        local options agency
    }
    else if "`mode'" == "choose" {
        capture noisily syntax , Agency(string) Dataflow(string) [Filters(string) ///
            STart(string) End(string) Column(string) Keep(string) add Letter(string) search(string)]
        local rc = _rc
        if "`add'" != "" local add 1
        local view screen
        local options agency dataflow filters start end column keep add letter search view action code
    }
    else {
        capture noisily syntax , agency(string) dataflow(string) [column(string) all frame(string)]
        local rc = _rc
        local options agency dataflow column all
    }
    if `rc' == 1 exit 1
    if `rc' exit 198

    mata: st_local("wildcard", strofreal(st_local("agency")=="*"))
    if `wildcard' & "`mode'" != "choose" local agency
    if "`all'" != "" local all 1
    foreach option of local options {
        mata: st_local("`option'", strtrim(st_local("`option'"))=="" ? "" : st_local("`option'"))
        tempname value
        mata: st_strscalar("`value'", st_local("`option'"))
        stdata360_option `option' `value'
        local values `values' `value'
    }
    if "`mode'" != "datasets" {
        foreach option in agency dataflow {
            if "`view'" == "dialog" & "`option'" == "dataflow" continue
            local length : length local `option'
            if !`length' {
                display as error "stdata360: `mode' needs `option'()."
                exit 198
            }
        }
        local length : length local column
        if "`mode'" == "choose" {
            local letters : length local letter
            local words : length local search
            if !`length' & ("`add'" != "" | `letters' | `words') {
                display as error "stdata360: add, letter() and search() need column()."
                exit 198
            }
            if `letters' & `words' {
                display as error "stdata360: use either letter() or search()."
                exit 198
            }
            mata: st_local("valid", strofreal(regexm(strlower(st_local("letter")), "^([a-z]|other)?$")))
            if !`valid' {
                display as error "stdata360: letter() needs one letter from A to Z or other."
                exit 198
            }
            // Compare whole names, without expanding any user text.
            mata: st_local("chosen", " "+invtokens(tokens(subinstr(subinstr(st_local("filters"), ",", " "), "=", " = ")))+" ")
            mata: st_local("found", strofreal(strpos(st_local("chosen")," "+st_local("column")+" = ")>0))
            if "`add'" != "" & !`found' {
                display as error "stdata360: add needs a column with a chosen code in filters()."
                exit 198
            }
        }
        else if `length' local table codes
        else if "`all'" != "" {
            display as error "stdata360: all needs column()."
            exit 198
        }
    }

    mata: st_local("frame", strtrim(st_local("frame")))
    local save : length local frame
    if `save' {
        tempname target copy_frame
        mata: st_strscalar("`target'", st_local("frame"))
        stdata360_frame `target' `copy_frame'
        local frame "`r(frame)'"
    }
    tempfile request result message data log
    tempname fh report
    stdata360_request "`request'" "`options'" "`values'"
    local version "`r(version)'"
    local endpoint "`r(endpoint)'"
    stdata360_response `mode' "`request'" "`result'" "`message'" "`data'" "`log'" `fh' `report' `table'
    if "`mode'" == "choose" local detail rows filters command
    foreach field in python_version pyxcore_version table_rows table_columns names types message_lines `detail' {
        mata: st_local("`field'", st_global("r(`field')"))
    }

    if "`view'" == "dialog" {
        foreach key in agency dataflow start end rows filters command {
            tempname expected
            mata: st_strscalar("`expected'", st_local("`key'"))
            local checks `checks' `expected'
        }
        capture stdata360_dialog_read "`message'" `message_lines' `checks'
        if _rc == 1 exit 1
        if _rc stdata360_program_failed "`log'"
        nobreak return add
        exit
    }

    // A cut-off message must not leave a frame or show part of a command.
    capture {
        file open `fh' using "`message'", read text
        forvalues i = 1/`message_lines' {
            file read `fh' line`i'
            if r(eof) exit 198
        }
        file read `fh' extra
        if !r(eof) exit 198
        file close `fh'
    }
    if _rc == 1 exit 1
    if _rc stdata360_program_failed "`log'"
    if `save' {
        stdata360_copy `copy_frame' "`data'" `table_rows' `table_columns' "`names'" "`types'"
    }
    nobreak {
        if `save' {
            capture noisily frame rename `copy_frame' `frame'
            if _rc stdata360_copy_failed
        }
        forvalues i = 1/`message_lines' {
            mata: printf("%s\n", st_local("line`i'"))
        }
        foreach field in version endpoint python_version pyxcore_version agency {
            return local `field' : copy local `field'
        }
        if "`mode'" == "choose" {
            foreach field in dataflow filters command {
                return local `field' : copy local `field'
            }
            return scalar N = real("`rows'")
            exit
        }
        return local frame : copy local frame
        if "`mode'" == "describe" {
            return local dataflow : copy local dataflow
            return local column : copy local column
        }
        return scalar N = `table_rows'
    }
end

// The controls see only safe values. Names travel as text, never as commands.
program define stdata360_dialog_read, rclass
    version 16
    args path count expected_agency expected_dataflow expected_start expected_end expected_rows expected_filters expected_command
    tempname fh raw
    file open `fh' using "`path'", read text
    local keys agency dataflow filters keep column start end rows command allowed notice
    local low 1
    local high 0
    local bytes 0
    local n_dataset 0
    local n_column 0
    local n_code 0
    forvalues i = 1/`count' {
        file read `fh' line
        if r(eof) exit 198
        mata: st_local("valid", strofreal(!ustrinvalidcnt(st_local("line"))))
        if !`valid' exit 198
        local bytes = `bytes' + `: length local line' + 1
        if `i' == `count' {
            mata: st_local("valid", strofreal(st_local("line")=="end"+char(9)+strtrim(strofreal(`high'*65536+`low',"%12.0f"))))
            if !`valid' exit 198
            continue
        }
        // Adler-32 counts every byte, including tabs and line endings.
        mata: st_local("high", strofreal(mod(`high'+sum(`low':+runningsum(ascii(st_local("line")+char(10)))),65521)))
        mata: st_local("low", strofreal(mod(`low'+sum(ascii(st_local("line")+char(10))),65521)))
        local key : word `i' of `keys'
        if "`key'" != "" {
            mata: st_local("valid", strofreal(strpos(st_local("line"),"`key'"+char(9))==1))
            if !`valid' exit 198
            mata: st_local("d_`key'", substr(st_local("line"),strlen("`key'")+2,.))
            continue
        }
        foreach part in kind status value {
            mata: st_local("tab", strofreal(strpos(st_local("line"),char(9))))
            if !`tab' exit 198
            mata: st_local("`part'", substr(st_local("line"),1,`tab'-1))
            mata: st_local("line", substr(st_local("line"),`tab'+1,.))
        }
        mata: st_local("valid", strofreal(any(st_local("kind"):==("dataset","column","code")) & st_local("value")!=""))
        if !`valid' exit 198
        if "`kind'" == "column" {
            mata: st_local("valid", strofreal(any(st_local("status"):==("open","kept","only","chosen","fixed"))))
            if `n_code' exit 198
        }
        else {
            mata: st_local("valid", strofreal(any(st_local("status"):==("0","1"))))
        }
        if !`valid' exit 198
        // The visible label still shows the reason. Never send this ID back.
        if inlist("`status'", "fixed", "0") local value ?
        else {
            mata: st_local("valid", strofreal(regexm(st_local("value"),"^[A-Za-z0-9_.-]+$") & strlen(st_local("value"))<=5000))
            if !`valid' exit 198
        }
        local ++n_`kind'
        local j = `n_`kind''
        local `kind'_v`j' : copy local value
        mata: st_local("line", subinstr(subinstr(subinstr(subinstr(st_local("line"),"%09",char(9)),"%0A",char(10)),"%0D",char(13)),"%25","%"))
        if !inrange(`: length local line',1,2000) exit 198
        local `kind'_t`j' : copy local line
    }
    file read `fh' extra
    if !r(eof) exit 198
    file close `fh'
    if strlen(fileread("`path'")) != `bytes' exit 198
    if `count' <= `: word count `keys'' exit 198
    foreach key in rows filters command agency dataflow start end {
        mata: st_local("valid", strofreal(st_local("d_`key'")==st_strscalar("`expected_`key''")))
        if !`valid' exit 198
    }
    foreach key in agency dataflow column start end {
        mata: st_local("valid", strofreal(regexm(st_local("d_`key'"),"^[A-Za-z0-9_.-]*$")))
        if !`valid' exit 198
    }
    mata: st_local("valid", strofreal(regexm(st_local("d_filters"),"^[A-Za-z0-9_.= -]*$") & regexm(st_local("d_keep"),"^[A-Za-z0-9_. -]*$") & regexm(st_local("d_allowed"),"^[01]$")))
    if !`valid' exit 198
    mata: st_local("valid", strofreal(st_local("d_command")=="" | regexm(st_local("d_command"),"^stdata360 get, agency[(][A-Za-z0-9_.-]+[)] dataflow[(][A-Za-z0-9_.-]+[)] [A-Za-z0-9_.=*() -]+$")))
    if !`valid' exit 198
    if "`d_dataflow'" == "" {
        if !`n_dataset' | `n_column' | `n_code' exit 198
        local lists dataset column code
    }
    else {
        if `n_dataset' exit 198
        local lists column code
    }

    // Break can interrupt the request and all checks, but never half a list.
    nobreak {
        foreach kind of local lists {
            .stdata360_dlg.`kind'_t.Arrdropall
            .stdata360_dlg.`kind'_v.Arrdropall
            // Stata can select the first row before the user clicks.
            .stdata360_dlg.`kind'_t[1] = "Choose a `kind'"
            .stdata360_dlg.`kind'_v[1] = "!"
            forvalues j = 1/`n_`kind'' {
                local pos = `j' + 1
                mata: st_strscalar("`raw'", st_local("`kind'_t`j'"))
                .stdata360_dlg.`kind'_t[`pos'] = (scalar(`raw'))
                .stdata360_dlg.`kind'_v[`pos'] = "``kind'_v`j''"
            }
        }
        foreach key of local keys {
            return local `key' : copy local d_`key'
        }
    }
end

program define stdata360_option
    version 16
    args option value
    mata: st_local("`option'", st_strscalar("`value'"))
    // Stata's syntax command adds spaces inside very long unquoted values, so
    // such values would not reach py-xcore unchanged. Refuse them.
    mata: st_local("invalid", strofreal(ustrinvalidcnt(st_local("`option'"))))
    if `invalid' {
        display as error "stdata360: the text in `option'() is not in UTF-8."
        display as error "  Retype it or convert the do-file with {cmd:unicode translate}."
        exit 198
    }
    local length : length local `option'
    if `length' > 5000 {
        display as error "stdata360: the value in `option'() is longer than 5,000 bytes."
        display as error "  A plain letter takes one byte; a letter with an accent takes two or more."
        display as error "  Values this long are not supported in the pilot. Nothing was downloaded."
        exit 198
    }
end

program define stdata360_frame, rclass
    version 16
    args target copy_frame
    mata: st_local("frame", st_strscalar("`target'"))
    // Reuse a free number. Only 110 means that a name is taken.
    mata: st_local("frame", strtrim(st_local("frame")))
    local length : length local frame
    if !`length' {
        local number 0
        local rc 110
        while `rc' == 110 {
            local ++number
            local frame data360_`number'
            capture confirm new frame `frame'
            local rc = _rc
        }
        if `rc' exit `rc'
    }
    capture confirm new frame `macval(frame)'
    if _rc == 1 exit 1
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

    // A free name does not guarantee room. Stata drops this frame on error or Break.
    capture frame create `copy_frame'
    if _rc == 1 exit 1
    if _rc == 123 {
        display as error "stdata360: Stata has no room for another frame. Nothing was downloaded."
        stdata360_fail transfer_failed
    }
    if _rc stdata360_copy_failed
    return local frame "`frame'"
end

program define stdata360_request, rclass
    version 16
    args request options values
    stdata360_settings
    local version "`r(version)'"
    local endpoint "`r(endpoint)'"
    local tested_python "`r(python_tested)'"
    foreach name in pyxcore_version pyxcore_commit pyxcore_archive {
        local tested_`name' "`r(`name')'"
    }

    foreach name of local options {
        gettoken value values : values
        mata: st_local("`name'", st_strscalar("`value'"))
    }
    nobreak {
        capture mata: st_local("out", strofreal(fopen(st_local("request"), "w")))
        if _rc stdata360_program_failed
        capture {
            foreach name in tested_python tested_pyxcore_version tested_pyxcore_commit tested_pyxcore_archive endpoint `options' {
                mata: fwrite(strtoreal(st_local("out")), "`name'"+char(0)+st_local("`name'")+char(0))
            }
        }
        local rc = _rc
        capture mata: fclose(strtoreal(st_local("out")))
        if _rc | `rc' stdata360_program_failed
    }
    return local version "`version'"
    return local endpoint "`endpoint'"
end

program define stdata360_response, rclass
    version 16
    args mode request result message data log fh report table
    local detail = cond("`mode'"=="get", "text_measures", "message_lines")
    if "`mode'" == "choose" local detail message_lines rows filters command
    stdata360_run `mode' "`request'" "`result'" "`message'" "`data'" "`log'"
    local python_exec `"`r(python_exec)'"'
    local started = r(started)
    capture {
        file open `fh' using "`result'", read text
        stdata360_result `fh' `mode' `table'
        foreach field in failure python_version pyxcore_version table_rows table_columns names types `detail' {
            mata: st_local("`field'", st_global("r(`field')"))
        }
        file close `fh'
    }
    // Stata does not close a handle named by the caller on a failed read.
    if _rc {
        local rc = _rc
        capture file close `fh'
        if `rc' == 1 exit 1
        stdata360_program_failed "`log'"
    }
    if "`failure'" != "" {
        if inlist("`failure'", "pyxcore_missing", "pyxcore_untested") {
            mata: st_strscalar("`report'", "  Python "+st_local("python_version")+" at "+st_local("python_exec")+", py-xcore version: "+st_local("pyxcore_version"))
            stdata360_text `report' error
        }
        stdata360_error `failure' "`message'" "`python_exec'" `started'
    }
    foreach field in python_version pyxcore_version table_rows table_columns names types `detail' {
        return local `field' : copy local `field'
    }
end

program define stdata360_copy
    version 16
    args copy_frame data table_rows table_columns names types
    capture noisily {
        frame `copy_frame' {
            quietly append using "`data'"
            local rows = _N
            local columns = c(k)
            if `rows' != `table_rows' | `columns' != `table_columns' {
                noisily display as error "stdata360: the copy is incomplete: the frame has `rows' rows and `columns' columns,"
                noisily display as error "  but the table has `table_rows' rows and `table_columns' columns."
                exit 8367
            }
            forvalues i = 1/`columns' {
                local expected : word `i' of `types'
                mata: st_local("column", st_varname(`i'))
                if "`column'" != "v`i'" {
                    display as error "stdata360: column `i' is named `column', expected v`i'."
                    exit 8367
                }
                local type : type v`i'
                if "`type'" != "`expected'" {
                    display as error "stdata360: column `i' has type `type', expected `expected'."
                    exit 8367
                }
                if "`type'" == "double" format v`i' %16.0g
                if substr("`type'", 1, 3) == "str" & real(substr("`type'", 4, .)) < 9 format v`i' %9s
            }
            // Rename together, since a real name can also be v1, v2, ...
            rename (v1-v`columns') (`names')
        }
    }
    if _rc == 1 exit 1
    if _rc stdata360_copy_failed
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
    local home_length : length local home
    if `home_length' & !`unsafe' {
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
    return local home : copy local home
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
    file write `fh' `"#       [prepare|compile]"' _n
    file write `fh' `"# Stata prepares first, then asks for compilation after showing progress."' _n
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
    file write `fh' `"phase=\${8:-all}"' _n
    file write `fh' `"if [ "\$#" -eq 7 ] && [ -n "\$status_file" ] && [ -f "\$status_file.phase" ]; then"' _n
    file write `fh' `"    IFS= read -r phase < "\$status_file.phase" || phase="""' _n
    file write `fh' `"    if [ "\$phase" = all ]; then phase=""; fi"' _n
    file write `fh' `"fi"' _n
    file write `fh' `""' _n
    file write `fh' `"# Stata opened from the Dock does not get Terminal's PATH, so the places where"' _n
    file write `fh' `"# uv usually lives are listed here. For tests only: STDATA360_SETUP_PATH, when"' _n
    file write `fh' `"# set and not empty, replaces this whole PATH (it must still hold the system"' _n
    file write `fh' `"# folders), so the tests can hide the uv of the computer they run on. An empty"' _n
    file write `fh' `"# value is ignored."' _n
    file write `fh' `"PATH=\${STDATA360_SETUP_PATH:-/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin:\${HOME:-/nonexistent}/.local/bin:\${HOME:-/nonexistent}/.cargo/bin}"' _n
    file write `fh' `"export PATH"' _n
    file write `fh' `""' _n
    file write `fh' `"# On macOS these two can point a Python at another one's libraries, even with -I."' _n
    file write `fh' `"# Setup would then judge a good private Python as broken and rebuild it."' _n
    file write `fh' `"unset __PYVENV_LAUNCHER__ PYTHONEXECUTABLE"' _n
    file write `fh' `""' _n
    file write `fh' `"log="""' _n
    file write `fh' `"locked=0"' _n
    file write `fh' `"uv="""' _n
    file write `fh' `"python_exec="""' _n
    file write `fh' `"found_python="""' _n
    file write `fh' `"found_pyxcore="""' _n
    file write `fh' `"compiled="""' _n
    file write `fh' `"ready_tmp="""' _n
    file write `fh' `"ready_status="""' _n
    file write `fh' `""' _n
    file write `fh' `"cleanup() {"' _n
    file write `fh' `"    if [ "\$locked" = 1 ]; then"' _n
    file write `fh' `"        if [ -n "\$ready_tmp" ]; then rm -f -- "\$ready_tmp"; fi"' _n
    file write `fh' `"        if [ -d "\$home/setup.lock/compiled" ]; then rm -rf -- "\$home/setup.lock/compiled"; fi"' _n
    file write `fh' `"        remove_cache"' _n
    file write `fh' `"        rmdir -- "\$home/setup.lock" 2>/dev/null"' _n
    file write `fh' `"    fi"' _n
    file write `fh' `"}"' _n
    file write `fh' `""' _n
    file write `fh' `"# Keep a complete result even if the disk fills during compilation."' _n
    file write `fh' `"write_status() {"' _n
    file write `fh' `"    {"' _n
    file write `fh' `"        printf 'status=%s\n' "\$1""' _n
    file write `fh' `"        printf 'step=%s\n' "\${2:-}""' _n
    file write `fh' `"        printf 'uv=%s\n' "\$uv""' _n
    file write `fh' `"        printf 'python_exec=%s\n' "\$python_exec""' _n
    file write `fh' `"        printf 'python_version=%s\n' "\$found_python""' _n
    file write `fh' `"        printf 'pyxcore_version=%s\n' "\$found_pyxcore""' _n
    file write `fh' `"        printf 'compiled=%s\n' "\$compiled""' _n
    file write `fh' `"        printf 'log=%s\n' "\$log""' _n
    file write `fh' `"        printf 'home=%s\n' "\$home""' _n
    file write `fh' `"    } > "\$status_file.tmp" 2>/dev/null &&"' _n
    file write `fh' `"    mv -f -- "\$status_file.tmp" "\$status_file" 2>/dev/null || {"' _n
    file write `fh' `"        rm -f -- "\$status_file.tmp" 2>/dev/null"' _n
    file write `fh' `"        return 1"' _n
    file write `fh' `"    }"' _n
    file write `fh' `"}"' _n
    file write `fh' `""' _n
    file write `fh' `"# finish <status> [<step>]: write the status file and stop. Always exit 0."' _n
    file write `fh' `"finish() {"' _n
    file write `fh' `"    cleanup"' _n
    file write `fh' `"    write_status "\$@""' _n
    file write `fh' `"    exit 0"' _n
    file write `fh' `"}"' _n
    file write `fh' `""' _n
    file write `fh' `"interrupted() {"' _n
    file write `fh' `"    trap '' HUP INT TERM"' _n
    file write `fh' `"    echo "Setup interrupted.""' _n
    file write `fh' `"    if [ -n "\$ready_status" ] && [ -f "\$ready" ]; then"' _n
    file write `fh' `"        compiled=failed"' _n
    file write `fh' `"        finish "\$ready_status""' _n
    file write `fh' `"    fi"' _n
    file write `fh' `"    cleanup"' _n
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
    file write `fh' `"    exec_path=\$1"' _n
    file write `fh' `"    shift"' _n
    file write `fh' `"    "\$exec_path" -I -B "\$@" -c 'import importlib.metadata as m, json, platform, py_xcore; d = m.distribution("py-xcore"); r = json.loads(d.read_text("direct_url.json") or "{}"); print(platform.python_version(), platform.machine(), d.version, r.get("url", "") if "archive_info" in r else "")'"' _n
    file write `fh' `"}"' _n
    file write `fh' `""' _n
    file write `fh' `"matches() {"' _n
    file write `fh' `"    found_minor=\$(printf '%s' "\${1%% *}" | cut -d. -f1-2)"' _n
    file write `fh' `"    [ -n "\$1" ] && [ "\$found_minor" = "\$python_version" ] && [ "\${1#* }" = "\$expected" ]"' _n
    file write `fh' `"}"' _n
    file write `fh' `""' _n
    file write `fh' `"# Keep the old ready file in place until the replacement is complete."' _n
    file write `fh' `"write_ready() {"' _n
    file write `fh' `"    ready_tmp=\$(mktemp "\$env/.stdata360-ready.XXXXXX") || return 1"' _n
    file write `fh' `"    {"' _n
    file write `fh' `"        printf 'pyxcore_version=%s\npyxcore_url=%s\npyxcore_constraints=%s\n' "\$pyxcore_version" "\$pyxcore_url" "\$constraints" &&"' _n
    file write `fh' `"        if [ "\$#" -gt 0 ]; then printf '%s\n' "\$1"; fi"' _n
    file write `fh' `"    } > "\$ready_tmp" && chmod 644 "\$ready_tmp" && mv -f -- "\$ready_tmp" "\$ready" || return 1"' _n
    file write `fh' `"    ready_tmp="""' _n
    file write `fh' `"}"' _n
    file write `fh' `""' _n
    file write `fh' `"compile_python() {"' _n
    file write `fh' `"    "\$python_exec" -I -B -X utf8 - "\$home" "\$env" "\$1" <<'PYTHON'"' _n
    file write `fh' `"import compileall"' _n
    file write `fh' `"from importlib.machinery import SourceFileLoader, SourcelessFileLoader"' _n
    file write `fh' `"from importlib.util import MAGIC_NUMBER, cache_from_source, find_spec, source_hash"' _n
    file write `fh' `"import os"' _n
    file write `fh' `"from pathlib import Path"' _n
    file write `fh' `"from py_compile import PycInvalidationMode"' _n
    file write `fh' `"import shutil"' _n
    file write `fh' `"import sys"' _n
    file write `fh' `"import sysconfig"' _n
    file write `fh' `""' _n
    file write `fh' `"home, env = (Path(p).resolve() for p in sys.argv[1:3])"' _n
    file write `fh' `"action = sys.argv[3]"' _n
    file write `fh' `""' _n
    file write `fh' `""' _n
    file write `fh' `"def within(path, folder):"' _n
    file write `fh' `"    # APFS can give the same folder several spellings."' _n
    file write `fh' `"    return any(parent.exists() and parent.samefile(folder)"' _n
    file write `fh' `"               for parent in path.resolve().parents)"' _n
    file write `fh' `""' _n
    file write `fh' `""' _n
    file write `fh' `"def check_cache(source, cache):"' _n
    file write `fh' `"    with open(cache, "rb") as file:"' _n
    file write `fh' `"        expected = MAGIC_NUMBER + b"\x03\x00\x00\x00" + source_hash(source.read_bytes())"' _n
    file write `fh' `"        if file.read(16) != expected:"' _n
    file write `fh' `"            raise ImportError(f"Invalid checked-hash file: {cache}.")"' _n
    file write `fh' `"    SourcelessFileLoader(source.stem, str(cache)).get_code(source.stem)"' _n
    file write `fh' `""' _n
    file write `fh' `""' _n
    file write `fh' `"if action == "present":"' _n
    file write `fh' `"    spec = find_spec("py_xcore")"' _n
    file write `fh' `"    if not spec or not isinstance(spec.loader, SourceFileLoader):"' _n
    file write `fh' `"        sys.exit(1)"' _n
    file write `fh' `"    source = Path(spec.origin)"' _n
    file write `fh' `"    try:"' _n
    file write `fh' `"        check_cache(source, cache_from_source(source))"' _n
    file write `fh' `"    except (OSError, ImportError, EOFError, ValueError, TypeError):"' _n
    file write `fh' `"        sys.exit(1)"' _n
    file write `fh' `"    sys.exit(0)"' _n
    file write `fh' `""' _n
    file write `fh' `"paths = sysconfig.get_paths()"' _n
    file write `fh' `"folders = {Path(paths[k]).resolve(strict=True) for k in"' _n
    file write `fh' `"           ("stdlib", "platstdlib", "purelib", "platlib")}"' _n
    file write `fh' `"for folder in sorted(folders | {env}):"' _n
    file write `fh' `"    if not within(folder, home):"' _n
    file write `fh' `"        sys.exit(f"No files compiled: {folder} is outside {home}.")"' _n
    file write `fh' `""' _n
    file write `fh' `"# Keep about 60 MB free beyond the measured 70 MB of compiled files."' _n
    file write `fh' `"minimum = 128_000_000"' _n
    file write `fh' `"if shutil.disk_usage(home).free < minimum:"' _n
    file write `fh' `"    sys.exit(f"No files compiled: at least 128 MB of free space is needed in {home}.")"' _n
    file write `fh' `""' _n
    file write `fh' `"roots = []"' _n
    file write `fh' `"for folder in sorted(folders, key=lambda path: (len(path.parts), path)):"' _n
    file write `fh' `"    if not any(folder.samefile(root) or within(folder, root) for root in roots):"' _n
    file write `fh' `"        roots.append(folder)"' _n
    file write `fh' `""' _n
    file write `fh' `"# A linked cache folder can send writes outside home even with safe roots."' _n
    file write `fh' `"files = []"' _n
    file write `fh' `"for root in roots:"' _n
    file write `fh' `"    for folder, dirs, names in os.walk(root):"' _n
    file write `fh' `"        if "__pycache__" in dirs:"' _n
    file write `fh' `"            dirs.remove("__pycache__")"' _n
    file write `fh' `"        if not within(Path(folder) / "__pycache__", home):"' _n
    file write `fh' `"            sys.exit(f"No files compiled: the cache beside {folder} is outside {home}.")"' _n
    file write `fh' `"        for name in sorted(names):"' _n
    file write `fh' `"            source = Path(folder) / name"' _n
    file write `fh' `"            if (source.suffix == ".py" and source.is_file() and"' _n
    file write `fh' `"                    (not source.is_symlink() or within(source, home))):"' _n
    file write `fh' `"                files.append(source)"' _n
    file write `fh' `""' _n
    file write `fh' `"if action == "plan":"' _n
    file write `fh' `"    sys.exit(0)"' _n
    file write `fh' `""' _n
    file write `fh' `"# Compile on the same volume under the lock. If writing fails, setup can"' _n
    file write `fh' `"# remove the whole staging folder without touching earlier compiled files."' _n
    file write `fh' `"stage = home / "setup.lock" / "compiled""' _n
    file write `fh' `"stage.mkdir()"' _n
    file write `fh' `"sys.pycache_prefix = str(stage)"' _n
    file write `fh' `"import pandas.io.stata"' _n
    file write `fh' `"import py_xcore"' _n
    file write `fh' `"import pysdmx.model"' _n
    file write `fh' `""' _n
    file write `fh' `"sources = set()"' _n
    file write `fh' `"for module in tuple(sys.modules.values()):"' _n
    file write `fh' `"    spec = getattr(module, "__spec__", None)"' _n
    file write `fh' `"    if spec and isinstance(spec.loader, SourceFileLoader):"' _n
    file write `fh' `"        source = Path(spec.origin)"' _n
    file write `fh' `"        if not within(source, home):"' _n
    file write `fh' `"            sys.exit(f"No files compiled: {source} is outside {home}.")"' _n
    file write `fh' `"        sources.add(source.parent.resolve() / source.name)"' _n
    file write `fh' `""' _n
    file write `fh' `"staged = {}"' _n
    file write `fh' `"for source in files:"' _n
    file write `fh' `"    if compileall.compile_file(source, quiet=1, force=True,"' _n
    file write `fh' `"                               invalidation_mode=PycInvalidationMode.CHECKED_HASH):"' _n
    file write `fh' `"        staged[source] = Path(cache_from_source(source))"' _n
    file write `fh' `"    else:"' _n
    file write `fh' `"        # compileall reports both syntax and write errors as false. Broken"' _n
    file write `fh' `"        # unused examples are fine; an actual write error stops the step."' _n
    file write `fh' `"        try:"' _n
    file write `fh' `"            compile(source.read_bytes(), str(source), "exec")"' _n
    file write `fh' `"        except SyntaxError:"' _n
    file write `fh' `"            continue"' _n
    file write `fh' `"        sys.exit(f"Could not write a compiled file for {source}.")"' _n
    file write `fh' `""' _n
    file write `fh' `"for source in sorted(sources):"' _n
    file write `fh' `"    check_cache(source, cache_from_source(source))"' _n
    file write `fh' `""' _n
    file write `fh' `"sys.pycache_prefix = None"' _n
    file write `fh' `"destinations = {cache: Path(cache_from_source(source)) for source, cache in staged.items()}"' _n
    file write `fh' `"for target in destinations.values():"' _n
    file write `fh' `"    if target.is_symlink() or (target.exists() and not target.is_file()):"' _n
    file write `fh' `"        sys.exit(f"Could not replace {target}.")"' _n
    file write `fh' `""' _n
    file write `fh' `"published = []"' _n
    file write `fh' `"try:"' _n
    file write `fh' `"    for cache, target in destinations.items():"' _n
    file write `fh' `"        target.parent.mkdir(exist_ok=True)"' _n
    file write `fh' `"        cache.replace(target)"' _n
    file write `fh' `"        published.append(target)"' _n
    file write `fh' `"except OSError:"' _n
    file write `fh' `"    # These are optional files written by this run. Free their space too."' _n
    file write `fh' `"    for target in published:"' _n
    file write `fh' `"        try:"' _n
    file write `fh' `"            target.unlink()"' _n
    file write `fh' `"        except OSError as error:"' _n
    file write `fh' `"            print(error, file=sys.stderr)"' _n
    file write `fh' `"    raise"' _n
    file write `fh' `""' _n
    file write `fh' `"print(f"Checked compiled files for {len(sources)} imported modules.")"' _n
    file write `fh' `"PYTHON"' _n
    file write `fh' `"}"' _n
    file write `fh' `""' _n
    file write `fh' `"compile_ready() {"' _n
    file write `fh' `"    compiled=failed"' _n
    file write `fh' `"    if [ "\$(sed -n '4p' "\$ready")" = "compiled=checked-hash" ] && compile_python present; then"' _n
    file write `fh' `"        compiled=present"' _n
    file write `fh' `"    elif [ "\$phase" = prepare ]; then"' _n
    file write `fh' `"        if compile_python plan; then compiled=pending; fi"' _n
    file write `fh' `"    elif write_status "\$ready_status" && compile_python run &&"' _n
    file write `fh' `"         write_ready 'compiled=checked-hash'; then"' _n
    file write `fh' `"        compiled=made"' _n
    file write `fh' `"    fi"' _n
    file write `fh' `"    if [ "\$compiled" = failed ]; then"' _n
    file write `fh' `"        echo "Compiling did not finish. Python is ready; see this log for the reason.""' _n
    file write `fh' `"    fi"' _n
    file write `fh' `"}"' _n
    file write `fh' `""' _n
    file write `fh' `"# ---- Arguments, folder and log ----"' _n
    file write `fh' `"if [ -z "\$status_file" ]; then exit 0; fi"' _n
    file write `fh' `"case "\$#:\$phase" in"' _n
    file write `fh' `"    7:all|7:prepare|7:compile|8:prepare|8:compile) ;;"' _n
    file write `fh' `"    *) finish failed arguments ;;"' _n
    file write `fh' `"esac"' _n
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
    file write `fh' `"trap interrupted HUP INT TERM"' _n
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
    file write `fh' `""' _n
    file write `fh' `"# ---- Already set up? ----"' _n
    file write `fh' `"# Do this before looking for uv: upgrading a working Python needs no downloads."' _n
    file write `fh' `"expected="\$machine \$pyxcore_version \$pyxcore_url""' _n
    file write `fh' `"if [ -f "\$ready" ] && [ -x "\$env/bin/python" ]; then"' _n
    file write `fh' `"    # A cut-off compiled file must not force a rebuild of working sources."' _n
    file write `fh' `"    found=\$(describe "\$env/bin/python") ||"' _n
    file write `fh' `"        found=\$(describe "\$env/bin/python" -X "pycache_prefix=\$home/setup.lock/source-only") || found="""' _n
    file write `fh' `"    if matches "\$found" && grep -Fxq "pyxcore_constraints=\$constraints" "\$ready"; then"' _n
    file write `fh' `"        python_exec=\$env/bin/python"' _n
    file write `fh' `"        found_python=\${found%% *}"' _n
    file write `fh' `"        found_pyxcore=\$pyxcore_version"' _n
    file write `fh' `"        ready_status=already"' _n
    file write `fh' `"        echo "Already set up: \$found""' _n
    file write `fh' `"        compile_ready"' _n
    file write `fh' `"        finish already"' _n
    file write `fh' `"    fi"' _n
    file write `fh' `"    echo "The private Python differs from the one needed (found: \$found). Rebuilding.""' _n
    file write `fh' `"fi"' _n
    file write `fh' `"# The second pass may race with another setup. Never rebuild here."' _n
    file write `fh' `"if [ "\$phase" = compile ]; then finish failed verify; fi"' _n
    file write `fh' `""' _n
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
    file write `fh' `"# Publish a usable Python first so an interruption only leaves compiling to do."' _n
    file write `fh' `"ready_status=ready"' _n
    file write `fh' `"write_ready || finish failed ready"' _n
    file write `fh' `"compile_ready"' _n
    file write `fh' `"finish ready"' _n
    // END stdata360_setup.sh
    file close `fh'
end
