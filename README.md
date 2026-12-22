# Green Loans vs Greenwashers

**Analysing ESG misrepresentation risk in green banking portfolios, using Python, PostgreSQL and Power BI.**

> **DATA DISCLOSURE:** The company-level ESG and Greenwashing Discrepancy Scores are derived from the original dissertation research using the NIFTY 100 sample and SEBI BRSR disclosures for FY2022–23 and FY2023–24. The banking institutions and loan records are entirely synthetic and were generated for analytical demonstration. No actual bank loan data is represented.
>
> **METHODOLOGY DISCLOSURE:** The sector transition-risk classifications are simplified researcher-defined analytical categories and do not represent an official regulatory taxonomy.
>
> **RESEARCH LIMITATION:** The dissertation's market-reaction findings were directionally negative but statistically underpowered. They must not be described as statistically significant.

## 1. Project overview
A portfolio project written from the viewpoint of a bank's ESG Risk Management team. It joins **real** company greenwashing scores from a dissertation to a **synthetic** green loan book, then measures how much green lending and green-loan discount sits with borrowers whose disclosures look stronger than their operations, and with high transition-risk sectors.

## 2. Business problem
A green label on a loan usually earns cheaper pricing. If the borrower's sustainability reporting overstates its operations, the bank carries risk it cannot see. Green exposure is typically reported as a single number.

## 3. Business objectives
Show exposure by bank; show exposure to high-GDS borrowers and high transition-risk sectors; produce a ranked screening list; size the discount attached to flagged borrowers; let managers test pricing thresholds.

## 4. Key business questions
Which bank has most green exposure to high-GDS borrowers? Which sectors combine green exposure with high transition risk? Which borrowers need priority ESG review? How concentrated is each green book? How much discount is attached to flagged borrowers? What would a GDS-threshold pricing rule affect?

## 5. Data sources
| Table | Rows | Status |
|---|---|---|
| `companies` | 99 | REAL (NIFTY 100 sample; Tata Motors has no score) |
| `gds_scores` | 193 company-years | REAL, verbatim from the dissertation |
| `sector_transition_risk` | 16 | Researcher-defined, simplified |
| `banks` | 3 | SYNTHETIC |
| `loans` | 1,500 | SYNTHETIC |

## 6. Real vs synthetic data
Real: company names, sectors, market capitalisation (INR), GDS scores. Synthetic: banks, loans, amounts, dates, ratings, rates and green discounts. GDS was never used to generate loans, so any relationship between the two in the results is by chance.

## 7. GDS in one paragraph
The Greenwashing Divergence Score is the standardised linguistic positivity of a company's BRSR report minus its standardised operational performance, within each fiscal year. **Higher GDS means disclosure tone is better than operational performance.** It is a screening signal, not proof of greenwashing, and levels are not comparable across years.

## 8. Project architecture
Data collection -> validation -> Python generation (seed 42) -> PostgreSQL -> SQL analysis -> Power BI model -> dashboard -> risk identification -> recommendation. See `docs/process_flow.md`.

## 9. Python methodology
`python/generate_loans.py` creates 3 fictional banks and 1,500 loans with a fixed seed: company choice weighted gently by market capitalisation, lognormal loan sizes (GBP 1m to 250m), start dates April 2022 to March 2024, tenors of 3 to 10 years, fictional ratings R1 to R6, a 4.50% reference rate plus spread, and about 34% green loans with 10 to 40 bp discounts. 17 validation checks pass and re-running gives identical files.

## 10. Database schema
Five tables with primary and foreign keys and CHECK constraints (`sql/schema.sql`). Data-quality checks: 33 PASS, 3 INFO (`sql/00_data_quality.sql`).

## 11. SQL analysis
Ten analyses in `sql/01` to `sql/10`: exposure, weighted GDS, borrower ranking, top-decile exposure, transition risk, priority review, GDS trend, concentration, discount at risk, policy simulation. Techniques: joins, CTEs, subqueries, window functions (RANK, NTILE, LAG), ROLLUP, conditional aggregation. Each loan joins FY2023-24 GDS only; joining both years would double exposure from GBP 14.35bn to GBP 28.03bn.

## 12. Financial metrics
Total, green and non-green exposure; green percentage; exposure-weighted GDS; high-GDS green exposure; top-decile exposure; high transition-risk exposure; top-five concentration; annualised discount value; discount value at risk; GDS change; policy-simulation exposure. Definitions: `docs/metrics_dictionary.md`.

## 13. Power BI dashboard
Six pages: Executive Overview, Bank Comparison, Sector and Transition Risk, Priority Review List, Company Drill-through, Policy Simulator. Star schema with 39 DAX measures. Build steps: `powerbi/dashboard_build_guide.md`. Banner on every page: *Illustrative synthetic banking loan book. Company ESG scores are sourced from the original dissertation research.*

