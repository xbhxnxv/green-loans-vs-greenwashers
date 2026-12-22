# DAX measures: purpose, formula, explanation, filter context, errors, validation

> Note: the finished dashboard divides every £ measure by 1,000,000 and formats it as £m (UK grouping). The expressions below are the full-pound versions; values in the validation notes are in £.

Naming convention: measures live in a table called `_Measures`, are named in plain words with Title Case, carry a unit in the name only when two versions exist (for example `(Green)`, `(Policy)`), and are formatted as shown. Columns are `table[column]` in lowercase; measures are written in `[square brackets]`.

**Filter context in one paragraph.** Every number in a visual is calculated inside a *filter context*: the slicers, the visual's axis/legend fields and any page or visual filters decide which rows of the fact table are visible to the measure. `CALCULATE` changes that context for one measure. Relationships pass filters from the dimension (one side) to the fact table (many side), never the other way in this model.

**Validation.** Each measure is checked against `sql_outputs/11_dashboard_reference_values.csv` (and the Phase 4 SQL outputs). Put the measure in a card, select the bank, and compare. See `docs/powerbi_validation_checklist.md`.

> The twelve measures requested in the brief are: Total Exposure, Green Exposure, Non-Green Exposure, Green Portfolio Percentage, Exposure-Weighted GDS, High-Risk Green Exposure, Top-Decile GDS Exposure, High Transition-Risk Exposure, Discount Value at Risk, Top Five Borrower Concentration, Number of High-Risk Borrowers, and Affected Exposure Under Policy Simulation. The rest are supporting measures they rely on.

## 1. Total Exposure

**Purpose.** Total amount lent (credit exposure) in whatever slice is selected.

```dax
Total Exposure =
    SUM ( fact_loans[loan_amount_gbp] )
```

Format: `£#,0`

**What each part does**
- SUM adds up the loan_amount_gbp column of the fact table.
- No filter is written inside it, so the result changes only with slicers and visual axes.

**Filter context.** Select Bank A and it sums Bank A's loans only. Put sector on a chart axis and each bar is that sector's loans. It cannot be affected by the fiscal-year slicer because dim_year is not connected to fact_loans.

**Common errors.** Summing a column from a table joined many-to-many; adding GDS-year rows into the fact table (would double it). Our model avoids both.

**Validate against SQL.** All banks must equal £14,353,590,000. Reference measure: 'Total Exposure'.

## 2. Green Exposure

**Purpose.** Amount lent on loans carrying a green label.

```dax
Green Exposure =
    CALCULATE ( [Total Exposure], fact_loans[loan_type] = "Green" )
```

Format: `£#,0`

**What each part does**
- CALCULATE re-runs [Total Exposure] after changing the filter.
- fact_loans[loan_type] = "Green" adds the condition "green loans only".

**Filter context.** The green condition is added on top of the existing slicers (bank, sector and so on). If a visual already splits by loan_type, the CALCULATE filter overrides that split for this measure.

**Common errors.** Using the Boolean/flag column in a plain SUM; forgetting that a visual with loan_type on its axis will show green values in the non-green row too.

**Validate against SQL.** £4,717,470,000 (All banks). Reference: 'Green Exposure'.

## 3. Non-Green Exposure

**Purpose.** Amount lent on loans without a green label.

```dax
Non-Green Exposure =
    CALCULATE ( [Total Exposure], fact_loans[loan_type] = "Non-green" )
```

Format: `£#,0`

**What each part does**
- Same pattern as Green Exposure with the opposite condition.

**Filter context.** Add on top of existing slicers.

**Common errors.** Computing it as Total minus Green is fine, but a hard-coded subtraction breaks if a third loan type is ever added.

**Validate against SQL.** £9,636,120,000. Reference: 'Non-Green Exposure'.

## 4. Green Portfolio Percentage

**Purpose.** Share of the lending that is green-labelled.

```dax
Green Portfolio Percentage =
    DIVIDE ( [Green Exposure], [Total Exposure] )
```

