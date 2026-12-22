# Phase 4: SQL analysis results and validation

All results below come from the ten SQL files in `sql/`, run on PostgreSQL 16 against the synthetic loan book (SEED = 42) joined to the real dissertation GDS scores (FY2023-24, one score per company). Amounts are GBP. The loans are synthetic and the green discounts are assumptions, so the numbers show how the method works, not how real banks behave.

## What the data say (preliminary until the Power BI reconciliation in Phase 5)

| Question | Result |
|---|---|
| Q1 Bank exposure | Total GBP 14.35bn. Green GBP 4.72bn (32.9% of exposure). Bank A 35.1% green, Bank B 29.3%, Bank C 32.4%. |
| Q2 Exposure-weighted GDS | Green -0.05 vs non-green -0.01 across all banks. Differences by bank go in both directions and are small next to a GDS spread of about 1.46. **No consistent link between green labelling and GDS.** |
| Q3 Ranking | Top decile (9 companies, GDS 2.11 to 4.62) is mostly heavy industry: 7 of 9 are High transition risk. |
| Q4 Top-decile exposure | GBP 447.5m = 9.5% of the green portfolio (the 9 firms are 9.1% of companies). Bank A 11.1%, Bank C 10.9%, Bank B 5.3%. |
| Q5 Transition risk | Green exposure: High 31.0%, Medium 20.5%, Low 48.5%. (30.3% of companies are High.) |
| Q6 Priority list | 13 borrowers are both top-quartile GDS and High risk: 64 green loans, GBP 837.0m, modelled discount GBP 1.91m a year. Screening list only. |
| Q7 GDS change | Of 94 paired companies: 33 increasing, 34 decreasing, 27 stable (band +/-0.30). Relative moves only. |
| Q8 Concentration | Top-5 share of the green book: Bank A 19.0%, Bank B 24.4%, Bank C 23.8%. No borrower above 6.4%. |
| Q9 Discount value | Annual modelled discount GBP 11.67m. Top-decile GDS: 8.1%; High risk: 29.8%; both: 6.8%. |
| Q10 Policy simulation | Threshold 1.0 affects 23 borrowers and GBP 1.19bn (23.9% of discount removed); 2.0 affects 9 and GBP 0.45bn (8.1%); 3.0 affects 4 and 4.4%. |

**Honest headline:** in this synthetic book, green lending is *not* tilted toward high-GDS borrowers. Shares line up with the borrowers' share of the book. That is expected, because loan allocation was random and not steered by GDS. A lack of relationship is a legitimate finding and the dashboard should say so. The one structural overlap is that high-GDS firms are mostly heavy industry, so the "high GDS" and "high transition risk" flags partly coincide (see Q3 and Q6).

## Validation

1. **Everything ran** on a real PostgreSQL 16 server with no errors, and 23 result sets were exported to `sql_outputs/`.
2. **Independent recalculation:** `python/crosscheck_sql_vs_pandas.py` recomputes the key figures with pandas straight from the CSVs, with its own NTILE and weighting code. **All 120 comparisons match** (exposure, green exposure, weighted GDS, deciles and quartiles, top-decile exposure, transition-risk exposure, priority list, trend counts, concentration, discount value, and the policy simulation).
3. **No double counting:** the GDS join is restricted to one fiscal year. Query 02c shows the wrong join would report GBP 28.03bn instead of GBP 14.35bn. The script also asserts that joining GDS does not change total exposure.
4. **Internal consistency:** the top-decile figure in Q4 (GBP 447.49m) equals the 2.0 threshold row in Q10 (9 borrowers), as it should, and discount removed + remaining equals existing discount in every row.
5. **Reproducible:** re-running the exporter gives byte-identical CSVs.

## SQL techniques used

| Technique | Where |
|---|---|
| INNER JOIN, LEFT JOIN | all files; LEFT JOIN in 01 |
| CTEs | all files |
| Subqueries (scalar, correlated, EXISTS) | 02b, 04c, 06c |
| Aggregation, GROUP BY, ROLLUP | 01, 02, 04, 09, 10 |
| CASE, conditional aggregation | 01, 02, 04, 09, 10 |
| RANK, DENSE_RANK, NTILE | 03 |
| ROW_NUMBER | 08 |
| LAG, PERCENT_RANK | 07 |
| Window sums (share of total) | 05, 08 |
| Exposure-weighted average | 02 |

## Limitations carried forward

Synthetic loans and hypothetical discounts; GDS is a relative, within-year screening signal; the transition-risk classification is the researcher's own and simplified; two years of scores only; no causal claim from any association.
