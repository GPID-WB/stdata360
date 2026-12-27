version 16
do "`pilot_tests'/pilot_common.do"
net install stdata360, from("`pilot_source'")
pilot_assert_installed, plus("`pilot_plus'")
set linesize 80
if "`pilot_scenario'" == "limits255" set linesize 255
quietly set obs 2
generate long id = _n
frame create busy
frame change busy
quietly set obs 3
generate str4 keep_me = "keep"
pilot_state before
local flow agency(A) dataflow(F)
local choose stdata360 choose, `flow'
local get stdata360 get, `flow'
local years start(2015) end(2016)

program define refused
    version 16
    gettoken ticket 0 : 0
    gettoken expected 0 : 0
    gettoken phrase options : 0
    if "`ticket'" != "-" pilot_child "choose:`ticket'"
    pilot_capture "failure.log" stdata360 choose, `options'
    assert r(rc) == `expected'
    pilot_assert_message "failure.log" "`phrase'"
    scalar shown = fileread("failure.log")
    foreach fragment in "Choose $" "codes have data" "Survey" "This selection" ///
        "Start again" "Command to download" "Click a code" {
        assert !strpos(shown, "`fragment'")
    }
    pilot_assert_state before
end

if "`pilot_scenario'" == "choose_interrupt" {
    program define pilot_resume
        version 16
        args code
        display "Break returned `code'"
        quietly log close interrupted
        assert `code' == 1
        scalar partial = fileread("interrupted.log")
        assert !strpos(partial, "Survey") & !strpos(partial, "This selection")
        pilot_assert_state before
        pilot_child choose:sample
        stdata360 choose, agency(A) dataflow(F)
        assert r(N) == 16
        pilot_assert_state before
        pilot_pass, marker("marker.txt") token($pilot_break_token) scenario(choose_interrupt)
    end
    global pilot_break_token "`pilot_token'"
    quietly log using "interrupted.log", text name(interrupted) replace
    pilot_child choose:interrupt
    exit
}

if "`pilot_scenario'" == "no_python" {
    refused - 8361 "Stata finds no Python" `flow'
}
else if "`pilot_scenario'" == "unsupported" {
    refused - 8362 "outside the supported range" `flow'
}
else if "`pilot_scenario'" == "missing" {
    refused - 8364 "could not load the Python library py-xcore" `flow'
}
else if "`pilot_scenario'" == "errors" {
    refused - 198 "need column()" `flow' add
    refused - 198 "need column()" `flow' letter(S)
    refused - 198 "need column()" `flow' search(x)
    refused - 198 "one letter" `flow' c(AREA) l(AA)
    refused - 198 "either letter() or search()" `flow' c(AREA) l(A) search(x)
    refused - 198 "chosen code" `flow' c(AREA) add
    refused - 198 "not allowed" `flow' frame(busy)
    refused sample 8371 "AREA has no code XX" `flow' filters(AREA=XX)
    refused sample 8371 "replace each <code>" `flow' filters(AREA=<code>)
    refused sample 8371 "List each column once" `flow' keep(AREA AREA)
    refused sample 8371 "List each column once" `flow' keep(AREA) f(AREA=01)
    refused sample 8371 "STATUS cannot be used here" `flow' column(STATUS)
    refused missing_flow 8371 "no dataset F in agency A" `flow'
    refused bad_request 8371 "Check agency(), dataflow(), filters(), start() and end()" `flow'
    refused untested 8365 "installed py-xcore is not the tested version" `flow'
    refused unavailable 8366 "status 503" `flow'
    refused incomplete 8366 "missing or inconsistent" `flow'
    refused wrong_answer 8366 "another dataset" `flow'
    erase "`pilot_plus'/py/stdata360_handoff.py"
    refused - 8363 "package's own Python file cannot be used" `flow'
}
else if "`pilot_scenario'" == "broken" {
    foreach ticket in short_message extra_message no_result omit_rows omit_filters ///
        omit_command omit_message_lines unknown_key bad_rows {
        refused `ticket' 8373 "did not return a usable result" `flow'
    }
}
else {
    include "`pilot_tests'/pilot_choose_common.do"
    quietly python query
    local py "`r(version)'"
    assert inlist("`pilot_scenario'", "walk", "options", "empty", "lists", "limits80", "limits255")
}

