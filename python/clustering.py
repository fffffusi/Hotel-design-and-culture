from __future__ import annotations
from pathlib import Path
from dataclasses import dataclass
import argparse
import os

for variable in ("OMP_NUM_THREADS", "MKL_NUM_THREADS", "OPENBLAS_NUM_THREADS"):
    os.environ.setdefault(variable, "1")

import numpy as np
import pandas as pd
from scipy.cluster.hierarchy import cut_tree, linkage, leaves_list
from scipy.optimize import linear_sum_assignment
from sklearn.cluster import KMeans
from sklearn.metrics import adjusted_rand_score, silhouette_score

ROOT = Path(__file__).resolve().parents[1]
DIMENSIONS = tuple(range(1, 7))


def write_table(frame: pd.DataFrame, output: Path, name: str) -> None:
    frame.to_csv(output / name, index=False, encoding="utf-8-sig")


def load_profiles(path: Path) -> pd.DataFrame:
    frame = pd.read_csv(path, encoding="utf-8-sig")
    if "origin_iso3" not in frame and "org_iso3" in frame:
        frame = frame.rename(columns={"org_iso3": "origin_iso3"})
    required = ["origin_iso3", "dimension", "n_reviews", "n_hotels",
                "expression_centered", "display_main32", "display_sensitivity49"]
    missing = set(required) - set(frame.columns)
    if missing:
        raise ValueError(f"Country profiles missing required columns: {sorted(missing)}")
    for column in required[1:]:
        frame[column] = pd.to_numeric(frame[column], errors="raise")
    if len(frame) != 702 or frame.origin_iso3.nunique() != 117:
        raise ValueError("Country profiles must contain 6 dimensions across 117 source markets (702 rows).")
    if frame.duplicated(["origin_iso3", "dimension"]).any():
        raise ValueError("Duplicate (origin_iso3, dimension) rows found.")
    for column in ("n_reviews", "n_hotels", "display_main32", "display_sensitivity49"):
        if frame.groupby("origin_iso3")[column].nunique(dropna=False).gt(1).any():
            raise ValueError(f"Inconsistent {column} within source market.")
    expected_main = frame.n_reviews.ge(1000) & frame.n_hotels.ge(100)
    expected_sensitivity = frame.n_reviews.ge(500) & frame.n_hotels.ge(50)
    if not frame.display_main32.eq(expected_main.astype(int)).all():
        raise ValueError("32-market inclusion flag does not match support threshold.")
    if not frame.display_sensitivity49.eq(expected_sensitivity.astype(int)).all():
        raise ValueError("49-market inclusion flag does not match support threshold.")
    return frame


def country_matrix(frame: pd.DataFrame, flag_column: str) -> tuple[pd.DataFrame, pd.DataFrame]:
    selected = frame.loc[frame[flag_column].eq(1)].copy()
    matrix = selected.pivot(index="origin_iso3", columns="dimension", values="expression_centered")
    matrix = matrix.reindex(columns=list(DIMENSIONS)).sort_index()
    if not np.isfinite(matrix.to_numpy(float)).all():
        raise ValueError("Non-finite or missing values in six-dimensional market expression matrix.")
    metadata = selected.drop_duplicates("origin_iso3").set_index("origin_iso3", drop=False)
    return matrix.astype(float), metadata.loc[matrix.index]


def canonical_labels(labels: np.ndarray, countries: list[str]) -> np.ndarray:
    groups = sorted(set(labels), key=lambda c: min(
        countries[i] for i in range(len(countries)) if labels[i] == c))
    mapping = {label: i + 1 for i, label in enumerate(groups)}
    return np.array([mapping[label] for label in labels], dtype=int)


def align_labels(reference: np.ndarray, labels: np.ndarray) -> np.ndarray:
    a, b = sorted(set(reference)), sorted(set(labels))
    contingency = np.array([[np.sum((reference == x) & (labels == y)) for y in b] for x in a])
    rows, cols = linear_sum_assignment(-contingency)
    mapping = {b[j]: a[i] for i, j in zip(rows, cols)}
    return np.array([mapping[label] for label in labels], dtype=int)


@dataclass
class ClusterResult:
    name: str
    matrix: pd.DataFrame
    metadata: pd.DataFrame
    z: np.ndarray
    tree: np.ndarray
    candidates: pd.DataFrame
    selected_k: int | None
    ward: np.ndarray | None
    kmeans: np.ndarray | None
    pair_probability: np.ndarray | None
    pair_seen: np.ndarray | None


def resampling_stability(z: np.ndarray, full_labels: np.ndarray, k: int,
                         draws: list[np.ndarray]) -> tuple[dict, np.ndarray, np.ndarray]:
    n = len(z)
    same, seen, aris = np.zeros((n, n)), np.zeros((n, n)), []
    for indices in draws:
        labels = cut_tree(linkage(z[indices], method="ward", metric="euclidean"),
                          n_clusters=k).ravel()
        aris.append(adjusted_rand_score(full_labels[indices], labels))
        ix = np.ix_(indices, indices)
        seen[ix] += 1
        same[ix] += labels[:, None] == labels[None, :]
    probability = np.divide(same, seen, out=np.full((n, n), np.nan), where=seen > 0)
    values = np.asarray(aris)
    upper = np.triu(np.ones((n, n), dtype=bool), k=1)
    within = upper & (full_labels[:, None] == full_labels[None, :])
    between = upper & ~within
    stats = {
        "subsample_replicates": len(values), "subsample_fraction": 0.8,
        "subsample_ari_mean": float(np.mean(values)),
        "subsample_ari_median": float(np.median(values)),
        "subsample_ari_p10": float(np.quantile(values, 0.1)),
        "subsample_ari_p90": float(np.quantile(values, 0.9)),
        "within_pair_coassignment_mean": float(np.nanmean(probability[within])),
        "between_pair_coassignment_mean": float(np.nanmean(probability[between])),
    }
    return stats, probability, seen


def cluster_countries(matrix: pd.DataFrame, metadata: pd.DataFrame, name: str,
                      *, repeats: int, seed: int, fixed_k: int | None = None) -> ClusterResult:
    countries = matrix.index.tolist()
    x = matrix.to_numpy(float)
    means, scales = x.mean(axis=0), x.std(axis=0, ddof=0)
    if len(x) < 8 or np.any(scales <= 1e-12):
        raise ValueError(f"Sample {name} has too few markets or zero variance in a dimension.")
    z = (x - means) / scales
    tree = linkage(z, method="ward", metric="euclidean", optimal_ordering=True)
    generator = np.random.default_rng(seed)
    size = max(6, int(np.floor(0.8 * len(z))))
    draws = [np.sort(generator.choice(len(z), size=size, replace=False)) for _ in range(repeats)]
    rows, payload = [], {}
    for k in range(2, 6):
        ward = canonical_labels(cut_tree(tree, n_clusters=k).ravel(), countries)
        sizes = np.bincount(ward)[1:]
        kmeans = KMeans(n_clusters=k, n_init=50, random_state=seed).fit_predict(z)
        kmeans = align_labels(ward, kmeans)
        stability, probabilities, seen = resampling_stability(z, ward, k, draws)
        row = {
            "sample": name, "n_countries": len(x), "k": k,
            "ward_silhouette": float(silhouette_score(z, ward)),
            "minimum_cluster_countries": int(sizes.min()),
            "eligible_minimum3": bool(sizes.min() >= 3),
            "kmeans_validation_ari": float(adjusted_rand_score(ward, kmeans)),
            "kmeans_silhouette": float(silhouette_score(z, kmeans)),
            "seed": seed, **stability,
        }
        rows.append(row)
        payload[k] = (ward, kmeans, probabilities, seen)
    candidates = pd.DataFrame(rows)
    eligible = candidates.loc[candidates.eligible_minimum3]
    if fixed_k is not None:
        selected_k = fixed_k if fixed_k in eligible.k.tolist() else None
        reason = "fixed_primary_k" if selected_k else "fixed_primary_k_fails_minimum3"
    elif len(eligible):
        selected_k = int(eligible.sort_values(["ward_silhouette", "k"], ascending=[False, True]).iloc[0].k)
        reason = "highest_full_sample_silhouette_among_minimum3"
    else:
        selected_k, reason = None, "no_candidate_meets_minimum3"
    candidates["selected"] = candidates.k.eq(selected_k)
    candidates["selection_rule"] = reason
    candidates["best_eligible_k_by_silhouette"] = (
        int(eligible.sort_values(["ward_silhouette", "k"], ascending=[False, True]).iloc[0].k)
        if len(eligible) else np.nan)
    chosen = payload[selected_k] if selected_k is not None else (None, None, None, None)
    print(f"Clustering {name}: {len(x)} markets, K={selected_k}; rule={reason}")
    return ClusterResult(name, matrix, metadata, z, tree, candidates, selected_k, *chosen)


