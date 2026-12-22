"""
build_real_tables.py
====================
Builds the three NON-synthetic tables of the project from the original
Greenwashing Quantification Engine (GQE) dissertation outputs:

    data/companies.csv               REAL      (99 NIFTY 100 companies)
    data/gds_scores.csv              REAL      (193 company-years, FY2022-23 and FY2023-24)
    data/sector_transition_risk.csv  RESEARCHER CLASSIFICATION (simplified, not official)

Research-integrity rules this script follows
--------------------------------------------
1. LPS, OPS, z(LPS), z(OPS) and GDS are copied VERBATIM as text. They are never
   recalculated, rounded or re-standardised.
2. Company names are matched EXACTLY. No fuzzy matching. Any name that cannot be
   matched stops the script.
3. The only derived fields are labelled as derived: company_id (a key),
   company_size (terciles of real market cap) and transition_sector
   (the researcher's own classification).

Source files (from the dissertation folder, read-only)
------------------------------------------------------
--gds         PowerBI_data/GDS_scores.csv. Canonical GDS file. Its GDS values are
              identical to submitted GQE_code/data/GDS_FINAL.csv and to Table 4.2
              of the dissertation.
--financials  PowerBI_data/firm_financials.csv. Real market capitalisation (INR).

Usage (from the project root)
-----------------------------
    python python/build_real_tables.py ^
        --gds "<dissertation folder>/PowerBI_data/GDS_scores.csv" ^
        --financials "<dissertation folder>/PowerBI_data/firm_financials.csv"
"""

import argparse
import sys
from pathlib import Path

import pandas as pd

# ---------------------------------------------------------------------------
# 1. Researcher-defined transition-risk classification
# ---------------------------------------------------------------------------
# Each transition_sector has one risk level and a short rationale.
# This is a SIMPLIFIED analytical classification. It is not an official
# regulatory taxonomy, a formal climate-risk model or a sector rating.
SECTOR_RISK = {
    # transition_sector: (transition_risk, risk_rationale)
    "Oil and Gas": ("High",
        "Revenue depends on producing, refining or selling fossil fuels, so the business is directly exposed "
        "to carbon pricing, falling long-run demand and decarbonisation policy."),
    "Power (Thermal)": ("High",
        "Generation is dominated by coal-fired plants, which carry very high direct (Scope 1) emissions and face "
        "phase-down pressure and rising compliance costs."),
    "Coal Mining and Trading": ("High",
        "Core earnings come from mining or trading thermal coal, the fuel most directly targeted by climate policy "
        "and financed-emissions limits."),
    "Metals and Mining": ("High",
        "Steel, aluminium and mining are among the most emissions-intensive industrial processes and need costly "
        "process changes (e.g. green hydrogen, scrap-based routes) to decarbonise."),
    "Cement": ("High",
        "Cement production releases CO2 both from burning fuel and from the chemical reaction in the kiln, "
        "so deep cuts require new technology such as carbon capture."),
    "Automobiles (ICE-heavy)": ("High",
        "Product portfolios are still dominated by internal-combustion vehicles and components, exposing firms to "
        "emissions standards, EV substitution and stranded-product risk."),
    "Diversified (Cement and Chemicals)": ("High",
        "Group earnings include cement and chemicals businesses, both emissions-intensive and facing significant "
        "decarbonisation requirements."),
    "Power Transmission": ("Medium",
        "Transmission is needed for the energy transition and has low direct emissions, but grid losses and "
        "dependence on a fossil-heavy generation mix create indirect exposure."),
    "Industrials": ("Medium",
        "Capital-goods and engineering firms have moderate direct emissions; demand can rise or fall with the "
        "transition depending on their product mix."),
    "Transport and Logistics": ("Medium",
        "Port and logistics operations use fuel-intensive equipment and depend on trade volumes that include "
        "fossil-fuel cargo."),
    "Consumer Goods": ("Medium",
        "Moderate manufacturing and supply-chain (packaging, agriculture) emissions; exposure is mainly indirect "
        "through input costs and consumer expectations."),
    "Renewable Power": ("Low",
        "Generation is from solar and wind, so direct operational emissions are low and the business model is "
        "aligned with decarbonisation (construction and supply-chain impacts still exist)."),
    "IT Services": ("Low",
        "Direct operational emissions are generally low (offices and data centres) compared with heavy industry."),
    "Financials": ("Low",
        "Own operational emissions are low. Note: financed emissions through lending and investment can be "
        "material but are outside this simplified operational classification."),
    "Healthcare": ("Low",
        "Pharmaceutical and hospital operations have moderate energy use but relatively low direct emissions "
        "compared with heavy industry."),
    "Telecom": ("Low",
        "Emissions come mainly from purchased electricity and backup diesel for network sites; direct process "
        "emissions are low."),
}