if "`pilot_scenario'" == "walk" {
    // Two areas by two groups by four years. A single frequency is implicit.
    pilot_screen datasets datasets:known:A list stdata360 datasets, agency(A)
    pilot_link F 1 `choose'
    pilot_screen first choose:sample 16 `click'
    assert "`r(agency)'" == "A" & "`r(dataflow)'" == "F" & "`r(python_version)'" == "`py'"
    assert "`r(filters)'" == "" & "`r(command)'" == "`get' filters(FREQ=Y)"
    pilot_assert_message "first.txt" "GROUP 2 options choose"
    scalar literal = char(36) + "S_DATE " + char(96) + "x' " + char(34) + "é" + char(34)
    assert strpos(fileread("first.txt"), literal + " {cmd:literal} tab end 日本語")
    pilot_link 01 1 `choose' filters(AREA=01)
    pilot_screen area choose:sample 8 `click'
    pilot_link "add another" 1 `choose' filters(AREA=01) column(AREA) add
    pilot_screen add choose:sample 8 `click'
    python: assert "01" not in screen.labels and "03" in screen.labels
    pilot_link 03 1 `choose' filters(AREA=01 03)
    pilot_screen both choose:sample 16 `click'
    pilot_link "add another" 1 `choose' filters(AREA=01 03) column(AREA) add
    pilot_screen exhausted choose:sample 16 `click'
    pilot_assert_message "exhausted.txt" "No other code has data"
    pilot_link "Back to my choices" 1 `choose' filters(AREA=01 03)
    pilot_screen back choose:sample 16 `click'
    pilot_link B 1 `choose' filters(AREA=01 03 GROUP=B)
    pilot_screen last choose:sample 8 `click'
    local n = r(N)
    assert "`r(filters)'" == "AREA=01 03 GROUP=B"
    assert "`r(command)'" == "`get' filters(AREA=01 03 GROUP=B FREQ=Y)"
    pilot_link Download 1 `get' filters(AREA=01 03 GROUP=B FREQ=Y)
    foreach i in 1 2 {
        pilot_child download:sample
        `click'
        assert "`r(frame)'" == "data360_`i'" & r(N) == `n'
        frame data360_`i' {
            assert _N == `n' & inlist(AREA, "01", "03") & GROUP == "B" & FREQ == "Y"
            assert inrange(TIME_PERIOD, 2014, 2017)
            isid AREA TIME_PERIOD
        }
    }
    frame drop data360_1
    frame drop data360_2
}

if "`pilot_scenario'" == "options" {
    // Only 2016 has E in this range. Both groups remain in every request
    // until the user explicitly opens GROUP and selects one.
    local one filters(AREA=01 STATUS=E)
    local two filters(AREA=01 03 STATUS=E)
    local kept keep(GROUP)
    pilot_screen original choose:sample 2 `choose' `one' `years' `kept'
    pilot_link "add another" 1 `choose' `one' `years' column(AREA) `kept' add
    pilot_screen add choose:sample 2 `click'
    pilot_link 03 1 `choose' `two' `years' `kept'
    python: screen.copy("add.do", Macro.getLocal("click"), code="03")
    pilot_screen both choose:sample 4 `click'
    assert "`r(filters)'" == "AREA=01 03 STATUS=E"
    local full `get' filters(AREA=01 03 FREQ=Y STATUS=E) `years'
    assert "`r(command)'" == "`full'"
    python: assert "keep all of them" not in screen.labels and "all 2" in screen.text
    pilot_child choose:sample
    run add.do
    python: same_request()
    pilot_assert_state before

    pilot_link Download 1 `full'
    pilot_child download:sample
    `click'
    assert r(N) == 4 & "`r(start)'" == "2015" & "`r(end)'" == "2016"
    frame data360_1 {
        assert _N == 4 & inlist(AREA, "01", "03") & inlist(GROUP, "A", "B")
        assert FREQ == "Y" & STATUS == "E" & TIME_PERIOD == 2016
        isid AREA GROUP
    }
    pilot_child download:sample
    run both-get.do
    python: same_request()
    frame data360_2: assert _N == 4 & TIME_PERIOD == 2016
    frame drop data360_1
    frame drop data360_2
    pilot_assert_state before

    pilot_link choose 1 `choose' `two' `years' column(GROUP)
    local reopen `click'
    pilot_link change 1 `choose' `two' `years' column(AREA) `kept'
    local change `click'
    pilot_link remove 1 `choose' `two' `kept'
    local undated `click'
    pilot_link remove 2 `choose' filters(AREA=01 03) `years' `kept'
    local allstatus `click'
    pilot_link "Start again" 1 `choose'
    local restart `click'
    pilot_link describe 1 stdata360 describe, `flow'
    pilot_screen detail describe:known list `click'
    pilot_screen reset choose:sample 16 `restart'
    pilot_screen undated choose:sample 8 `undated'
    pilot_screen allstatus choose:sample 8 `allstatus'
    pilot_screen reopened choose:sample 4 `reopen'
    pilot_link A 1 `choose' filters(AREA=01 03 STATUS=E GROUP=A) `years'
    pilot_screen group choose:sample 2 `click'
    pilot_screen change choose:sample 4 `change'
    pilot_link 03 1 `choose' filters(AREA=03 STATUS=E) `years' `kept'
    local replace `click'
    pilot_link "keep all of them" 1 `choose' filters(STATUS=E) `years' keep(GROUP AREA)
    pilot_screen keep choose:sample 4 `click'
    assert "`r(filters)'" == "STATUS=E"
    pilot_screen replace choose:sample 2 `replace'

    pilot_screen short choose:sample 2 stdata360 choose, a(A) d(F) f(AREA=01 STATUS=E) ///
        st(2015) e(2016) c(AREA) k(GROUP) l(S) add
    pilot_link 03 1 `choose' `two' `years' `kept'
    pilot_child download:sample
    stdata360 get, a(A) d(F) f(AREA=01 STATUS=E) st(2015) e(2016)
    assert r(N) == 2 & "`r(filters)'" == "AREA=01 STATUS=E"
    frame drop data360_1
    pilot_screen all choose:sample 16 `choose' keep(AREA GROUP FREQ)
    pilot_link Download 1 `get' key(*)
    pilot_child download:sample
    stdata360 get, a(A) d(F) k(*)
    assert r(N) == 16 & "`r(key)'" == "*"
    frame drop data360_1
}

