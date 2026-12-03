// Run from the project root with the Python environment selected in Stata.
// All population values in this check are made up; it does not call Data360.
version 16

python:
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

from sfi import Macro

sys.path.insert(0, str(Path("tests").resolve()))
try:
    from data360_reference import save_reference
    from test_data360_reference import FIXTURE_ENVIRONMENT, FIXTURE_ROWS
finally:
    sys.path.pop(0)

_data360_fixture_directory = TemporaryDirectory()
_data360_fixture_path = Path(_data360_fixture_directory.name) / "reference.csv"
save_reference(_data360_fixture_path, FIXTURE_ROWS, FIXTURE_ENVIRONMENT)
Macro.setLocal("reference", str(_data360_fixture_path))
end

if c(k) > 0 {
    quietly datasignature
    local before `r(datasignature)'
}

local expected_changed_value different_value
local expected_missing_year nonconsecutive_years
local expected_missing_label missing_label
local expected_wrong_label wrong_label

foreach case in valid changed_value missing_year missing_label wrong_label {
    python: _data360_validation_code = ""
    capture noisily do tests/verify_data360.do `"`reference'"' `case'
    local rc_`case' = _rc
    python: Macro.setLocal("validation_code", _data360_validation_code)
    local code_`case' `validation_code'
    if `"`before'"' != "" {
        quietly datasignature
        local preserved_`case' = (`"`r(datasignature)'"' == `"`before'"')
    }
    else local preserved_`case' = (c(k) == 0 & _N == 0)
}
python: _data360_fixture_directory.cleanup()

assert `rc_valid' == 0
foreach case in changed_value missing_year missing_label wrong_label {
    if `"`code_`case''"' != `"`expected_`case''"' {
        display as error "`case': expected `expected_`case'', received '`code_`case'''."
        exit 9
    }
    assert `rc_`case'' == 7102
}
foreach case in valid changed_value missing_year missing_label wrong_label {
    assert `preserved_`case'' == 1
}
display as result "PASS: Synthetic transfer, four rejections, and Stata data preservation."
