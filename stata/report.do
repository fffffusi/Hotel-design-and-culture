version 17.0
postfile $R_TB str8 table_id str80 panel int row_order str120 row_label ///
    int column_order str120 column_label str244 value using "$R_CELLS"

program define r_desc
    syntax varname [if], TABLE(string) PANEL(string) ROW(integer) LABEL(string) [TAILS]
    marksample keep
    preserve
    keep if `keep'
    keep `varlist'
    drop if missing(`varlist')
    sort `varlist'
    quietly summarize `varlist'
    local n=r(N)
    local mean=strtrim(string(r(mean),"%9.3f"))
    local sd=strtrim(string(r(sd),"%9.3f"))
    local min=strtrim(string(r(min),"%9.3f"))
    local max=strtrim(string(r(max),"%9.3f"))
    local probs ".25 .50 .75"
    local names "P25 P50 P75"
    if "`tails'"!="" {
        local probs ".05 .50 .95"
        local names "P5 P50 P95"
    }
    local c=2
    foreach p of local probs {
        local c=`c'+1
        local pos=1+(`n'-1)*`p'
        local low=floor(`pos')
        local high=ceil(`pos')
        local q=`varlist'[`low']+(`pos'-`low')*(`varlist'[`high']-`varlist'[`low'])
        local q`c'=strtrim(string(`q',"%9.3f"))
    }
    restore
    r_cell, table("`table'") panel("`panel'") row(`row') label("`label'") col(1) column("N") value("`n'")
    r_cell, table("`table'") panel("`panel'") row(`row') label("`label'") col(2) column("Mean (SD)") value("`mean' (`sd')")
    forvalues c=3/5 {
        local ix=`c'-2
        local name : word `ix' of `names'
        r_cell, table("`table'") panel("`panel'") row(`row') label("`label'") col(`c') column("`name'") value("`q`c''")
    }
    if "`tails'"=="" r_cell, table("`table'") panel("`panel'") row(`row') label("`label'") col(6) column("Range") value("`min'-`max'")
end

r_load
egen byte hotel_tag=tag(hid)
egen byte market_tag=tag(org_id)
r_desc y, table("T3") panel("Panel A. Overall rating, source-market culture, and domestic stays") row(1) label("Overall stay rating") tails
local row=1
foreach c in pdi idv mas uai {
    local row=`row'+1
    local clabel = upper("`c'") + "o"
    r_desc org_`c' if market_tag, table("T3") panel("Panel A. Overall rating, source-market culture, and domestic stays") row(`row') label("`clabel'") tails
}
quietly summarize domestic
local domestic_mean=strtrim(string(r(mean),"%9.3f"))
local domestic_sd=strtrim(string(r(sd),"%9.3f"))
r_cell, table("T3") panel("Panel A. Overall rating, source-market culture, and domestic stays") row(6) label("Domestic stay") col(1) column("N") value("153252")
r_cell, table("T3") panel("Panel A. Overall rating, source-market culture, and domestic stays") row(6) label("Domestic stay") col(2) column("Mean (SD)") value("`domestic_mean' (`domestic_sd')")
forvalues k=1/6 {
    quietly summarize t`k'
    local rate=strtrim(string(100*r(mean),"%9.2f"))
    quietly summarize m`k' if hotel_tag
    local mm=strtrim(string(r(mean),"%9.3f"))
    local ms=strtrim(string(r(sd),"%9.3f"))
    quietly summarize u`k' if img_n>0 & !missing(img_n)
    local um=strtrim(string(r(mean),"%9.3f"))
    local us=strtrim(string(r(sd),"%9.3f"))
    r_cell, table("T3") panel("Panel B. Text and image measures of hotel design") row(`k') label("D`k'") col(1) column("Text mention (%)") value("`rate'")
    r_cell, table("T3") panel("Panel B. Text and image measures of hotel design") row(`k') label("D`k'") col(2) column("Marketing images: Mean (SD)") value("`mm' (`ms')")
    r_cell, table("T3") panel("Panel B. Text and image measures of hotel design") row(`k') label("D`k'") col(3) column("Guest images: Mean (SD)") value("`um' (`us')")
}

r_desc nights, table("S5") panel("Panel A. Continuous variables and image counts") row(1) label("Nights stayed")
r_desc rev_words, table("S5") panel("Panel A. Continuous variables and image counts") row(2) label("Review length (language units)")
r_desc mkt_img_n if hotel_tag, table("S5") panel("Panel A. Continuous variables and image counts") row(3) label("Valid marketing images per hotel")
r_desc img_n if img_n>0 & !missing(img_n), table("S5") panel("Panel A. Continuous variables and image counts") row(4) label("Linked images per review with images")
forvalues j=1/4 {
    local label "Couples"
    if `j'==2 local label "Families"
    if `j'==3 local label "Groups"
    if `j'==4 local label "Solo travelers"
    quietly count if trav_id==`j'
    local n=r(N)
    local share=strtrim(string(100*`n'/_N,"%9.2f"))
    r_cell, table("S5") panel("Panel B. Traveler type") row(`j') label("`label'") col(1) column("Reviews") value("`n'")
    r_cell, table("S5") panel("Panel B. Traveler type") row(`j') label("`label'") col(2) column("Share (%)") value("`share'")
}
forvalues k=1/6 {
    r_coef, table("T4") panel("Design mentions, sentiment, and overall stay ratings") row(`k') label("D`k'") col(1) column("Mention") model("C12_joint") term("1.t`k'")
    forvalues s=3/5 {
        local c=`s'-1
        local name "Positive only"
        if `s'==4 local name "Negative only"
        if `s'==5 local name "Mixed sentiment"
        r_coef, table("T4") panel("Design mentions, sentiment, and overall stay ratings") row(`k') label("D`k'") col(`c') column("`name'") model("R1E_state_D`k'") term("`s'.sentstate`k'")
    }
    r_testcell, table("T4") panel("Design mentions, sentiment, and overall stay ratings") row(`k') label("D`k'") col(5) column("Symmetry test pHolm") id("R1E_asym_D`k'")

    r_testcell, table("T5") panel("Source-market differences") row(`k') label("D`k'") col(1) column("F(df1, df2)") id("C42_source_D`k'_joint") format("FDF")
    r_testcell, table("T5") panel("Source-market differences") row(`k') label("D`k'") col(2) column("pHolm") id("C42_source_D`k'_joint")
    r_coef, table("T5") panel("Source-market differences") row(`k') label("D`k'") col(3) column("Domestic - cross-border mention diff (pp)") model("C25_expression_D`k'") term("1.domestic") scale(100)
    r_coef, table("T5") panel("Source-market differences") row(`k') label("D`k'") col(4) column("Domestic - cross-border slope diff") model("C25_rating_D`k'") term("1.t`k'#1.domestic")

    r_coef, table("S8") panel("Panel A. Rating slopes for domestic and cross-border guests") row(`k') label("D`k'") col(1) column("Cross-border mention-rating slope") model("C25_rating_D`k'") term("1.t`k'")
    r_coef, table("S8") panel("Panel A. Rating slopes for domestic and cross-border guests") row(`k') label("D`k'") col(2) column("Domestic - cross-border slope diff") model("C25_rating_D`k'") term("1.t`k'#1.domestic")
    r_testcell, table("S8") panel("Panel A. Rating slopes for domestic and cross-border guests") row(`k') label("D`k'") col(3) column("Difference pHolm") id("C25_rating_D`k'_joint")

    local col=0
    foreach c in pdi idv mas uai {
        local col=`col'+1
        local clabel = upper("`c'") + "o"
        r_coef, table("T6") panel("Joint four-indicator culture models") row(`k') label("D`k'") col(`col') column("`clabel' mention association (pp/10 pts)") model("C04_joint_D`k'") term("org_`c'10") scale(100)
        r_coef, table("S9") panel("Cultural moderation of mention-rating associations") row(`k') label("D`k'") col(`col') column("T x `clabel'") model("C14_jointculture_D`k'") term("1.t`k'#c.org_`c'10")
    }
    r_testcell, table("S9") panel("Cultural moderation of mention-rating associations") row(`k') label("D`k'") col(5) column("Joint F(4, 116)") id("C14_jointculture_D`k'_joint") format("F")
    r_testcell, table("S9") panel("Cultural moderation of mention-rating associations") row(`k') label("D`k'") col(6) column("Joint pHolm") id("C14_jointculture_D`k'_joint")
    r_testcell, table("T6") panel("Joint four-indicator culture models") row(`k') label("D`k'") col(5) column("Culture-mention joint F(df)") id("C04_joint_D`k'_joint") format("FDF")
    r_testcell, table("T6") panel("Joint four-indicator culture models") row(`k') label("D`k'") col(6) column("Culture-mention pHolm") id("C04_joint_D`k'_joint")
    r_testcell, table("T6") panel("Joint four-indicator culture models") row(`k') label("D`k'") col(7) column("Culture x mention joint F(df)") id("C14_jointculture_D`k'_joint") format("FDF")
    r_testcell, table("T6") panel("Joint four-indicator culture models") row(`k') label("D`k'") col(8) column("Culture x mention pHolm") id("C14_jointculture_D`k'_joint")

    r_coef, table("T7") panel("Panel A. Rating associations") row(`k') label("D`k'") col(1) column("Text only, Tik") model("R1V_C12_base") term("1.t`k'")
    r_coef, table("T7") panel("Panel A. Rating associations") row(`k') label("D`k'") col(2) column("Text + images, Tik") model("R1V_C12_visual") term("1.t`k'")
    r_coef, table("T7") panel("Panel A. Rating associations") row(`k') label("D`k'") col(3) column("Text + images, Uik") model("R1V_C12_visual") term("u`k'")
    local col=3
    foreach spec in length origin no_train {
        local col=`col'+1
        local name "Review-length control"
        if "`spec'"=="origin" local name "Equal weight per market"
        if "`spec'"=="no_train" local name "Training hotels excluded"
        r_coef, table("T7") panel("Panel A. Rating associations") row(`k') label("D`k'") col(`col') column("`name'") model("R1Q_C12_`spec'_joint") term("1.t`k'")
    }

    local col=0
    foreach fe in raw dest city hotel {
        local col=`col'+1
        local name "No fixed effects"
        if "`fe'"=="dest" local name "Destination country + year-month"
        if "`fe'"=="city" local name "City + year-month"
        if "`fe'"=="hotel" local name "Hotel + year-month"
        r_testcell, table("S7") panel("Panel A. Source-market differences under alternative location controls") row(`k') label("D`k'") col(`col') column("`name'") id("C02_`fe'_D`k'_joint") format("F")
    }
}
r_load
quietly levelsof org_id if org_iso3=="CHN", local(china)
quietly levelsof org_id if org_iso3=="USA", local(usa)
assert "`china'"!="" & "`usa'"!=""
preserve
use "$R_COEF", clear
keep if model_id=="C42_source_D2" & term=="1.t2#`china'.org_id" & estimable==1
assert _N==1
local b=strtrim(string(b[1],"%9.3f"))
local se=strtrim(string(se[1],"%9.3f"))
local lo=strtrim(string(ci_low[1],"%9.3f"))
local hi=strtrim(string(ci_high[1],"%9.3f"))
local p=strtrim(string(p_holm[1],"%9.3f"))
if p_holm[1]<.001 local p "<0.001"
restore
r_cell, table("S8") panel("Panel B. China-United States difference in the warmth-rating slope") row(1) label("China - United States (D2)") col(1) column("Difference (SE)") value("`b' (`se')")
r_cell, table("S8") panel("Panel B. China-United States difference in the warmth-rating slope") row(1) label("China - United States (D2)") col(2) column("95% CI") value("[`lo', `hi']")
r_cell, table("S8") panel("Panel B. China-United States difference in the warmth-rating slope") row(1) label("China - United States (D2)") col(3) column("pHolm") value("`p'")

local row=0
foreach pair in idv1 idv3 idv4 uai5 {
    local row=`row'+1
    local c=substr("`pair'",1,3)
    local k=substr("`pair'",4,1)
    local clabel = upper("`c'") + "o - Ti`k'"
    local col=0
    foreach spec in length origin no_train {
        local col=`col'+1
        local name "Review-length control"
        if "`spec'"=="origin" local name "Equal weight per market"
        if "`spec'"=="no_train" local name "Training hotels excluded"
        r_coef, table("T7") panel("Panel B. Culture-mention associations") row(`row') label("`clabel'") col(`col') column("`name' (pp)") model("R1S_A_`spec'_D`k'") term("org_`c'10") scale(100)
    }
    r_coef, table("S10") panel("Panel B. Cultural-score versions in a common sample") row(`row') label("`clabel'") col(1) column("Current version (pp)") model("R1X_C_current_D`k'") term("org_`c'10") scale(100)
    r_coef, table("S10") panel("Panel B. Cultural-score versions in a common sample") row(`row') label("`clabel'") col(2) column("Classic version (pp)") model("R1X_C_classic_D`k'") term("classic_`c'10") scale(100)
}
local row=0
foreach model in C12_joint R1Q_C12_length_joint R1Q_C12_origin_joint R1Q_C12_no_train_joint R1V_C12_base R1V_C12_visual {
    local row=`row'+1
    local label "Main text model"
    if `row'==2 local label "Controlling for review length"
    if `row'==3 local label "Equal source-market weights"
    if `row'==4 local label "Excluding training hotels"
    if `row'==5 local label "Reviews with images: text only"
    if `row'==6 local label "Reviews with images: text + images"
    preserve
    use "$R_MODELS", clear
    keep if model_id=="`model'"
    assert _N==1
    local col=0
    foreach v in N hotels markets r2 r2_within {
        local col=`col'+1
        local value=strtrim(string(`v'[1],"%12.3f"))
        if `col'<=3 local value=strtrim(string(`v'[1],"%12.0f"))
        r_cell, table("S10") panel("Panel A. Rating-model samples and fit") row(`row') label("`label'") col(`col') column("`v'") value("`value'")
    }
    restore
}
postclose $R_TB

use "$R_CELLS", clear
tempfile generated diagnostics clusters
save `generated'
foreach item in diagnostics clusters {
    local file "results/analysis/diagnostics_tables.csv"
    if "`item'"=="clusters" local file "results/analysis/cluster_tables.csv"
    import delimited using "`file'", varnames(1) encoding("UTF-8") stringcols(_all) clear
    keep table_id panel row_order row_label column_order column_label value
    destring row_order column_order, replace
    save ``item''
}
use `generated', clear
append using `diagnostics' `clusters'
assert table_id!="" & panel!=""
assert !missing(row_order,column_order)
isid table_id panel row_order column_order
gen int table_order=real(substr(table_id,2,.))+cond(substr(table_id,1,1)=="S",100,0)
sort table_order table_id panel row_order column_order
save "$R_TABLES"

* Export formatted replication log and model summaries.
tempname log
file open `log' using "results/R1_replication.log", write text
file write `log' "R1 Replication Results" _n ///
    "D1 Spatial openness; D2 Overall spatial warmth; D3 Modern-traditional style; D4 Luxury and refinement; D5 Visual complexity; D6 Local cultural identity." _n ///
    "Coefficients (clustered standard errors in parentheses); *, **, *** denote within-family Holm-adjusted p < 0.05, 0.01, 0.001. — indicates not applicable or unestimated." _n ///
    "Cultural scores enter per 10 points; Table 6 mention models, Table 7 Panel B, and Table S10.2 are scaled in percentage points." _n ///
    "Sample: 153,252 reviews; 2,100 hotels; 117 source markets. Eqs. (3) and (5) cluster by hotel; all remaining main models cluster two-way by hotel and source market." _n ///
    "Percentiles in Table 3 and Table S5 use linear interpolation." _n _n
local title_T3 "Variable definitions and descriptive statistics"
local title_T4 "Design mentions, sentiment, and overall stay ratings"
local title_T5 "Source-market differences in design mentions and rating associations"
local title_T6 "National culture, design mentions, and rating associations"
local title_T7 "Text-image comparisons and robustness checks"
local title_S5 "Supplementary descriptive statistics"
local title_S6 "Correlations and multicollinearity"
local title_S7 "Source-market differences in design expression and cluster stability"
local title_S8 "Supplementary comparisons of rating slopes"
local title_S9 "Cultural moderation of mention-rating associations"
local title_S10 "Model fit and cultural-score versions"
foreach tab in T3 T4 T5 T6 T7 S5 S6 S7 S8 S9 S10 {
    use "$R_TABLES", clear
    keep if table_id=="`tab'"
    assert _N>0
    tempfile table_slice
    save `table_slice'
    file write `log' _n _n "===== `tab'  `title_`tab'' =====" _n
    quietly levelsof panel, local(panels)
    foreach pan of local panels {
        use `table_slice', clear
        keep if panel==`"`pan'"'
        sort row_order column_order
        gen long cell_index=_n
        quietly levelsof column_order, local(columns)
        quietly levelsof row_order, local(rows)
        file write `log' _n `"`pan'"' _n "Item"
        foreach col of local columns {
            quietly levelsof column_label if column_order==`col', local(label) clean
            file write `log' _tab `"`label'"'
        }
        foreach row of local rows {
            quietly levelsof row_label if row_order==`row', local(label) clean
            file write `log' _n `"`label'"'
            foreach col of local columns {
                local value "—"
                quietly summarize cell_index if row_order==`row' & column_order==`col', meanonly
                if r(N)==1 {
                    local index=r(min)
                    local value=value[`index']
                }
                file write `log' _tab `"`value'"'
            }
        }
        file write `log' _n
    }
}

file write `log' _n _n "===== Model Specifications and Fit Statistics =====" _n ///
    "model_id | FE | cluster | weighting | N | hotels | markets | R2 | within_R2" _n
use "$R_MODELS", clear
sort model_id
forvalues i=1/`=_N' {
    local id=model_id[`i']
    local fe=absorb[`i']
    local cluster=cluster[`i']
    local weight=weighting[`i']
    if "`weight'"=="" local weight "review_equal"
    local n=string(N[`i'],"%12.0f")
    local h=string(hotels[`i'],"%8.0f")
    local o=string(markets[`i'],"%8.0f")
    local rs=string(r2[`i'],"%9.6f")
    local rw=string(r2_within[`i'],"%9.6f")
    file write `log' "`id' | `fe' | `cluster' | `weight' | `n' | `h' | `o' | `rs' | `rw'" _n
}
file write `log' _n "===== Regression Coefficients and Holm Adjustment (Unscaled) =====" _n ///
    "model_id | family | term | b | SE | 95%CI | Holm_p | family_m | estimable" _n
use "$R_COEF", clear
keep if focus
sort family model_id term
forvalues i=1/`=_N' {
    local id=model_id[`i']
    local family=family[`i']
    local term=term[`i']
    foreach v in b se ci_low ci_high p_holm {
        local `v'=strtrim(string(`v'[`i'],"%12.8g"))
    }
    local m=family_m_used[`i']
    local valid=estimable[`i']
    file write `log' "`id' | `family' | `term' | `b' | `se' | [`ci_low',`ci_high'] | `p_holm' | `m' | `valid'" _n
}
file write `log' _n "===== Joint and Symmetry F Tests =====" _n ///
    "model_id | test_id | status | F | df | residual_df | Holm_p | family_m | restriction" _n
use "$R_TEST", clear
sort family model_id test_id
forvalues i=1/`=_N' {
    local id=model_id[`i']
    local test=test_id[`i']
    local status=status[`i']
    local restriction=restriction[`i']
    foreach v in F p_holm {
        local `v'=strtrim(string(`v'[`i'],"%12.8g"))
    }
    local q=df_test[`i']
    local d=df_residual[`i']
    local m=family_m_used[`i']
    file write `log' "`id' | `test' | `status' | `F' | `q' | `d' | `p_holm' | `m' | `restriction'" _n
}
file write `log' _n "===== All 117 Source Markets x 6 Dimensions Postestimation =====" _n ///
    "ISO3 | D | reviews | hotels | expression | SE | 95%CI | rating | SE | 95%CI | rating_estimable | display_support" _n
import delimited using "results/analysis/country_profiles.csv", varnames(1) encoding("UTF-8") clear
sort origin_iso3 dimension
forvalues i=1/`=_N' {
    local iso=origin_iso3[`i']
    local k=dimension[`i']
    local n=n_reviews[`i']
    local h=n_hotels[`i']
    foreach v in expression_centered expression_se expression_ci_low expression_ci_high rating_slope rating_se rating_ci_low rating_ci_high {
        local `v'=strtrim(string(`v'[`i'],"%12.8g"))
    }
    local estimable=rating_estimable[`i']
    local supported=rating_supported[`i']
    file write `log' "`iso' | `k' | `n' | `h' | `expression_centered' | `expression_se' | [`expression_ci_low',`expression_ci_high'] | `rating_slope' | `rating_se' | [`rating_ci_low',`rating_ci_high'] | `estimable' | `supported'" _n
}
file write `log' _n "Replication completed." _n
file close `log'

use "$R_TABLES", clear
keep table_id panel row_order row_label column_order column_label value
export delimited using "results/analysis/paper_tables.csv", replace
