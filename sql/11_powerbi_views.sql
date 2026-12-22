-- =============================================================================
-- 11_powerbi_views.sql   |   Star-schema views for Power BI
-- =============================================================================
-- PURPOSE
--   Power BI should read CLEAN, ready-made tables, not raw files. These views are the
--   "output layer" of the database. Each one becomes one table in the Power BI model:
--
--       v_fact_loans            -> fact_loans          (one row per loan, the measurable facts)
--       v_dim_company           -> dim_company         (one row per borrower, with GDS and flags)
--       v_dim_bank              -> dim_bank
--       v_dim_sector            -> dim_sector          (dissertation sector labels)
--       v_dim_transition_risk   -> dim_transition_risk (High / Medium / Low)
--       v_dim_year              -> dim_year
--       v_gds_company_year      -> gds_company_year    (one row per company per fiscal year)
--
-- HOW COMPANY-YEAR GDS SCORES AVOID DOUBLE-COUNTING LOAN EXPOSURE
--   A company has up to two GDS rows. If loans were linked to that two-row table, every loan
--   would be counted twice. So:
--     * fact_loans links ONLY to dim_company (one row per company). The snapshot GDS
--       (FY2023-24) and the decile/quartile flags live as columns on dim_company.
--     * gds_company_year links to dim_company too, but NOTHING in the model joins fact_loans
--       to it. It is used for trends and the drill-through chart only.
--
-- DATA STATUS: fact_loans and dim_bank are SYNTHETIC; dim_company, gds_company_year are REAL
-- (dissertation); dim_transition_risk and the transition columns are the researcher's classification.
--
-- Run this file after load_data.sql. The last query (11_dashboard_reference_values) gives
-- the numbers every Power BI measure must reproduce.
-- =============================================================================

CREATE OR REPLACE VIEW v_dim_bank AS
SELECT bank_id, bank_name, bank_type, headquarters, data_status
FROM banks;

CREATE OR REPLACE VIEW v_dim_sector AS
SELECT sector, COUNT(*) AS num_companies
FROM companies
GROUP BY sector;

CREATE OR REPLACE VIEW v_dim_transition_risk AS
SELECT *
FROM (VALUES
    ('High',   1, 'Sectors with the largest direct emissions and the most exposure to carbon pricing and decarbonisation policy (researcher classification)'),
    ('Medium', 2, 'Sectors with moderate emissions or mainly indirect exposure (researcher classification)'),
    ('Low',    3, 'Sectors with low direct operational emissions (researcher classification)')
) AS t (transition_risk, risk_order, risk_description);

CREATE OR REPLACE VIEW v_dim_year AS
SELECT *
FROM (VALUES
    ('FY2022-23', 'FY 2022-23', 1),
    ('FY2023-24', 'FY 2023-24', 2)
) AS t (fiscal_year, year_label, year_order);

CREATE OR REPLACE VIEW v_dim_company AS
WITH g AS (
    SELECT company_id,
           MAX(CASE WHEN fiscal_year = 'FY2022-23' THEN gds END) AS gds_fy2022_23,
           MAX(CASE WHEN fiscal_year = 'FY2023-24' THEN gds END) AS gds_fy2023_24
    FROM gds_scores
    GROUP BY company_id
),
r AS (
    SELECT g.*,
           NTILE(10) OVER (ORDER BY gds_fy2023_24)                                   AS gds_decile,     -- 10 = highest GDS
           NTILE(4)  OVER (ORDER BY gds_fy2023_24)                                   AS gds_quartile,   -- 4  = highest GDS
           ROUND(100 * PERCENT_RANK() OVER (ORDER BY gds_fy2023_24)::numeric, 1)     AS gds_percentile
    FROM g
)
SELECT c.company_id,
       c.company_name,
       c.sector,
       c.transition_sector,
       s.transition_risk,
       s.risk_rationale                                  AS transition_rationale,
       c.company_size,
       c.market_cap_inr,
       r.gds_fy2022_23,
       r.gds_fy2023_24,
       ROUND(r.gds_fy2023_24 - r.gds_fy2022_23, 6)       AS gds_change,
       r.gds_decile,
       r.gds_quartile,
       r.gds_percentile,
       CASE WHEN r.gds_decile = 10 THEN 1 ELSE 0 END     AS top_decile_flag,
       CASE WHEN r.gds_quartile = 4 THEN 1 ELSE 0 END    AS top_quartile_flag,
       CASE WHEN s.transition_risk = 'High' THEN 1 ELSE 0 END AS high_transition_flag,
       CASE WHEN r.gds_quartile = 4 AND s.transition_risk = 'High' THEN 'Priority for ESG review'
            WHEN r.gds_quartile = 4                                THEN 'High GDS screening flag'
            WHEN s.transition_risk = 'High'                        THEN 'High transition risk'
            ELSE 'No flag' END                                     AS review_flag,
       CASE WHEN r.gds_fy2023_24 < 0 THEN '1. Below 0'
            WHEN r.gds_fy2023_24 < 1 THEN '2. 0 to 1'
            WHEN r.gds_fy2023_24 < 2 THEN '3. 1 to 2'
            ELSE '4. Above 2' END                                  AS gds_band,
       CASE WHEN r.gds_fy2022_23 IS NULL THEN 'Single year only'
            WHEN r.gds_fy2023_24 - r.gds_fy2022_23 >  0.30 THEN 'Increasing'
            WHEN r.gds_fy2023_24 - r.gds_fy2022_23 < -0.30 THEN 'Decreasing'
            ELSE 'Relatively stable' END                           AS gds_trend_direction
