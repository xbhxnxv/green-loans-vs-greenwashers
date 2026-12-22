# Dashboard build guide (Power BI Desktop, click by click)

Time: about 3 to 5 hours the first time. Work in order. Do not skip the checks: after the model and measures, compare numbers with `docs/powerbi_validation_checklist.md` before building visuals.

**Data status to keep visible on every page:** loans and banks are SYNTHETIC; GDS scores are REAL (dissertation); transition risk is a simplified researcher classification. GDS is a screening signal, not proof of greenwashing.

---
## Part 1. Set up the file

1. Open Power BI Desktop > **Blank report**. **File > Save as** `dashboard.pbix` in `<project folder>\powerbi\`.
2. **File > Options and settings > Options > Current File > Data Load**: untick **Auto date/time**. OK.
3. **View > Themes > Browse for themes** > pick `powerbi\theme_green_loans.json`.
4. **Home > Transform data** opens the Power Query Editor window. In it, **Home > Manage Parameters > New Parameter**: Name `DataFolder`, Type Text, Current Value `<project folder>\powerbi\data\` (keep the final backslash and leave nothing empty). OK. Then, for each table, **Home > New Source > Blank Query**. In this version the code box opens straight away: paste that table's script from `powerbi/power_query_m.md` and click **Next**. Rename each query to its table name (`fact_loans`, `dim_company`, `dim_bank`, `dim_sector`, `dim_transition_risk`, `dim_year`, `gds_company_year`) in the Name box under Query Settings. **Close & Apply**.
5. Open **Model view** and create the six relationships in `powerbi/data_model.md` (drag many side to one side; check each says Many to one, Single). Make sure no other relationship exists (delete any auto-created extras).
6. Set **Sort by column** (select the column in Data view > Column tools > Sort by column): `dim_transition_risk[transition_risk]` by `risk_order`; `dim_year[year_label]` by `year_order`.
7. Create the measure table: **Home > Enter data**, one column named `x`, table name `_Measures`, Load. Later hide column `x`.
8. Create two helper items:
   - **Modeling > New parameter > Numeric range**: Name `GDS Threshold`, minimum 0, maximum 5, increment 0.1, default 2, **Add slicer to this page** ticked. Power BI creates a table `GDS Threshold` and the measure `[GDS Threshold Value]`.
   - **Home > Enter data**: one column named `Threshold` with values 1, 1.5, 2, 3. Table name `policy_thresholds`. Load. (Disconnected: do not relate it to anything.)
9. Create all measures: Model view or Report view > select `_Measures` > **Home > New measure** > paste each one from `powerbi/dax_measures.dax` (one at a time) and set the format from the comment above it (Measure tools > Format).
10. Hide helper columns as listed in `data_model.md`.
11. Do the checks in `docs/powerbi_validation_checklist.md` sections A and B now. Fix before continuing.

---
## Part 2. Common building blocks (use on every page)

- **Canvas:** View > Page view > Fit to page; Format page > Canvas settings: 16:9 (1280 x 720).
- **Banner (every page):** Insert > Text box at the very top, full width, height 40. Text exactly: **Illustrative synthetic banking loan book. Company ESG scores are sourced from the original dissertation research.** Bold, 14 pt, dark text, fill amber `#FFF4D6`, border amber `#E8A317`. Copy and paste it onto each page (same position).
- **Footer (every page):** small text 9 pt grey: *GDS is a screening signal, not proof of greenwashing. Transition-risk categories are simplified researcher-defined classifications, not an official taxonomy. Discount values are modelled annual pricing concessions, not losses.*
- **Cards:** use the **Card** visual, field = one measure, Format > Category label on, Callout value 24 pt. Add a short title.
- **Slicers:** Insert > Slicer. Style Tile/Dropdown. Bank = `dim_bank[bank_name]`; Sector = `dim_sector[sector]`; Transition risk = `dim_transition_risk[transition_risk]`; Fiscal year = `dim_year[year_label]`.
- **Sync slicers:** View > **Sync slicers**. For Bank, Sector and Transition risk: tick Sync and Visible on pages 1, 2, 3, 4 and 6. For Fiscal year: pages 3 and 5 only (it filters GDS scores, never loan exposure; see `data_model.md`).
- **Avoid misleading comparisons:** Format > Edit interactions so slicers use **Filter**, not Highlight. Do not put `loan_type` on an axis next to the measures `Green Exposure` or `Non-Green Exposure` (they override it); use `Total Exposure` when `loan_type` is on the axis or legend.
- **Number formats:** £ for exposure, 0.00 for GDS, 0.0% for shares.
- **Titles:** every visual gets a plain-English title that says what it shows and the data type, for example "Exposure by bank (synthetic loans)".

---
## Page 1: Executive Overview
Purpose: a 30-second picture for senior management.

Layout (1280 x 720): banner (top), six KPI cards (row under it), four visuals in a 2 x 2 grid, footer.