Format: `0.0%`

**What each part does**
- DIVIDE returns blank instead of an error when the denominator is zero (safe division).

**Filter context.** Both parts are evaluated in the same context, so for Bank B it is Bank B's green divided by Bank B's total.

**Common errors.** Averaging percentages across banks instead of dividing totals (gives the wrong answer). Always divide the sums.

**Validate against SQL.** 32.87% (All banks); Bank A 35.06%, Bank B 29.34%, Bank C 32.44%. Reference: 'Green Portfolio Percentage' (shown as a number like 32.87).

## 5. Exposure-Weighted GDS

**Purpose.** Average GDS of the borrowers, weighting each by how much was lent to them. Larger loans count more.

```dax
Exposure-Weighted GDS =
    DIVIDE ( SUMX ( fact_loans, fact_loans[loan_amount_gbp] * RELATED ( dim_company[gds_fy2023_24] ) ), [Total Exposure] )
```

Format: `0.00`

**What each part does**
- SUMX goes through the fact table one loan at a time (row context) and adds loan amount x GDS.
- RELATED looks up that loan's borrower in dim_company (the 'one' side) and returns its FY2023-24 GDS.
- Dividing by Total Exposure turns the weighted sum into a weighted average.

**Filter context.** SUMX respects slicers, so the result is for the selected banks, sectors and so on. Because each loan looks up ONE GDS value, nothing is double counted.

**Common errors.** AVERAGE(gds) gives an unweighted average. Joining loans to the two-row company-year table would count loans twice.

**Validate against SQL.** All banks -0.02. Reference: 'Exposure-Weighted GDS'. Green: use the next measure.

## 6. Exposure-Weighted GDS (Green)

**Purpose.** Weighted GDS of the green portfolio only (the Q2 comparison).

```dax
Exposure-Weighted GDS (Green) =
    CALCULATE ( [Exposure-Weighted GDS], fact_loans[loan_type] = "Green" )
```

Format: `0.00`

**What each part does**
- CALCULATE restricts the measure above to green loans.

**Filter context.** Because the denominator is also inside the measure, the green weights are re-based to green exposure only.

**Common errors.** Dividing a green numerator by total exposure.

**Validate against SQL.** All banks -0.05; Bank A 0.11, B -0.41, C 0.00. Reference: 'Exposure-Weighted GDS (Green)'.

## 7. Exposure-Weighted GDS (Non-Green)

**Purpose.** Weighted GDS of the non-green portfolio (the comparison partner).

```dax
Exposure-Weighted GDS (Non-Green) =
    CALCULATE ( [Exposure-Weighted GDS], fact_loans[loan_type] = "Non-green" )
```

Format: `0.00`

**What each part does**
- Same pattern as the green version.

**Filter context.** As above.

**Common errors.** As above.

**Validate against SQL.** All banks about -0.005. Reference: 'Exposure-Weighted GDS (Non-Green)'.

## 8. High-Risk Green Exposure

**Purpose.** Green exposure to borrowers in the top quartile of GDS (the broader 'high GDS' screen). It is a screening flag, not proof of greenwashing.

```dax
High-Risk Green Exposure =
    CALCULATE ( [Green Exposure], dim_company[top_quartile_flag] = 1 )
```

Format: `£#,0`

**What each part does**
- top_quartile_flag = 1 means the company is in the top 24 of 99 by FY2023-24 GDS.
- The filter on dim_company flows down to fact_loans through the relationship.

**Filter context.** Filters on dim_company reach the fact table because the relationship runs from dim_company (one) to fact_loans (many).

**Common errors.** Writing the filter on a fact_loans column that does not exist; using a text flag and mistyping the value.

**Validate against SQL.** £1,206,550,000. Reference: 'High-Risk Green Exposure (Top Quartile GDS)'.

## 9. Top-Decile GDS Exposure

**Purpose.** Green exposure to the 9 borrowers in the top GDS decile (highest GDS). Name follows the project brief; it is a screening exposure, not a confirmed misstatement.