if "`pilot_scenario'" == "lists" {
    // 301 place names, 26 regions, Évora and Tokyo. Search keeps its context.
    local selected filters(AREA=001 002 STATUS=E) `years'
    local open `choose' `selected' column(AREA) keep(GROUP) add
    pilot_screen letters choose:wide 4 `open'
    python: assert screen.labels[:27] == list("ABCDEFGHIJKLMNOPQRSTUVWXYZ") + ["other"]
    pilot_link E 1 `choose' `selected' column(AREA) keep(GROUP) letter(E) add
    local e `click'
    pilot_link other 1 `choose' `selected' column(AREA) keep(GROUP) letter(other) add
    local other `click'
    local search `choose' `selected' column(AREA) keep(GROUP) search(eVoRa) add
    python: screen.copy("search.do", Macro.getLocal("search"), search="eVoRa")
    pilot_screen search choose:wide 4 do search.do
    pilot_link 00001 1 `choose' filters(AREA=001 002 00001 STATUS=E) `years' keep(GROUP)
    python: assert "LE" not in screen.labels
    pilot_screen accent choose:wide 4 `e'
    python: assert "LE" in screen.labels and "00001" in screen.labels
    pilot_link 00001 1 `choose' filters(AREA=001 002 00001 STATUS=E) `years' keep(GROUP)
    pilot_screen added choose:wide 6 `click'
    pilot_screen other choose:wide 4 `other'
    python: assert "000002" in screen.labels and "東京" in screen.text
    pilot_screen none choose:wide 4 `choose' `selected' column(AREA) keep(GROUP) search(moon) add
    pilot_assert_message "none.txt" "No matches."
    pilot_link "Back to all choices" 1 `open'
    pilot_screen again choose:wide 4 `click'
    python: assert screen.labels[:27] == list("ABCDEFGHIJKLMNOPQRSTUVWXYZ") + ["other"]
    pilot_screen wide choose:wide 2632 `choose'
    pilot_link P 1 `choose' column(AREA) letter(P)
    pilot_screen capped choose:wide 2632 `click'
    pilot_assert_message "capped.txt" "2 more. Narrow the list with search()."
    python: assert [l for l in screen.labels if l.isdigit()] == [f"{i:03}" for i in range(1, 300)]
    pilot_screen last choose:wide 2632 `choose' column(AREA) search(PlácE301)
    pilot_link 301 1 `choose' filters(AREA=301)
    pilot_screen picked choose:wide 8 `click'
}

