"""
validate_real_tables.py
=======================
Checks that data/companies.csv, data/gds_scores.csv and
data/sector_transition_risk.csv are complete, consistent and an exact copy
of the dissertation's GDS values.

Usage (from the project root):
    python python/validate_real_tables.py --source "<path to PowerBI_data/GDS_scores.csv>" ^
        [--reference "<path to submitted GQE_code/data/GDS_FINAL.csv>"]

Exit code 0 = every check passed. Exit code 1 = at least one check failed.
"""

import argparse
import sys

import pandas as pd

# Table 4.2 of the submitted dissertation (highest and lowest GDS company-years).
# Used as an independent spot check against the printed thesis.
TABLE_4_2 = [
    ("Vedanta Limited", "FY2023-24", 4.615, 0.965, -3.650),
    ("BPCL", "FY2022-23", 4.507, 2.200, -2.307),
    ("BPCL", "FY2023-24", 4.349, 1.788, -2.561),
    ("Tata Steel", "FY2022-23", 4.104, 2.988, -1.116),
    ("Vedanta Limited", "FY2022-23", 4.084, 0.696, -3.388),
    ("HCL Technologies", "FY2023-24", -2.435, -1.626, 0.809),
    ("Cummins India", "FY2023-24", -2.582, -0.896, 1.686),
    ("BSE Ltd", "FY2022-23", -2.596, -1.712, 0.884),
    ("Paytm", "FY2022-23", -2.667, -1.507, 1.160),
]

results = []


