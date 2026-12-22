# Power BI data model

**Shape:** a star schema with two fact tables that share one dimension. `fact_loans` holds the measurable loan facts. `gds_company_year` holds the yearly GDS scores. Both link to `dim_company`, the hub, and nothing links `fact_loans` to `gds_company_year` directly. That is how company-year scores are used **without duplicating loan exposure**.

Data status: `fact_loans`, `dim_bank` SYNTHETIC. `dim_company`, `gds_company_year` REAL (dissertation). `dim_transition_risk` and the transition columns are the researcher's simplified classification.

```mermaid
erDiagram
    dim_bank ||--o{ fact_loans : "bank_id"
    dim_company ||--o{ fact_loans : "company_id"
    dim_company ||--o{ gds_company_year : "company_id"
    dim_year ||--o{ gds_company_year : "fiscal_year"
    dim_sector ||--o{ dim_company : "sector"
    dim_transition_risk ||--o{ dim_company : "transition_risk"
```

## Relationships (Model view: drag the column on the "many" side onto the "one" side)

| # | Many side (from) | One side (to) | Cardinality | Cross-filter direction | Active |
|---|---|---|---|---|---|
| 1 | fact_loans[company_id] | dim_company[company_id] | Many to one | Single (dim_company filters fact_loans) | Yes |
| 2 | fact_loans[bank_id] | dim_bank[bank_id] | Many to one | Single | Yes |
| 3 | dim_company[sector] | dim_sector[sector] | Many to one | Single | Yes |
| 4 | dim_company[transition_risk] | dim_transition_risk[transition_risk] | Many to one | Single | Yes |
| 5 | gds_company_year[company_id] | dim_company[company_id] | Many to one | Single | Yes |
| 6 | gds_company_year[fiscal_year] | dim_year[fiscal_year] | Many to one | Single | Yes |

Not connected on purpose: `policy_thresholds` (comparison list), the `GDS Threshold` what-if table, and `_Measures`. They only supply numbers and must never filter data.

**Why single direction?** Filters flow from the small descriptive tables down to the facts, so a slicer on Bank or Sector narrows the loans. Two-way filtering is avoided because it can create ambiguous paths and silently change totals.

**Why is `dim_year` not linked to `fact_loans`?** Each loan is scored with the borrower's single FY2023-24 GDS (the snapshot), which sits on `dim_company`. If the year slicer filtered loans, exposure numbers would change when only the score year was meant to change, which would be misleading. The fiscal-year slicer therefore only affects GDS-score visuals (distribution, trend).

**How does a loan get a GDS?** Through `RELATED(dim_company[gds_fy2023_24])`. One loan, one company, one score, so `SUM(loan_amount)` never changes.

**Dates:** loan dates are ordinary columns. There is no date table and no date relationship, because nothing in the analysis needs time intelligence. Turn off **File > Options > Current File > Data Load > Time intelligence > Auto date/time** so Power BI does not add hidden date tables that could create accidental relationships.

## Table details and settings

| Table | Rows | Key | Hide in report view | Notes |
|---|---|---|---|---|
| fact_loans | 1,500 | loan_id | bank_id, company_id, is_green_flag, origination_fy optional | Do not drag raw columns into cards. Use measures. |
| dim_company | 99 | company_id | company_id, flags (top_decile_flag, top_quartile_flag, high_transition_flag), gds_decile, gds_quartile | gds_band sorts correctly because of its numeric prefix. |
| dim_bank | 3 | bank_id | bank_id | |
| dim_sector | 15 | sector | | Dissertation sector labels. |
| dim_transition_risk | 3 | transition_risk | risk_order | **Sort `transition_risk` by `risk_order`** (Column tools > Sort by column) so it reads High, Medium, Low. |
| dim_year | 2 | fiscal_year | fiscal_year | **Sort `year_label` by `year_order`.** |
| gds_company_year | 193 | company_id + fiscal_year | company_id, fiscal_year | |

Number formats: exposure columns and measures `£#,0`; GDS `0.00`; percentages `0.0%`.

## Documented limitations of the model
- Loans use FY2023-24 GDS only. Loans originated in FY2022-23 are scored with the later year's GDS (a snapshot approach). That is stated on the dashboard.
- GDS is standardised within each year, so a company's two yearly scores are relative positions, not comparable absolute levels.
- Five companies have no FY2022-23 score; their trend shows one point.