```dax
Top-Decile GDS Exposure =
    CALCULATE ( [Green Exposure], dim_company[top_decile_flag] = 1 )
```

Format: `£#,0`

**What each part does**
- top_decile_flag = 1 for decile 10 (NTILE with 10 = highest GDS).

**Filter context.** As for High-Risk Green Exposure.

**Common errors.** Confusing decile 1 and decile 10: here 10 is the highest GDS.

**Validate against SQL.** £447,490,000 (Bank A 295.96m, B 69.51m, C 82.02m). Equals SQL 04a. Reference: 'Top-Decile GDS Exposure'.

## 10. High Transition-Risk Exposure

**Purpose.** All lending (green and non-green) to borrowers in High transition-risk sectors (researcher classification).

```dax
High Transition-Risk Exposure =
    CALCULATE ( [Total Exposure], dim_company[high_transition_flag] = 1 )
```

Format: `£#,0`

**What each part does**
- high_transition_flag is 1 when the borrower's transition_risk is 'High'.

**Filter context.** Works with the transition-risk slicer: if 'Low' is selected the result is blank, because the two filters contradict each other.

**Common errors.** Expecting a number when the slicer is set to Low or Medium.

**Validate against SQL.** £4,018,380,000. Reference: 'High Transition-Risk Exposure'. The green-only version is next.

## 11. High Transition-Risk Green Exposure

**Purpose.** Green exposure in High transition-risk sectors (SQL Q5 'High' row).

```dax
High Transition-Risk Green Exposure =
    CALCULATE ( [Green Exposure], dim_company[high_transition_flag] = 1 )
```

Format: `£#,0`

**What each part does**
- Same pattern with the green measure.

**Filter context.** As above.

**Common errors.** As above.

**Validate against SQL.** £1,464,520,000 = SQL 05a High. Reference: 'High Transition-Risk Green Exposure'.

## 12. Total Green Discount Value

**Purpose.** Modelled annual interest concession given through green discounts = loan amount x discount bps / 10,000 (calculated per loan in SQL). It is NOT a loss.

```dax
Total Green Discount Value =
    SUM ( fact_loans[annual_discount_value_gbp] )
```

Format: `£#,0`

**What each part does**
- Non-green loans have 0 discount, so the sum covers only green loans automatically.
- Summing per-loan values is correct. Averaging bps and multiplying by total exposure would be wrong.

**Filter context.** Follows all slicers.

**Common errors.** Multiplying total exposure by an average bps. Describing the result as a loss.

**Validate against SQL.** £11,668,240. Reference: 'Total Green Discount Value'.

## 13. Discount Value at Risk

**Purpose.** Modelled annual discount value linked to top-decile GDS borrowers. 'At risk' means 'linked to a flagged borrower', not 'lost'.

```dax
Discount Value at Risk =
    CALCULATE ( [Total Green Discount Value], dim_company[top_decile_flag] = 1 )
```

Format: `£#,0`

**What each part does**
- Same flag filter as Top-Decile GDS Exposure, applied to the discount value.

**Filter context.** As above.

**Common errors.** Labelling it a financial loss. It is a pricing concession.

**Validate against SQL.** £939,130. Reference: 'Discount Value at Risk'.

## 14. Discount Value - High Transition Risk

**Purpose.** Discount value linked to High transition-risk borrowers (SQL Q9 second metric).

```dax
Discount Value - High Transition Risk =
    CALCULATE ( [Total Green Discount Value], dim_company[high_transition_flag] = 1 )
```

Format: `£#,0`

**What each part does**
- Flag filter on the transition dimension.

**Filter context.** As above.

**Common errors.** As above.

**Validate against SQL.** £3,473,220. Reference: 'Discount Value - High Transition Risk'.

## 15. Discount Value - Both Flags

**Purpose.** Discount value linked to borrowers that are top-decile GDS AND High transition risk.