**Screenshots** (synthetic loan book; screening flags, not findings of greenwashing):

![Executive Overview](powerbi/screenshots/01_executive_overview.png)
![Bank Comparison](powerbi/screenshots/02_bank_comparison.png)
![Sector and Transition Risk](powerbi/screenshots/03_sector_and_transition_risk.png)
![Priority Review List](powerbi/screenshots/04_priority_review_list.png)
![Company Drill-through](powerbi/screenshots/05_company_drill_through.png)
![Policy Simulator](powerbi/screenshots/06_policy_simulator.png)

Reconciliation: headline measures in the Power BI file (total and green exposure, top-decile exposure, High transition-risk exposure, 13 priority borrowers, policy simulation at 2.0) match the SQL reference table `sql_outputs/11_dashboard_reference_values.csv`. A Bank dropdown is synced across pages 1 to 3. In the built `.pbix`, £ measures are divided by 1,000,000 inside the DAX and shown as £m (for example `Total Exposure` reads £14,353.59m), so the figures read the same in UK number format; the SQL reference table and the DAX files in `powerbi/` hold the full-pound versions of the same numbers. Pages have plain-English titles; the top-decile measure is called "Top-Decile GDS Exposure" because it is a screening signal, not a finding. The model's key columns are hidden from the report view, the custom green theme (`powerbi/theme_green_loans.json`) is applied, and slicer, card and legend headers use plain names. A few table column headers on pages 5 and 6 still show the raw field names (for example `loan_id`).

**Opening the file:** `powerbi/dashboard.pbix` reads the CSVs in `powerbi/data/` through the `DataFolder` parameter. Change that parameter to your local folder, then Refresh.

**How it was built:** I used Claude (an AI assistant) as a pair-programming and documentation partner for the SQL, Python, DAX and dashboard build, and checked its output against independent SQL and pandas calculations. The research design, data decisions and interpretation are mine.

## 14. Key findings (synthetic book, seed 42)
1. Green lending is **not** tilted toward high-GDS borrowers: top-decile GDS companies hold 9.5% of green exposure (9.1% of companies). This is expected from random allocation.
2. Top-decile share is higher at Bank A (11.1%) and Bank C (10.9%) than Bank B (5.3%).
3. High GDS and High transition risk overlap, since 7 of the 9 top-decile companies are heavy industry. 31.0% of green exposure is High transition risk.
4. 13 borrowers are both top-quartile GDS and High risk: GBP 837.0m of green exposure, GBP 1.91m modelled discount a year. Screening list only.
5. Top-five concentration is 19.0% (Bank A), 24.4% (B) and 23.8% (C). Removing the discount above GDS 2.0 would affect 9 borrowers and 8.1% of discount value.

Full detail: `docs/findings_and_recommendations.md`.

## 15. Business recommendations
Add enhanced due diligence for top-quartile GDS borrowers; review the evidence basis for green pricing; monitor GDS rank deterioration; set a limit on green exposure to High transition-risk sectors; report green-book concentration; test any pricing rule on real data first. No recommendation claims causation.

## 16. Limitations
The loan book, banks and discounts are synthetic. GDS is a relative within-year screening signal and two years only. The transition classification is simplified. Allocation was random, so no behaviour of real banks can be inferred. The modelled discount is not a loss. This is an analytical demonstration, not a regulatory risk model.

## 17. Reproducibility
```
pip install -r requirements.txt
python python/generate_loans.py          # regenerates banks.csv and loans.csv (seed 42)
python python/validate_real_tables.py    # 37 checks on the real tables
psql -d green_loans -f sql/schema.sql
psql -d green_loans -f sql/load_data.sql  # run from the repository root
psql -d green_loans -f sql/00_data_quality.sql
python python/export_sql_outputs.py      # runs sql/01-11, writes CSVs
python python/crosscheck_sql_vs_pandas.py
```
Then follow `powerbi/dashboard_build_guide.md` and `docs/powerbi_validation_checklist.md`.

## 18. Repository structure
```
README.md
data/        companies, gds_scores, sector_transition_risk, banks, loans (CSV)
python/      generate_loans.py, validation, export and cross-check scripts
sql/         schema, load, 00 data quality, 01-10 analyses, 11 Power BI views
sql_outputs/ results of each analysis
powerbi/     data model tables, DAX, theme, build guide, screenshots/, dashboard.pbix
docs/        BRD, user stories, process flow, findings, metrics dictionary, deck, validation notes
requirements.txt
```

## 19. Future improvements
Add a third GDS year; test thresholds on real loan data; extend transition risk using an official taxonomy; add physical-risk and rating context.
