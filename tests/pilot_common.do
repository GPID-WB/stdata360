// Shared helpers for the stdata360 pilot checks.
// The pilot test do-files load this file; tests/run_pilot_checks.py starts
// them in a fresh Stata session outside the repository.
version 16

foreach name in pilot_fail pilot_pass pilot_assert_installed pilot_state ///
    pilot_assert_state pilot_capture pilot_assert_message pilot_setup_snapshot pilot_child ///
    pilot_assert_mata_empty pilot_installed_programs pilot_numbers {
    capture program drop `name'
}

// Stop the session with a labelled failure that the runner can find in the log.
program define pilot_fail
    version 16
    args label
    display as error "PILOT-FAIL `label'"
    exit 9
end

// Write the pass marker. A test calls this as its last command.
program define pilot_pass
    version 16
    syntax , marker(string) token(string) scenario(string)
    tempname out
    file open `out' using `"`marker'"', write text replace
    file write `out' "PASS `token' `scenario'" _n
    file close `out'
    display as result "PASS: `scenario'"
end

// Prove that this session uses the installed package and nothing else:
// the command, help file, dialog and Python handoff must all be found inside
// the throwaway install folder. This also catches a same-named file in one of
// the user's personal folders that sits earlier on the search path.
program define pilot_assert_installed
    version 16
    syntax , plus(string)
    if `"`c(sysdir_plus)'"' != `"`plus'/"' pilot_fail install_folder_not_throwaway
    capture which stdata360
    if _rc pilot_fail command_not_installed
    local label_ado command
    local label_sthlp help
    local label_py handoff
    local label_dlg dialog
    foreach file in stdata360.ado stdata360.sthlp stdata360_handoff.py stdata360.dlg {
        local kind = substr("`file'", strrpos("`file'", ".") + 1, .)
        capture findfile `file'
        if _rc pilot_fail `label_`kind''_not_installed
        if strpos(`"`r(fn)'"', `"`plus'/"') != 1 pilot_fail `label_`kind''_outside_install_folder
    }
end

// Save a description of what a command must not change: Python settings, the
// search path for commands, the working folder, the frames and their data.
// The description is kept in a string scalar named pilot_state_<name>.
program define pilot_state
    version 16
    args name
    quietly frames dir
    local frames `r(frames)'
    local data
    foreach frame of local frames {
        frame `frame' {
            local signature empty
            if c(k) > 0 {
                quietly datasignature
                local signature `r(datasignature)'
            }
            local data `data' `frame'=`signature',N=`c(N)',k=`c(k)',changed=`c(changed)'
        }
    }
    scalar pilot_state_`name' = "python_exec=" + c(python_exec) ///
        + "|python_userpath=" + c(python_userpath) ///
        + "|adopath=" + c(adopath) ///
        + "|sysdir=" + c(sysdir_stata) + ";" + c(sysdir_base) + ";" + c(sysdir_site) ///
        + ";" + c(sysdir_plus) + ";" + c(sysdir_personal) + ";" + c(sysdir_oldplace) ///
        + "|pwd=" + c(pwd) ///
        + "|current_frame=" + c(frame) ///
        + "|frames=`frames'" ///
        + "|data=`data'" ///
        + "|linesize=" + string(c(linesize)) + "|rmsg=" + c(rmsg) + "|more=" + c(more)
end

// Compare the current state with the description saved under <name>.
program define pilot_assert_state
    version 16
    args name
    tempname before
    scalar `before' = pilot_state_`name'
    pilot_state `name'
    if `before' != pilot_state_`name' {
        display as error "State before:"
        display as text `before'
        display as error "State after:"
        display as text pilot_state_`name'
        pilot_fail state_changed
    }
end

// Run a command and keep what it prints in a text file. The command's return
// code comes back in r(rc), next to the command's own r() results.
program define pilot_capture, rclass
    version 16
    gettoken file command : 0
    quietly log using `"`file'"', text name(pilot_message) replace
    capture noisily `command'
    local rc = _rc
    return add
    return scalar rc = `rc'
    quietly log close pilot_message
end

// Check that a captured message contains a phrase. Line breaks and spaces are
// ignored, because Stata wraps long lines and marks the wrap with "> ".
program define pilot_assert_message
    version 16
    args file phrase
    // String scalars, not macros: without its spaces a phrase can hold a
    // double quote followed by an apostrophe, which would end a macro's quotes.
    tempname text wanted
    scalar `text' = subinstr(fileread(`"`file'"'), char(13), "", .)
    scalar `text' = subinstr(`text', char(10) + "> ", "", .)
    scalar `text' = subinstr(subinstr(`text', char(10), "", .), " ", "", .)
    scalar `wanted' = subinstr(`"`phrase'"', " ", "", .)
    if strpos(`text', `wanted') == 0 {
        display as error `"The message lacks: `phrase'"'
        pilot_fail message_incomplete
    }
end

program define pilot_setup_snapshot
    version 16
    args home listing
    // Leave out the setup log. The private Python must be unchanged.
    shell /usr/bin/find "`home'/python" "`home'/pythons" "`home'/base" -exec /usr/bin/stat -f "%N %z %.9Fm" {} + 2>/dev/null | LC_ALL=C /usr/bin/sort > "`listing'"
    confirm file `"`listing'"'
    assert strlen(fileread(`"`listing'"')) > 0
end

// One ticket per expected launch. The child consumes it even on an error.
// The runner compares this list with the complete call record after Stata exits.
program define pilot_child
    version 16
    args scenario
    tempname out
    file open `out' using "next.txt", write text
    file write `out' "`scenario'" _n
    file close `out'
    file open `out' using "expected.txt", write text append
    file write `out' "`scenario'" _n
    file close `out'
end

// Define, at the top level, copies of programs that are private to the
// installed ado-file, so that a test can call them directly. Their lines are
// copied from the installed file into a file of their own and run from there.
// String scalars hold the text, not macros, because the ado-file is full of
// quotes. The caller drops the programs when done.
program define pilot_installed_programs
    version 16
    syntax , ado(string) copy(string) names(string)
    tempname text start length part written
    scalar `text' = char(10) + subinstr(fileread(`"`ado'"'), char(13), "", .)
    scalar `written' = ""
    foreach name of local names {
        scalar `start' = strpos(`text', char(10) + "program define `name'" + char(10))
        if `start' == 0 scalar `start' = strpos(`text', char(10) + "program define `name',")
        if `start' == 0 pilot_fail program_`name'_not_found
        scalar `part' = substr(`text', `start' + 1, .)
        scalar `length' = strpos(`part', char(10) + "end" + char(10))
        if `length' == 0 pilot_fail program_`name'_not_found
        scalar `written' = `written' + substr(`part', 1, `length' + 4)
        capture program drop `name'
    }
    scalar `length' = filewrite(`"`copy'"', `written', 1)
    run `"`copy'"'
end


// An empty Mata listing has two adjacent separator lines and no objects.
program define pilot_assert_mata_empty
    version 16
    tempfile listing
    pilot_capture `"`listing'"' mata: mata describe
    assert r(rc) == 0
    tempname text
    scalar `text' = subinstr(fileread(`"`listing'"'), char(13), "", .)
    assert strpos(`text', "name and extent") > 0
    assert strpos(`text', "-----" + char(10) + "-----") > 0
end

// Stata reads its own numeric cells. Keep every bit and distinguish . from
// an ordinary value and from extended missing values (.a through .z).
program define pilot_numbers
    version 16
    args frame
    tempname out
    file open `out' using "numbers.bin", write binary replace
    frame `frame' {
        foreach var of varlist _all {
            capture confirm numeric variable `var'
            if _rc continue
            if "`:type `var''" == "double" assert "`:format `var''" == "%16.0g"
            forvalues i = 1/`=_N' {
                file write `out' %8z (`var'[`i']) %1b (`var'[`i']==.)
            }
        }
    }
    file close `out'
end