```dax
Discount Value - Both Flags =
    CALCULATE ( [Total Green Discount Value], dim_company[top_decile_flag] = 1, dim_company[high_transition_flag] = 1 )
```

Format: `£#,0`

**What each part does**
- Two filters in one CALCULATE are combined with AND.

**Filter context.** As above.

**Common errors.** Using two separate CALCULATEs nested incorrectly; one CALCULATE with both filters is clearest.

**Validate against SQL.** £791,935. Reference: 'Discount Value - Both Flags'.

## 16. Top Five Green Borrowers Exposure

**Purpose.** Green exposure to the five largest green borrowers in the current slice.

```dax
Top Five Green Borrowers Exposure =
    SUMX ( TOPN ( 5, VALUES ( dim_company[company_id] ), [Green Exposure], DESC ), [Green Exposure] )
```

Format: `£#,0`

**What each part does**
- VALUES(dim_company[company_id]) is the list of borrowers.
- TOPN keeps the 5 with the highest [Green Exposure] in the current context (for example inside the selected bank).
- SUMX adds their exposures.

**Filter context.** Select Bank A and the five largest are chosen from Bank A's green loans. With no bank selected they are chosen across all banks (not the sum of each bank's top five).

**Common errors.** Using RANKX in a visual that hides rows; ties at rank 5 could add a sixth borrower (none occur here).

**Validate against SQL.** Bank A £506.93m, Bank B £317.78m, Bank C £179.49m.

## 17. Top Five Borrower Concentration

**Purpose.** Share of the green book held by the five largest green borrowers.

```dax
Top Five Borrower Concentration =
    DIVIDE ( [Top Five Green Borrowers Exposure], [Green Exposure] )
```

Format: `0.0%`

**What each part does**
- Numerator from the measure above; denominator is Green Exposure in the same context.

**Filter context.** Per bank in a table or bar chart, it is each bank's own top five over its own green book.

**Common errors.** Computing the top five over all banks and dividing by a single bank's total.

**Validate against SQL.** Bank A 19.04%, B 24.40%, C 23.83%, All banks 15.86%. Reference: 'Top Five Borrower Concentration'.

## 18. Number of High-Risk Borrowers

**Purpose.** Number of borrowers with green loans that are in the top GDS quartile AND in a High transition-risk sector (the priority review list).

```dax
Number of High-Risk Borrowers =
    CALCULATE ( DISTINCTCOUNT ( fact_loans[company_id] ), fact_loans[loan_type] = "Green", dim_company[top_quartile_flag] = 1, dim_company[high_transition_flag] = 1 )
```

Format: `#,0`

**What each part does**
- DISTINCTCOUNT counts each borrower once however many loans it has.
- Three conditions are combined with AND.

**Filter context.** Respects bank and sector slicers. A bank slicer counts only borrowers with green loans at that bank.

**Common errors.** COUNTROWS would count loans, not borrowers.

**Validate against SQL.** 13 (All banks); 11 at each bank. Reference: 'Number of High-Risk Borrowers'.

## 19. Affected Borrowers (Policy)

**Purpose.** Borrowers that would lose the green discount if the threshold rule applied (GDS strictly above the threshold).

```dax
Affected Borrowers (Policy) =
    CALCULATE ( DISTINCTCOUNT ( fact_loans[company_id] ), fact_loans[loan_type] = "Green", FILTER ( fact_loans, RELATED ( dim_company[gds_fy2023_24] ) > [GDS Threshold Value] ) )
```

Format: `#,0`

**What each part does**
- [GDS Threshold Value] is created by the What-if parameter and returns the slicer value.
- FILTER walks the fact table and keeps loans whose borrower's GDS is above the threshold.

**Filter context.** Moves when the threshold slicer moves and respects the bank slicer. The threshold slicer is not connected to any table, so it never filters data; it only supplies a number.

**Common errors.** Using >= instead of > (a borrower exactly at the threshold). Our SQL uses strictly greater than.

