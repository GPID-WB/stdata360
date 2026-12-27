version 16
// The runner makes each reference independently before opening Stata.
do "`pilot_tests'/pilot_common.do"
net install stdata360, from("`pilot_source'")
pilot_assert_installed, plus("`pilot_plus'")
include "`pilot_tests'/pilot_choose_common.do"
set linesize 80
quietly set obs 2
generate long id = _n
frame create busy
pilot_state before
python:
import json
from pathlib import Path
from pilot_choose import live_step, verify_frame
steps = json.loads(Path(Macro.getLocal("pilot_reference")).read_text(encoding="utf-8"))
Macro.setLocal("last", str(len(steps) - 1))
Macro.setLocal("click", steps[0]["command"])
end

forvalues index = 0/`last' {
    python: Macro.setLocal("rows", str(steps[`index']["rows"]))
    display "`pilot_scenario' screen `index', independent count `rows'"
    pilot_screen step`index' - `rows' `click'
    local filters "`r(filters)'"
    local command "`r(command)'"
    assert "`r(dataflow)'" == "`pilot_scenario'"
    python: Macro.setLocal("click", live_step(screen, steps, `index', Macro.getLocal("filters"), Macro.getLocal("command")))
}
if "`pilot_scenario'" == "DF_BREADY" {
    assert "`click'" == "" & missing(`rows')
}
else {
    assert inrange(`rows', 1, 1000)
    `click'
    assert r(N) == `rows' & "`r(frame)'" == "data360_1"
    python: verify_frame(steps[-1])
    frame drop data360_1
}
pilot_assert_state before
pilot_pass, marker("`pilot_marker'") token("`pilot_token'") scenario("`pilot_scenario'")
