# Metrics dictionary

Amounts GBP, synthetic loans. Reference values are for all banks, and come from `sql_outputs/11_dashboard_reference_values.csv`.

| Metric | Plain definition | Calculation | Value |
|---|---|---|---|
| Total Exposure | Sum of loan amounts outstanding | SUM(loan_amount_gbp) | GBP 14.35bn |
| Green Exposure | Exposure on loans classed green | SUM where loan_type = Green | GBP 4.72bn |
| Non-Green Exposure | The rest | Total - Green | GBP 9.64bn |
| Green Portfolio Percentage | Green share of exposure | Green / Total | 32.87% |
| Exposure-Weighted GDS | Average GDS weighted by loan size | SUM(amount x GDS) / SUM(amount), GDS = FY2023-24 | -0.02 |
| High-Risk Green Exposure | Green exposure to top-quartile GDS borrowers | Green where GDS rank quartile = top | GBP 1.21bn |
| Top-Decile GDS Exposure | Green exposure to the 9 highest-GDS companies | Green where GDS decile = 10 | GBP 447.49m |
| High Transition-Risk Exposure | Exposure to High-risk sectors | Total where transition_risk = High | GBP 4.02bn |
| High-GDS x High-Risk Exposure | Green exposure meeting both flags (top quartile) | Green where both | GBP 836.98m |
| Top Five Borrower Concentration | Share of the green book held by the five largest green borrowers | Top 5 borrower green exposure / green exposure | 15.86% |
| Annualised Green Discount Value | Yearly value of the green rate discount | amount x discount bps / 10,000 | GBP 11,668,240 |
| Discount Value at Risk | Discount value attached to top-decile GDS borrowers | Same, top decile only | GBP 939,130 |
| Number of High-Risk Borrowers | Companies that are top-quartile GDS and High risk | Count | 13 |
| GDS Year-on-Year Change | Change in a company's relative position | GDS FY2023-24 - GDS FY2022-23 | see 07a |
| Affected Exposure Under Policy Simulation | Green exposure to borrowers with GDS above a threshold | Green where GDS > threshold | GBP 447.49m at 2.0 |

## Definitions that matter
- **GDS** (Greenwashing Divergence Score) = standardised linguistic positivity minus standardised operational performance, within each fiscal year. Higher means disclosure tone is better than operational performance. It is a screening signal, not proof of greenwashing.
- **Why year-on-year change is "relative":** scores are standardised within each year, so levels are not comparable across years.
- **Top decile / quartile:** ranked over all 99 companies (NTILE). Decile 10 has 9 companies (GDS 2.11 or more); quartile 4 has 24 (about 1.0 or more).
- **Stable band:** a change within +/-0.30.
- **Annualised discount value** is a modelled pricing concession, not a loss.
- **Transition risk** is the researcher's simplified High / Medium / Low classification, not an official taxonomy.