def check(name: str, ok: bool, detail: str = "") -> None:
    results.append(ok)
    print(f"[{'PASS' if ok else 'FAIL'}] {name}" + (f"  ({detail})" if detail else ""))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", default="data")
    ap.add_argument("--source", required=True, help="Canonical PowerBI_data/GDS_scores.csv")
    ap.add_argument("--reference", help="Optional: submitted GQE_code/data/GDS_FINAL.csv")
    a = ap.parse_args()

    comp = pd.read_csv(f"{a.data}/companies.csv")
    gds_txt = pd.read_csv(f"{a.data}/gds_scores.csv", dtype=str)
    gds = pd.read_csv(f"{a.data}/gds_scores.csv")
    risk = pd.read_csv(f"{a.data}/sector_transition_risk.csv")
    src = pd.read_csv(a.source, dtype=str)

    print("\n--- 1. Row counts ---")
    check("companies has 99 rows", len(comp) == 99, f"{len(comp)}")
    check("gds_scores has 193 rows", len(gds) == 193, f"{len(gds)}")
    yc = gds.fiscal_year.value_counts().to_dict()
    check("94 rows FY2022-23, 99 rows FY2023-24",
          yc.get("FY2022-23") == 94 and yc.get("FY2023-24") == 99, str(yc))

    print("\n--- 2. Keys and duplicates ---")
    check("company_id unique", comp.company_id.is_unique)
    check("company_name unique", comp.company_name.is_unique)
    check("(company_id, fiscal_year) unique", not gds.duplicated(["company_id", "fiscal_year"]).any())
    check("transition_sector unique in risk table", risk.transition_sector.is_unique)

    print("\n--- 3. Foreign keys (no orphans) ---")
    orphan_g = set(gds.company_id) - set(comp.company_id)
    check("every gds row has a company", not orphan_g, f"orphans={sorted(orphan_g)}")
    orphan_r = set(comp.transition_sector) - set(risk.transition_sector)
    check("every company has a valid transition_sector", not orphan_r, f"unmapped={sorted(orphan_r)}")
    unused = set(risk.transition_sector) - set(comp.transition_sector)
    check("no unused rows in risk table", not unused, f"unused={sorted(unused)}")
    no_gds = set(comp.company_id) - set(gds.company_id)
    check("every company has at least one GDS row", not no_gds, f"{sorted(no_gds)}")

    print("\n--- 4. Missing values ---")
    req_c = ["company_id", "company_name", "sector", "transition_sector", "market_cap_inr", "company_size"]
    req_g = ["company_id", "fiscal_year", "lps", "ops", "z_lps", "z_ops", "gds"]
    check("no nulls in required companies columns", int(comp[req_c].isna().sum().sum()) == 0)
    check("no nulls in gds_scores", int(gds[req_g].isna().sum().sum()) == 0)
    check("industry intentionally blank (no source in dissertation)", comp.industry.isna().all())
    check("risk levels only High/Medium/Low", set(risk.transition_risk) <= {"High", "Medium", "Low"})
    check("market cap > 0", (comp.market_cap_inr > 0).all())

    print("\n--- 5. Verbatim copy of the dissertation scores ---")
    m = gds_txt.merge(comp[["company_id", "company_name"]], on="company_id")
    m = m.merge(src, left_on=["company_name", "fiscal_year"], right_on=["Company", "Year"], how="outer",
                indicator=True)
    check("every row matches a source row (and vice versa)", (m._merge == "both").all())
    for ours, theirs in [("lps", "LPS"), ("ops", "OPS"), ("z_lps", "zLPS"), ("z_ops", "zOPS"), ("gds", "GDS")]:
        same = (m[ours] == m[theirs]).all()
        check(f"{ours} identical to source text, character for character", bool(same))
    if a.reference:
        ref = pd.read_csv(a.reference)
        mm = m.merge(ref, left_on=["company_name", "fiscal_year"], right_on=["company", "year"])
        diff = (mm["gds"].astype(float) - mm["GDS_y"].astype(float)).abs().max() if "GDS_y" in mm else \
               (mm["gds"].astype(float) - mm["GDS"].astype(float)).abs().max()
        check("GDS equals the submitted GDS_FINAL.csv", len(mm) == 193 and diff == 0,
              f"rows={len(mm)}, max diff={diff}")

    print("\n--- 6. Methodology checks (nothing recalculated, only verified) ---")
    ident = (gds.gds - (gds.z_lps - gds.z_ops)).abs().max()
    check("GDS = z(LPS) - z(OPS) for every row", ident < 1e-5, f"max |diff| = {ident:.1e}")
    for y, g in gds.groupby("fiscal_year"):
        for col in ["z_lps", "z_ops"]:
            mu, sd = g[col].mean(), g[col].std(ddof=0)
            check(f"{y} {col}: mean 0, population SD 1 (within-year z)",
                  abs(mu) < 1e-4 and abs(sd - 1) < 1e-4, f"mean={mu:.5f}, sd={sd:.5f}")

    print("\n--- 7. Spot check against Table 4.2 of the dissertation ---")
    t = gds.merge(comp[["company_id", "company_name"]], on="company_id")
    alias = {"BSE Ltd": "BSE Ltd"}
    for name, yr, g_, zl, zo in TABLE_4_2:
        row = t[(t.company_name == alias.get(name, name)) & (t.fiscal_year == yr)]
        ok = len(row) == 1 and abs(row.gds.iloc[0] - g_) < 0.0006 and abs(row.z_lps.iloc[0] - zl) < 0.0006 \
            and abs(row.z_ops.iloc[0] - zo) < 0.0006
        got = f"{row.gds.iloc[0]:+.3f}" if len(row) else "missing"
        check(f"{name} {yr} GDS {g_:+.3f}", ok, f"got {got}")

    print("\n--- 8. Summary ---")
    tiers = comp.merge(risk, on="transition_sector").transition_risk.value_counts().to_dict()
    print(f"Companies by transition risk: {tiers}")
    print(f"Companies by size band: {comp.company_size.value_counts().to_dict()}")
    single = t.groupby("company_name").size()
    print(f"Single-year companies: {sorted(single[single == 1].index)}")
    n_fail = results.count(False)
    print(f"\n{len(results) - n_fail} of {len(results)} checks passed.")
    sys.exit(1 if n_fail else 0)


if __name__ == "__main__":
    main()
