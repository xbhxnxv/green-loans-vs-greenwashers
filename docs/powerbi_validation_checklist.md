# Power BI validation checklist

Do not trust a dashboard just because it shows numbers. Tick each item. The expected values come from SQL (`sql_outputs/11_dashboard_reference_values.csv`, `sql_outputs/10_policy_simulation.csv`) and were independently re-computed with pandas (`python/crosscheck_sql_vs_pandas.py`).

## A. Load checks (Power Query and Model view)
- [ ] Row counts: fact_loans 1,500; dim_company 99; dim_bank 3; dim_sector 15; dim_transition_risk 3; dim_year 2; gds_company_year 193.
- [ ] Relationships match `powerbi/data_model.md` exactly (6 relationships, all many-to-one, single direction).
- [ ] No relationship between fact_loans and gds_company_year or dim_year.
- [ ] Sum of `loan_amount_gbp` in Power Query = 14,353,590,000.

## B. Measure checks (build one card per measure, no slicers, then each bank)
Compare to the table in section D. Percent measures display as percentages (32.87% = 32.87 in the CSV).

## C. Behaviour tests
| Test | What to do | Pass if |
|---|---|---|
| Double counting | Add the Fiscal year slicer, pick FY2022-23 then FY2023-24 | Total Exposure stays £14,353,590,000 (dim_year does not filter loans) |
| Naive-join trap | Compare Total Exposure to the SQL 02c "WRONG" line (28.03bn) | You do NOT see £28,029,370,000 anywhere |
| Bank filter | Select Bank A | Total Exposure £7,594,340,000; Green £2,662,230,000 |
| Sector filter | Select Metals & Mining | Green Exposure equals SQL 04c/05 sector value for that sector (check against `fact_loans` filtered by hand in Excel if unsure) |
| Transition filter | Select High | High Transition-Risk Green Exposure £1,464,520,000 |
| Contradictory filter | Select Low risk and look at High Transition-Risk Exposure | Blank, not an error (filters contradict) |
| Weighted vs simple GDS | Add a card with AVERAGE of dim_company[gds_fy2023_24] and compare to Exposure-Weighted GDS | They differ (weighting works) |
| Drill-through | Right-click a company on page 4 and go to page 5 | Page 5 shows only that company; FY2022-23 and FY2023-24 GDS match SQL 07a |
| Single-year companies | Drill to SBI | Trend shows one point (FY2023-24) and GDS Movement is blank |

## D. Reference values (SQL "truth", all measures)
| Measure | All banks | Bank A | Bank B | Bank C | Power BI result | Match |
|---|---|---|---|---|---|---|
| Total Exposure | £14,353,590,000 | £7,594,340,000 | £4,437,890,000 | £2,321,360,000 | | [ ] |
| Green Exposure | £4,717,470,000 | £2,662,230,000 | £1,302,130,000 | £753,110,000 | | [ ] |
| Non-Green Exposure | £9,636,120,000 | £4,932,110,000 | £3,135,760,000 | £1,568,250,000 | | [ ] |
| Green Portfolio Percentage | 32.87% | 35.06% | 29.34% | 32.44% | | [ ] |
| Exposure-Weighted GDS | -0.020 | 0.041 | -0.023 | -0.215 | | [ ] |
| Exposure-Weighted GDS (Green) | -0.050 | 0.110 | -0.407 | 0.001 | | [ ] |
| Exposure-Weighted GDS (Non-Green) | -0.005 | 0.004 | 0.137 | -0.319 | | [ ] |
| High-Risk Green Exposure (Top Quartile GDS) | £1,206,550,000 | £836,140,000 | £188,960,000 | £181,450,000 | | [ ] |
| Top-Decile GDS Exposure | £447,490,000 | £295,960,000 | £69,510,000 | £82,020,000 | | [ ] |
| High Transition-Risk Exposure | £4,018,380,000 | £2,085,820,000 | £1,361,650,000 | £570,910,000 | | [ ] |
| High Transition-Risk Green Exposure | £1,464,520,000 | £930,030,000 | £289,700,000 | £244,790,000 | | [ ] |
| Total Green Discount Value | £11,668,240 | £6,549,085 | £3,242,645 | £1,876,510 | | [ ] |
| Discount Value at Risk | £939,130 | £553,220 | £196,820 | £189,090 | | [ ] |
| Discount Value - High Transition Risk | £3,473,220 | £2,087,255 | £761,190 | £624,775 | | [ ] |
| Discount Value - Both Flags | £791,935 | £425,820 | £189,425 | £176,690 | | [ ] |
| Top Five Borrower Concentration | 15.86% | 19.04% | 24.40% | 23.83% | | [ ] |
| Number of High-Risk Borrowers | 13 | 11 | 11 | 11 | | [ ] |
| Policy at 2.0: Affected Borrowers | 9 | 8 | 8 | 7 | | [ ] |
| Policy at 2.0: Affected Loans | 45 | 22 | 13 | 10 | | [ ] |
| Policy at 2.0: Affected Exposure | £447,490,000 | £295,960,000 | £69,510,000 | £82,020,000 | | [ ] |
| Policy at 2.0: Discount Removed | £939,130 | £553,220 | £196,820 | £189,090 | | [ ] |
| Policy at 2.0: Remaining Discount | £10,729,110 | £5,995,865 | £3,045,825 | £1,687,420 | | [ ] |

Policy simulator thresholds (All banks) from `sql_outputs/10_policy_simulation.csv`:

| Threshold | Affected borrowers | Affected green loans | Affected exposure | Discount removed | Remaining discount |
|---|---|---|---|---|---|
| 1.0 | 23 | 105 | £1,187,260,000 | £2,783,420 | £8,884,820 |
| 1.5 | 16 | 76 | £882,690,000 | £2,027,335 | £9,640,905 |
| 2.0 | 9 | 45 | £447,490,000 | £939,130 | £10,729,110 |
| 3.0 | 4 | 24 | £192,910,000 | £511,490 | £11,156,750 |

## E. If a number does not match
1. Compare the same bank selection and the same slicers (clear every slicer first).
2. Duplicated exposure usually means a wrong relationship (check the six in `data_model.md`) or a table loaded twice.
3. A weighted GDS that matches the simple average means the measure is not weighted (check `SUMX`).
4. A percentage that looks 100x too small or large is only a format issue (percent vs number).
5. A blank where a number is expected usually means contradictory filters.
6. Wrong policy numbers: confirm the threshold slicer value and that you used strictly greater than (>).
7. Record the difference and its cause in the Notes column before changing anything.

Notes:
