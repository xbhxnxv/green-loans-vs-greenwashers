"""
generate_loans.py
=================
Creates the SYNTHETIC half of the project: 3 fictional banks and ~1,500
fictional loans made to the 99 REAL NIFTY 100 companies in data/companies.csv.

    data/banks.csv   SYNTHETIC (3 rows)
    data/loans.csv   SYNTHETIC (~1,500 rows)
    docs/loan_generation_report.md   validation summary written after generation

NOTHING HERE REPRESENTS REAL BANK LENDING. The banks do not exist, the loans
are random draws, and the green discounts are assumptions. The company names
are real only because they come from the dissertation research sample.

RESEARCH-INTEGRITY RULE (most important line in this file)
----------------------------------------------------------
Loan generation NEVER reads gds_scores.csv and NEVER uses any greenwashing
score. Which companies get loans, which loans are green, and how big the
discounts are depend only on:
    * a fixed random seed,
    * company size (real market cap, used loosely and with a lot of noise).
If a link between GDS and green lending shows up later in the SQL analysis, it
has emerged from the process below, not from a built-in relationship. (A
GDS-vs-green-share diagnostic is printed at the very end, AFTER the data are
saved, purely for transparency. Do NOT change the seed or the rules to alter it.)

Usage (from the project root)
-----------------------------
    python python/generate_loans.py
Re-running always produces byte-identical CSVs (same seed, same inputs).
"""

import sys
from pathlib import Path

import numpy as np
import pandas as pd

# ---------------------------------------------------------------------------
# 0. Parameters. Every assumption is here so it can be read and challenged.
# ---------------------------------------------------------------------------
SEED = 42                      # fixed seed -> reproducible dataset
N_LOANS = 1500                 # target number of loans
GREEN_SHARE = 0.35             # approx. share of loans that are green-labelled
SNAPSHOT_DATE = "2024-03-31"   # portfolio "as at" date (end of FY2023-24)
CURRENCY = "GBP"               # ALL synthetic amounts are pounds sterling

# Loans start between these dates. Tenors are >= 3 years, so every loan is
# still outstanding at SNAPSHOT_DATE (no matured or defaulted loans: kept simple).
START_FROM, START_TO = "2022-04-01", "2024-03-31"
TENORS_YEARS = [3, 5, 7, 10]
TENOR_PROBS = [0.25, 0.40, 0.20, 0.15]

# Fictional banks. Share = chance a loan is booked at that bank (independent of
# the borrower). Size factor scales typical loan size. The names are generic and
# the headquarters are invented places, not real banks or branches.
BANKS = [
    # bank_id, bank_name, bank_type,                          headquarters,  share, size_factor
    ("B01", "Bank A", "Large universal bank (fictional)",           "Northgate",   0.45, 1.25),
    ("B02", "Bank B", "Mid-sized commercial bank (fictional)",      "Riverside",   0.33, 1.00),
    ("B03", "Bank C", "Regional corporate lender (fictional)",      "Eastbrook",   0.22, 0.80),
]

# Loan size: lognormal around a median that grows loosely with company size.
#   median_gbp = BASE_MEDIAN_GBP * (market_cap / sample median market cap) ** SIZE_ELASTICITY
# Market cap is the real INR figure from the dissertation data, used ONLY as a
# relative size proxy (INR is never converted to GBP). Elasticity 0.25 means a
# company 4x the median size borrows only ~1.4x as much on average, and sigma
# adds plenty of randomness so loan size is not a neat function of company size.
BASE_MEDIAN_GBP = 6_000_000
SIZE_ELASTICITY = 0.25
LOAN_SIGMA = 0.70
LOAN_MIN, LOAN_MAX = 1_000_000, 250_000_000
ROUND_TO = 10_000

# How likely a company is to be picked as a borrower: proportional to
# market_cap ** BORROWER_SIZE_POWER. Bigger firms get somewhat more loans, but
# the power is small, so every company can borrow from every bank.
BORROWER_SIZE_POWER = 0.30

# Pricing. All-in rate = reference rate + credit spread by internal rating
#                        + small tenor premium + noise, then less green discount.
REFERENCE_RATE = 4.50                     # % (a made-up reference rate)
SPREAD_BPS = {"R1": 120, "R2": 170, "R3": 230, "R4": 310, "R5": 410, "R6": 540}
TENOR_PREMIUM_PER_YEAR = 0.05             # % per year beyond 3 years
RATE_NOISE_SD = 0.10                      # % noise

# Internal rating scale is a FICTIONAL scale: R1 strongest ... R6 weakest.
# Drawn from company size plus noise (not from any ESG score).
RATING_SIZE_WEIGHT = 0.8

# Green loans: discount of 10 to 40 bps in steps of 5, uniform, independent of
# everything else. 1 bp = 0.01 percentage points, so 30 bps on 8.00% -> 7.70%.
GREEN_DISCOUNT_BPS_CHOICES = np.arange(10, 41, 5)