def cluster_tables(results: list[ClusterResult], output: Path) -> tuple[pd.DataFrame, pd.DataFrame, pd.DataFrame]:
    write_table(pd.concat([result.candidates for result in results], ignore_index=True),
                output, "cluster_candidates.csv")
    assignments, profiles, pairs = [], [], []
    for result in results:
        if result.selected_k is None:
            continue
        for position, iso in enumerate(result.matrix.index):
            row = result.metadata.loc[iso]
            record = {"sample": result.name, "origin_iso3": iso,
                      "n_reviews": row.n_reviews,
                      "n_hotels": row.n_hotels, "selected_k": result.selected_k,
                      "ward_cluster": int(result.ward[position]),
                      "kmeans_aligned_cluster": int(result.kmeans[position])}
            for column, k in enumerate(DIMENSIONS):
                record[f"d{k}_expression_centered"] = result.matrix.iloc[position, column]
                record[f"d{k}_cluster_z"] = result.z[position, column]
            assignments.append(record)
        for cluster in range(1, result.selected_k + 1):
            members = result.ward == cluster
            for column, k in enumerate(DIMENSIONS):
                profiles.append({
                    "sample": result.name, "ward_cluster": cluster, "dimension": k,
                    "n_countries": int(members.sum()),
                    "expression_centered_country_equal_mean": float(result.matrix.to_numpy()[members, column].mean()),
                    "cluster_z_country_equal_mean": float(result.z[members, column].mean()),
                })
        for i, iso_i in enumerate(result.matrix.index):
            for j in range(i + 1, len(result.matrix)):
                pairs.append({
                    "sample": result.name, "origin_iso3_i": iso_i,
                    "origin_iso3_j": result.matrix.index[j],
                    "same_full_sample_cluster": bool(result.ward[i] == result.ward[j]),
                    "coassignment_probability": result.pair_probability[i, j],
                    "coobserved_subsamples": int(result.pair_seen[i, j]),
                })
    write_table(pd.DataFrame(assignments), output, "cluster_assignments.csv")
    write_table(pd.DataFrame(profiles), output, "cluster_profiles.csv")
    write_table(pd.DataFrame(pairs), output, "cluster_stability_pairs.csv")
    main, sensitivity = results
    common = main.matrix.index.intersection(sensitivity.matrix.index)
    comparison = {
        "primary_sample": main.name, "sensitivity_sample": sensitivity.name,
        "primary_n": len(main.matrix), "sensitivity_n": len(sensitivity.matrix),
        "n_common_countries": len(common), "primary_k": main.selected_k,
        "sensitivity_fixed_k": sensitivity.selected_k, "ward_ari_common_countries": np.nan,
        "note": "Same K; equal-weighted market z-standardization within each support sample",
    }
    if main.ward is not None and sensitivity.ward is not None:
        a = pd.Series(main.ward, index=main.matrix.index).loc[common]
        b = pd.Series(sensitivity.ward, index=sensitivity.matrix.index).loc[common]
        comparison["ward_ari_common_countries"] = adjusted_rand_score(a, b)
    write_table(pd.DataFrame([comparison]), output, "cluster_threshold_comparison.csv")

    return pd.DataFrame(assignments), pd.DataFrame(profiles), pd.DataFrame([comparison])


def figure_data(result: ClusterResult, assignments: pd.DataFrame,
                profiles: pd.DataFrame, output: Path) -> None:
    markets = assignments.loc[assignments["sample"].eq(result.name)].copy()
    markets = markets.set_index("origin_iso3").loc[result.matrix.index].reset_index()
    markets["leaf_id"] = np.arange(len(markets))
    order = leaves_list(result.tree)
    if result.ward[order[-1]] == 1:
        order = order[::-1]
    row_order = np.empty(len(order), dtype=int)
    row_order[order] = np.arange(1, len(order) + 1)
    markets["row_order"] = row_order
    for k in DIMENSIONS:
        markets[f"d{k}_expression_pp"] = markets[f"d{k}_expression_centered"] * 100
    write_table(markets.sort_values("row_order"), output, "Figure5_markets.csv")
    group_profiles = profiles.loc[profiles["sample"].eq(result.name)].copy()
    group_profiles["expression_pp"] = group_profiles.expression_centered_country_equal_mean * 100
    write_table(group_profiles, output, "Figure5_profiles.csv")
    tree = pd.DataFrame(result.tree, columns=["left_node", "right_node", "distance", "n_markets"])
    tree.insert(0, "node_id", np.arange(len(markets), 2 * len(markets) - 1))
    for col in ("left_node", "right_node", "n_markets"):
        tree[col] = tree[col].astype(int)
    write_table(tree, output, "Figure5_linkage.csv")


