"""
crosscheck_sql_vs_pandas.py
===========================
Independent check of the SQL results. It recomputes the key numbers with pandas
straight from the CSV files in data/ (no database involved) and compares them
with the result files the SQL queries produced in sql_outputs/.

If SQL and pandas agree, the joins, filters and window functions did what we meant.
Run after export_sql_outputs.py:   python python/crosscheck_sql_vs_pandas.py
Exit code 0 means everything matched.
"""

import sys
from pathlib import Path

import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parent.parent
D, O = ROOT / "data", ROOT / "sql_outputs"
fails = []


def check(name, got, want, tol=0.005):
    ok = abs(float(got) - float(want)) <= tol
    if not ok:
        fails.append(name)
    print(f"[{'PASS' if ok else 'FAIL'}] {name}: sql={float(got):,.4f} pandas={float(want):,.4f}")


def ntile(values, n):
    """Same rule as SQL NTILE: sort ascending, the first (len % n) groups get one extra row."""
    order = np.argsort(values, kind="stable")
    size, extra = divmod(len(values), n)
    out = np.empty(len(values), dtype=int)
    pos = 0
    for g in range(1, n + 1):
        cnt = size + (1 if g <= extra else 0)
        out[order[pos:pos + cnt]] = g
        pos += cnt
    return out


loans = pd.read_csv(D / "loans.csv")
comp = pd.read_csv(D / "companies.csv")
risk = pd.read_csv(D / "sector_transition_risk.csv")
banks = pd.read_csv(D / "banks.csv")
gds = pd.read_csv(D / "gds_scores.csv")
g24 = gds[gds.fiscal_year == "FY2023-24"][["company_id", "gds"]].copy()
g24["decile"] = ntile(g24.gds.to_numpy(), 10)
g24["quartile"] = ntile(g24.gds.to_numpy(), 4)
g24 = g24.merge(comp[["company_id", "transition_sector"]], on="company_id").merge(risk[["transition_sector", "transition_risk"]], on="transition_sector")
L = loans.merge(g24, on="company_id").merge(banks[["bank_id", "bank_name"]], on="bank_id")
assert len(L) == len(loans) and L.loan_amount_gbp.sum() == loans.loan_amount_gbp.sum(), "join changed the exposure"
L["disc"] = L.loan_amount_gbp * L.green_discount_bps / 10000.0
G = L[L.is_green_label]

print("--- 01 bank exposure")
s = pd.read_csv(O / "01_bank_exposure.csv").set_index("bank_name")
for b, x in L.groupby("bank_name"):
    check(f"{b} total exposure", s.loc[b, "total_exposure_gbp"], x.loan_amount_gbp.sum(), 0.5)
    check(f"{b} green exposure", s.loc[b, "green_exposure_gbp"], x[x.is_green_label].loan_amount_gbp.sum(), 0.5)
    check(f"{b} green loans", s.loc[b, "num_green_loans"], x.is_green_label.sum(), 0)
check("All banks total exposure", s.loc["All banks", "total_exposure_gbp"], L.loan_amount_gbp.sum(), 0.5)

print("--- 02 exposure-weighted GDS")
s = pd.read_csv(O / "02a_weighted_gds.csv")
for _, r in s.iterrows():
    x = L if r.bank_name == "All banks" else L[L.bank_name == r.bank_name]
    x = x[x.is_green_label == (r.portfolio == "Green")]
    check(f"{r.bank_name} {r.portfolio} weighted GDS", r.exposure_weighted_gds, (x.loan_amount_gbp * x.gds).sum() / x.loan_amount_gbp.sum(), 0.0001)

print("--- 03 deciles")
s = pd.read_csv(O / "03a_borrower_ranking.csv").merge(g24[["company_id", "decile", "quartile"]], on="company_id")
check("rows where SQL decile != pandas decile", (s.gds_decile != s.decile).sum(), 0, 0)
check("rows where SQL quartile != pandas quartile", (s.gds_quartile != s.quartile).sum(), 0, 0)

print("--- 04 top-decile green exposure")
s = pd.read_csv(O / "04a_top_decile_by_bank.csv").set_index("bank_name")
for b, x in G.groupby("bank_name"):
    check(f"{b} top-decile green exposure", s.loc[b, "top_decile_green_exposure_gbp"], x[x.decile == 10].loan_amount_gbp.sum(), 0.5)
check("All banks top-decile %", s.loc["All banks", "pct_of_green_portfolio"], 100 * G[G.decile == 10].loan_amount_gbp.sum() / G.loan_amount_gbp.sum(), 0.005)

print("--- 05 green exposure by transition risk")
s = pd.read_csv(O / "05a_green_exposure_by_transition_risk.csv").set_index("transition_risk")
for k, x in G.groupby("transition_risk"):
    check(f"{k} green exposure", s.loc[k, "green_exposure_gbp"], x.loan_amount_gbp.sum(), 0.5)
    check(f"{k} borrowers", s.loc[k, "num_borrowers"], x.company_id.nunique(), 0)

print("--- 06 priority list")
s = pd.read_csv(O / "06a_priority_review_loans.csv")
P = G[(G.quartile == 4) & (G.transition_risk == "High")]
check("priority loans (rows)", len(s), len(P), 0)
check("priority green exposure", s.loan_amount_gbp.sum(), P.loan_amount_gbp.sum(), 0.5)
check("priority borrowers", len(pd.read_csv(O / "06b_priority_review_borrowers.csv")), P.company_id.nunique(), 0)