GREEN_PURPOSES = ["Renewable energy and efficiency", "Sustainable capex", "Low-carbon transition project",
                  "Sustainability-linked general purposes"]
OTHER_PURPOSES = ["General corporate purposes", "Capital expenditure", "Working capital", "Refinancing"]

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
DOCS = ROOT / "docs"


def build_banks() -> pd.DataFrame:
    banks = pd.DataFrame([(b[0], b[1], b[2], b[3]) for b in BANKS],
                         columns=["bank_id", "bank_name", "bank_type", "headquarters"])
    banks["data_status"] = "SYNTHETIC"
    return banks


def build_loans(companies: pd.DataFrame, rng: np.random.Generator) -> pd.DataFrame:
    n = N_LOANS

    # --- who borrows from whom (random; size-weighted company choice only) ----
    mcap = companies["market_cap_inr"].to_numpy(dtype=float)
    w = mcap ** BORROWER_SIZE_POWER
    w = w / w.sum()
    company_idx = rng.choice(len(companies), size=n, p=w)

    bank_ids = [b[0] for b in BANKS]
    bank_p = np.array([b[4] for b in BANKS])
    bank_factor = {b[0]: b[5] for b in BANKS}
    bank = rng.choice(bank_ids, size=n, p=bank_p / bank_p.sum())

    company_id = companies["company_id"].to_numpy()[company_idx]
    size_ratio = mcap[company_idx] / np.median(mcap)

    # --- loan amount ----------------------------------------------------------
    median_gbp = BASE_MEDIAN_GBP * size_ratio ** SIZE_ELASTICITY * np.array([bank_factor[b] for b in bank])
    amount = median_gbp * rng.lognormal(mean=0.0, sigma=LOAN_SIGMA, size=n)
    amount = np.clip(amount, LOAN_MIN, LOAN_MAX)
    amount = (np.round(amount / ROUND_TO) * ROUND_TO).astype(np.int64)

    # --- dates ----------------------------------------------------------------
    start_days = pd.date_range(START_FROM, START_TO, freq="D")
    start = pd.DatetimeIndex(start_days[rng.integers(0, len(start_days), size=n)])
    tenor = rng.choice(TENORS_YEARS, size=n, p=TENOR_PROBS)
    maturity = pd.DatetimeIndex([s + pd.DateOffset(years=int(t)) for s, t in zip(start, tenor)])

    # --- internal rating (fictional scale, size + noise, no ESG input) --------
    z_size = (np.log(mcap[company_idx]) - np.log(mcap).mean()) / np.log(mcap).std()
    score = 3.5 - RATING_SIZE_WEIGHT * z_size + rng.normal(0, 1.0, size=n)
    rating_no = np.clip(np.round(score), 1, 6).astype(int)
    rating = np.array([f"R{r}" for r in rating_no])

    # --- green label (independent coin flip with p = 35%) ---------------------
    is_green = rng.random(n) < GREEN_SHARE

    # --- pricing ----------------------------------------------------------------
    spread = np.array([SPREAD_BPS[r] for r in rating]) / 100.0
    base = (REFERENCE_RATE + spread + TENOR_PREMIUM_PER_YEAR * (tenor - 3)
            + rng.normal(0, RATE_NOISE_SD, size=n))
    base = np.round(base, 2)

    # Draw a discount for EVERY loan (keeps the random stream aligned), then
    # zero it for non-green loans.
    disc_draw = rng.choice(GREEN_DISCOUNT_BPS_CHOICES, size=n)
    discount_bps = np.where(is_green, disc_draw, 0).astype(int)
    final_rate = np.round(base - discount_bps / 100.0, 2)

    # --- descriptive fields ----------------------------------------------------
    green_purpose = rng.choice(GREEN_PURPOSES, size=n)
    other_purpose = rng.choice(OTHER_PURPOSES, size=n)
    purpose = np.where(is_green, green_purpose, other_purpose)
    repayment = rng.choice(["Amortising", "Bullet"], size=n, p=[0.6, 0.4])

    loans = pd.DataFrame({
        "bank_id": bank,
        "company_id": company_id,
        "loan_amount_gbp": amount,
        "currency": CURRENCY,
        "start_date": start.strftime("%Y-%m-%d"),
        "maturity_date": maturity.strftime("%Y-%m-%d"),
        "loan_purpose": purpose,
        "repayment_type": repayment,
        "is_green_label": is_green,
        "base_rate_pct": base,
        "green_discount_bps": discount_bps,
        "interest_rate_pct": final_rate,
        "internal_rating": rating,
        "data_status": "SYNTHETIC",
    })
    loans = loans.sort_values(["start_date", "bank_id", "company_id"]).reset_index(drop=True)
    loans.insert(0, "loan_id", [f"L{i:05d}" for i in range(1, len(loans) + 1)])
    return loans


