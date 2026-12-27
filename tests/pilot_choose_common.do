version 16
// Shared by the two walks. Preserve both the markup and the rendered text.
python:
import sys
from sfi import Macro
sys.dont_write_bytecode = True
sys.path.insert(0, Macro.getLocal("pilot_tests"))
try:
    from pilot_choose import Screen, same_request
finally:
    sys.path.pop(0)
end

program define pilot_screen, rclass
    version 16
    gettoken tag 0 : 0
    gettoken ticket 0 : 0
    gettoken rows command : 0
    pilot_state prior
    if "`ticket'" != "-" pilot_child "`ticket'"
    quietly log using "`tag'.smcl", smcl name(markup) replace
    pilot_capture "`tag'.txt" `command'
    local rc = r(rc)
    local n = r(N)
    local cmd "`r(command)'"
    assert `rc' == 0
    if "`rows'" != "list" {
        assert `n' == `rows'
        assert "`r(version)'" == "0.7.0" & "`r(pyxcore_version)'" == "0.9.0"
        assert "`r(endpoint)'" == "https://idpms-qa.worldbank.org/disseminate/sdmx"
        assert "`r(python_version)'" != ""
    }
    return add
    quietly log close markup
    pilot_assert_state prior
    python: import __main__ as m; from sfi import Macro
    python: m.screen = m.Screen(Macro.getLocal("tag"), Macro.getLocal("rows"))
    if "`rows'" != "list" & "`cmd'" != "" {
        python: m.screen.copy("`tag'-get.do", Macro.getLocal("cmd"))
    }
end

// The command run next always comes from the log. Repeated labels (remove,
// choose) are indexed in display order, even if their commands differ.
program define pilot_link
    version 16
    gettoken label 0 : 0
    gettoken index expected : 0
    python: import __main__ as m; from sfi import Macro
    python: Macro.setLocal("target", m.screen.follow(Macro.getLocal("label"), Macro.getLocal("expected").strip(), int(Macro.getLocal("index"))))
    c_local click "`target'"
end
