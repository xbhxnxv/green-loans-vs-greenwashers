# Process flow

Data collection -> Data validation -> Python data generation -> SQL database -> SQL analysis -> Power BI data model -> Dashboard -> Risk identification -> Management recommendation

| # | Stage | What happens | Output | Checks |
|---|---|---|---|---|
| 1 | Data collection | Real GDS scores and market capitalisation taken from the dissertation files. The canonical file is identified among several older versions. | `companies.csv`, `gds_scores.csv`, `sector_transition_risk.csv` | Matches dissertation Table 4.2 |
| 2 | Data validation | Row counts, duplicates, orphans, z-score consistency, spot checks. | 37 passing checks | `validate_real_tables.py` |
| 3 | Python data generation | Fictional banks and 1,500 loans are generated with seed 42. GDS is never read. | `banks.csv`, `loans.csv` | 17 checks; identical output on re-run |
| 4 | SQL database | Tables with keys and constraints are created and loaded in PostgreSQL. | `schema.sql`, `load_data.sql` | 33 PASS, 3 INFO |
| 5 | SQL analysis | Ten analyses: exposure, weighted GDS, ranking, top decile, transition risk, priority list, trend, concentration, discount, policy. | 23 result files | pandas cross-check |
| 6 | Power BI data model | Star schema: loans link to company and bank; GDS sits on the company. Measures in DAX. | Seven model tables, 39 measures | Reference value table |
| 7 | Dashboard | Six pages with slicers, drill-through and a policy simulator. | `dashboard.pbix` | Checklist sections A to D |
| 8 | Risk identification | Flag top-quartile GDS and High transition risk borrowers; size discount attached. | Priority list | Screening only |
| 9 | Management recommendation | Recommendations tied to findings, with limitations. | Findings document, deck | Only validated figures used |