# ---------------------------------------------------------------------------
# Validation
# ---------------------------------------------------------------------------
checks = []


def check(name, ok, detail=""):
    checks.append((name, bool(ok), detail))
    print(f"[{'PASS' if ok else 'FAIL'}] {name}" + (f"  ({detail})" if detail else ""))


def validate(loans, banks, companies):
    check("row count is 1,500", len(loans) == N_LOANS, f"{len(loans)}")
    check("loan_id unique", loans.loan_id.is_unique)
    check("no missing values", int(loans.isna().sum().sum()) == 0)
    check("every bank_id exists in banks", set(loans.bank_id) <= set(banks.bank_id))
    check("every company_id exists in companies", set(loans.company_id) <= set(companies.company_id))
    check("exactly 3 banks, all used", loans.bank_id.nunique() == 3)
    n_cov = loans.company_id.nunique()
    check("every one of the 99 companies has at least one loan", n_cov == len(companies), f"{n_cov} covered")
    gp = loans.is_green_label.mean()
    check("green share is 35% +/- 3 points", abs(gp - GREEN_SHARE) <= 0.03, f"{gp:.1%}")
    g = loans[loans.is_green_label]
    ng = loans[~loans.is_green_label]
    check("green discounts are 10-40 bps", g.green_discount_bps.between(10, 40).all(),
          f"min {g.green_discount_bps.min()}, max {g.green_discount_bps.max()}")
    check("non-green discounts are exactly 0", (ng.green_discount_bps == 0).all())
    recon = (loans.base_rate_pct - loans.green_discount_bps / 100.0 - loans.interest_rate_pct).abs().max()
    check("interest_rate = base_rate - discount/100 on every loan", recon < 1e-9, f"max diff {recon:.1e}")
    check("interest rates between 3% and 15%", loans.interest_rate_pct.between(3, 15).all(),
          f"{loans.interest_rate_pct.min():.2f}% to {loans.interest_rate_pct.max():.2f}%")
    check("all loan amounts positive and within caps",
          (loans.loan_amount_gbp > 0).all() and loans.loan_amount_gbp.between(LOAN_MIN, LOAN_MAX).all())
    check("maturity after start", (pd.to_datetime(loans.maturity_date) > pd.to_datetime(loans.start_date)).all())
    check("all loans outstanding at snapshot date", (pd.to_datetime(loans.maturity_date) > SNAPSHOT_DATE).all())
    check("currency is GBP and data_status is SYNTHETIC",
          (loans.currency == "GBP").all() and (loans.data_status == "SYNTHETIC").all())
    check("loan amounts are right-skewed (mean > median)",
          loans.loan_amount_gbp.mean() > loans.loan_amount_gbp.median())


def money(x):
    return f"£{x/1e6:,.1f}m"


