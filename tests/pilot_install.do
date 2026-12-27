// Pilot check: install stdata360 with net install into an empty throwaway
// folder, use it, and remove it again.
// Started by tests/run_pilot_checks.py --case install, which sets the
// pilot_* locals, the throwaway install folder and the tested Python for this
// session only. Not meant to be run by hand.
version 16
do `"`pilot_tests'/pilot_common.do"'

// ---- Helpers for the help-file check (section 2a) ----
capture program drop pilot_installed_settings
capture program drop pilot_assert_help_pin

// Return what the installed command's own settings program returns.
// stdata360_settings is private to the ado-file, so a test cannot call it.
// Its lines are copied from the installed file into a file of their own, run
// from there, and dropped again. String scalars hold the text, not macros,
// because the ado-file is full of quotes.
program define pilot_installed_settings, rclass
    version 16
    syntax , ado(string) copy(string)
    tempname text start length written
    scalar `text' = char(10) + subinstr(fileread(`"`ado'"'), char(13), "", .)
    scalar `start' = strpos(`text', char(10) + "program define stdata360_settings,")
    if `start' == 0 pilot_fail settings_program_not_found
    scalar `text' = substr(`text', `start' + 1, .)
    scalar `length' = strpos(`text', char(10) + "end" + char(10))
    if `length' == 0 pilot_fail settings_program_not_found
    scalar `text' = substr(`text', 1, `length' + 4)
    scalar `written' = filewrite(`"`copy'"', `text', 1)
    capture program drop stdata360_settings
    run `"`copy'"'
    stdata360_settings
    return add
    program drop stdata360_settings
end