**Validate against SQL.** Threshold 2.0 -> 9 borrowers (All banks). Reference: 'Policy at 2.0: Affected Borrowers'.

## 20. Affected Loans (Policy)

**Purpose.** Number of green loans that would lose the discount.

```dax
Affected Loans (Policy) =
    CALCULATE ( COUNTROWS ( fact_loans ), fact_loans[loan_type] = "Green", FILTER ( fact_loans, RELATED ( dim_company[gds_fy2023_24] ) > [GDS Threshold Value] ) )
```

Format: `#,0`

**What each part does**
- COUNTROWS counts loans left after the two conditions.

**Filter context.** As above.

**Common errors.** As above.

**Validate against SQL.** Threshold 2.0 -> 45 loans. Reference: 'Policy at 2.0: Affected Loans'.

## 21. Affected Exposure Under Policy Simulation

**Purpose.** Green exposure whose discount would be removed under the hypothetical policy. The loans stay; only the concession changes.

```dax
Affected Exposure Under Policy Simulation =
    CALCULATE ( [Green Exposure], FILTER ( fact_loans, RELATED ( dim_company[gds_fy2023_24] ) > [GDS Threshold Value] ) )
```

Format: `£#,0`

**What each part does**
- Green Exposure supplies the green condition.
- The FILTER adds the GDS condition using the selected threshold.

**Filter context.** Responds to the threshold slicer and to bank/sector slicers.

**Common errors.** Reading it as exposure that is cancelled or lost. It is exposure that loses a discount.

**Validate against SQL.** Threshold 2.0 -> £447,490,000 (equals the top-decile figure because exactly 9 companies are above 2.0). Reference: 'Policy at 2.0: Affected Exposure'.

## 22. Discount Value Removed (Policy)

**Purpose.** Annual discount value that would be removed under the policy.

```dax
Discount Value Removed (Policy) =
    CALCULATE ( [Total Green Discount Value], FILTER ( fact_loans, RELATED ( dim_company[gds_fy2023_24] ) > [GDS Threshold Value] ) )
```

Format: `£#,0`

**What each part does**
- Same FILTER, applied to the discount value.

**Filter context.** As above.

**Common errors.** As above.

**Validate against SQL.** Threshold 2.0 -> £939,130. Reference: 'Policy at 2.0: Discount Removed'.

## 23. Remaining Eligible Discount (Policy)

**Purpose.** Annual discount value left after the policy.

```dax
Remaining Eligible Discount (Policy) =
    [Total Green Discount Value] - [Discount Value Removed (Policy)]
```

Format: `£#,0`

**What each part does**
- Simple subtraction of two measures.

**Filter context.** As above.

**Common errors.** Subtracting inside a visual instead of in a measure.

**Validate against SQL.** Threshold 2.0 -> £10,729,110. Reference: 'Policy at 2.0: Remaining Discount'.

## 24. Affected Exposure @ Table Threshold

**Purpose.** Same as the policy exposure but takes the threshold from each ROW of a small comparison table (1.0, 1.5, 2.0, 3.0) so several thresholds appear side by side.

```dax
Affected Exposure @ Table Threshold =
    VAR t = SELECTEDVALUE ( policy_thresholds[Threshold] )
    RETURN
    CALCULATE ( [Green Exposure], FILTER ( fact_loans, RELATED ( dim_company[gds_fy2023_24] ) > t ) )
```

Format: `£#,0`

**What each part does**
- policy_thresholds is a disconnected table: no relationship, so it does not filter anything.
- SELECTEDVALUE reads the threshold on the current table row.

**Filter context.** In a matrix with Threshold on rows, every row evaluates with its own t.

**Common errors.** Connecting policy_thresholds to a real table, which would filter data.

**Validate against SQL.** Compare with sql_outputs/10_policy_simulation.csv (All banks rows).

## 25. Discount Removed @ Table Threshold

**Purpose.** Discount value removed at each table threshold.

