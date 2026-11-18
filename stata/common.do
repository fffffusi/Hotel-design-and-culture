version 17.0

program define r_load
    use "$R_DATA", clear
end

program define r_fit, rclass
    syntax anything(name=spec equalok) [if] [aweight], ID(string) FAMILY(string) ///
        CLUSTER(varlist numeric) [ABSORB(string) FOCUS(string) TEST(string) WEIGHTING(string)]
    gettoken depvar rhs : spec, bind
    marksample sample, novarlist
    local w ""
    if "`weight'"!="" local w "[`weight'`exp']"
    if "`absorb'"=="" quietly regress `depvar' `rhs' if `sample' `w', vce(cluster `cluster')
    else quietly reghdfe `depvar' `rhs' if `sample' `w', absorb(`absorb') vce(cluster `cluster')
    global R_CURRENT "`id'"
    local n=e(N)
    local df=e(df_r)
    local r2=e(r2)
    local rw=.
    capture local rw=e(r2_within)
    tempvar th to
    quietly egen byte `th'=tag(hid) if e(sample)
    quietly count if `th'==1
    local nh=r(N)
    quietly egen byte `to'=tag(org_id) if e(sample)
    quietly count if `to'==1
    local no=r(N)
    post $R_PM ("`id'") ("`family'") ("`absorb'") ("`cluster'") ("`weighting'") ///
        (`n') (`nh') (`no') (`df') (`r2') (`rw')
    tempname B V O
    matrix `B'=e(b)
    matrix `V'=e(V)
    _ms_omit_info `B'
    matrix `O'=r(omit)
    local terms : colnames `B'
    forvalues j=1/`=colsof(`B')' {
        local term : word `j' of `terms'
        local b=`B'[1,`j']
        local se=.
        if `V'[`j',`j']>=0 & `V'[`j',`j']<. local se=sqrt(`V'[`j',`j'])
        local omitted=`O'[1,`j']
        local valid=(!`omitted' & `se'>0 & `se'<. & `b'<.)
        local focused=0
        foreach target of local focus {
            if strmatch("`term'","`target'") local focused=1
        }
        local p=.
        local lo=.
        local hi=.
        if `valid' & `df'>0 & `df'<. {
            local p=2*ttail(`df',abs(`b'/`se'))
            local lo=`b'-invttail(`df',.025)*`se'
            local hi=`b'+invttail(`df',.025)*`se'
        }
        local fam "`family'"
        if "`id'"=="R1V_C12_visual" & regexm("`term'","^u[1-6]$") local fam "R1V_images"
        post $R_PC ("`id'") ("`fam'") ("`term'") (`b') (`se') (`p') (`lo') (`hi') ///
            (`omitted') (`valid') (`focused')
    }
    if "`test'"!="" r_test, id("`id'_joint") family("`family'") restriction("`test'")
    display as text "`id': N=`n'"
    return scalar N=`n'
end

program define r_test, rclass
    syntax, ID(string) FAMILY(string) RESTRICTION(string)
    local requested=.
    capture fvexpand `restriction' if e(sample)
    if !_rc {
        local expanded "`r(varlist)'"
        local expanded : list uniq expanded
        local requested=0
        foreach item of local expanded {
            if !regexm("`item'","(^|#)[0-9]+b[.]") local requested=`requested'+1
        }
    }
    capture quietly testparm `restriction'
    local rc=_rc
    if `rc' {
        capture quietly test `restriction'
        local rc=_rc
    }
    local q=.
    local df=.
    local F=.
    local p=.
    local status "failed"
    if !`rc' {
        local q=r(df)
        local df=r(df_r)
        local F=r(F)
        local p=r(p)
        local status "ok"
        if `requested'<. & `q'<`requested' local status "ok_rank_reduced"
        if missing(`p',`q') | `q'<=0 {
            local status "not_estimable"
            local rc=498
        }
    }
    post $R_PT ("$R_CURRENT") ("`id'") ("`family'") ("`restriction'") ///
        ("`status'") (`rc') (`requested') (`q') (`df') (`F') (`p')
    return scalar ok=(`rc'==0)
end

program define r_equal_fit
    syntax anything(name=spec equalok), ID(string) FAMILY(string) ///
        ABSORB(string) CLUSTER(varlist numeric) FOCUS(string) TEST(string)
    gettoken depvar rhs : spec, bind
    quietly reghdfe `depvar' `rhs', absorb(`absorb') vce(cluster `cluster')
    tempvar pilot nc w final mass tag
    gen byte `pilot'=e(sample)
    bysort org_id: egen long `nc'=total(`pilot')
    gen double `w'=1/`nc' if `pilot'
    r_fit `depvar' `rhs' if `pilot' [aw=`w'], id("`id'") family("`family'") ///
        absorb("`absorb'") cluster(`cluster') focus("`focus'") test("`test'") weighting("market_equal")
    gen byte `final'=e(sample)
    assert `pilot'==`final'
    bysort org_id: egen double `mass'=total(cond(`final',`w',0))
    egen byte `tag'=tag(org_id) if `final'
    assert abs(`mass'-1)<1e-8 if `tag'
end

program define r_country
    syntax, DIMension(integer) KIND(string)
    local k=`dimension'
    tempname B V O
    matrix `B'=e(b)
    matrix `V'=e(V)
    _ms_omit_info `B'
    matrix `O'=r(omit)
    local terms : colnames `B'
    local baseline=.
    local main ""
    local mean "0"
    quietly levelsof org_id, local(markets)
    foreach term of local terms {
        _ms_parse_parts `term'
        if "`r(type)'"=="factor" {
            if "`r(name)'"=="org_id" {
                local o=r(level)
                local col=colnumb(`B',"`term'")
                if r(base)==1 {
                    local baseline=`o'
                    local country_`o' "0"
                }
                else if `O'[1,`col']==0 & `V'[`col',`col']>0 & `V'[`col',`col']<. {
                    local country_`o' "`term'"
                    local mean "`mean'+`term'"
                }
            }
            if "`r(name)'"=="t`k'" & r(level)==1 & r(base)==0 local main "`term'"
        }
        else if "`r(type)'"=="interaction" & r(k_names)==2 {
            if "`r(name1)'"=="t`k'" & r(level1)==1 & r(base1)==0 & "`r(name2)'"=="org_id" {
                local o=r(level2)
                if r(base2)==1 local baseline=`o'
                else local interaction_`o' "`term'"
            }
        }
    }
    local nm : word count `markets'
    assert `nm'==117
    foreach o of local markets {
        local expr ""
        local valid=1
        if "`kind'"=="expression" {
            if "`country_`o''"=="" error 498
            local expr "(`country_`o'')-(`mean')/117"
        }
        else {
            if missing(`baseline') | "`main'"=="" error 498
            local expr "`main'"
            local needed "`main'"
            if `o'!=`baseline' {
                if "`interaction_`o''"=="" local valid=0
                else {
                    local expr "`main'+`interaction_`o''"
                    local needed "`main' `interaction_`o''"
                }
            }
            foreach term of local needed {
                local col=colnumb(`B',"`term'")
                if missing(`col') local valid=0
                else if `O'[1,`col']!=0 | `V'[`col',`col']<=0 | missing(`V'[`col',`col']) local valid=0
            }
            quietly count if e(sample) & org_id==`o' & t`k'==1
            if r(N)==0 local valid=0
            quietly count if e(sample) & org_id==`o' & t`k'==0
            if r(N)==0 local valid=0
        }
        local b=.
        local se=.
        local lo=.
        local hi=.
        if `valid' {
            capture quietly lincom `expr'
            if _rc local valid=0
            else {
                local b=r(estimate)
                local se=r(se)
                local lo=r(lb)
                local hi=r(ub)
                if missing(`b',`se') | `se'<=0 local valid=0
            }
        }
        if "`kind'"=="expression" {
            if !`valid' error 498
            post $R_PE (`o') (`k') (`b') (`se') (`lo') (`hi')
        }
        else post $R_PR (`o') (`k') (`b') (`se') (`lo') (`hi') (`valid')
    }
end

program define r_adjust
    syntax, KIND(string)
    local source "$R_COEF"
    if "`kind'"=="tests" local source "$R_TEST"
    use "`source'", clear
    gen long result_row=_n
    tempfile full corrected
    save `full'
    if "`kind'"=="coefficients" keep if focus==1 & estimable==1 & omitted==0 & inrange(p,0,1)
    else keep if rc==0 & inrange(p,0,1)
    gen int family_m_planned=.
    if "`kind'"=="coefficients" {
        replace family_m_planned=24 if inlist(family,"C04_joint","R1S_A_length","R1S_A_origin","R1S_A_no_train","R1X_C_current","R1X_C_classic")
        replace family_m_planned=6 if inlist(family,"R1Q_C12_length","R1Q_C12_origin","R1Q_C12_no_train")
        replace family_m_planned=30 if family=="R1E_sentiment"
    }
    else {
        replace family_m_planned=6 if inlist(family,"C04_joint","R1S_A_length","R1S_A_origin","R1S_A_no_train","R1X_C_current","R1X_C_classic")
        replace family_m_planned=6 if inlist(family,"R1E_state_joint","R1E_asymmetry")
        replace family_m_planned=1 if inlist(family,"R1Q_C12_length","R1Q_C12_origin","R1Q_C12_no_train")
    }
    sort family p result_row
    by family: gen int family_m_estimable=_N
    gen int family_m_used=max(family_m_estimable,family_m_planned)
    by family: gen int p_rank=_n
    gen double p_holm=min(1,(family_m_used-p_rank+1)*p)
    by family: replace p_holm=max(p_holm,p_holm[_n-1]) if _n>1
    keep result_row family_m_planned family_m_estimable family_m_used p_holm
    save `corrected'
    use `full', clear
    merge 1:1 result_row using `corrected', assert(master match) nogen
    save "`source'", replace
end

program define r_profiles
    r_load
    egen byte htag=tag(org_id hid)
    collapse (count) n_reviews=hid (sum) n_hotels=htag mention_n1=t1 mention_n2=t2 ///
        mention_n3=t3 mention_n4=t4 mention_n5=t5 mention_n6=t6, by(org_id org_iso3)
    reshape long mention_n, i(org_id org_iso3) j(dimension)
    gen long unmentioned_n=n_reviews-mention_n
    gen byte display_main32=n_reviews>=1000 & n_hotels>=100
    gen byte display_sensitivity49=n_reviews>=500 & n_hotels>=50
    gen byte rating_supported=display_sensitivity49 & mention_n>=30 & unmentioned_n>=30
    merge 1:1 org_id dimension using "$R_EXPR", assert(match) nogen
    merge 1:1 org_id dimension using "$R_RATING", assert(match) nogen
    rename org_iso3 origin_iso3
    tempfile country_names
    preserve
    import delimited using "data/country_lookup.csv", varnames(1) encoding("UTF-8") stringcols(_all) clear
    rename iso3 origin_iso3
    isid origin_iso3
    keep origin_iso3 country_name region
    save `country_names'
    restore
    merge m:1 origin_iso3 using `country_names', keep(master match) assert(match) nogen
    sort origin_iso3 dimension
    export delimited using "results/analysis/country_profiles.csv", replace
    preserve
    keep origin_iso3 country_name region dimension n_reviews n_hotels mention_n unmentioned_n ///
        expression_centered expression_se expression_ci_low expression_ci_high ///
        display_main32 display_sensitivity49
    export delimited using "results/figure_data/Market_expression.csv", replace
    restore
    preserve
    keep if rating_supported & rating_estimable
    keep origin_iso3 country_name region dimension n_reviews n_hotels mention_n unmentioned_n ///
        rating_slope rating_se rating_ci_low rating_ci_high rating_supported rating_estimable
    export delimited using "results/figure_data/Market_rating.csv", replace
    restore
end

program define r_cell
    syntax, TABLE(string) PANEL(string) ROW(integer) LABEL(string) COL(integer) COLUMN(string) VALUE(string)
    post $R_TB ("`table'") ("`panel'") (`row') ("`label'") (`col') ("`column'") ("`value'")
end

program define r_coef
    syntax, TABLE(string) PANEL(string) ROW(integer) LABEL(string) COL(integer) COLUMN(string) ///
        MODEL(string) TERM(string) [SCALE(real 1)]
    preserve
    use "$R_COEF", clear
    keep if model_id=="`model'" & term=="`term'" & estimable==1
    local value "—"
    if _N==1 {
        local stars ""
        if p_holm[1]<.05 local stars "*"
        if p_holm[1]<.01 local stars "**"
        if p_holm[1]<.001 local stars "***"
        local b=strtrim(string(b[1]*`scale',"%9.3f"))
        local se=strtrim(string(se[1]*`scale',"%9.3f"))
        local value "`b'`stars' (`se')"
    }
    restore
    r_cell, table("`table'") panel("`panel'") row(`row') label("`label'") ///
        col(`col') column("`column'") value("`value'")
end

program define r_testcell
    syntax, TABLE(string) PANEL(string) ROW(integer) LABEL(string) COL(integer) COLUMN(string) ///
        ID(string) [FORMAT(string)]
    preserve
    use "$R_TEST", clear
    keep if test_id=="`id'"
    local value "—"
    if _N==1 & rc[1]==0 {
        if "`format'"=="F" local value=strtrim(string(F[1],"%9.3f"))
        else if "`format'"=="FDF" {
            local f=strtrim(string(F[1],"%9.3f"))
            local q=strtrim(string(df_test[1],"%9.0f"))
            local d=strtrim(string(df_residual[1],"%9.0f"))
            local value "`f' (`q', `d')"
        }
        else {
            local value=strtrim(string(p_holm[1],"%9.3f"))
            if p_holm[1]<.001 local value "<0.001"
        }
    }
    restore
    r_cell, table("`table'") panel("`panel'") row(`row') label("`label'") ///
        col(`col') column("`column'") value("`value'")
end
