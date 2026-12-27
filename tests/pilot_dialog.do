version 16
do "`pilot_tests'/pilot_common.do"
net install stdata360, from("`pilot_source'")
pilot_assert_installed, plus("`pilot_plus'")
quietly set obs 2
generate long id = _n
frame create busy
global d EXPANDED
quietly adopath ++ "`pilot_tests'"
pilot_capture "closed.log" stdata360 dialog_fill, agency(A)
assert r(rc) == 198
pilot_assert_message "closed.log" "Open the dialog with db stdata360 first."
.stdata360_dlg = .pilot_dialog.new
pilot_state before

do "`pilot_tests'/pilot_dialog_common.do"
if inlist("`pilot_scenario'", "no_python", "unsupported", "missing", "dialog_interrupt") {
    .stdata360_dlg.code_t[1] = "old name"
    .stdata360_dlg.code_v[1] = "old"
    pilot_snapshot prior
    if "`pilot_scenario'" == "dialog_interrupt" {
        program define pilot_resume
            version 16
            args code
            display "Break returned `code'"
            assert `code' == 1
            pilot_snapshot after
            assert prior == after
            pilot_assert_state before
            pilot_child dialog:dialog
            stdata360 dialog_fill, agency(A) dataflow(F)
            assert "`r(rows)'" == "2"
            pilot_assert_state before
            pilot_pass, marker("marker.txt") token($pilot_break_token) scenario(dialog_interrupt)
        end
        global pilot_break_token "`pilot_token'"
        pilot_child dialog:interrupt
        exit
    }
    local no_python 8361
    local unsupported 8362
    local missing 8364
    capture noisily stdata360 dialog_fill, agency(A) dataflow(F)
    assert _rc == ``pilot_scenario''
    pilot_snapshot after
    assert prior == after
    pilot_assert_state before
    pilot_pass, marker("`pilot_marker'") token("`pilot_token'") scenario("`pilot_scenario'")
    exit
}
// Check the installed event binding here. The window exercises the pick program.
findfile stdata360.dlg
assert ustrregexm(fileread("`r(fn)'"), "LISTBOX +code +[^\n]*ondblclick[(]program pick[)]")
pilot_child dialog:many
stdata360 dialog_fill, agency(A)
assert `.stdata360_dlg.dataset_v.arrnels' == 302 & `.stdata360_dlg.dataset_t.arrnels' == 302
assert "`.stdata360_dlg.dataset_v[302]'" == "F301" & strpos("`.stdata360_dlg.dataset_t[302]'", "F301")
pilot_child dialog:many
stdata360 dialog_fill, agency(A) dataflow(F)
assert `.stdata360_dlg.code_v.arrnels' == 302 & `.stdata360_dlg.code_t.arrnels' == 302
assert "`.stdata360_dlg.code_v[302]'" == "301" & "`.stdata360_dlg.code_t[302]'" == "301  Place301"

pilot_child dialog:dialog
stdata360 dialog_fill, agency(A)
assert `.stdata360_dlg.dataset_v.arrnels' == 3
assert "`.stdata360_dlg.dataset_v[2]'" == "F"
assert "`.stdata360_dlg.dataset_t[2]'" == "F  Second (2.0)"
pilot_child dialog:dialog
stdata360 dialog_fill, agency(A) dataflow(F)
assert "`r(column)'" == "AREA" & "`r(rows)'" == "2"
assert "`r(command)'" == "stdata360 get, agency(A) dataflow(F) filters(FREQ=Y)"
foreach kind in dataset column code {
    assert "`.stdata360_dlg.`kind'_t[1]'" == "Choose a `kind'"
    assert "`.stdata360_dlg.`kind'_v[1]'" == "!"
}
assert `.stdata360_dlg.code_t.arrnels' == 3
local text `"`macval(.stdata360_dlg.code_t[2])'"'
mata: st_local("expected","01  "+char(36)+"S_DATE "+char(36)+"{d} "+char(36)+"3.00 (2021 PPP) "+char(96)+"x' "+char(34)+"' {words}"+char(9)+"日本語"+char(10)+"line"+char(92)+"%09")
mata: assert(st_local("text")==st_local("expected"))
local text `"`macval(.stdata360_dlg.code_t[3])'"'
mata: assert(st_local("text")=="03  "+1995*"x")
pilot_snapshot prior
pilot_assert_state before

capture noisily stdata360 dialog_fill, bad
assert _rc == 198
pilot_snapshot after
assert prior == after
pilot_assert_state before

foreach pair in "missing_flow 8371" "unavailable 8366" "untested 8365" "empty 8372" ///
    "corrupt 8373" "short_message 8373" "extra_message 8373" "no_result 8373" ///
    "crlf 8373" "differ_rows 8373" "differ_filters 8373" "differ_command 8373" ///
    "differ_agency 8373" "differ_dataflow 8373" "differ_start 8373" "differ_end 8373" {
    gettoken ticket expected : pair
    local flow dataflow(F)
    if "`ticket'" == "empty" local flow
    pilot_child dialog:`ticket'
    capture noisily stdata360 dialog_fill, agency(A) `flow'
    local rc = _rc
    assert `rc' == `expected'
    pilot_snapshot after
    assert prior == after
    pilot_assert_state before
}

local base agency(A) dataflow(F) start(2015) end(2020)
pilot_child dialog:dialog
stdata360 dialog_fill, `base' column(AREA) action(pick) code(01)
assert "`r(filters)'" == "AREA=01" & "`r(column)'" == "GROUP"
assert strpos("`.stdata360_dlg.code_t[2]'", "(outside the official list)  C")
assert "`.stdata360_dlg.code_v[2]'" == "?" & "`.stdata360_dlg.code_v[3]'" == "A"
pilot_child dialog:dialog
stdata360 dialog_fill, `base' filters(AREA=01) column(AREA) action(add) code(03)
assert "`r(filters)'" == "AREA=01 03" & "`r(column)'" == "GROUP"
pilot_child dialog:dialog
stdata360 dialog_fill, `base' filters(AREA=01 03) column(GROUP) action(keep)
local cmd "`r(command)'"
assert "`r(keep)'" == "GROUP" & "`r(column)'" == "" & "`r(allowed)'" == "1"
pilot_child dialog:dialog
stdata360 choose, `base' filters(AREA=01 03) keep(GROUP)
assert "`cmd'" == "`r(command)'" & r(N) == 2
pilot_assert_state before
pilot_snapshot prior
pilot_child dialog:damaged
capture noisily `cmd'
assert _rc == 8367
pilot_snapshot after
assert prior == after
pilot_assert_state before
pilot_child dialog:dialog
`cmd'
assert "`r(frame)'" == "data360_1" & r(N) == 2
frame data360_1: assert _N == 2
frame drop data360_1
pilot_snapshot prior
erase "`pilot_plus'/py/stdata360_handoff.py"
capture noisily stdata360 dialog_fill, agency(A) dataflow(F)
assert _rc == 8363
pilot_snapshot after
assert prior == after
pilot_assert_state before
pilot_pass, marker("`pilot_marker'") token("`pilot_token'") scenario("`pilot_scenario'")
