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
- `results/figure_data/`：正文与附录图表所需数值文件（`Market_expression.csv`、`Market_rating.csv`、`Figure6_*.csv`）。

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
| `nights`, `rev_words` | 入住晚数、评论语言单位数 |
| `trainhotel` | 测量模型训练酒店标识（1＝训练酒店） |
| `t1`—`t6` | 六维设计文本提及（0＝未提及、1＝提及） |
| `sentstate1`—`sentstate6` | 情感状态（0＝未提及、1＝标签缺失、2＝无正负表达、3＝仅正面、4＝仅负面、5＝正负并存） |
| `org_pdi`, `org_idv`, `org_mas`, `org_uai` | 主分析国家文化指数（PDI、IDV、MAS、UAI） |
| `classic_pdi`, `classic_idv`, `classic_mas`, `classic_uai` | 经典文化对照指数（缺失值留空） |
| `m1`—`m6` | 酒店营销图像六维均值（0–1） |
| `u1`—`u6` | 评论关联住客图像六维均值（0–1，无图时缺失） |
| `mkt_img_n`, `img_n` | 酒店有效营销图像数、评论关联住客图像数 |

六维构念依次为：D1 空间开放性、D2 整体空间温暖氛围、D3 现代与传统风格观感、D4 豪华精致感、D5 视觉复杂度、D6 地方文化特色。图像得分越高依次对应更开敞、更温暖、更现代、更高档精致、更繁复与更具地方文化特色。

`data/country_lookup.csv` 提供 117 个客源市场的 ISO3 代码、标准名称及联合国 M49 地区归属。

## 测量模型结构

模型依赖见 `requirements-measurement.txt`。原始评论、图像和训练权重不随代码分发。

- **文本模型**：`measurement.text.model.PartialFineTuneModel`（参数见 `measurement/text/config.py`）。以 `xlm-roberta-base` 为编码器并微调顶部 2 层，结合六维标签注意力查询、评论/营销分域任务头及 D4/D6 证据辅助监督头；窗口最大长度 384，重叠 64 个 token。
- **图像模型**：`measurement.image.model.SixDimensionCLIP`（参数见 `measurement/image/config.py`）。以 `CLIP ViT-L/14` 为视觉骨干并解冻末 2 个视觉块，连接 768 维共享隐层、六个设计等级分类头及八类空间场景辅助头。

## 绘图数值输出

执行完成后，`results/figure_data/` 将输出以下数值表：

| 文件 | 内容 |
|---|---|
| `Market_expression.csv` | 117个客源市场的六维调整表达水平、标准误、95%CI及样本支持标记 |
| `Market_rating.csv` | 达到支持门槛的客源市场—维度评分斜率及95%CI |
| `Figure6_markets.csv` | 高支持市场（≥1,000评论、≥100酒店）的聚类归属与标准化六维数值 |
| `Figure6_profiles.csv` | 各市场聚类的六维平均表达画像 |
| `Figure6_linkage.csv` | Ward层次聚类树节点与合并距离 |

## 方法参考文献

- Conneau, A., et al. (2020). Unsupervised Cross-lingual Representation Learning at Scale. *ACL*, 8440–8451.
- Radford, A., et al. (2021). Learning Transferable Visual Models From Natural Language Supervision. *ICML*, PMLR 139, 8748–8763.
- Holm, S. (1979). A Simple Sequentially Rejective Multiple Test Procedure. *Scandinavian Journal of Statistics*, 6(2), 65–70.
- Ward, J. H., Jr. (1963). Hierarchical Grouping to Optimize an Objective Function. *Journal of the American Statistical Association*, 58(301), 236–244.
