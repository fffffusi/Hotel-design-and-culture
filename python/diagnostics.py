from pathlib import Path
import argparse
import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
EXPECTED_N = 153252
CULTURE = ["org_pdi10", "org_idv10", "org_mas10", "org_uai10"]
MENTIONS = [f"t{k}" for k in range(1, 7)]
LABELS = dict(zip(CULTURE, [
    "Power distance (PDI)",
    "Individualism (IDV)",
    "Motivation towards achievement and success (MAS)",
    "Uncertainty avoidance (UAI)",
]))
LABELS.update(dict(zip(MENTIONS, [
    "D1 Spatial openness",
    "D2 Overall spatial warmth",
    "D3 Modern-traditional style",
    "D4 Luxury and refinement",
    "D5 Visual complexity",
    "D6 Local cultural identity",
])))


def require(condition, message):
    if not condition:
        raise ValueError(message)


def demean_fixed_effects(x, groups, tol=1e-12, max_iter=20000):
    # Alternating projections to residualize columns against fixed effects (M_FE X).
    r = (x - x.mean(axis=0)) / x.std(axis=0, ddof=0)
    require(np.isfinite(r).all(), "Design matrix contains constant, missing, or non-finite columns.")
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
        raise RuntimeError("Fixed-effects demeaning did not converge.")
    max_group_mean = max(
        np.max(np.abs(np.bincount(codes, weights=r[:, j], minlength=len(counts)) / counts))
        for codes, counts in groups for j in range(r.shape[1])
    )
    require(max_group_mean < 1e-10, "Residualized columns remain correlated with fixed effects.")
    return r, iteration, float(max_group_mean)


def calculate_vif(xwithin):
    centered = xwithin - xwithin.mean(axis=0)
    norms = np.sqrt(np.sum(centered ** 2, axis=0))
    require(np.all(norms > 1e-8), "At least one regressor is collinear with the fixed effects.")
    z = centered / norms
    gram = z.T @ z
    require(np.linalg.matrix_rank(gram) == gram.shape[0], "Residualized design matrix is rank-deficient.")
    inverse = np.linalg.inv(gram)
    vifs = np.diag(inverse)
    # Cross-check against auxiliary OLS TSS/SSE for each regressor.
    auxiliary = []
    for j in range(z.shape[1]):
        others = np.delete(z, j, axis=1)
        coef = np.linalg.lstsq(others, z[:, j], rcond=None)[0]
        resid = z[:, j] - others @ coef
        auxiliary.append(float((z[:, j] @ z[:, j]) / (resid @ resid)))
    np.testing.assert_allclose(vifs, auxiliary, rtol=1e-10, atol=1e-10)
    require(np.all(vifs >= 1 - 1e-10), "Computed VIF below 1.")
    return vifs, float(np.sqrt(np.linalg.cond(gram)))


def main():
    parser = argparse.ArgumentParser(
        description="Conditional VIFs and correlation matrices after absorbing fixed effects."
    )
    parser.add_argument("--data", type=Path, default=ROOT / "data/R1_analysis.dta")
    parser.add_argument("--output-dir", type=Path, default=ROOT / "results/analysis")
    args = parser.parse_args()
    raw_culture = ["org_pdi", "org_idv", "org_mas", "org_uai"]
    cols = ["rid", "hid", "org_iso3", "ym", "trav_id", "nights", "y"] + MENTIONS + raw_culture
    df = pd.read_stata(args.data, columns=cols, convert_categoricals=False)
    require(len(df) == EXPECTED_N and df.rid.is_unique, "Sample size or review identifier mismatch.")
    require(not df[cols].isna().any().any(), "Missing values found in diagnostic variables.")
    require(df.org_iso3.str.strip().ne("").all(), "Empty source-market ISO3 code.")
    require(set(df.trav_id.unique()) == {1, 2, 3, 4}, "Unexpected traveler-type categories.")
    require(df.nights.ge(0).all(), "Length of stay must be non-negative.")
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
            require(counts.min() >= 2, f"Singleton group found in {field}; unexpected diagnostic sample.")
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
    require(len(output) == 10 and np.isfinite(output.vif).all(), "Invalid VIF output.")
    args.output_dir.mkdir(parents=True, exist_ok=True)
    output.to_csv(args.output_dir / "vif.csv", index=False, encoding="utf-8-sig",
                  float_format="%.12g")
    pd.DataFrame(summaries).to_csv(args.output_dir / "vif_diagnostics.csv", index=False,
                                 encoding="utf-8-sig", float_format="%.12g")
    country = df[["org_iso3", *raw_culture]].drop_duplicates()
    require(len(country) == 117 and country.org_iso3.is_unique,
            "Cultural correlation matrix requires one consistent record per source market (N = 117).")
    cells = []
    panels = [
        ("Panel A. Overall rating and design mentions (N = 153,252)", df, ["y", *MENTIONS],
         {"y": "Overall stay rating (Y)", **LABELS}, output.loc[output.model.eq("C12_joint")].set_index("variable").vif),
        ("Panel B. Source-market cultural scores (N = 117)", country, raw_culture,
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
                "column_label": "VIF",
                "value": f"{vif[variable]:.3f}" if variable in vif.index else "—",
            })
    pd.DataFrame(cells).to_csv(args.output_dir / "diagnostics_tables.csv", index=False,
                              encoding="utf-8-sig")


if __name__ == "__main__":
    main()