if "`pilot_scenario'" == "empty" {
    // Each date alone covers two of the four years.
    pilot_screen endonly choose:sample 8 `choose' end(2015)
    pilot_link Download 1 `get' filters(FREQ=Y) end(2015)
    pilot_child download:sample
    `click'
    frame data360_1: assert _N == 8 & inrange(TIME_PERIOD, 2014, 2015)
    frame drop data360_1
    pilot_screen startonly choose:sample 8 `choose' start(2016)
    pilot_link Download 1 `get' filters(FREQ=Y) start(2016)
    pilot_child download:sample
    `click'
    frame data360_1: assert _N == 8 & inrange(TIME_PERIOD, 2016, 2017)
    frame drop data360_1
    pilot_screen empty choose:sample 0 `choose' filters(AREA=02)
    pilot_assert_message "empty.txt" "no data for this selection"
    python: assert "(no data)" not in screen.text and "Download" not in screen.labels
    pilot_link change 1 `choose' filters(AREA=02) column(AREA)
    pilot_screen change choose:sample 0 `click'
    pilot_link 03 1 `choose' filters(AREA=03)
    pilot_screen recovered choose:sample 8 `click'
    pilot_screen mixed choose:sample 8 `choose' filters(AREA=02 03)
    pilot_assert_message "mixed.txt" "Empty (02) (no data)"
    python: assert screen.text.count("(no data)") == 1
    pilot_screen future choose:sample 0 `choose' filters(AREA=01) start(2090)
    pilot_link remove 1 `choose' filters(AREA=01)
    pilot_screen dates choose:sample 8 `click'
    pilot_screen outside choose:outside 400 `choose'
    pilot_assert_message "outside.txt" "00 (outside the official list)"
    python: assert "00" not in screen.labels and "AREA=00" not in screen.text
    pilot_screen unknown choose:unknown . `choose'
    assert missing(r(N)) & "`r(command)'" == ""
    pilot_assert_message "unknown.txt" "Data360 does not say which codes hold data here."
    pilot_link describe 1 stdata360 describe, `flow'
    python: screen.copy("describe.do", Macro.getLocal("click"))
    pilot_screen missing choose:missing_count . `choose'
    pilot_assert_message "missing.txt" "Data360 did not report the number of rows."
    pilot_screen limit choose:limit 200000 `choose'
    pilot_link Download 1 `get' filters(FREQ=Y)
    pilot_screen large choose:large 200001 `choose'
    pilot_assert_message "large.txt" "Choose fewer rows"
}

if inlist("`pilot_scenario'", "limits80", "limits255") {
    // 27 letter links must wrap between commands, at either Stata line size.
    pilot_screen letters choose:wide 2632 `choose'
    python: assert screen.labels[:27] == list("ABCDEFGHIJKLMNOPQRSTUVWXYZ") + ["other"]
    forvalues i = 1/52 {
        local code : display %03.0f `i'
        local codes `codes' `code'
        if `i' == 47 local dated : list retokenize codes
    }
    local codes : list retokenize codes
    // 49 areas, two groups and two years. Both date options must fit.
    local exact AREA=`dated' LA 00001
    local over AREA=`codes' 000002
    local target stdata360 get, a(A) d(F) f(`exact' FREQ=Y) st(2015) e(2016)
    assert strlen("`target'") == 253
    pilot_screen exact choose:wide 196 `choose' filters(`exact') start(2015) end(2016) keep(GROUP)
    pilot_link Download 1 `target'
    pilot_child download:wide
    `click'
    frame data360_1: assert _N == 196 & FREQ == "Y" & inrange(TIME_PERIOD, 2015, 2016)
    pilot_child download:wide
    run exact-get.do
    python: same_request()
    frame data360_2: assert _N == 196 & inrange(TIME_PERIOD, 2015, 2016)
    frame drop data360_1
    frame drop data360_2

    assert strlen("stdata360 get, a(A) d(F) f(`over' FREQ=Y)") == 254
    local current `choose' filters(`over') keep(GROUP)
    pilot_screen over choose:wide 424 `current'
    python: assert "Download" not in screen.labels
    pilot_assert_message "over.txt" "Use the command below to download."
    pilot_assert_message "over.txt" "Type the command or use db stdata360."
    pilot_assert_message "over.txt" "column(NAME) opens a column and add selects one more code."
    python: screen.copy("current.do", Macro.getLocal("current"))
    pilot_child choose:wide
    run current.do
    python: same_request()
    pilot_child download:wide
    run over-get.do
    frame data360_1: assert _N == 424 & FREQ == "Y"
    frame drop data360_1
    pilot_screen open choose:wide 424 `choose' filters(`over')
    local next `choose' filters(`over' GROUP=B)
    python: screen.copy("next.do", Macro.getLocal("next"), code="B")
    pilot_screen continued choose:wide 212 do next.do
}
pilot_assert_state before
pilot_pass, marker("`pilot_marker'") token("`pilot_token'") scenario("`pilot_scenario'")