```dax
Discount Removed @ Table Threshold =
    VAR t = SELECTEDVALUE ( policy_thresholds[Threshold] )
    RETURN
    CALCULATE ( [Total Green Discount Value], FILTER ( fact_loans, RELATED ( dim_company[gds_fy2023_24] ) > t ) )
```

Format: `£#,0`

**What each part does**
- Same pattern.

**Filter context.** As above.

**Common errors.** As above.

**Validate against SQL.** Compare with sql_outputs/10_policy_simulation.csv.

## 26. Top-Decile Share of Green Exposure

**Purpose.** Top-decile green exposure as a share of the green book (the 'Percentage of green portfolio' in SQL Q4).

```dax
Top-Decile Share of Green Exposure =
    DIVIDE ( [Top-Decile GDS Exposure], [Green Exposure] )
```

Format: `0.0%`

**What each part does**
- Ratio of two measures in the same context.

**Filter context.** Per bank it is that bank's share.

**Common errors.** Averaging bank percentages.

**Validate against SQL.** 9.49% (All banks); Bank A 11.12%, B 5.34%, C 10.89% (SQL 04a).

## 27. High Transition-Risk Share of Green Exposure

**Purpose.** Share of the green book in High transition-risk sectors.

```dax
High Transition-Risk Share of Green Exposure =
    DIVIDE ( [High Transition-Risk Green Exposure], [Green Exposure] )
```

Format: `0.0%`

**What each part does**
- Ratio of two measures.

**Filter context.** Per bank it is that bank's share.

**Common errors.** As above.

**Validate against SQL.** 31.04% (All banks); Bank A 34.93%, B 22.25%, C 32.50% (SQL 05a, 05b).

## 28. Share of Green Exposure

**Purpose.** Each row or bar's share of the green exposure currently selected by the slicers.

```dax
Share of Green Exposure =
    DIVIDE ( [Green Exposure], CALCULATE ( [Green Exposure], ALLSELECTED () ) )
```

Format: `0.0%`

**What each part does**
- ALLSELECTED() removes the visual's own grouping (rows/axis) but keeps the slicer choices, so the denominator is the slicer-selected green total.

**Filter context.** With no slicers, rows add up to 100%. With a bank selected they add to 100% of that bank.

**Common errors.** Using ALL() instead of ALLSELECTED(), which ignores the slicers and makes shares not add up to 100% for a selected bank.

**Validate against SQL.** 05a shares: High 31.04%, Medium 20.47%, Low 48.48% when grouped by transition risk.

## 29. Green Interest Rate

**Purpose.** Exposure-weighted final interest rate (after discount) on green loans.

```dax
Green Interest Rate =
    CALCULATE ( [Exposure-Weighted Interest Rate], fact_loans[loan_type] = "Green" )
```

Format: `0.00`

**What each part does**
- Restricts the weighted-rate measure to green loans.

**Filter context.** Follows slicers.

**Common errors.** Using base rate by mistake.

**Validate against SQL.** Compare with a pandas check if wanted.

## 30. Companies Count

**Purpose.** Number of companies with a GDS score in the selected fiscal year(s). Used for the GDS distribution chart.

```dax
Companies Count =
    DISTINCTCOUNT ( gds_company_year[company_id] )
```

Format: `#,0`

**What each part does**
- Counts companies in the yearly score table.

**Filter context.** Reacts to the fiscal-year slicer: FY2022-23 gives 94, FY2023-24 gives 99.

**Common errors.** Reading it as a count of borrowers with loans.

**Validate against SQL.** 94 and 99.

## 31. GDS Flag Color

**Purpose.** Returns a colour code used for conditional formatting: pale red for top-quartile GDS.

```dax
GDS Flag Color =
    IF ( MAX ( dim_company[top_quartile_flag] ) = 1, "#F4C7C3", "#FFFFFF" )
```

Format: `text`

**What each part does**
- Formatting measure; returns text.

**Filter context.** Evaluated per table row.

**Common errors.** Forgetting to choose 'Field value' as the format style.

**Validate against SQL.** Visual check on page 4.

