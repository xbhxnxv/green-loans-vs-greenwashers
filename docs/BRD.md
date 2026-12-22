# Business Requirements Document

**Project:** Green Loans vs Greenwashers: ESG misrepresentation risk in green banking portfolios
**Prepared from the perspective of:** a bank's ESG Risk Management department (hypothetical)
**Version:** 1.0 | **Status:** analytical demonstration, not a regulatory model

> Data disclosure: company-level scores come from the author's dissertation (NIFTY 100 sample, SEBI BRSR disclosures, FY2022-23 and FY2023-24). The banks and loans are entirely synthetic.

## 1. Project background
Banks price and report green loans on the basis that the funded activity or borrower is environmentally sound. Supervisors and investors increasingly ask whether borrowers' sustainability disclosures match their operations. A dissertation developed a Greenwashing Divergence Score (GDS) that compares how positive a company's BRSR disclosure sounds with how well it performs operationally. This project applies that score to a hypothetical green loan book.

## 2. Business problem
ESG Risk has no structured way to see how much green lending and preferential pricing sits with borrowers whose disclosures look stronger than their operations, or with sectors facing high climate transition risk.

## 3. Business objectives
1. Show green and total credit exposure by bank.
2. Show green exposure to borrowers with a high GDS and to high transition-risk sectors.
3. Produce a ranked screening list of borrowers for ESG review.
4. Quantify the modelled discount attached to flagged borrowers.
5. Let managers test pricing-policy thresholds before adopting one.

## 4. Stakeholders
| Stakeholder | Interest |
|---|---|
| Head of ESG Risk | Overall exposure and priorities |
| ESG Risk Analyst | Borrower-level screening and drill-down |
| Credit Risk Manager | Concentration and rating context |
| Green Finance Product Owner | Pricing and eligibility of green loans |
| Senior Management / Risk Committee | Policy decisions |
| Compliance | Defensible wording, no unsupported claims |

## 5. Current-state problem
Green exposure is reported as one number. Borrower sustainability evidence is not linked to loan data. Transition risk is not shown alongside it. Pricing concessions are not reviewed against borrower-level evidence.

## 6. Proposed solution
A PostgreSQL database and SQL analysis layer feeding a six-page Power BI dashboard: Executive Overview, Bank Comparison, Sector and Transition Risk, Priority Review List, Company Drill-through and Policy Simulator.

## 7. Scope
Three fictional banks; 1,500 synthetic loans (GBP); 99 real companies with FY2022-23 and FY2023-24 GDS; a researcher-defined transition-risk classification; exposure, weighted GDS, concentration, discount and policy measures; documentation and a reproducible Python generator (seed 42).

## 8. Out-of-scope items
Real bank data; causal claims; machine-learning prediction of greenwashing; credit-risk capital models (PD, LGD); regulatory reporting; real-time data; changing the dissertation's scores.

## 9. Functional requirements
| ID | Requirement |
|---|---|
| FR1 | Show total, green and non-green exposure and green share, by bank. |
| FR2 | Show exposure-weighted GDS for all, green and non-green loans. |
| FR3 | Identify top-decile and top-quartile GDS borrowers and their green exposure. |
| FR4 | Show green exposure by High / Medium / Low transition risk and by sector. |
| FR5 | List priority borrowers (top-quartile GDS and High risk) with exposure, rate and discount. |
| FR6 | Show each company's GDS for both years and the change. |
| FR7 | Show top-five borrower concentration by bank. |
| FR8 | Show modelled discount value and discount attached to flagged borrowers. |
| FR9 | Simulate withdrawing the discount above a chosen GDS threshold. |
| FR10 | Filter by bank, sector, transition risk and (for scores) fiscal year. |
| FR11 | Display the synthetic-data banner on every page. |

## 10. Non-functional requirements
Reproducible from the repository with the fixed seed. All figures reconcile between Python, SQL and Power BI. Dashboard pages open without delay on a standard laptop (1,500 loans). Wording must not call any company a confirmed greenwasher. Plain-language labels for non-technical users.

## 11. Data requirements
Real: `companies`, `gds_scores` (193 company-years), market capitalisation as a size proxy. Researcher-defined: `sector_transition_risk`. Synthetic: `banks` (3) and `loans` (1,500). Each loan joins one company and one bank; each loan is scored with the borrower's FY2023-24 GDS so exposure is never double counted.

## 12. Reporting requirements
Six dashboard pages; reference table of validated figures; written findings and recommendations; a five-to-six-slide summary deck.

## 13. Assumptions
Green discounts of 10 to 40 basis points are hypothetical. The reference rate is a fixed 4.50%. A borrower's FY2023-24 GDS is used for all of its loans. Company size is approximated by market capitalisation.

## 14. Constraints
Two years of GDS only. GDS is relative within each year. One analyst working alone. Free tools only (PostgreSQL, Python, Power BI Desktop).

## 15. Risks
| Risk | Mitigation |
|---|---|
| Synthetic results read as real | Banner on every page; disclosures in README and deck |
| GDS read as proof of greenwashing | "Screening flag" wording; limitations text |
| Double counting from joins | One GDS year per loan; test in checklist |
| DAX disagrees with SQL | Reconciliation against `11_dashboard_reference_values.csv` |
| Transition classification challenged | Labelled as simplified and researcher-defined |

## 16. Acceptance criteria
1. All data-quality checks pass (33 PASS, 3 INFO).
2. Python and SQL results match (148 of 148).
3. Every dashboard figure matches the reference table.
4. Total exposure is unchanged by the fiscal-year slicer.
5. Policy simulation at threshold 2.0 shows 9 borrowers, 45 loans, GBP 447.49m exposure and GBP 939,130 discount removed.
6. Disclosures appear in the README and the banner on every page.
7. No finding is stated that is not supported by a validated result.