def write_report(loans, banks, companies, gds_diag, results):
    amt = loans.loan_amount_gbp
    lines = []
    A = lines.append
    A("# Synthetic loan book: generation and validation report\n")
    A("**All banks and loans in this report are SYNTHETIC (fictional).** Generated by `python/generate_loans.py` "
      f"with `SEED = {SEED}`. Amounts are in GBP (£). Only the company names and market caps are real "
      "(from the dissertation research sample).\n")
    A("## Validation checks\n")
    A("| Check | Result | Detail |\n|---|---|---|")
    for name, ok, detail in results:
        A(f"| {name} | {'PASS' if ok else 'FAIL'} | {detail} |")
    n_ok = sum(1 for _, ok, _ in results if ok)
    A(f"\n**{n_ok} of {len(results)} checks passed.**\n")
    A("## Loan book summary\n")
    A(f"- Loans: {len(loans):,}. Companies with at least one loan: {loans.company_id.nunique()} of {len(companies)}.")
    A(f"- Total exposure: {money(amt.sum())}. Mean {money(amt.mean())}, median {money(amt.median())}, "
      f"min {money(amt.min())}, max {money(amt.max())}.")
    A(f"- Green-labelled: {int(loans.is_green_label.sum())} loans ({loans.is_green_label.mean():.1%}), "
      f"{money(loans.loc[loans.is_green_label, 'loan_amount_gbp'].sum())} "
      f"({loans.loc[loans.is_green_label, 'loan_amount_gbp'].sum()/amt.sum():.1%} of exposure).")
    A(f"- Interest rate: non-green mean {loans.loc[~loans.is_green_label, 'interest_rate_pct'].mean():.2f}%, "
      f"green mean {loans.loc[loans.is_green_label, 'interest_rate_pct'].mean():.2f}% "
      f"(average green discount {loans.loc[loans.is_green_label, 'green_discount_bps'].mean():.1f} bps).\n")
    A("### By bank\n")
    A("| Bank | Loans | Exposure | Green loans | Green % of loans | Mean loan |\n|---|---|---|---|---|---|")
    for b in banks.itertuples():
        x = loans[loans.bank_id == b.bank_id]
        A(f"| {b.bank_name} | {len(x)} | {money(x.loan_amount_gbp.sum())} | {int(x.is_green_label.sum())} | "
          f"{x.is_green_label.mean():.1%} | {money(x.loan_amount_gbp.mean())} |")
    A("\n### Loan amount distribution (£m)\n")
    q = amt.quantile([0, .1, .25, .5, .75, .9, .99, 1]) / 1e6
    A("| min | p10 | p25 | median | p75 | p90 | p99 | max |\n|---|---|---|---|---|---|---|---|")
    A("| " + " | ".join(f"{v:,.1f}" for v in q) + " |\n")
    A("### Internal rating mix (fictional scale, R1 strongest)\n")
    rc = loans.internal_rating.value_counts().sort_index()
    A("| " + " | ".join(rc.index) + " |\n|" + "---|" * len(rc))
    A("| " + " | ".join(str(v) for v in rc.values) + " |\n")
    A("## Transparency diagnostic: is green lending related to GDS in the generated data?\n")
    A("Generation never used GDS. This table is computed AFTER the data were saved, using FY2023-24 GDS, "
      "only to show what the random process happened to produce. It is not a finding and must not be tuned.\n")
    A("| FY2023-24 GDS group | Loans | Green share of loans | Green share of exposure |\n|---|---|---|---|")
    for r in gds_diag["rows"]:
        A(f"| {r[0]} | {r[1]} | {r[2]:.1%} | {r[3]:.1%} |")
    A(f"\nCorrelation between GDS and the green flag across loans: {gds_diag['corr']:+.3f}. "
      "With random assignment, small non-zero values are expected by chance.\n")
    A("## Assumptions and limitations\n")
    for s in [
        "The loan book, the three banks and every loan are fictional and do not represent real bank lending or real corporate borrowing.",
        "Loan sizes are loosely scaled by real market cap (used only as a relative size proxy, never converted from INR) plus heavy randomness.",
        "Companies are picked as borrowers with probability proportional to market cap to the power 0.3, so bigger firms appear slightly more often.",
        "About 35% of loans are labelled green by an independent random draw; the 10 to 40 bps discount is an assumption, not observed pricing.",
        "Internal ratings use a fictional R1 to R6 scale drawn from company size plus noise.",
        "All loans start between 2022-04-01 and 2024-03-31 and are outstanding at the 2024-03-31 snapshot. There are no defaults, repayments or matured loans.",
        "Because assignment is random, any relationship between GDS and green lending in the analysis cannot show how real banks behave.",
    ]:
        A(f"- {s}")
    DOCS.mkdir(exist_ok=True)
    (DOCS / "loan_generation_report.md").write_text("\n".join(lines) + "\n", encoding="utf-8")


def main():
    rng = np.random.default_rng(SEED)
    companies = pd.read_csv(DATA / "companies.csv")
    if len(companies) != 99:
        print(f"ERROR: expected 99 companies, found {len(companies)}")
        sys.exit(1)

    banks = build_banks()
    loans = build_loans(companies, rng)

    DATA.mkdir(exist_ok=True)
    banks.to_csv(DATA / "banks.csv", index=False)
    loans.to_csv(DATA / "loans.csv", index=False)
    print(f"Wrote banks.csv ({len(banks)} rows) and loans.csv ({len(loans)} rows)\n")

    validate(loans, banks, companies)

    # ---- post-hoc transparency diagnostic (reads GDS AFTER saving) -----------
    gds = pd.read_csv(DATA / "gds_scores.csv")
    g24 = gds[gds.fiscal_year == "FY2023-24"][["company_id", "gds"]]
    d = loans.merge(g24, on="company_id", how="left")
    d["grp"] = pd.cut(d.gds, [-np.inf, 0, 1, np.inf], labels=["GDS below 0", "GDS 0 to 1", "GDS above 1"])
    rows = []
    for k, x in d.groupby("grp", observed=True):
        rows.append((str(k), len(x), x.is_green_label.mean(),
                     x.loc[x.is_green_label, "loan_amount_gbp"].sum() / x.loan_amount_gbp.sum()))
    corr = float(np.corrcoef(d.gds, d.is_green_label.astype(float))[0, 1])
    write_report(loans, banks, companies, {"rows": rows, "corr": corr}, checks)
    print("\nGDS diagnostic (post-hoc only):", [(r[0], r[1], f"{r[2]:.1%}") for r in rows], f"corr={corr:+.3f}")

    failed = [c for c in checks if not c[1]]
    print(f"\n{len(checks) - len(failed)} of {len(checks)} checks passed.")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