| Visual | Type | Fields |
|---|---|---|
| KPI 1 | Card | Total Exposure |
| KPI 2 | Card | Green Exposure |
| KPI 3 | Card | Green Portfolio Percentage |
| KPI 4 | Card | Exposure-Weighted GDS (add subtitle "higher = tone ahead of performance") |
| KPI 5 | Card | High Transition-Risk Exposure |
| KPI 6 | Card | Discount Value at Risk (subtitle "modelled annual discount, not a loss") |
| Green vs non-green exposure | Donut | Legend `fact_loans[loan_type]`, Values **Total Exposure** |
| Exposure by bank | Stacked bar | Y `dim_bank[bank_name]`, X Green Exposure + Non-Green Exposure |
| Exposure by transition-risk category | Clustered column | X `dim_transition_risk[transition_risk]`, Y Green Exposure + Non-Green Exposure (colour Green = dark green, Non-green = grey) |
| High-GDS borrower exposure | Bar | Y `dim_company[company_name]`, X Green Exposure, **visual filter** `top_decile_flag` is 1, sort descending. Title: "Green exposure to top-decile GDS borrowers (9 companies)" |

Slicers: Bank, Sector, Transition risk (top right). Add the What-if slicer only on page 6.

---
## Page 2: Bank Comparison
Purpose: compare Bank A, B and C.

| Visual | Type | Fields |
|---|---|---|
| 6 cards | Card (Multi-row card also works) | Total Exposure, Green Exposure, Non-Green Exposure, Green Portfolio Percentage, Exposure-Weighted GDS, High-Risk Green Exposure |
| Bank comparison | Clustered bar | Y `dim_bank[bank_name]`, X Total Exposure, Green Exposure, Non-Green Exposure |
| Green vs non-green GDS | Clustered column | X `dim_bank[bank_name]`, Y Exposure-Weighted GDS (Green) and Exposure-Weighted GDS (Non-Green). Add a constant line at 0 (Analytics pane). Note under chart: "No bank shows a consistent tilt; differences are small relative to a GDS spread of about 1.5." |
| Top-decile exposure by bank | Column | X bank, Y Top-Decile GDS Exposure, tooltip Top-Decile Share of Green Exposure |
| Bank-level discount | Clustered column | X bank, Y Total Green Discount Value, Discount Value at Risk, Discount Value - High Transition Risk |
| Concentration | Table | bank_name, Top Five Borrower Concentration, Green Exposure |

Slicer: **Bank** (tile/buttons) so a user can pick one or more banks. The Fiscal-year slicer is not used on this page.

---
## Page 3: Sector and Climate Transition Risk
Purpose: which industries hold the highest-risk green exposure.

