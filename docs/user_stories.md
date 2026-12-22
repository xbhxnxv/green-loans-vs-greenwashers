# User stories

Synthetic loan data; real GDS scores. Format: As a [user], I want [function], so that [benefit]. Acceptance criteria use Given / When / Then.

## US1. Transition-risk filtering
As an **ESG Risk Analyst**, I want to filter green-loan exposure by transition-risk category, so that I can identify portfolios with greater climate-related exposure.
- Given the Sector and Transition Risk page, when I select High, then green exposure shows GBP 1,464,520,000 for all banks.
- Given High is selected, when I add Bank A, then the figure falls to GBP 930,030,000.
- Given I clear the filter, then the total returns to GBP 4,717,470,000.

## US2. Comparing banks
As a **Head of ESG Risk**, I want to compare green exposure and weighted GDS across banks, so that I can see which bank carries the most exposure to borrowers with a large disclosure-performance gap.
- Given the Bank Comparison page, when no filter is applied, then green share shows Bank A 35.06%, Bank B 29.34%, Bank C 32.44%.
- Given the page, then top-decile exposure shows Bank A GBP 295.96m, Bank B GBP 69.51m, Bank C GBP 82.02m.
- Given any bank is selected, then the synthetic-data banner remains visible.

## US3. Priority review list
As an **ESG Risk Analyst**, I want a ranked list of borrowers that are both high GDS and High transition risk, so that I can focus enhanced due diligence.
- Given the Priority Review List, when I filter to "Priority for ESG review", then 13 borrowers appear with total green exposure of about GBP 837.0m.
- Given the list, then each row shows GDS, risk category, green exposure, rate, discount basis points and annualised discount value.
- Given any row, then it is labelled a screening flag and never "greenwasher".

## US4. Drill-through on a company
As a **Credit Risk Manager**, I want to drill through to one company, so that I can see its GDS in both years, its loans and which banks lend to it.
- Given a company on the priority list, when I drill through, then the page shows only that company's loans.
- Given a company with two years of scores, then both GDS values and the change are shown.
- Given a company with one year of scores (for example SBI), then the trend shows one point and no change.

## US5. Concentration
As a **Credit Risk Manager**, I want top-five borrower concentration in green lending by bank, so that I can see dependence on a few names.
- Given the Bank Comparison page, then concentration shows Bank A 19.04%, Bank B 24.40%, Bank C 23.83%.

## US6. Policy simulation
As a **Green Finance Product Owner**, I want to set a GDS threshold and see the loans and discount affected, so that I can judge a pricing policy before adopting it.
- Given the Policy Simulator at threshold 2.0, then it shows 9 borrowers, 45 loans, GBP 447,490,000 exposure and GBP 939,130 discount removed.
- Given I move the threshold to 3.0, then it shows 4 borrowers and GBP 511,490 removed.
- Given any threshold, then removed plus remaining discount equals GBP 11,668,240.
- Given the page, then a note states the scenario is hypothetical and static.

## US7. Responsible interpretation
As a **Compliance Officer**, I want clear limitations on every page, so that no one reads the dashboard as evidence of real-bank behaviour or of proven greenwashing.
- Given any page, then the synthetic-data banner and footer note are visible.
- Given the transition-risk visuals, then a note says the classification is simplified and researcher-defined.