def report_tables(results: list[ClusterResult], comparison: pd.DataFrame, output: Path) -> None:
    cells = []
    for row_order, result in enumerate(results, 1):
        row = result.candidates.loc[result.candidates.selected].iloc[0]
        sizes = np.bincount(result.ward)[1:]
        values = [
            ("Markets", str(len(result.matrix))),
            ("Cluster 1 markets", str(int(sizes[0]))),
            ("Cluster 2 markets", str(int(sizes[1]))),
            ("Silhouette score", f"{row.ward_silhouette:.3f}"),
            ("Ward vs. k-means ARI", f"{row.kmeans_validation_ari:.3f}"),
            ("Subsampling ARI P50", f"{row.subsample_ari_median:.3f}"),
        ]
        for column_order, (label, value) in enumerate(values, 1):
            cells.append({
                "table_id": "S7", "panel": "Panel B. Market inclusion criteria and cluster stability",
                "row_order": row_order,
                "row_label": "Primary (>=1,000 reviews, >=100 hotels)" if row_order == 1 else "Sensitivity (>=500 reviews, >=50 hotels)",
                "column_order": column_order, "column_label": label, "value": value,
            })
    notes = []
    for result in results:
        values = "; ".join(f"K={int(row.k)}: {row.ward_silhouette:.3f}"
                          for row in result.candidates.itertuples())
        notes.append(f"{len(result.matrix)}-market silhouette scores ({values})")
    common_ari = comparison.iloc[0].ward_ari_common_countries
    notes.append(f"ARI across the 32 common markets = {common_ari:.3f}")
    cells.append({
        "table_id": "S7", "panel": "Note", "row_order": 1, "row_label": "Supplementary statistics",
        "column_order": 1, "column_label": "Details", "value": "; ".join(notes),
    })
    write_table(pd.DataFrame(cells), output, "cluster_tables.csv")


def main():
    parser = argparse.ArgumentParser(
        description="Six-dimensional source-market clustering, subsampling stability, and Fig. 5 data."
    )
    parser.add_argument("--profiles", type=Path, default=ROOT / "results/analysis/country_profiles.csv")
    parser.add_argument("--output-dir", type=Path, default=ROOT / "results/analysis")
    parser.add_argument("--figure-data-dir", type=Path, default=ROOT / "results/figure_data")
    parser.add_argument("--subsamples", type=int, default=200)
    parser.add_argument("--seed", type=int, default=20261102)
    args = parser.parse_args()
    if args.subsamples < 2:
        raise ValueError("subsamples must be at least 2.")
    countries = load_profiles(args.profiles)
    main_matrix, main_metadata = country_matrix(countries, "display_main32")
    sensitivity_matrix, sensitivity_metadata = country_matrix(countries, "display_sensitivity49")
    if len(main_matrix) != 32 or len(sensitivity_matrix) != 49:
        raise ValueError("Support samples must contain 32 and 49 source markets, respectively.")
    primary = cluster_countries(
        main_matrix, main_metadata, "main_1000reviews_100hotels",
        repeats=args.subsamples, seed=args.seed)
    sensitivity = cluster_countries(
        sensitivity_matrix, sensitivity_metadata, "sensitivity_500reviews_50hotels",
        repeats=args.subsamples, seed=args.seed + 1, fixed_k=primary.selected_k)
    if primary.selected_k is None or sensitivity.selected_k is None:
        raise ValueError("No clustering solution met the minimum cluster size constraint.")
    args.output_dir.mkdir(parents=True, exist_ok=True)
    args.figure_data_dir.mkdir(parents=True, exist_ok=True)
    assignments, profiles, comparison = cluster_tables([primary, sensitivity], args.output_dir)
    report_tables([primary, sensitivity], comparison, args.output_dir)
    figure_data(primary, assignments, profiles, args.figure_data_dir)


if __name__ == "__main__":
    main()