| Visual | Type | Fields |
|---|---|---|
| Sector exposure | Bar | Y `dim_sector[sector]`, X Green Exposure, sort descending |
| Green loan concentration | Treemap | Group `dim_sector[sector]`, Values Green Exposure, tooltip Share of Green Exposure |
| High / Medium / Low comparison | Clustered column | X `dim_transition_risk[transition_risk]`, Y Green Exposure, Number of Green Loans (second chart or data labels), data labels as `Share of Green Exposure` via tooltip |
| Sector risk matrix | Matrix | Rows `dim_sector[sector]`, Columns `dim_transition_risk[transition_risk]`, Values Green Exposure. **Conditional formatting:** Cell elements > Background colour > Colour scale (white to dark green) |
| GDS band vs transition-risk matrix | Matrix | Rows `dim_company[gds_band]`, Columns `dim_transition_risk[transition_risk]`, Values Green Exposure, same colour scale |
| Bubble chart | Scatter | Details `dim_company[company_name]`, X `dim_company[gds_fy2023_24]` (set to Don't summarise), Y Green Exposure, Size Total Exposure, Legend `dim_transition_risk[transition_risk]` (High red, Medium amber, Low green) |
| GDS distribution | Column | X: right-click `gds_company_year[gds]` > New group > Bin size 1; Y Companies Count; **Fiscal year slicer** applies here only |

Text box: "Transition-risk categories are a simplified classification defined by the researcher for this project. They are not an official regulatory taxonomy, and companies within a sector can differ in real exposure."

Slicers: Sector, Transition risk, Fiscal year (distribution chart only; add a label saying so).

---
## Page 4: Priority Review List
Purpose: let ESG analysts decide who to look at first. **Never label a company as a confirmed greenwasher.**

1. Insert a **Table** with these columns, in order: `dim_company[company_name]`, `dim_bank[bank_name]`, `dim_company[sector]`, `dim_company[gds_fy2023_24]` (rename "GDS FY2023-24", Don't summarise), `dim_company[transition_risk]`, **Green Exposure** (rename "Green loan exposure"), **Green Interest Rate**, **Average Green Discount (bps)**, **Total Green Discount Value** (rename "Annualised discount value"), `dim_company[review_flag]`.
2. Visual-level filters: **Green Exposure** is greater than 0 (removes borrowers without green loans at that bank).
3. Conditional formatting (column drop-down > Conditional formatting > Background colour > Format style **Field value** > based on field):
   - GDS column: `GDS Flag Color`
   - Transition risk column: `Risk Color`
   - Company name column: `Priority Color` (marks borrowers that meet both conditions)
4. Turn on **Column headers > sort** (click a header to sort). Default sort: Green loan exposure descending.
5. Slicers: Bank, Sector, Transition risk, and `dim_company[review_flag]` (values: Priority for ESG review, High GDS screening flag, High transition risk, No flag).
6. Legend text box: "Red = top-quartile GDS (24 of 99 companies). Stronger red = also High transition risk. These are screening flags for further ESG review, not evidence of greenwashing or non-compliance."
7. Add a total row (Format > Totals on).
8. Expected: setting the `review_flag` slicer to *Priority for ESG review* and no bank selected shows 13 companies and total green exposure of about £837.0m (matches SQL 06b).

**Tooltip page:** add a new page named `Tooltip Company`, Format page > Page information > **Allow use as tooltip** on, Canvas settings > Type: Tooltip. Put: company_name card, GDS FY2023-24 card, transition_risk, Green Exposure, review_flag. In the table visual: Format > General > Tooltips > Type: Report page > Page: `Tooltip Company`.

---
## Page 5: Company Drill-through
Purpose: one borrower in detail.

1. New page `Company Profile`. In **Visualizations > Build > Drill through**, drag `dim_company[company_name]` into *Add drill-through fields here*. Keep "Keep all filters" off.
2. Layout: banner; title card (company_name, as a Card with the field set to First); cards: Sector (`dim_company[sector]`), Transition risk, GDS FY2022-23 (`dim_company[gds_fy2022_23]`), GDS FY2023-24, **GDS Movement**, Total Exposure, Green Exposure.
3. **GDS trend chart:** Line chart, X `dim_year[year_label]`, Y **Average GDS**. Two points. Title: "GDS by fiscal year (relative position within each year)". Note under it: "Scores are standardised within each year, so compare position, not absolute level."
4. **Bank-wise exposure:** Clustered bar, Y `dim_bank[bank_name]`, X Total Exposure and Green Exposure.
5. **Loans table:** `fact_loans[loan_id]`, bank, `loan_amount_gbp`, `loan_type`, `interest_rate_pct`, `green_discount_bps`, `annual_discount_value_gbp`, `start_date`, `maturity_date`.
6. Fiscal-year slicer: optional; it affects the trend chart only.
7. Test: on page 4 right-click a company > **Drill through > Company Profile**. Check one borrower against SQL 07a (for example Jindal Steel: GDS +0.41 to +2.70, change +2.29).

---
## Page 6: Policy Simulator
Purpose: a hypothetical "what if the green discount stopped above a GDS threshold" tool for bank managers.

1. Slicer: the **GDS Threshold** what-if slicer (default 2.0). Bank slicer next to it.
2. Cards: Selected threshold (`[GDS Threshold Value]`), Affected Borrowers (Policy), Affected Loans (Policy), Affected Exposure Under Policy Simulation, Discount Value Removed (Policy), Remaining Eligible Discount (Policy).
3. **Comparison of multiple thresholds:** Matrix, Rows `policy_thresholds[Threshold]`, Values Affected Exposure @ Table Threshold and Discount Removed @ Table Threshold. Compare with `sql_outputs/10_policy_simulation.csv`.
4. Chart: Stacked column by bank, Values Discount Value Removed (Policy) and Remaining Eligible Discount (Policy), updating with the slider.
5. Text box: "Hypothetical scenario. A GDS threshold is not an established regulatory requirement. Rule: green loans to borrowers whose FY2023-24 GDS is strictly above the threshold would lose the preferential discount. The loans themselves remain. The effect is static: no change in borrower behaviour or repricing is assumed."
6. Check: threshold 2.0, All banks: 9 borrowers, 45 loans, £447,490,000, £939,130 removed, £10,729,110 remaining.

---
## Part 3. Final checks before screenshots
1. Run every item in `docs/powerbi_validation_checklist.md` (sections B, C, D).
2. Check each page with no slicers, then one bank, then one risk level. No error tiles. Blanks only where expected.
3. Confirm the banner and footer are on all six pages and no text calls a company a confirmed greenwasher.
4. **File > Export > Report as PDF** is optional. Take screenshots with **Windows + Shift + S** at 1280 x 720 per page and save to `powerbi\screenshots\` named `01_executive_overview.png` and so on.
5. Save `dashboard.pbix`.

## Troubleshooting
| Symptom | Likely cause and fix |
|---|---|
| Totals are about double | A relationship is wrong, or a table is loaded twice. Re-check the six relationships. |
| "Can't determine relationships" in a visual | Two tables used together with no path (for example gds_company_year fields with fact_loans measures). Use dim_company fields instead. |
| `RELATED` error | The measure is not evaluated in a fact_loans row context. Use it only inside `SUMX`/`FILTER` over fact_loans. |
| Policy measures show the same value for all thresholds in the matrix | The matrix is using `[GDS Threshold Value]`, not the table version. Use the `@ Table Threshold` measures. |
| Transition risk shows Low, High, Medium | Sort `transition_risk` by `risk_order`. |
| Percentages show 0.33 | Set measure format to Percentage. |
| Slicer on Fiscal year does nothing to cards | Correct: it only affects GDS-score visuals. |