# Default mapping: dissertation sector label -> transition_sector
SECTOR_DEFAULT = {
    "Oil & Gas": "Oil and Gas",
    "Metals & Mining": "Metals and Mining",
    "Cement": "Cement",
    "Auto": "Automobiles (ICE-heavy)",
    "Diversified": "Diversified (Cement and Chemicals)",
    "Infrastructure": "Industrials",
    "FMCG": "Consumer Goods",
    "Consumer": "Consumer Goods",
    "IT": "IT Services",
    "Banking": "Financials",
    "Financial Services": "Financials",
    "Insurance": "Financials",
    "Pharma": "Healthcare",
    "Telecom": "Telecom",
    # "Energy" is intentionally absent: it mixes very different businesses and is
    # split company by company below (decision taken 21 Dec 2026).
}

# Company-level overrides (exact dissertation company names)
COMPANY_OVERRIDE = {
    # Energy split by business line
    "Coal India": "Coal Mining and Trading",
    "Adani Enterprises": "Coal Mining and Trading",
    "NTPC": "Power (Thermal)",
    "Tata Power": "Power (Thermal)",
    "ONGC": "Oil and Gas",
    "Reliance Industries": "Oil and Gas",
    "Power Grid": "Power Transmission",
    "Adani Green": "Renewable Power",
    # Ports are transport rather than general industrials
    "Adani Ports": "Transport and Logistics",
}

FISCAL_YEARS = {"FY2022-23", "FY2023-24"}
SIZE_YEAR = "FY2023-24"  # market cap year used for the size band


