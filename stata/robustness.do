version 17.0
r_load

* Sensitivity checks for the joint six-dimension rating model.
r_fit y $R_T $R_X c.lnlen, id("R1Q_C12_length_joint") family("R1Q_C12_length") ///
    absorb("hid org_id ym") cluster(hid org_id) focus("$R_TF") test("$R_TF")
r_equal_fit y $R_T $R_X, id("R1Q_C12_origin_joint") family("R1Q_C12_origin") ///
    absorb("hid org_id ym") cluster(hid org_id) focus("$R_TF") test("$R_TF")
r_fit y $R_T $R_X if trainhotel==0, id("R1Q_C12_no_train_joint") family("R1Q_C12_no_train") ///
    absorb("hid org_id ym") cluster(hid org_id) focus("$R_TF") test("$R_TF")

* Sensitivity checks for the four-indicator culture-mention models.
forvalues k=1/6 {
    r_fit t`k' $R_C $R_X c.lnlen, id("R1S_A_length_D`k'") family("R1S_A_length") ///
        absorb("hid ym") cluster(hid org_id) focus("org_*10") test("$R_CF")
    r_equal_fit t`k' $R_C $R_X, id("R1S_A_origin_D`k'") family("R1S_A_origin") ///
        absorb("hid ym") cluster(hid org_id) focus("org_*10") test("$R_CF")
    r_fit t`k' $R_C $R_X if trainhotel==0, id("R1S_A_no_train_D`k'") family("R1S_A_no_train") ///
        absorb("hid ym") cluster(hid org_id) focus("org_*10") test("$R_CF")
}

* Current vs. classic cultural scores in the common 68-market sample.
gen byte version_input=!missing(classic_pdi10,classic_idv10,classic_mas10,classic_uai10, ///
    org_pdi10,org_idv10,org_mas10,org_uai10,t1,t2,t3,t4,t5,t6,hid,org_id,ym,trav_id,lnnights)
forvalues k=1/6 {
    r_fit t`k' $R_C $R_X if version_input, id("R1X_C_current_D`k'") family("R1X_C_current") ///
        absorb("hid ym") cluster(hid org_id) focus("org_*10") test("$R_CF")
    tempvar common
    gen byte `common'=e(sample)
    r_fit t`k' c.classic_pdi10 c.classic_idv10 c.classic_mas10 c.classic_uai10 $R_X if `common', ///
        id("R1X_C_classic_D`k'") family("R1X_C_classic") absorb("hid ym") cluster(hid org_id) ///
        focus("classic_*10") test("classic_pdi10 classic_idv10 classic_mas10 classic_uai10")
    assert e(sample)==`common'
    drop `common'
}

* Paired text-only and text-plus-image models on reviews with linked guest images.
gen byte image_input=img_n>0 & !missing(img_n)
markout image_input y t1 t2 t3 t4 t5 t6 u1 u2 u3 u4 u5 u6 img_n trav_id lnnights hid org_id ym
r_fit y $R_T c.u1 c.u2 c.u3 c.u4 c.u5 c.u6 c.img_n $R_X if image_input, ///
    id("R1V_C12_visual") family("R1V_text_visual") absorb("hid org_id ym") cluster(hid org_id) ///
    focus("$R_TF u1 u2 u3 u4 u5 u6") test("$R_TF")
gen byte image_pair=e(sample)
r_test, id("R1V_C12_visual_images_joint") family("R1V_images") restriction("u1 u2 u3 u4 u5 u6")
r_fit y $R_T $R_X if image_pair, id("R1V_C12_base") family("R1V_text_base") ///
    absorb("hid org_id ym") cluster(hid org_id) focus("$R_TF") test("$R_TF")
assert e(sample)==image_pair
