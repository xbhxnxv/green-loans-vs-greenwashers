# Power Query (M) scripts: load the seven model tables

These scripts load the CSV files in `powerbi/data/` and set every column to the right data type, so there is
no guessing. Each table is a copy of a SQL view from `sql/11_powerbi_views.sql`.

## Step A: create the folder parameter (once)
1. Power BI Desktop > **Home > Transform data** (opens Power Query).
2. **Home > Manage Parameters > New Parameter**. Name: `DataFolder`. Type: **Text**. Current value (change if your folder is elsewhere, and keep the final backslash):
   `<project folder>\powerbi\data\`
3. OK.

## Step B: add each table
For each block below: **Home > New Source > Blank Query > Advanced Editor**, select everything, paste the block, click Done, and rename the query (right panel, under Name) to the heading shown. Then **Close & Apply** at the end.

If you later install PostgreSQL, replace the `Source` line with
`PostgreSQL.Database("localhost", "green_loans")` and select the matching `v_...` view. The columns are identical.

## fact_loans
```m
let
    Source   = Csv.Document(File.Contents(DataFolder & "fact_loans.csv"), [Delimiter = ",", Encoding = 65001, QuoteStyle = QuoteStyle.Csv]),
    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),
    Typed    = Table.TransformColumnTypes(Promoted, {
        {"loan_id", type text},
        {"bank_id", type text},
        {"company_id", type text},
        {"loan_amount_gbp", type number},
        {"start_date", type date},
        {"maturity_date", type date},
        {"origination_fy", type text},
        {"loan_purpose", type text},
        {"repayment_type", type text},
        {"loan_type", type text},
        {"is_green_flag", Int64.Type},
        {"base_rate_pct", type number},
        {"green_discount_bps", Int64.Type},
        {"interest_rate_pct", type number},
        {"internal_rating", type text},
        {"annual_discount_value_gbp", type number}
    }, "en-US")
in
    Typed
```

## dim_company
```m
let
    Source   = Csv.Document(File.Contents(DataFolder & "dim_company.csv"), [Delimiter = ",", Encoding = 65001, QuoteStyle = QuoteStyle.Csv]),
    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),
    Typed    = Table.TransformColumnTypes(Promoted, {
        {"company_id", type text},
        {"company_name", type text},
        {"sector", type text},
        {"transition_sector", type text},
        {"transition_risk", type text},
        {"transition_rationale", type text},
        {"company_size", type text},
        {"market_cap_inr", type number},
        {"gds_fy2022_23", type number},
        {"gds_fy2023_24", type number},
        {"gds_change", type number},
        {"gds_decile", Int64.Type},
        {"gds_quartile", Int64.Type},
        {"gds_percentile", type number},
        {"top_decile_flag", Int64.Type},
        {"top_quartile_flag", Int64.Type},
        {"high_transition_flag", Int64.Type},
        {"review_flag", type text},
        {"gds_band", type text},
        {"gds_trend_direction", type text}
    }, "en-US")
in
    Typed
```

## dim_bank
```m
let
    Source   = Csv.Document(File.Contents(DataFolder & "dim_bank.csv"), [Delimiter = ",", Encoding = 65001, QuoteStyle = QuoteStyle.Csv]),
    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),
    Typed    = Table.TransformColumnTypes(Promoted, {
        {"bank_id", type text},
        {"bank_name", type text},
        {"bank_type", type text},
        {"headquarters", type text},
        {"data_status", type text}
    }, "en-US")
in
    Typed
```

## dim_sector
```m
let
    Source   = Csv.Document(File.Contents(DataFolder & "dim_sector.csv"), [Delimiter = ",", Encoding = 65001, QuoteStyle = QuoteStyle.Csv]),
    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),
    Typed    = Table.TransformColumnTypes(Promoted, {
        {"sector", type text},
        {"num_companies", Int64.Type}
    }, "en-US")
in
    Typed
```

## dim_transition_risk
```m
let
    Source   = Csv.Document(File.Contents(DataFolder & "dim_transition_risk.csv"), [Delimiter = ",", Encoding = 65001, QuoteStyle = QuoteStyle.Csv]),
    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),
    Typed    = Table.TransformColumnTypes(Promoted, {
        {"transition_risk", type text},
        {"risk_order", Int64.Type},
        {"risk_description", type text}
    }, "en-US")
in
    Typed
```

## dim_year
```m
let
    Source   = Csv.Document(File.Contents(DataFolder & "dim_year.csv"), [Delimiter = ",", Encoding = 65001, QuoteStyle = QuoteStyle.Csv]),
    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),
    Typed    = Table.TransformColumnTypes(Promoted, {
        {"fiscal_year", type text},
        {"year_label", type text},
        {"year_order", Int64.Type}
    }, "en-US")
in
    Typed
```

## gds_company_year
```m
let
    Source   = Csv.Document(File.Contents(DataFolder & "gds_company_year.csv"), [Delimiter = ",", Encoding = 65001, QuoteStyle = QuoteStyle.Csv]),
    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),
    Typed    = Table.TransformColumnTypes(Promoted, {
        {"company_id", type text},
        {"fiscal_year", type text},
        {"lps", type number},
        {"ops", type number},
        {"z_lps", type number},
        {"z_ops", type number},
        {"gds", type number},
        {"gds_percentile_in_year", type number}
    }, "en-US")
in
    Typed
```

## Check after loading (Power Query)
- fact_loans 1,500 rows, dim_company 99, dim_bank 3, dim_sector 15, dim_transition_risk 3, dim_year 2, gds_company_year 193.
- No column shows an error or "null" where a value should be (for example `gds_fy2022_23` is legitimately blank for 5 companies).
- `loan_amount_gbp` is a decimal number, dates are Date, and `is_green_flag` is a whole number.
