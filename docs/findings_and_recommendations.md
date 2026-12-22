# Findings and recommendations

All figures come from the validated SQL results (`sql_outputs/`, SEED = 42), recomputed independently in pandas (148 checks pass). The loan book and banks are **synthetic**. The GDS scores are **real** dissertation scores. Amounts are GBP. Dashboard figures should be compared to these before the figures are used anywhere else (`docs/powerbi_validation_checklist.md`).

## Findings

**Finding 1. In this synthetic book, green lending is not tilted toward high-GDS borrowers.**
Borrowers in the top GDS decile (9 of 99 companies, 9.1%) hold 9.5% of green exposure (GBP 447.5m of GBP 4.72bn). Exposure-weighted GDS is -0.05 for green loans and -0.01 for non-green loans, a difference small next to a GDS spread of about 1.5. The loan allocation was random and never used GDS, so this is the expected result. It shows the method works and is not evidence about real banks. A lack of relationship is a legitimate finding.

**Finding 2. Bank A and Bank C hold about twice the top-decile share of Bank B.**
Top-decile GDS share of each bank's green exposure: Bank A 11.1% (GBP 296.0m), Bank C 10.9% (GBP 82.0m), Bank B 5.3% (GBP 69.5m). With random allocation these gaps reflect how a small number of large loans fall, not bank policy.

**Finding 3. High GDS and high transition risk overlap because high-GDS firms are mostly heavy industry.**
7 of the 9 top-decile companies are High transition risk. 31.0% of green exposure (GBP 1.46bn) goes to High transition-risk borrowers, against 30.3% of companies being High. Green loans to borrowers that are both top-decile GDS and High transition risk total GBP 369.6m, which is 7.8% of green exposure.

**Finding 4. Thirteen borrowers are a sensible first ESG review list.**
13 borrowers are both top-quartile GDS (GDS above about 1.0) and High transition risk: 64 green loans, GBP 837.0m (17.7% of green exposure), modelled discount of GBP 1.91m a year. The largest are Reliance Industries (GBP 134.5m), Adani Enterprises (GBP 134.1m), Coal India (GBP 122.3m) and ONGC (GBP 105.9m). This is a screening list. A flag is not a finding of greenwashing.

**Finding 5. Concentration is highest at Banks B and C, and the policy effect is small at high thresholds.**
The five largest green borrowers make up 24.4% of Bank B's green book, 23.8% of Bank C's and 19.0% of Bank A's (no single borrower above 6.4%). Of the GBP 11.67m annual modelled green discount, removing it above a GDS threshold of 1.0 would affect 23 borrowers (23.9% of discount value), 2.0 affects 9 borrowers (8.1%, GBP 0.94m), and 3.0 affects 4 (4.4%). The discount is a modelled pricing concession, not a loss.

**Supporting facts.** Green share of exposure is 32.9% (Bank A 35.1%, B 29.3%, C 32.4%). Of 94 companies with two years of scores, 33 moved up, 34 moved down and 27 were stable (band +/-0.30); these are relative positions only, since GDS is standardised within each year.

## Recommendations (each tied to a finding)

| # | Recommendation for a hypothetical bank | Based on |
|---|---|---|
| 1 | Add an enhanced ESG due-diligence step for green loans to borrowers in the top GDS quartile, starting with the 13-borrower priority list. Use GDS as a screening trigger, not a verdict. | Findings 3 and 4 |
| 2 | Review whether green-loan pricing eligibility rests on borrower-level evidence as well as the loan's stated purpose, since modelled discount reaches high-GDS and High-risk borrowers. | Findings 4 and 5 |
| 3 | Monitor borrowers whose GDS rank is worsening year to year, noting that GDS is relative within each year. | Supporting facts |
| 4 | Track green exposure to High transition-risk sectors as its own limit, because it is 31% of the green book. | Finding 3 |
| 5 | Report top-five borrower concentration for the green book by bank, especially for Banks B and C. | Finding 5 |
| 6 | Before any pricing rule is adopted, test it on real portfolio data. The simulator shows the size of the effect under assumptions only. | Finding 5 |

No recommendation says GDS causes or predicts lending outcomes. The analysis does not establish causality.

## Limits on what these results mean
The loans, banks and discounts are synthetic. The transition-risk classification is the researcher's own simplified one. Only two years of GDS exist. The dissertation's market-reaction result was directionally negative but statistically underpowered and must not be described as significant.
