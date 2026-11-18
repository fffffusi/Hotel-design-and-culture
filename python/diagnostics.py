from pathlib import Path
import argparse
import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
EXPECTED_N = 153252
CULTURE = ["org_pdi10", "org_idv10", "org_mas10", "org_uai10"]
MENTIONS = [f"t{k}" for k in range(1, 7)]
LABELS = dict(zip(CULTURE, ["权力距离（PDI）", "个人主义（IDV）",
                          "成就导向（MAS）", "不确定性规避（UAI）"]))
LABELS.update(dict(zip(MENTIONS, ["空间开放性", "整体空间温暖氛围", "现代与传统风格观感",
                                "豪华精致感", "视觉复杂度", "地方文化特色"])))


def require(condition, message):
    if not condition:
        raise ValueError(message)


def demean_fixed_effects(x, groups, tol=1e-12, max_iter=20000):
    # 交替去除各固定效应组均值，计算 M_FE X。
    r = (x - x.mean(axis=0)) / x.std(axis=0, ddof=0)
    require(np.isfinite(r).all(), "设计矩阵包含常量、缺失或非有限列")
    for iteration in range(1, max_iter + 1):
        before = r.copy()
        for codes, counts in groups:
            means = np.column_stack([
                np.bincount(codes, weights=r[:, j], minlength=len(counts)) / counts
                for j in range(r.shape[1])
            ])
            r -= means[codes]
        if np.max(np.abs(r - before)) < tol:
            break
    else:
        raise RuntimeError("固定效应残差化没有收敛")
    max_group_mean = max(
        np.max(np.abs(np.bincount(codes, weights=r[:, j], minlength=len(counts)) / counts))
        for codes, counts in groups for j in range(r.shape[1])
    )
    require(max_group_mean < 1e-10, "残差仍与某组固定效应相关")
    return r, iteration, float(max_group_mean)


def calculate_vif(xwithin):
    centered = xwithin - xwithin.mean(axis=0)
    norms = np.sqrt(np.sum(centered ** 2, axis=0))
    require(np.all(norms > 1e-8), "存在已被固定效应完全吸收的解释列")
    z = centered / norms
    gram = z.T @ z
    require(np.linalg.matrix_rank(gram) == gram.shape[0], "残差化设计矩阵不满秩")
    inverse = np.linalg.inv(gram)
    vifs = np.diag(inverse)
    # 与逐列辅助最小二乘的 SSE/TSS 独立核对。
    auxiliary = []
    for j in range(z.shape[1]):
        others = np.delete(z, j, axis=1)
        coef = np.linalg.lstsq(others, z[:, j], rcond=None)[0]
        resid = z[:, j] - others @ coef
        auxiliary.append(float((z[:, j] @ z[:, j]) / (resid @ resid)))
    np.testing.assert_allclose(vifs, auxiliary, rtol=1e-10, atol=1e-10)
    require(np.all(vifs >= 1 - 1e-10), "VIF出现小于1的异常值")
    return vifs, float(np.sqrt(np.linalg.cond(gram)))


