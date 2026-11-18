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
    r_cell, table("`table'") panel("`panel'") row(`row') label("`label'") col(2) column("均值（SD）") value("`mean' (`sd')")
    forvalues c=3/5 {
        local ix=`c'-2
        local name : word `ix' of `names'
        r_cell, table("`table'") panel("`panel'") row(`row') label("`label'") col(`c') column("`name'") value("`q`c''")
    }
    if "`tails'"=="" r_cell, table("`table'") panel("`panel'") row(`row') label("`label'") col(6) column("范围") value("`min'—`max'")
end

r_load
egen byte hotel_tag=tag(hid)
egen byte market_tag=tag(org_id)
r_desc y, table("T3") panel("A 整体评分与文化") row(1) label("整体住宿评分") tails
local row=1
foreach c in pdi idv mas uai {
    local row=`row'+1
    r_desc org_`c' if market_tag, table("T3") panel("A 整体评分与文化") row(`row') label("`c'") tails
}
quietly summarize domestic
local domestic_mean=strtrim(string(r(mean),"%9.3f"))
local domestic_sd=strtrim(string(r(sd),"%9.3f"))
r_cell, table("T3") panel("A 整体评分与文化") row(6) label("国内入住") col(1) column("N") value("153252")
r_cell, table("T3") panel("A 整体评分与文化") row(6) label("国内入住") col(2) column("均值（SD）") value("`domestic_mean' (`domestic_sd')")
forvalues k=1/6 {
    quietly summarize t`k'
    local rate=strtrim(string(100*r(mean),"%9.2f"))
    quietly summarize m`k' if hotel_tag
    local mm=strtrim(string(r(mean),"%9.3f"))
    local ms=strtrim(string(r(sd),"%9.3f"))
    quietly summarize u`k' if img_n>0 & !missing(img_n)
    local um=strtrim(string(r(mean),"%9.3f"))
    local us=strtrim(string(r(sd),"%9.3f"))
    r_cell, table("T3") panel("B 六维设计") row(`k') label("D`k'") col(1) column("提及率（%）") value("`rate'")
    r_cell, table("T3") panel("B 六维设计") row(`k') label("D`k'") col(2) column("营销图均值（SD）") value("`mm' (`ms')")
    r_cell, table("T3") panel("B 六维设计") row(`k') label("D`k'") col(3) column("住客图均值（SD）") value("`um' (`us')")
}

r_desc nights, table("S5") panel("A 连续变量") row(1) label("入住晚数")
r_desc rev_words, table("S5") panel("A 连续变量") row(2) label("评论语言单位数")
r_desc mkt_img_n if hotel_tag, table("S5") panel("A 连续变量") row(3) label("每酒店有效营销图片数")
r_desc img_n if img_n>0 & !missing(img_n), table("S5") panel("A 连续变量") row(4) label("每条有图评论的图片关联数")
local travel "情侣伴侣 家庭 团体 独行"
forvalues j=1/4 {
    local label : word `j' of `travel'
    quietly count if trav_id==`j'
    local n=r(N)
    local share=strtrim(string(100*`n'/_N,"%9.2f"))
    r_cell, table("S5") panel("B 旅行者类型") row(`j') label("`label'") col(1) column("评论数") value("`n'")
    r_cell, table("S5") panel("B 旅行者类型") row(`j') label("`label'") col(2) column("占比（%）") value("`share'")
}
forvalues k=1/6 {
    r_coef, table("T4") panel("设计表达与评分") row(`k') label("D`k'") col(1) column("六维共同提及") model("C12_joint") term("1.t`k'")
    forvalues s=3/5 {
        local c=`s'-1
        local names "仅正面 仅负面 正负并存"
        local ix=`s'-2
        local name : word `ix' of `names'
        r_coef, table("T4") panel("设计表达与评分") row(`k') label("D`k'") col(`c') column("`name'") model("R1E_state_D`k'") term("`s'.sentstate`k'")
    }
    r_testcell, table("T4") panel("设计表达与评分") row(`k') label("D`k'") col(5) column("等幅检验Holm p") id("R1E_asym_D`k'")

    r_testcell, table("T5") panel("市场差异") row(`k') label("D`k'") col(1) column("市场斜率联合F(df)") id("C42_source_D`k'_joint") format("FDF")
    r_testcell, table("T5") panel("市场差异") row(`k') label("D`k'") col(2) column("Holm p") id("C42_source_D`k'_joint")
    r_coef, table("T5") panel("市场差异") row(`k') label("D`k'") col(3) column("国内−跨境提及差（百分点）") model("C25_expression_D`k'") term("1.domestic") scale(100)
    r_coef, table("T5") panel("市场差异") row(`k') label("D`k'") col(4) column("国内−跨境评分斜率差") model("C25_rating_D`k'") term("1.t`k'#1.domestic")

    r_coef, table("S8") panel("A 国内与跨境客源") row(`k') label("D`k'") col(1) column("跨境提及−评分系数") model("C25_rating_D`k'") term("1.t`k'")
    r_coef, table("S8") panel("A 国内与跨境客源") row(`k') label("D`k'") col(2) column("国内−跨境斜率差") model("C25_rating_D`k'") term("1.t`k'#1.domestic")
    r_testcell, table("S8") panel("A 国内与跨境客源") row(`k') label("D`k'") col(3) column("差值Holm p") id("C25_rating_D`k'_joint")

    local col=0
    foreach c in pdi idv mas uai {
        local col=`col'+1
        r_coef, table("T6") panel("四文化共同模型") row(`k') label("D`k'") col(`col') column("`c' 提及率差（百分点/10分）") model("C04_joint_D`k'") term("org_`c'10") scale(100)
        r_coef, table("S9") panel("四文化共同评分交互") row(`k') label("D`k'") col(`col') column("提及×`c'") model("C14_jointculture_D`k'") term("1.t`k'#c.org_`c'10")
    }
    r_testcell, table("S9") panel("四文化共同评分交互") row(`k') label("D`k'") col(5) column("联合检验F(4,116)") id("C14_jointculture_D`k'_joint") format("F")
    r_testcell, table("S9") panel("四文化共同评分交互") row(`k') label("D`k'") col(6) column("联合检验Holm p") id("C14_jointculture_D`k'_joint")
    r_testcell, table("T6") panel("四文化共同模型") row(`k') label("D`k'") col(5) column("表达联合F(df)") id("C04_joint_D`k'_joint") format("FDF")
    r_testcell, table("T6") panel("四文化共同模型") row(`k') label("D`k'") col(6) column("表达联合Holm p") id("C04_joint_D`k'_joint")
    r_testcell, table("T6") panel("四文化共同模型") row(`k') label("D`k'") col(7) column("评分交互联合F(df)") id("C14_jointculture_D`k'_joint") format("FDF")
    r_testcell, table("T6") panel("四文化共同模型") row(`k') label("D`k'") col(8) column("评分交互联合Holm p") id("C14_jointculture_D`k'_joint")

    r_coef, table("T7") panel("A 评分关联") row(`k') label("D`k'") col(1) column("有图样本仅文本") model("R1V_C12_base") term("1.t`k'")
    r_coef, table("T7") panel("A 评分关联") row(`k') label("D`k'") col(2) column("图文模型文本") model("R1V_C12_visual") term("1.t`k'")
    r_coef, table("T7") panel("A 评分关联") row(`k') label("D`k'") col(3) column("图文模型图像") model("R1V_C12_visual") term("u`k'")
    local col=3
    foreach spec in length origin no_train {
        local col=`col'+1
        local name "控制篇幅"
        if "`spec'"=="origin" local name "各市场相同比重"
        if "`spec'"=="no_train" local name "剔除训练酒店"
        r_coef, table("T7") panel("A 评分关联") row(`k') label("D`k'") col(`col') column("`name'") model("R1Q_C12_`spec'_joint") term("1.t`k'")
    }

    local col=0
    foreach fe in raw dest city hotel {
        local col=`col'+1
        local name "无固定效应"
        if "`fe'"=="dest" local name "目的国、入住年月"
        if "`fe'"=="city" local name "城市、入住年月"
        if "`fe'"=="hotel" local name "酒店、入住年月"
        r_testcell, table("S7") panel("A 市场表达联合F") row(`k') label("D`k'") col(`col') column("`name'") id("C02_`fe'_D`k'_joint") format("F")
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
r_cell, table("S8") panel("B 中国与美国温暖氛围") row(1) label("中国−美国 D2") col(1) column("斜率差") value("`b' (`se')")
r_cell, table("S8") panel("B 中国与美国温暖氛围") row(1) label("中国−美国 D2") col(2) column("95% CI") value("[`lo', `hi']")
r_cell, table("S8") panel("B 中国与美国温暖氛围") row(1) label("中国−美国 D2") col(3) column("Holm p") value("`p'")

local row=0
foreach pair in idv1 idv3 idv4 uai5 {
    local row=`row'+1
    local c=substr("`pair'",1,3)
    local k=substr("`pair'",4,1)
    local col=0
    foreach spec in length origin no_train {
        local col=`col'+1
        local name "控制篇幅"
        if "`spec'"=="origin" local name "各市场相同比重"
        if "`spec'"=="no_train" local name "剔除训练酒店"
        r_coef, table("T7") panel("B 文化−提及关联") row(`row') label("`c'−D`k'") col(`col') column("`name'（百分点）") model("R1S_A_`spec'_D`k'") term("org_`c'10") scale(100)
    }
    r_coef, table("S10") panel("B 文化版本比较") row(`row') label("`c'−D`k'") col(1) column("现用文化资料（百分点）") model("R1X_C_current_D`k'") term("org_`c'10") scale(100)
    r_coef, table("S10") panel("B 文化版本比较") row(`row') label("`c'−D`k'") col(2) column("经典文化资料（百分点）") model("R1X_C_classic_D`k'") term("classic_`c'10") scale(100)
}
local row=0
foreach model in C12_joint R1Q_C12_length_joint R1Q_C12_origin_joint R1Q_C12_no_train_joint R1V_C12_base R1V_C12_visual {
    local row=`row'+1
    local names "主文本模型 控制评论篇幅 各市场相同比重 剔除训练酒店 有图样本仅文本 有图样本文本加图像"
    local label : word `row' of `names'
    preserve
    use "$R_MODELS", clear
    keep if model_id=="`model'"
    assert _N==1
    local col=0
    foreach v in N hotels markets r2 r2_within {
        local col=`col'+1
        local value=strtrim(string(`v'[1],"%12.3f"))
        if `col'<=3 local value=strtrim(string(`v'[1],"%12.0f"))
        r_cell, table("S10") panel("A 评分模型样本与拟合") row(`row') label("`label'") col(`col') column("`v'") value("`value'")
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

* 输出回归表和模型统计量。
tempname log
file open `log' using "results/R1_replication.log", write text
file write `log' "R1 论文复现结果" _n ///
    "D1空间开放性；D2整体空间温暖氛围；D3现代—传统风格；D4豪华精致感；D5视觉复杂度；D6地方文化特色。" _n ///
    "系数（聚类标准误）；*、**、***对应家族内Holm p<0.05、0.01、0.001。—表示无相应估计或检验。" _n ///
    "文化按每10分进入回归；表6表达、表7文化及S10版本比较按百分点显示。" _n ///
    "评论样本153252；酒店2100；来源市场117。市场系数模型按酒店聚类；其余主体模型按酒店与市场双向聚类。" _n ///
    "表3与S5分位数使用线性插值。" _n _n
local title_T3 "研究变量定义与描述统计"
local title_T4 "设计表达、情感与整体评分"
local title_T5 "设计表达及其评分关联的市场差异"
local title_T6 "国家文化与设计表达及评分关联"
local title_T7 "图文配对与稳健性检验"
local title_S5 "补充变量描述统计"
local title_S6 "变量相关性与多重共线性"
local title_S7 "客源市场表达差异与聚类稳定性"
local title_S8 "评分斜率的补充比较"
local title_S9 "四项文化共同进入的评分交互"
local title_S10 "模型拟合与文化版本比较"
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
        file write `log' _n `"`pan'"' _n "项目"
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

file write `log' _n _n "===== 模型设置与拟合统计量 =====" _n ///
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
file write `log' _n "===== 回归系数与Holm校正（原始尺度） =====" _n ///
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
file write `log' _n "===== 联合检验与等幅检验 =====" _n ///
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
file write `log' _n "===== 全部117市场×6维后估计 =====" _n ///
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
file write `log' _n "分析完成。" _n
file close `log'

use "$R_TABLES", clear
keep table_id panel row_order row_label column_order column_label value
export delimited using "results/analysis/paper_tables.csv", replace