FROM companies c
JOIN sector_transition_risk s ON s.transition_sector = c.transition_sector
JOIN r ON r.company_id = c.company_id;

CREATE OR REPLACE VIEW v_gds_company_year AS
SELECT g.company_id,
       g.fiscal_year,
       g.lps, g.ops, g.z_lps, g.z_ops, g.gds,
       ROUND(100 * PERCENT_RANK() OVER (PARTITION BY g.fiscal_year ORDER BY g.gds)::numeric, 1) AS gds_percentile_in_year
FROM gds_scores g;

CREATE OR REPLACE VIEW v_fact_loans AS
SELECT l.loan_id,
       l.bank_id,
       l.company_id,
       l.loan_amount_gbp,
       l.start_date,
       l.maturity_date,
       CASE WHEN l.start_date >= DATE '2023-04-01' THEN 'FY2023-24' ELSE 'FY2022-23' END AS origination_fy,
       l.loan_purpose,
       l.repayment_type,
       CASE WHEN l.is_green_label THEN 'Green' ELSE 'Non-green' END                       AS loan_type,
       CASE WHEN l.is_green_label THEN 1 ELSE 0 END                                       AS is_green_flag,
       l.base_rate_pct,
       l.green_discount_bps,
       l.interest_rate_pct,
       l.internal_rating,
       ROUND(l.loan_amount_gbp * l.green_discount_bps / 10000.0, 2)                       AS annual_discount_value_gbp
FROM loans l;

-- =============================================================================
-- Exports for Power BI (read by python/export_sql_outputs.py into powerbi/data/)
-- =============================================================================
-- @export: fact_loans
SELECT * FROM v_fact_loans ORDER BY loan_id;

-- @export: dim_company
SELECT * FROM v_dim_company ORDER BY company_id;

-- @export: dim_bank
SELECT * FROM v_dim_bank ORDER BY bank_id;

-- @export: dim_sector
SELECT * FROM v_dim_sector ORDER BY sector;

-- @export: dim_transition_risk
SELECT * FROM v_dim_transition_risk ORDER BY risk_order;

-- @export: dim_year
SELECT * FROM v_dim_year ORDER BY year_order;

-- @export: gds_company_year
SELECT * FROM v_gds_company_year ORDER BY company_id, fiscal_year;

