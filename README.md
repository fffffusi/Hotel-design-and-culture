# Hotel Design and Culture: Analysis Code

This repository provides analysis data, statistical code, and measurement model architectures for research on hotel design expression and source-market culture.

- **Statistical analysis (`stata/`, `python/`)**: Reproduces the reported regressions, descriptive statistics, correlations, variance inflation factors (VIFs), and market clustering results. Outputs cover Tables 3–7 and Supplementary Tables S5–S10.
- **Measurement models (`measurement/`)**: Provides network architectures, label definitions, and model configurations for text and image measurement.

## Requirements and usage

Statistical analysis requires Stata 17 or later with `reghdfe` and `ftools`, and Python 3.10 or later. Python dependencies are listed in `requirements-analysis.txt`.

Run from the repository root:

```stata
do run_all.do
```

To specify a Python interpreter, pass its path as an argument:

```stata
do run_all.do "path/to/python"
```

The analysis produces:

- `results/R1_replication.log`: Regression tables, coefficient estimates, and statistical tests.
- `results/analysis/`: CSV files containing model coefficients, test results, VIF diagnostics, profiles for 117 source markets, and clustering results.
- `results/figure_data/`: Numerical inputs for main-text and supplementary figures and tables (`Market_expression.csv`, `Market_rating.csv`, and `Figure5_*.csv`).

Move or delete any existing `results/R1_replication.log` before rerunning the analysis.

| File | Purpose |
|---|---|
| `run_all.do` | Main analysis entry point |
| `stata/common.do` | Regression estimation, joint tests, Holm adjustment, and market-level postestimation |
| `stata/main_models.do` | Design expression across markets, rating associations and sentiment decomposition, domestic–international comparisons, and national culture models |
| `stata/robustness.do` | Review-length controls, equal market weighting, exclusion of training hotels, culture-score version comparisons, and paired text–image checks |
| `stata/report.do` | Compiles and exports Tables 3–7 and Supplementary Tables S5–S10 |
| `python/postprocess.py` | Runs the Python diagnostic and clustering modules |
| `python/diagnostics.py` | Correlation matrices and VIFs after absorbing fixed effects |
| `python/clustering.py` | Ward hierarchical clustering, agreement with K-means, and subsampling stability |

## Data

`data/R1_analysis.dta` contains 153,252 reviews from 2,100 hotels and 117 source markets, with 45 variables. Review, hotel, and city identifiers have been anonymised by recoding.

Culture statistics are calculated at the source-market level. Marketing-image statistics are calculated by hotel; guest-image statistics are calculated by review with valid linked images.

| Variable | Definition |
|---|---|
| `rid`, `hid`, `city_id` | Review, hotel, and city identifiers |
| `org_iso3`, `dest_iso3` | ISO3 codes for the source market and destination country or territory |
| `ym` | Stay year–month code |
| `y` | Overall stay rating (1–10) |
| `trav_id` | Traveller type (1 = couple/partners; 2 = family; 3 = group; 4 = solo) |
| `nights`, `rev_words` | Length of stay in nights; deduplicated review-body length in language units (reviews meet the 10-unit retention threshold in the body, positive, or negative field) |
| `trainhotel` | Indicator for hotels included in measurement model training (1 = training hotel) |
| `t1`–`t6` | Mentions of the six design dimensions (0 = not mentioned; 1 = mentioned) |
| `sentstate1`–`sentstate6` | Sentiment state (0 = not mentioned; 1 = missing label; 2 = neither positive nor negative; 3 = positive only; 4 = negative only; 5 = mixed positive and negative) |
| `org_pdi`, `org_idv`, `org_mas`, `org_uai` | National culture scores used in the main analysis (PDI, IDV, MAS, UAI) |
| `classic_pdi`, `classic_idv`, `classic_mas`, `classic_uai` | Classic culture scores used for comparison; unavailable values remain missing |
| `m1`–`m6` | Hotel-level mean marketing-image scores for the six dimensions (0–1) |
| `u1`–`u6` | Mean guest-image scores linked to each review (0–1; missing when no images are available) |
| `mkt_img_n`, `img_n` | Number of valid marketing images per hotel; number of guest images linked to each review (`sum(img_n) = 13,486` counts review–image links across the 7,366 photo-attached reviews, corresponding to 13,476 unique physical guest images reported in Section 3.1) |

The six design dimensions are D1 Spatial openness, D2 Overall spatial warmth, D3 Modern–traditional style, D4 Luxury and refinement, D5 Visual complexity, and D6 Local cultural identity.