## 32. Risk Color

**Purpose.** Colour code for the transition-risk column (High red, Medium amber, Low green tint).

```dax
Risk Color =
    SWITCH ( MAX ( dim_company[transition_risk] ), "High", "#F4C7C3", "Medium", "#FCE8B2", "Low", "#D5EBDD", "#FFFFFF" )
```

Format: `text`

**What each part does**
- SWITCH picks the colour for the row's risk level.

**Filter context.** Per row.

**Common errors.** As above.

**Validate against SQL.** Visual check on page 4.

## 33. Priority Color

**Purpose.** Stronger red for borrowers meeting both screening conditions.

```dax
Priority Color =
    IF ( MAX ( dim_company[top_quartile_flag] ) = 1 && MAX ( dim_company[high_transition_flag] ) = 1, "#E6A19B", "#FFFFFF" )
```

Format: `text`

**What each part does**
- Combines two flags with AND.

**Filter context.** Per row.

**Common errors.** As above.

**Validate against SQL.** Visual check on page 4.

## 34. Number of Loans

**Purpose.** Count of loans in the slice.

```dax
Number of Loans =
    COUNTROWS ( fact_loans )
```

Format: `#,0`

**What each part does**
- COUNTROWS counts rows of the fact table.

**Filter context.** Follows all slicers.

**Common errors.** Counting loan_id with COUNT is equivalent here.

**Validate against SQL.** 1,500 (All banks).

## 35. Number of Green Loans

**Purpose.** Count of green loans.

```dax
Number of Green Loans =
    CALCULATE ( COUNTROWS ( fact_loans ), fact_loans[loan_type] = "Green" )
```

Format: `#,0`

**What each part does**
- Green filter on COUNTROWS.

**Filter context.** Follows all slicers.

**Common errors.** None specific.

**Validate against SQL.** 506 (All banks).

## 36. Exposure-Weighted Interest Rate

**Purpose.** Average interest rate weighted by loan size.

```dax
Exposure-Weighted Interest Rate =
    DIVIDE ( SUMX ( fact_loans, fact_loans[loan_amount_gbp] * fact_loans[interest_rate_pct] ), [Total Exposure] )
```

Format: `0.00`

**What each part does**
- SUMX multiplies each loan's amount by its final rate.

**Filter context.** Follows all slicers.

**Common errors.** A simple average ignores loan size.

**Validate against SQL.** Compare with python check if wanted.

## 37. Average Green Discount (bps)

**Purpose.** Average discount in basis points on green loans (loan-count average).

```dax
Average Green Discount (bps) =
    CALCULATE ( AVERAGE ( fact_loans[green_discount_bps] ), fact_loans[loan_type] = "Green" )
```

Format: `0.0`

**What each part does**
- AVERAGE of a column filtered to green loans.

**Filter context.** Follows all slicers.

**Common errors.** Averaging across all loans includes zeros.

**Validate against SQL.** 25.2 bps (All banks).

## 38. GDS Movement

**Purpose.** FY2023-24 GDS minus FY2022-23 GDS for the single company selected (drill-through page).

```dax
GDS Movement =
    MAX ( dim_company[gds_change] )
```

Format: `0.00`

**What each part does**
- With one company in context MAX simply returns its value.

**Filter context.** Meaningful only when one company is selected.

**Common errors.** Showing it for many companies (MAX is not an average).

**Validate against SQL.** Compare with SQL 07a gds_change.

## 39. Average GDS

**Purpose.** Average GDS of the selected company-years (use with the year axis on the trend chart).

```dax
Average GDS =
    AVERAGE ( gds_company_year[gds] )
```

Format: `0.00`

**What each part does**
- Averages the yearly score table, which has one row per company per year.

**Filter context.** Reacts to the fiscal-year slicer (dim_year to gds_company_year).

**Common errors.** Mixing its result with exposure measures; the two tables are not linked to each other except through the company.

**Validate against SQL.** Check against gds_scores.csv.