// The install command in the help text must name the release zip that the
// installed command holds, and the help must name no other py-xcore address:
// no git address, no other release and no full commit. Spaces and line breaks
// are removed first, because the long command wraps.
program define pilot_assert_help_pin
    version 16
    syntax , text(string) archive(string)
    tempname help rest
    scalar `help' = subinstr(fileread(`"`text'"'), char(13), "", .)
    scalar `help' = subinstr(subinstr(`help', char(10), "", .), " ", "", .)
    if !ustrregexm(`help', "'py-xcore@(https://[^']+)'") {
        pilot_fail help_install_command_missing
    }
    local found_archive = ustrregexs(1)
    if `"`found_archive'"' != `"`archive'"' pilot_fail help_archive_differs
    if strpos(`help', "git+") pilot_fail help_names_a_git_source
    // The tested address may also be written without "https://".
    scalar `rest' = subinstr(`help', subinstr(`"`archive'"', "https://", "", 1), "", .)
    if strpos(`rest', "archive/refs/tags") pilot_fail help_names_another_release
    if ustrregexm(`rest', "[0-9a-f]{40}") pilot_fail help_names_a_full_commit
end

// ---- Self-test: the runner must report a failing do-file as a failure ----
if "`pilot_scenario'" == "fail_on_purpose" {
    pilot_fail deliberate_failure
}
assert "`pilot_scenario'" == "install"

// ---- 1. The session is outside the repository and nothing is installed ----
assert strpos(`"`c(pwd)'/"', `"`pilot_repository'/"') != 1
assert `"`c(pwd)'"' == `"`pilot_work'"'
assert `"`c(pwd)'"' != `"`pilot_source'"'
assert `"`c(sysdir_plus)'"' == `"`pilot_plus'/"'
foreach file in stdata360.ado stdata360.sthlp stdata360_handoff.py stdata360.dlg {
    capture confirm file `"`c(pwd)'/`file'"'
    assert _rc == 601
    capture findfile `file'
    assert _rc == 601
}
capture which stdata360
assert _rc == 111
local installed_before : dir `"`pilot_plus'"' files "*"
assert `"`installed_before'"' == ""

// ---- 2. Clean install: all four files resolve inside the install folder ----
net install stdata360, from(`"`pilot_source'"')
pilot_assert_installed, plus(`"`pilot_plus'"')
// Exactly the four package files, and no setup script: net install does not
// copy .sh files, so the command writes the script itself (plan F8, R14).
// (pilot_assert_installed above found those four where they belong.)
local installed_s : dir `"`pilot_plus'/s"' files "stdata360*"
local installed_py : dir `"`pilot_plus'/py"' files "stdata360*"
assert `: word count `installed_s'' == 3
assert `: word count `installed_py'' == 1
local installed_sh : dir `"`pilot_plus'"' files "*.sh"
assert `"`installed_sh'"' == ""
local installed_sh : dir `"`pilot_plus'/s"' files "*.sh"
assert `"`installed_sh'"' == ""
capture findfile stdata360_setup.sh
assert _rc == 601

local installed_dlg `"`pilot_plus'/s/stdata360.dlg"'
local installed_ado `"`pilot_plus'/s/stdata360.ado"'
local installed_sthlp `"`pilot_plus'/s/stdata360.sthlp"'
local installed_py `"`pilot_plus'/py/stdata360_handoff.py"'
foreach kind in ado sthlp py dlg {
    quietly checksum `"`installed_`kind''"'
    local first_`kind' = r(checksum)
}
if "`pilot_source_is_folder'" == "1" {
    // The installed files are exact copies of the source files.
    local source_dlg stdata360.dlg
    local source_ado stdata360.ado
    local source_sthlp stdata360.sthlp
    local source_py stdata360_handoff.py
    foreach kind in ado sthlp py dlg {
        quietly checksum `"`pilot_source'/`source_`kind''"'
        assert r(checksum) == `first_`kind''
    }
}

// The installed command answers. An unknown subcommand is a syntax error.
capture noisily stdata360 not_a_subcommand
assert _rc == 198

// ---- 2a. The installed help file documents the pilot (plan row V7) ----
// "help stdata360" itself is not asserted: in batch mode it always returns 0.
// The evidence is the installed file: where Stata finds it, that it converts
// to plain text, and what that text says.
findfile stdata360.sthlp
local found_help `"`r(fn)'"'
assert strpos(`"`found_help'"', `"`pilot_plus'/"') == 1
local help_text `"`pilot_work'/help.txt"'
translate `"`found_help'"' `"`help_text'"', translator(smcl2txt) replace
confirm file `"`help_text'"'
// A second, wide copy for the checks against the installed settings below.
// The pinned install command holds a word longer than the default line of 79
// characters. The translator breaks such a word and marks the break with an
// indented "> ", which the helpers do not remove. linesize() applies to this
// one call only and changes no setting.
local help_wide `"`pilot_work'/help_wide.txt"'
translate `"`found_help'"' `"`help_wide'"', translator(smcl2txt) linesize(255) replace
confirm file `"`help_wide'"'

// The three subcommands, with the full syntax of get.
pilot_assert_message `"`help_text'"' "stdata360 setup"
pilot_assert_message `"`help_text'"' "stdata360 check"
pilot_assert_message `"`help_text'"' "stdata360 get, agency(string) dataflow(string) {filters(string) | key(string)} [start(string) end(string) frame(string)]"

// Both ways of selecting Kenya and the change from text to numbers.
pilot_assert_message `"`help_wide'"' "stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) filters(REF_AREA=KEN INDICATOR=POP SEX=_T AGE=_T URBANIZATION=_T UNIT_MEASURE=PS FREQ=A) start(2015) end(2020)"
pilot_assert_message `"`help_text'"' "stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) key(KEN.POP._T._T._T.PS.A) start(2015) end(2020) frame(kenya)"
pilot_assert_message `"`help_text'"' "stdata360 get, agency(TN1) dataflow(MILLED_RICE) key(*)"
pilot_assert_message `"`help_text'"' "OBS_VALUE and yearly TIME_PERIOD now hold numbers in the Kenya example."
pilot_assert_message `"`help_text'"' "keep if TIME_PERIOD == 2020"
pilot_assert_message `"`help_text'"' "The download now stores r(filters), r(end) and r(text_measures)."
foreach old in switched restart_needed {
    assert strpos(fileread(`"`found_help'"'), "r(`old')") == 0
    assert strpos(fileread(`"`help_wide'"'), "r(`old')") == 0
}
pilot_assert_message `"`help_text'"' "frame kenya: list TIME_PERIOD OBS_VALUE in 1/5"

// Every failure: its return code next to its identifier. The codes are
// written here independently of the package files.
local code_syntax 198
local code_frame_exists 110
local code_python_unavailable 8361
local code_python_unsupported 8362
local code_handoff_unavailable 8363
local code_pyxcore_missing 8364
local code_pyxcore_untested 8365
local code_download_failed 8366
local code_transfer_failed 8367
local code_setup_unavailable 8368
local code_setup_failed 8369
local code_python_other_started 8370
local code_request_refused 8371
local code_no_data 8372
local code_program_failed 8373
foreach failure in syntax frame_exists python_unavailable python_unsupported ///
    handoff_unavailable pyxcore_missing pyxcore_untested download_failed ///
    transfer_failed setup_unavailable setup_failed python_other_started request_refused no_data program_failed {
    pilot_assert_message `"`help_text'"' "`code_`failure'' `failure'"
}
pilot_assert_message `"`help_text'"' "a separate Python program"
pilot_assert_message `"`help_text'"' "2045"

// The pilot notice, the tested versions and the not-verified list.
foreach phrase in "not a release" "test service" "StataNow 19.5 MP" ///
    "3 June 2026" "macOS" "Apple Silicon" "Python 3.13.13" "py-xcore 0.9.0" ///
    "Python 3.13.14" "uv 0.12.0" "0c43e68" "Setting up Python" ///
    "~/.local/share/stdata360" "270 MB" "already set up" "setup.log" ///
    "If setup is not available or fails" "source_unknown" "source_differs" ///
    "r(pyxcore_url)" "delete the folder" "Updating from 0.4.0" "pilot version 0.7.0" ///
    "data360_1" "r(frame)" "r(filters)" "r(end)" "r(text_measures)" "destring" ///
    "Not verified" "Stata 16, 17, 18" "other than MP" "Windows and Linux" ///
    "Python 3.11, 3.12 and 3.14" "Anaconda" "production service" "Break" ///
    "Open decisions" "placeholder" "GPID-WB/stdata360" {
    pilot_assert_message `"`help_text'"' "`phrase'"
}

// The pinned install command and the service address are the ones that the
// installed command holds in stdata360_settings.
pilot_installed_settings, ado(`"`installed_ado'"') copy(`"`pilot_work'/installed_settings.do"')
local settings_archive `"`r(pyxcore_archive)'"'
local settings_constraints `"`r(pyxcore_constraints)'"'
local settings_endpoint `"`r(endpoint)'"'
local settings_pyxcore "`r(pyxcore_version)'"
assert `"`settings_archive'"' != ""
assert `"`settings_endpoint'"' != "" & "`settings_pyxcore'" != ""
capture stdata360_settings
assert _rc == 199
pilot_assert_help_pin, text(`"`help_wide'"') archive(`"`settings_archive'"')
local install_command `"uv pip install --python "<path to python>" 'py-xcore @ `settings_archive'' -c `settings_constraints'"'
pilot_assert_message `"`help_wide'"' `"`install_command'"'
pilot_assert_message `"`help_wide'"' `"`settings_endpoint'"'
pilot_assert_message `"`help_wide'"' "py-xcore `settings_pyxcore'"

// ---- 3. A second install of the identical source returns 0, changes nothing ----
capture noisily net install stdata360, from(`"`pilot_source'"')
assert _rc == 0
foreach kind in ado sthlp py dlg {
    quietly checksum `"`installed_`kind''"'
    assert r(checksum) == `first_`kind''
}

// ---- 4. A changed source without replace returns 602, first install stays ----
if `"`pilot_changed_source'"' != "" {
    capture noisily net install stdata360, from(`"`pilot_changed_source'"')
    assert _rc == 602
    foreach kind in ado sthlp py dlg {
        quietly checksum `"`installed_`kind''"'
        assert r(checksum) == `first_`kind''
    }
    discard
    pilot_assert_installed, plus(`"`pilot_plus'"')
    capture noisily stdata360 not_a_subcommand
    assert _rc == 198
}

// ---- 5. Uninstall removes the command, help file, dialog and handoff ----
ado uninstall stdata360
discard
capture which stdata360
assert _rc == 111
foreach file in stdata360.ado stdata360.sthlp stdata360_handoff.py stdata360.dlg {
    capture findfile `file'
    assert _rc == 601
}
foreach folder in s py {
    local left : dir `"`pilot_plus'/`folder'"' files "stdata360*"
    assert `"`left'"' == ""
}

pilot_pass, marker(`"`pilot_marker'"') token(`pilot_token') scenario(`pilot_scenario')