def main():
    parser = argparse.ArgumentParser(description='四文化模型及六维评分模型的固定效应条件VIF。')
    parser.add_argument("--data", type=Path, default=ROOT / "data/R1_analysis.dta")
    parser.add_argument("--output-dir", type=Path, default=ROOT / "results/analysis")
    args = parser.parse_args()
    raw_culture = ["org_pdi", "org_idv", "org_mas", "org_uai"]
    cols = ["rid", "hid", "org_iso3", "ym", "trav_id", "nights", "y"] + MENTIONS + raw_culture
    df = pd.read_stata(args.data, columns=cols, convert_categoricals=False)
    require(len(df) == EXPECTED_N and df.rid.is_unique, "样本数或评论标识不符")
    require(not df[cols].isna().any().any(), "诊断所需变量存在缺失")
    require(df.org_iso3.str.strip().ne("").all(), "客源市场代码为空")
    require(set(df.trav_id.unique()) == {1, 2, 3, 4}, "旅行者分类不符")
    require(df.nights.ge(0).all(), "入住晚数不能为负")
    df["org_id"] = pd.factorize(df.org_iso3, sort=True)[0] + 1
    df["lnnights"] = np.log(1 + df.nights.to_numpy(float))
    for raw, scaled in zip(raw_culture, CULTURE):
        df[scaled] = df[raw] / 10
    controls = np.column_stack(
        [(df.trav_id.to_numpy() == v).astype(float) for v in [2, 3, 4]]
        + [df.lnnights.to_numpy(float)]
    )
    result_rows, summaries = [], []
    for model, focal, fe in [
        ("C04_joint", CULTURE, ["hid", "ym"]),
        ("C12_joint", MENTIONS, ["hid", "org_id", "ym"]),
    ]:
        groups = []
        for field in fe:
            codes, _ = pd.factorize(df[field], sort=True)
            counts = np.bincount(codes)
            require(counts.min() >= 2, f"{field}存在单例，诊断样本不符")
            groups.append((codes, counts))
        matrix = np.column_stack([df[focal].to_numpy(float), controls])
        within, iterations, error = demean_fixed_effects(matrix, groups)
        vifs, condition = calculate_vif(within)
        for i, variable in enumerate(focal):
            result_rows.append({
                "model": model, "variable": variable, "label": LABELS[variable],
                "vif": float(vifs[i]), "tolerance": float(1 / vifs[i]),
                "auxiliary_r2": float(1 - 1 / vifs[i]), "n": len(df),
                "fixed_effects": " ".join(fe),
            })
        summaries.append({
            "model": model, "n": len(df), "rank": matrix.shape[1],
            "iterations": iterations, "max_fe_group_mean": error,
            "condition_number": condition,
            "max_core_vif": float(vifs[:len(focal)].max()),
            "max_control_vif": float(vifs[len(focal):].max()),
        })
    output = pd.DataFrame(result_rows)
    require(len(output) == 10 and np.isfinite(output.vif).all(), "VIF输出异常")
    args.output_dir.mkdir(parents=True, exist_ok=True)
    output.to_csv(args.output_dir / "vif.csv", index=False, encoding="utf-8-sig",
                  float_format="%.12g")
    pd.DataFrame(summaries).to_csv(args.output_dir / "vif_diagnostics.csv", index=False,
                                 encoding="utf-8-sig", float_format="%.12g")
    country = df[["org_iso3", *raw_culture]].drop_duplicates()
    require(len(country) == 117 and country.org_iso3.is_unique,
            "文化相关矩阵必须每个客源市场保留一个一致的文化向量")
    cells = []
    panels = [
        ("A 评分与六维提及（153252条评论）", df, ["y", *MENTIONS],
         {"y": "评分", **LABELS}, output.loc[output.model.eq("C12_joint")].set_index("variable").vif),
        ("B 四项文化（117个客源市场等权）", country, raw_culture,
         dict(zip(raw_culture, [LABELS[key] for key in CULTURE])),
         pd.Series(output.loc[output.model.eq("C04_joint"), "vif"].to_numpy(), index=raw_culture)),
    ]
    for panel, sample, variables, labels, vif in panels:
        correlation = sample[variables].corr(method="pearson")
        for row_order, variable in enumerate(variables, 1):
            for column_order, other in enumerate(variables, 1):
                value = f"{correlation.loc[variable, other]:.3f}" if column_order <= row_order else ""
                cells.append({
                    "table_id": "S6", "panel": panel, "row_order": row_order,
                    "row_label": labels[variable], "column_order": column_order,
                    "column_label": labels[other], "value": value,
                })
            cells.append({
                "table_id": "S6", "panel": panel, "row_order": row_order,
                "row_label": labels[variable], "column_order": len(variables) + 1,
                "column_label": "条件VIF",
                "value": f"{vif[variable]:.3f}" if variable in vif.index else "—",
            })
    pd.DataFrame(cells).to_csv(args.output_dir / "diagnostics_tables.csv", index=False,
                              encoding="utf-8-sig")


if __name__ == "__main__":
    main()
