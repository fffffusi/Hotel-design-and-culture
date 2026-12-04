version 17.0
clear all
set more off
set linesize 160
args python
if `"`python'"'=="" local python "python"

foreach command in reghdfe ftools {
    capture which `command'
    if _rc {
        display as error "Missing required Stata package: `command'"
        exit 499
    }
}
confirm file "data/R1_analysis.dta"
confirm file "data/country_lookup.csv"
capture mkdir "results"
capture mkdir "results/analysis"
capture mkdir "results/figure_data"
confirm new file "results/R1_replication.log"

tempfile analysis coefficients tests models expression rating cells tabledata
tempname pc pt pm pe pr tb
global R_DATA "`analysis'"
global R_COEF "`coefficients'"
global R_TEST "`tests'"
global R_MODELS "`models'"
global R_EXPR "`expression'"
global R_RATING "`rating'"
global R_CELLS "`cells'"
global R_TABLES "`tabledata'"
global R_PC `pc'
global R_PT `pt'
global R_PM `pm'
global R_PE `pe'
global R_PR `pr'
global R_TB `tb'
global R_X "i.trav_id c.lnnights"
global R_T "ib0.t1 ib0.t2 ib0.t3 ib0.t4 ib0.t5 ib0.t6"
global R_TF "1.t1 1.t2 1.t3 1.t4 1.t5 1.t6"
global R_C "c.org_pdi10 c.org_idv10 c.org_mas10 c.org_uai10"
global R_CF "org_pdi10 org_idv10 org_mas10 org_uai10"

do "stata/common.do"
use "data/R1_analysis.dta", clear
isid rid
assert _N==153252
egen long org_id=group(org_iso3)
egen long dest_id=group(dest_iso3)
gen byte domestic=(org_iso3==dest_iso3)
gen double lnnights=ln(1+nights)
gen double lnlen=ln(1+rev_words)
foreach c in pdi idv mas uai {
    gen double org_`c'10=org_`c'/10
    gen double classic_`c'10=classic_`c'/10
}
foreach v in y hid org_id dest_id city_id ym trav_id nights rev_words trainhotel t1 t2 t3 t4 t5 t6 {
    assert !missing(`v')
}
assert inrange(y,1,10)
assert inlist(trainhotel,0,1)
forvalues k=1/6 {
    assert inlist(t`k',0,1)
    assert inrange(sentstate`k',0,5)
    assert (sentstate`k'>0)==t`k'
}
egen byte htag=tag(hid)
count if htag
assert r(N)==2100
drop htag
save "$R_DATA"

postfile $R_PC str50 model_id str40 family str100 term double b se p ci_low ci_high ///
    byte omitted estimable focus using "$R_COEF"
postfile $R_PT str50 model_id str60 test_id str40 family str244 restriction ///
    str24 status int rc double df_requested df_test df_residual F p using "$R_TEST"
postfile $R_PM str50 model_id str40 family str100 absorb str40 cluster str24 weighting ///
    double N hotels markets df_r r2 r2_within using "$R_MODELS"
postfile $R_PE long org_id byte dimension double expression_centered expression_se ///
    expression_ci_low expression_ci_high using "$R_EXPR"
postfile $R_PR long org_id byte dimension double rating_slope rating_se ///
    rating_ci_low rating_ci_high byte rating_estimable using "$R_RATING"

capture noisily do "stata/main_models.do"
local rc=_rc
if !`rc' {
    capture noisily do "stata/robustness.do"
    local rc=_rc
}
capture postclose $R_PC
capture postclose $R_PT
capture postclose $R_PM
capture postclose $R_PE
capture postclose $R_PR
if `rc' exit `rc'
r_adjust, kind("coefficients")
r_adjust, kind("tests")
r_profiles

use "$R_COEF", clear
keep if focus | (regexm(model_id,"^C25_rating_D[1-6]$") & regexm(term,"^1[.]t[1-6]$"))
export delimited using "results/analysis/coefficients.csv", replace
use "$R_TEST", clear
export delimited using "results/analysis/tests.csv", replace
use "$R_MODELS", clear
export delimited using "results/analysis/models.csv", replace

tempfile python_status python_log
capture erase "results/analysis/diagnostics_tables.csv"
capture erase "results/analysis/cluster_tables.csv"
shell "`python'" -X utf8 -B "python/postprocess.py" --complete "`python_status'" > "`python_log'" 2>&1
capture noisily type "`python_log'"
confirm file "`python_status'"
confirm file "results/analysis/diagnostics_tables.csv"
confirm file "results/analysis/cluster_tables.csv"

do "stata/report.do"
display as result "Completed: results/R1_replication.log"