Higher image scores indicate greater openness, warmth, modernity, luxury and refinement, visual complexity, and local cultural identity, respectively.

`data/country_lookup.csv` lists ISO3 codes, standard names, and United Nations M49 regions for the 117 source markets.

## Measurement model architectures

Dependencies are listed in `requirements-measurement.txt`. Raw reviews, images, and trained model weights are not included.

- **Text model**: `measurement.text.model.PartialFineTuneModel` (configuration: `measurement/text/config.py`). The model fine-tunes the final two layers of `xlm-roberta-base`. It uses six label-specific attention queries, multitask classification heads, and auxiliary evidence-supervision heads for D4 and D6. Input windows contain up to 384 tokens, with an overlap of 64 tokens.
- **Image model**: `measurement.image.model.SixDimensionCLIP` (configuration: `measurement/image/config.py`). The model uses a CLIP ViT-L/14 visual backbone with its final two transformer blocks unfrozen. A shared 768-dimensional hidden layer feeds six design-rating classification heads and an auxiliary eight-class scene-classification head.

## Figure data

The following files are written to `results/figure_data/`:

| File | Contents |
|---|---|
| `Market_expression.csv` | Adjusted expression levels across six dimensions for 117 source markets, standard errors, 95% confidence intervals, and sample-support indicators |
| `Market_rating.csv` | Rating slopes and 95% confidence intervals for market–dimension combinations meeting the sample-support thresholds |
| `Figure5_markets.csv` | Cluster assignments and standardised six-dimensional values for markets with at least 1,000 reviews and 100 hotels |
| `Figure5_profiles.csv` | Mean expression profiles across the six dimensions for each market cluster |
| `Figure5_linkage.csv` | Ward hierarchical clustering nodes and linkage distances |

## Methodological references

- Conneau, A., et al. (2020). Unsupervised Cross-lingual Representation Learning at Scale. *ACL*, 8440–8451.
- Radford, A., et al. (2021). Learning Transferable Visual Models From Natural Language Supervision. *ICML*, PMLR 139, 8748–8763.
- Holm, S. (1979). A Simple Sequentially Rejective Multiple Test Procedure. *Scandinavian Journal of Statistics*, 6(2), 65–70.
- Ward, J. H., Jr. (1963). Hierarchical Grouping to Optimize an Objective Function. *Journal of the American Statistical Association*, 58(301), 236–244.

---

# 酒店设计与文化：分析代码

本仓库提供酒店设计表达与客源市场文化研究的分析数据、统计代码及测量模型结构。

- **统计分析（`stata/`、`python/`）**：复现论文报告的回归、描述统计、相关性、VIF及市场聚类结果，输出正文表3–表7和补充表S5–S10。
- **测量模型（`measurement/`）**：提供文本与图像模型的网络结构、标签定义和模型参数。

## 运行环境与执行

统计分析需安装 Stata 17 或以上版本（含 `reghdfe` 与 `ftools` 外部命令）及 Python 3.10 或以上版本（依赖见 `requirements-analysis.txt`）。

在公开代码根目录执行：

```stata
do run_all.do
```

如需指定 Python 解释器路径，可将其作为参数传入：

```stata
do run_all.do "path/to/python"
```

运行完成后将生成：
- `results/R1_replication.log`：回归表、系数估计与检验结果；
- `results/analysis/`：模型系数、检验、VIF诊断、117个客源市场画像及聚类结果CSV；
- `results/figure_data/`：正文与附录图表所需数值文件（`Market_expression.csv`、`Market_rating.csv`、`Figure5_*.csv`）。

再次运行前，移走或删除已有的 `results/R1_replication.log`。

| 程序路径 | 功能说明 |
|---|---|
| `run_all.do` | 复现主入口 |
| `stata/common.do` | 回归估计、联合检验、Holm校正与市场后估计 |
| `stata/main_models.do` | 市场表达、评分与情感分解、国内/跨境比较、国家文化模型 |
| `stata/robustness.do` | 评论篇幅控制、市场等权、排除训练酒店、文化版本对照与图文配对检验 |
| `stata/report.do` | 汇总并导出正文表3–表7及补充表S5–S10 |
| `python/postprocess.py` | 串联调用Python诊断与聚类模块 |
| `python/diagnostics.py` | 相关性矩阵与吸收固定效应后的条件VIF |
| `python/clustering.py` | Ward层次聚类、K-means一致性检验与子抽样稳定性 |

