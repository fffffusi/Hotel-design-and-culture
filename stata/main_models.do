version 17.0
r_load

* Source-market design expression and alternative location fixed effects.
forvalues k=1/6 {
    r_fit t`k' i.org_id $R_X, id("C01_D`k'") family("C01") ///
        absorb("hid ym") cluster(hid) focus("*.org_id") test("i.org_id")
    assert e(N)==153252
    r_country, dimension(`k') kind("expression")
    tempvar common
    gen byte `common'=e(sample)
    foreach level in raw dest city hotel {
        local af ""
        if "`level'"=="dest" local af "dest_id ym"
        if "`level'"=="city" local af "city_id ym"
        if "`level'"=="hotel" local af "hid ym"
        r_fit t`k' i.org_id $R_X if `common', id("C02_`level'_D`k'") ///
            family("C02_FE_`level'") absorb("`af'") cluster(hid) test("i.org_id")
        assert e(sample)==`common'
    }
    drop `common'
}

* Joint six-dimension rating model.
r_fit y $R_T $R_X, id("C12_joint") family("C12_joint") ///
    absorb("hid org_id ym") cluster(hid org_id) focus("$R_TF") test("$R_TF")

* Dimension-by-dimension sentiment decomposition controlling for the other five mentions.
forvalues k=1/6 {
    local other ""
    forvalues j=1/6 {
        if `j'!=`k' local other "`other' ib0.t`j'"
    }
    r_fit y ib0.sentstate`k' `other' $R_X, id("R1E_state_D`k'") family("R1E_sentiment") ///
        absorb("hid org_id ym") cluster(hid org_id) focus("*.sentstate`k'")
    assert e(N)==153252
    r_test, id("R1E_state_joint_D`k'") family("R1E_state_joint") restriction("i.sentstate`k'")
    quietly count if e(sample) & sentstate`k'==3
    local np=r(N)
    quietly count if e(sample) & sentstate`k'==4
    local nn=r(N)
    if `np'>0 & `nn'>0 {
        r_test, id("R1E_asym_D`k'") family("R1E_asymmetry") restriction("3.sentstate`k'+4.sentstate`k'=0")
    }
    else post $R_PT ("R1E_state_D`k'") ("R1E_asym_D`k'") ("R1E_asymmetry") ///
        ("3.sentstate`k'+4.sentstate`k'=0") ("not_estimable") (498) (1) (.) (.) (.) (.)
}

* Source-market rating slopes; reference market selected by sample support.
tempvar n htag nh ev nev
bysort org_id: gen long `n'=_N
egen byte `htag'=tag(org_id hid)
bysort org_id: egen long `nh'=total(`htag')
forvalues k=1/6 {
    bysort org_id: egen long `ev'=total(t`k'==1)
    bysort org_id: egen long `nev'=total(t`k'==0)
    quietly levelsof org_id if org_iso3=="USA" & `n'>=500 & `nh'>=50 & `ev'>=30 & `nev'>=30, local(reference)
    if "`reference'"=="" {
        quietly summarize `n' if `n'>=500 & `nh'>=50 & `ev'>=30 & `nev'>=30, meanonly
        local largest=r(max)
        quietly levelsof org_id if `n'==`largest' & `nh'>=50 & `ev'>=30 & `nev'>=30, local(reference)
    }
    local base : word 1 of `reference'
    if "`base'"=="" error 498
    r_fit y ib0.t`k'##ib`base'.org_id $R_X, id("C42_source_D`k'") family("C42") ///
        absorb("hid ym") cluster(hid) focus("*#*") test("1.t`k'#ib`base'.org_id")
    r_country, dimension(`k') kind("rating")
    drop `ev' `nev'
}
drop `n' `htag' `nh'

forvalues k=1/6 {
    r_fit t`k' ib0.domestic $R_X, id("C25_expression_D`k'") family("C25_expression") ///
        absorb("hid ym") cluster(hid org_id) focus("1.domestic")
    r_fit y ib0.t`k'##ib0.domestic $R_X, id("C25_rating_D`k'") family("C25_rating") ///
        absorb("hid org_id ym") cluster(hid org_id) focus("1.t`k'#1.domestic") test("1.t`k'#1.domestic")
}

* Joint four-indicator national culture models.
forvalues k=1/6 {
    r_fit t`k' $R_C $R_X, id("C04_joint_D`k'") family("C04_joint") ///
        absorb("hid ym") cluster(hid org_id) focus("org_*10") test("$R_CF")
    r_fit y ib0.t`k'##($R_C) $R_X, id("C14_jointculture_D`k'") family("C14") ///
        absorb("hid org_id ym") cluster(hid org_id) focus("*#c.org_*") ///
        test("1.t`k'#c.org_pdi10 1.t`k'#c.org_idv10 1.t`k'#c.org_mas10 1.t`k'#c.org_uai10")
}