def fail(msg: str) -> None:
    print(f"ERROR: {msg}")
    sys.exit(1)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--gds", required=True, help="Path to canonical PowerBI_data/GDS_scores.csv")
    ap.add_argument("--financials", required=True, help="Path to PowerBI_data/firm_financials.csv")
    ap.add_argument("--out", default="data", help="Output folder (default: data)")
    args = ap.parse_args()

    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)

    # dtype=str keeps every score exactly as written in the source file
    gds_src = pd.read_csv(args.gds, dtype=str)
    fin_src = pd.read_csv(args.financials, dtype={"company": str, "year": str})

    # ---- basic shape checks on the source --------------------------------
    need = ["Company", "Year", "LPS", "OPS", "zLPS", "zOPS", "GDS", "Sector"]
    missing_cols = [c for c in need if c not in gds_src.columns]
    if missing_cols:
        fail(f"GDS source is missing columns {missing_cols}. Is this the canonical file?")
    if len(gds_src) != 193:
        fail(f"Expected 193 company-years in the canonical GDS file, found {len(gds_src)}")
    if set(gds_src["Year"]) != FISCAL_YEARS:
        fail(f"Unexpected fiscal years: {sorted(set(gds_src['Year']))}")

    # ---- companies --------------------------------------------------------
    sector_per_company = gds_src.groupby("Company")["Sector"].nunique()
    if (sector_per_company > 1).any():
        fail(f"Companies with conflicting sectors: {list(sector_per_company[sector_per_company > 1].index)}")

    comp = (gds_src[["Company", "Sector"]].drop_duplicates()
            .rename(columns={"Company": "company_name", "Sector": "sector"}))
    comp = comp.sort_values("company_name", key=lambda s: s.str.lower()).reset_index(drop=True)
    comp.insert(0, "company_id", [f"C{i:03d}" for i in range(1, len(comp) + 1)])

    # transition_sector: company override first, then sector default
    def to_transition(row):
        if row.company_name in COMPANY_OVERRIDE:
            return COMPANY_OVERRIDE[row.company_name]
        if row.sector in SECTOR_DEFAULT:
            return SECTOR_DEFAULT[row.sector]
        return None

    comp["transition_sector"] = comp.apply(to_transition, axis=1)
    unmapped = comp[comp.transition_sector.isna()]
    if len(unmapped):
        fail(f"Companies with no transition_sector: {unmapped.company_name.tolist()}")
    unknown_override = set(COMPANY_OVERRIDE) - set(comp.company_name)
    if unknown_override:
        fail(f"Override names not found in the data (check spelling): {sorted(unknown_override)}")

    # industry: the dissertation data has no industry field. Left blank on purpose
    # rather than invented.
    comp["industry"] = pd.NA

    # company_size: terciles of REAL market cap (INR) within this 99-company sample.
    # All NIFTY 100 firms are large caps in absolute terms; the bands are relative.
    fin = fin_src[fin_src["year"] == SIZE_YEAR][["company", "market_cap"]]
    comp = comp.merge(fin, left_on="company_name", right_on="company", how="left").drop(columns="company")
    if comp.market_cap.isna().any():
        fail(f"No market cap for: {comp[comp.market_cap.isna()].company_name.tolist()}")
    comp = comp.rename(columns={"market_cap": "market_cap_inr"})
    comp["market_cap_inr"] = comp["market_cap_inr"].round(2)
    comp["company_size"] = pd.qcut(comp["market_cap_inr"], 3, labels=["Small", "Mid", "Large"]).astype(str)
    comp["data_status"] = "REAL"

    comp = comp[["company_id", "company_name", "sector", "transition_sector", "industry",
                 "market_cap_inr", "company_size", "data_status"]]

    # ---- gds_scores (verbatim) ------------------------------------------
    id_map = dict(zip(comp.company_name, comp.company_id))
    gds = gds_src.rename(columns={"Year": "fiscal_year", "LPS": "lps", "OPS": "ops",
                                  "zLPS": "z_lps", "zOPS": "z_ops", "GDS": "gds"})
    gds.insert(0, "company_id", gds["Company"].map(id_map))
    if gds.company_id.isna().any():
        fail("Some GDS rows could not be matched to a company_id")
    gds = gds[["company_id", "fiscal_year", "lps", "ops", "z_lps", "z_ops", "gds"]]
    gds = gds.sort_values(["company_id", "fiscal_year"]).reset_index(drop=True)

    # ---- sector_transition_risk -----------------------------------------
    used = sorted(set(comp.transition_sector))
    risk = pd.DataFrame(
        [(s, SECTOR_RISK[s][0], SECTOR_RISK[s][1]) for s in used],
        columns=["transition_sector", "transition_risk", "risk_rationale"],
    )
    order = {"High": 0, "Medium": 1, "Low": 2}
    risk = risk.sort_values(["transition_risk", "transition_sector"],
                            key=lambda s: s.map(order) if s.name == "transition_risk" else s)
    risk["data_status"] = "RESEARCHER_CLASSIFICATION"

    # ---- write ------------------------------------------------------------
    comp.to_csv(out / "companies.csv", index=False)
    gds.to_csv(out / "gds_scores.csv", index=False)
    risk.to_csv(out / "sector_transition_risk.csv", index=False)
    print(f"companies.csv              {len(comp):>4} rows")
    print(f"gds_scores.csv             {len(gds):>4} rows")
    print(f"sector_transition_risk.csv {len(risk):>4} rows")


if __name__ == "__main__":
    main()