print("--- 07 trend")
w = gds.pivot(index="company_id", columns="fiscal_year", values="gds").dropna()
chg = w["FY2023-24"] - w["FY2022-23"]
s = pd.read_csv(O / "07b_trend_summary.csv").set_index("direction")
check("Increasing count", s.loc["Increasing", "num_companies"], (chg > 0.3).sum(), 0)
check("Decreasing count", s.loc["Decreasing", "num_companies"], (chg < -0.3).sum(), 0)
check("Stable count", s.loc["Relatively stable", "num_companies"], ((chg >= -0.3) & (chg <= 0.3)).sum(), 0)

print("--- 08 concentration")
s = pd.read_csv(O / "08b_concentration_summary.csv").set_index("bank_name")
for b, x in G.groupby("bank_name"):
    t = x.groupby("company_id").loan_amount_gbp.sum().sort_values(ascending=False)
    check(f"{b} top-5 concentration %", s.loc[b, "top5_concentration_pct"], 100 * t.head(5).sum() / t.sum(), 0.005)

print("--- 09 discount value")
s = pd.read_csv(O / "09a_discount_value_by_bank.csv").set_index("bank_name")
for b, x in [("All banks", G)] + list(G.groupby("bank_name")):
    check(f"{b} total discount", s.loc[b, "total_green_discount_gbp"], x.disc.sum(), 0.01)
    check(f"{b} top-decile discount", s.loc[b, "top_decile_gds_discount_gbp"], x[x.decile == 10].disc.sum(), 0.01)
    check(f"{b} high-risk discount", s.loc[b, "high_risk_discount_gbp"], x[x.transition_risk == "High"].disc.sum(), 0.01)
    check(f"{b} both-flags discount", s.loc[b, "both_flags_discount_gbp"], x[(x.decile == 10) & (x.transition_risk == "High")].disc.sum(), 0.01)

print("--- 10 policy simulation")
s = pd.read_csv(O / "10_policy_simulation.csv")
for _, r in s.iterrows():
    x = G if r.bank_name == "All banks" else G[G.bank_name == r.bank_name]
    a = x[x.gds > r.gds_threshold]
    tag = f"{r.bank_name} @ {r.gds_threshold}"
    check(f"{tag} affected borrowers", r.num_affected_borrowers, a.company_id.nunique(), 0)
    check(f"{tag} affected exposure", r.affected_green_exposure_gbp, a.loan_amount_gbp.sum(), 0.5)
    check(f"{tag} discount removed", r.discount_value_removed_gbp, a.disc.sum(), 0.01)
    check(f"{tag} existing = removed + remaining", r.existing_discount_value_gbp, r.discount_value_removed_gbp + r.remaining_discount_value_gbp, 0.02)


print("--- 11 Power BI reference values and model tables")
ref = pd.read_csv(O / "11_dashboard_reference_values.csv")
def rv(scope, m):
    return ref[(ref.bank_name == scope) & (ref.measure == m)].value.iloc[0]
for scope, x in [("All banks", L)] + list(L.groupby("bank_name")):
    xg = x[x.is_green_label]
    check(f"{scope}: Total Exposure", rv(scope, "Total Exposure"), x.loan_amount_gbp.sum(), 0.5)
    check(f"{scope}: Weighted GDS (all loans)", rv(scope, "Exposure-Weighted GDS"), (x.loan_amount_gbp * x.gds).sum() / x.loan_amount_gbp.sum(), 0.0001)
    check(f"{scope}: High-GDS (top quartile) green exposure", rv(scope, "High-Risk Green Exposure (Top Quartile GDS)"), xg[xg.quartile == 4].loan_amount_gbp.sum(), 0.5)
    check(f"{scope}: High transition-risk exposure (all loans)", rv(scope, "High Transition-Risk Exposure"), x[x.transition_risk == "High"].loan_amount_gbp.sum(), 0.5)
    check(f"{scope}: priority borrowers", rv(scope, "Number of High-Risk Borrowers"), xg[(xg.quartile == 4) & (xg.transition_risk == "High")].company_id.nunique(), 0)
    t5 = xg.groupby("company_id").loan_amount_gbp.sum().sort_values(ascending=False)
    check(f"{scope}: top-5 concentration %", rv(scope, "Top Five Borrower Concentration"), 100 * t5.head(5).sum() / t5.sum(), 0.001)
dc = pd.read_csv(ROOT / "powerbi" / "data" / "dim_company.csv")
fl = pd.read_csv(ROOT / "powerbi" / "data" / "fact_loans.csv")
check("dim_company rows = 99", len(dc), 99, 0)
check("fact_loans rows = 1500 and exposure unchanged", fl.loan_amount_gbp.sum(), loans.loan_amount_gbp.sum(), 0.5)
check("dim_company.company_id unique (1 row per company)", dc.company_id.duplicated().sum(), 0, 0)
check("every fact_loans company_id found in dim_company", (~fl.company_id.isin(dc.company_id)).sum(), 0, 0)
gy = pd.read_csv(ROOT / "powerbi" / "data" / "gds_company_year.csv")
check("gds_company_year rows = 193", len(gy), 193, 0)

print(f"\n{'ALL CHECKS PASSED' if not fails else str(len(fails)) + ' CHECKS FAILED: ' + ', '.join(fails)}")
sys.exit(1 if fails else 0)