-- =============================================================================
-- REFERENCE VALUES: what each Power BI measure must show (long format).
-- Pick a bank in a slicer in Power BI and the card must equal the matching row here.
-- "All banks" = no bank selected. Measure names match the DAX measure names.
-- =============================================================================
-- @result: 11_dashboard_reference_values
WITH f AS (
    SELECT l.*, b.bank_name,
           c.gds_fy2023_24 AS gds, c.top_decile_flag, c.top_quartile_flag, c.high_transition_flag
    FROM v_fact_loans l
    JOIN v_dim_bank b    ON b.bank_id    = l.bank_id
    JOIN v_dim_company c ON c.company_id = l.company_id
),
scoped AS (
    SELECT 'All banks'::text AS scope, f.* FROM f
    UNION ALL
    SELECT f.bank_name, f.* FROM f
),
agg AS (
    SELECT scope,
        SUM(loan_amount_gbp)                                                              AS total_exp,
        SUM(CASE WHEN loan_type = 'Green' THEN loan_amount_gbp ELSE 0 END)                AS green_exp,
        SUM(CASE WHEN loan_type = 'Non-green' THEN loan_amount_gbp ELSE 0 END)            AS nongreen_exp,
        SUM(loan_amount_gbp * gds) / SUM(loan_amount_gbp)                                 AS w_gds_all,
        SUM(CASE WHEN loan_type = 'Green' THEN loan_amount_gbp * gds END)
          / SUM(CASE WHEN loan_type = 'Green' THEN loan_amount_gbp END)                   AS w_gds_green,
        SUM(CASE WHEN loan_type = 'Non-green' THEN loan_amount_gbp * gds END)
          / SUM(CASE WHEN loan_type = 'Non-green' THEN loan_amount_gbp END)               AS w_gds_nongreen,
        SUM(CASE WHEN loan_type = 'Green' AND top_quartile_flag = 1 THEN loan_amount_gbp ELSE 0 END) AS green_topq,
        SUM(CASE WHEN loan_type = 'Green' AND top_decile_flag = 1 THEN loan_amount_gbp ELSE 0 END)   AS green_topd,
        SUM(CASE WHEN high_transition_flag = 1 THEN loan_amount_gbp ELSE 0 END)           AS high_tr_all,
        SUM(CASE WHEN loan_type = 'Green' AND high_transition_flag = 1 THEN loan_amount_gbp ELSE 0 END) AS high_tr_green,
        SUM(annual_discount_value_gbp)                                                    AS disc_total,
        SUM(CASE WHEN top_decile_flag = 1 THEN annual_discount_value_gbp ELSE 0 END)      AS disc_topd,
        SUM(CASE WHEN high_transition_flag = 1 THEN annual_discount_value_gbp ELSE 0 END) AS disc_high,
        SUM(CASE WHEN top_decile_flag = 1 AND high_transition_flag = 1 THEN annual_discount_value_gbp ELSE 0 END) AS disc_both,
        COUNT(DISTINCT CASE WHEN loan_type = 'Green' AND top_quartile_flag = 1 AND high_transition_flag = 1 THEN company_id END) AS n_priority,
        COUNT(DISTINCT CASE WHEN loan_type = 'Green' AND gds > 2.0 THEN company_id END)   AS p2_borrowers,
        SUM(CASE WHEN loan_type = 'Green' AND gds > 2.0 THEN 1 ELSE 0 END)                AS p2_loans,
        SUM(CASE WHEN loan_type = 'Green' AND gds > 2.0 THEN loan_amount_gbp ELSE 0 END)  AS p2_exposure,
        SUM(CASE WHEN loan_type = 'Green' AND gds > 2.0 THEN annual_discount_value_gbp ELSE 0 END) AS p2_removed
    FROM scoped
    GROUP BY scope
),
borrower AS (
    SELECT scope, company_id, SUM(loan_amount_gbp) AS amt
    FROM scoped WHERE loan_type = 'Green' GROUP BY scope, company_id
),
ranked AS (
    SELECT scope, amt, ROW_NUMBER() OVER (PARTITION BY scope ORDER BY amt DESC, company_id) AS rn FROM borrower
),
top5 AS (
    SELECT scope, 100.0 * SUM(CASE WHEN rn <= 5 THEN amt ELSE 0 END) / SUM(amt) AS top5_pct FROM ranked GROUP BY scope
)
SELECT a.scope AS bank_name, m.measure, ROUND(m.value::numeric, 4) AS value
FROM agg a
JOIN top5 t ON t.scope = a.scope
CROSS JOIN LATERAL (VALUES
    ( 1, 'Total Exposure',                           a.total_exp),
    ( 2, 'Green Exposure',                           a.green_exp),
    ( 3, 'Non-Green Exposure',                       a.nongreen_exp),
    ( 4, 'Green Portfolio Percentage',               100.0 * a.green_exp / a.total_exp),
    ( 5, 'Exposure-Weighted GDS',                    a.w_gds_all),
    ( 6, 'Exposure-Weighted GDS (Green)',            a.w_gds_green),
    ( 7, 'Exposure-Weighted GDS (Non-Green)',        a.w_gds_nongreen),
    ( 8, 'High-Risk Green Exposure (Top Quartile GDS)', a.green_topq),
    ( 9, 'Top-Decile Greenwashing Exposure',         a.green_topd),
    (10, 'High Transition-Risk Exposure',            a.high_tr_all),
    (11, 'High Transition-Risk Green Exposure',      a.high_tr_green),
    (12, 'Total Green Discount Value',               a.disc_total),
    (13, 'Discount Value at Risk',                   a.disc_topd),
    (14, 'Discount Value - High Transition Risk',    a.disc_high),
    (15, 'Discount Value - Both Flags',              a.disc_both),
    (16, 'Top Five Borrower Concentration',          t.top5_pct),
    (17, 'Number of High-Risk Borrowers',            a.n_priority),
    (18, 'Policy at 2.0: Affected Borrowers',        a.p2_borrowers),
    (19, 'Policy at 2.0: Affected Loans',            a.p2_loans),
    (20, 'Policy at 2.0: Affected Exposure',         a.p2_exposure),
    (21, 'Policy at 2.0: Discount Removed',          a.p2_removed),
    (22, 'Policy at 2.0: Remaining Discount',        a.disc_total - a.p2_removed)
) AS m (ord, measure, value)
ORDER BY CASE WHEN a.scope = 'All banks' THEN 0 ELSE 1 END, a.scope, m.ord;
