version 16
do "`pilot_tests'/pilot_common.do"
do "`pilot_tests'/pilot_dialog_common.do"
net install stdata360, from("`pilot_source'")
pilot_assert_installed, plus("`pilot_plus'")
local home : environment STDATA360_HOME
assert "`home'" == "`pilot_home'"
quietly set obs 2
generate long id = _n
frame create busy
global d EXPANDED
pilot_state before

// Record each result inside the window, before db restores the caller's results.
program define pilot_record
    version 16
    gettoken stage 0 : 0
    pilot_snapshot lists
    tempname out
    file open `out' using "dialog.txt", write text append
    file write `out' "Stage `stage'" _n (lists) _n
    foreach field in flow focus filters kept first last rows allowed notice download_cmd alert busy ///
        agency dataset col code frame tx_n preview right {
        if inlist("`field'", "tx_n", "preview", "right") {
            local text `"`macval(.stdata360_dlg.main.`field'.label)'"'
        }
        else if inlist("`field'", "agency", "dataset", "col", "code", "frame") {
            local text `"`macval(.stdata360_dlg.main.`field'.value)'"'
        }
        else local text `"`macval(.stdata360_dlg.`field'.value)'"'
        file write `out' "`field' = `macval(text)'" _n
        mata: st_strscalar("`stage'_`field'",st_local("text"))
    }
    file write `out' "Copy = `macval(0)'" _n
    file close `out'
    mata: st_strscalar("`stage'_lists", st_strscalar("lists"))
    mata: st_strscalar("`stage'_copy", strtrim(st_local("0")))
    .stdata360_dlg.alert.setvalue ""
end

// In this installation only, record a box and return instead of waiting for OK.
findfile stdata360.dlg
local dlg "`r(fn)'"
scalar form = fileread("`dlg'")
scalar form = subinstr(form, "create BOOLEAN busy", "create STRING alert" + char(10) + "    create BOOLEAN busy", 1)
scalar form = subinstr(form, "stopbox stop ", "call alert.setvalue ", .)
scalar form = ustrregexra(form, "(call alert[.]setvalue [^\n]+)", "$1" + char(10) + "        exit")
// Exercise button programs from a running do-file and simulate edits during a reply.
scalar form = subinstr(form, "    TEXT     tx_a", "    EDIT press 10 485 90 ., nomemory onchange(program press)" + char(10) + "    TEXT     tx_a", 1)
scalar form = subinstr(form, "    call flow.setvalue r(dataflow)", ///
    "    if operation.iseq(" + char(34) + "pick" + char(34) + ") {" + char(10) + ///
    "        call main.agency.setvalue " + char(34) + "Other" + char(34) + char(10) + ///
    "        call main.dataset.setvalue " + char(34) + "Z" + char(34) + char(10) + ///
    "    }" + char(10) + "    call flow.setvalue r(dataflow)", 1)
scalar form = form + char(10) + fileread("`pilot_tests'/pilot_dialog_actions.dlg")
assert filewrite("`dlg'", form, 1) > 0
db stdata360
sleep 200
foreach button in Download Copy List {
    .stdata360_dlg.main.press.setvalue "`button'"
    pilot_record busy`button'
}
.stdata360_dlg.main.col.setvalue "GROUP"
pilot_record busycol
.stdata360_dlg.main.agency.setvalue "B"
pilot_record reset

foreach stage in noflow noadd nokeep norestart noget nocopy unsafe listed initial failed picked twice ///
    nocode blocked blockedadd neutral reopened added kept nocol nopick noextra openfail lastcol again badyear edited recheck ///
    named taken study refreshed invalid refused final received endonly large empty unknown unavailable restored busyDownload ///
    busyCopy busyList busycol reset {
    assert `stage'_busy == "0"
    assert `stage'_right == cond(`stage'_focus == "", "2. Codes", "2. Codes for " + `stage'_focus)
    assert `stage'_preview == `stage'_download_cmd + ///
        cond(`stage'_frame == "" | "`stage'" == "invalid", "", " frame(" + `stage'_frame + ")")
    if !inlist("`stage'", "received", "study") assert `stage'_tx_n == `stage'_notice
    if `stage'_flow != "" {
        assert `stage'_agency == "A" & `stage'_dataset == `stage'_flow
        assert `stage'_col == cond(`stage'_focus == "", "!", `stage'_focus)
        if !inlist("`stage'", "failed", "blocked", "blockedadd") assert `stage'_code == "!"
    }
}
foreach stage in busyDownload busyCopy busyList busycol {
    assert strpos(`stage'_alert, "Stata is busy") & `stage'_lists == restored_lists
}
foreach stage in noflow noadd nokeep norestart noget nocopy {
    assert strpos(`stage'_alert, "datasets")
}
foreach stage in nocol nopick noextra {
    assert strpos(`stage'_alert, "column first")
}
assert unsafe_alert == "Choose another dataset. This one cannot be used."
assert unsafe_dataset == "!" & unsafe_flow == "" & strpos(unsafe_lists, "F}")
assert listed_dataset == "!" & listed_agency == "A"
assert twice_alert == "Choose a code first." & twice_filters == picked_filters
assert nocode_alert == twice_alert
assert strpos(blocked_alert, "another code") & blockedadd_alert == blocked_alert
assert neutral_alert == "" & neutral_lists == picked_lists
assert reopened_alert == "" & lastcol_alert == ""
assert reopened_focus == "AREA" & added_filters == "AREA=01 03"
assert kept_focus == "" & openfail_lists == kept_lists & strpos(openfail_alert,"Results window")
assert lastcol_focus == "GROUP" & again_kept == "GROUP"
assert strpos(badyear_alert, "Results window") & badyear_first == ""
assert edited_alert == "The years changed. Check the number of rows, then press again."
assert edited_last == "" & again_first == "" & again_last == ""
assert recheck_alert == edited_alert
assert endonly_alert == edited_alert & endonly_first == "2015" & endonly_last == "2019"
assert strpos(endonly_download_cmd, "start(2015) end(2019)")
assert study_tx_n == "Downloaded 2 rows into frame study."
assert refreshed_copy == study_download_cmd + " frame(study)"
pilot_assert_message "study.log" "`=refreshed_copy'"
assert invalid_frame == "bad-name" & invalid_alert == "Enter a valid Stata frame name."
assert received_tx_n == "Downloaded 2 rows into frame data360_1."
pilot_assert_message "download.log" "`=final_copy'"
assert strpos(empty_alert, "0 rows") & strpos(unknown_alert, "not known")
assert strpos(unavailable_alert, "No command")
assert strpos(initial_lists, char(36)+"S_DATE "+char(36)+"{d}") > 0
assert strpos(initial_lists, "日本語"+char(10)+"line"+char(92)+"%09") > 0
assert strpos(initial_lists, "03  "+1995*"x"+char(10)) > 0
assert initial_focus == "AREA" & initial_rows == "2"
assert failed_lists == initial_lists & failed_download_cmd == initial_download_cmd
assert strpos(failed_alert,"Results window") > 0
assert picked_filters == "AREA=01" & picked_focus == "GROUP"
assert edited_first == "2014" & strpos(edited_download_cmd, "start(2014)") > 0
assert named_copy == named_download_cmd + " frame(busy)"
assert strpos(taken_alert, "Download failed") & taken_lists == named_lists
assert strpos(refused_alert, "Download failed") & refused_lists == named_lists
assert final_filters == "AREA=01 03" & final_kept == "GROUP"
assert final_first == "2015" & final_last == "2020"
assert final_download_cmd == final_copy
assert large_allowed == "0" & strpos(large_alert, "one more choice") > 0
assert large_copy == large_download_cmd & large_copy != ""
assert strpos(empty_notice, "0 rows") > 0
assert strpos(unknown_notice, "not known") > 0 & unknown_download_cmd == ""
assert reset_lists == "" & reset_flow == "" & reset_download_cmd == ""
frame study: assert _N == 2 & c(k) == 3
frame drop study
frame data360_1: assert _N == 2 & c(k) == 3
frame drop data360_1
pilot_assert_state before
pilot_child dialog:dialog
stdata360 choose, agency(A) dataflow(F) filters(AREA=01 03) keep(GROUP) start(2015) end(2020)
assert final_copy == "`r(command)'" & real(final_rows) == r(N)
local cmd "`r(command)'"
pilot_child dialog:dialog
`cmd'
assert "`r(frame)'" == "data360_1" & r(N) == 2
frame drop data360_1
pilot_assert_state before
pilot_pass, marker("`pilot_marker'") token("`pilot_token'") scenario("`pilot_scenario'")
