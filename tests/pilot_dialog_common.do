version 16
// Compare the arrays by index, never evaluating literal names as Stata code.
program define pilot_snapshot
    version 16
    args name
    mata: st_strscalar("`name'", "")
    foreach list in dataset_v dataset_t column_v column_t code_v code_t {
        local n = `.stdata360_dlg.`list'.arrnels'
        forvalues i = 1/`n' {
            local text `"`macval(.stdata360_dlg.`list'[`i'])'"'
            mata: st_strscalar("`name'",st_strscalar("`name'")+st_local("list")+char(9)+st_local("text")+char(10))
        }
    }
end