## 公开数据说明

`data/R1_analysis.dta` 包含 153,252 条评论、2,100 家酒店及 117 个客源市场（45个字段），评论、酒店与城市编号均已脱敏重编码。文化统计按客源市场计算，营销图像按酒店计算，住客图像按有效配图评论计算。

| 字段 | 定义 |
|---|---|
| `rid`, `hid`, `city_id` | 评论、酒店、城市编号 |
| `org_iso3`, `dest_iso3` | 客源市场与目的地国家/地区 ISO3 代码 |
| `ym` | 入住年月编码 |
| `y` | 整体住宿评分（1–10） |
| `trav_id` | 旅行者类型（1 情侣/伴侣、2 家庭、3 团体、4 独行） |
| `nights`, `rev_words` | 入住晚数、去重后评论正文栏语言单位数（正文、正面或负面栏任一达到10个单位即保留） |
| `trainhotel` | 测量模型训练酒店标识（1＝训练酒店） |
| `t1`—`t6` | 六维设计文本提及（0＝未提及、1＝提及） |
| `sentstate1`—`sentstate6` | 情感状态（0＝未提及、1＝标签缺失、2＝无正负表达、3＝仅正面、4＝仅负面、5＝正负并存） |
| `org_pdi`, `org_idv`, `org_mas`, `org_uai` | 主分析国家文化指数（PDI、IDV、MAS、UAI） |
| `classic_pdi`, `classic_idv`, `classic_mas`, `classic_uai` | 经典文化对照指数（缺失值留空） |
| `m1`—`m6` | 酒店营销图像六维均值（0–1） |
| `u1`—`u6` | 评论关联住客图像六维均值（0–1，无图时缺失） |
| `mkt_img_n`, `img_n` | 酒店有效营销图像数、评论关联住客图像数（7,366条有图评论的 `img_n` 合计为 13,486 次评论—图像关联，对应正文第3.1节报告的 13,476 张独立物理住客图像） |

六维构念依次为：D1 空间开放性、D2 整体空间温暖氛围、D3 现代-传统风格、D4 豪华精致感、D5 视觉复杂度、D6 地方文化特色。图像得分越高依次对应更开敞、更温暖、更现代、更高档精致、更繁复与更具地方文化特色。

`data/country_lookup.csv` 提供 117 个客源市场的 ISO3 代码、标准名称及联合国 M49 地区归属。

## 测量模型结构

模型依赖见 `requirements-measurement.txt`。原始评论、图像和训练权重不随代码分发。

- **文本模型**：`measurement.text.model.PartialFineTuneModel`（参数见 `measurement/text/config.py`）。以 `xlm-roberta-base` 为编码器并微调顶部 2 层，结合六维标签注意力查询、多任务分类头及 D4/D6 证据辅助监督头；窗口最大长度 384，重叠 64 个 token。
- **图像模型**：`measurement.image.model.SixDimensionCLIP`（参数见 `measurement/image/config.py`）。以 `CLIP ViT-L/14` 为视觉骨干并解冻末 2 个视觉块，连接 768 维共享隐层、六个设计等级分类头及八类空间场景辅助头。

## 绘图数值输出

执行完成后，`results/figure_data/` 将输出以下数值表：

| 文件 | 内容 |
|---|---|
| `Market_expression.csv` | 117个客源市场的六维调整表达水平、标准误、95%CI及样本支持标记 |
| `Market_rating.csv` | 达到支持门槛的客源市场—维度评分斜率及95%CI |
| `Figure5_markets.csv` | 高支持市场（≥1,000评论、≥100酒店）的聚类归属与标准化六维数值 |
| `Figure5_profiles.csv` | 各市场聚类的六维平均表达画像 |
| `Figure5_linkage.csv` | Ward层次聚类树节点与合并距离 |

## 方法参考文献

- Conneau, A., et al. (2020). Unsupervised Cross-lingual Representation Learning at Scale. *ACL*, 8440–8451.
- Radford, A., et al. (2021). Learning Transferable Visual Models From Natural Language Supervision. *ICML*, PMLR 139, 8748–8763.
- Holm, S. (1979). A Simple Sequentially Rejective Multiple Test Procedure. *Scandinavian Journal of Statistics*, 6(2), 65–70.
- Ward, J. H., Jr. (1963). Hierarchical Grouping to Optimize an Objective Function. *Journal of the American Statistical Association*, 58(301), 236–244.
