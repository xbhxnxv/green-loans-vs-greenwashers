-- =============================================================================
-- 09_discount_at_risk.sql   |   Green pricing discount linked to risk flags
-- =============================================================================
-- DATA: loans SYNTHETIC (the discounts are HYPOTHETICAL assumptions); GDS REAL;
--       transition risk = researcher classification.
--
-- BUSINESS QUESTION
--   How much preferential pricing (green discount) goes to borrowers flagged by high GDS,
--   high transition risk, or both?
-- BUSINESS PURPOSE
--   Shows how much of the interest-rate concession is tied to borrowers whose green claims
--   or sectors deserve scrutiny: i.e. what a stricter green-eligibility test would touch.
--
-- FORMULA
--   Green discount rate        = green_discount_bps / 10,000
--   Annualised discount value  = loan amount x green discount rate
--   Example: GBP 10m at 30 bps = 10,000,000 x 0.0030 = GBP 30,000 per year.
--
-- *** IMPORTANT: the annualised discount value is a MODELLED annual PRICING CONCESSION. ***
-- *** It is NOT a realised loss, NOT a financial misstatement, and NOT money "lost". ***
-- *** "Discount value at risk" means value linked to flagged borrowers, nothing more. ***
--
-- FLAG DEFINITIONS
--   Top-decile GDS      = GDS decile 10 of the 99 companies (FY2023-24), 9 companies.
--   High transition risk = researcher classification 'High'.
--   Both                 = top-decile GDS AND High transition risk.
--
-- LOGIC
--   Conditional aggregation: SUM(CASE WHEN flag THEN discount_value ELSE 0 END).
--   Only green loans carry a discount (non-green = 0), so we filter to green loans.
--
-- EXPECTED OUTPUT COLUMNS
--   09a: bank_name, total_green_discount_gbp, top_decile_gds_discount_gbp, high_risk_discount_gbp,
--        both_flags_discount_gbp, and each as a pct_of_total
--   09b: company_name, sector, gds, transition_risk, num_green_loans, green_exposure_gbp,
--        annual_discount_value_gbp, flag
--
-- BUSINESS INTERPRETATION
--   If the flagged shares are well above their natural size, pricing support is skewed toward
--   flagged borrowers. If not, the discounts are not concentrated there.
--
-- RESULT (SEED = 42)
--   Total modelled annual green discount GBP 11.67m. Linked to top-decile GDS borrowers: GBP 0.94m
--   (8.1%); to High transition-risk borrowers: GBP 3.47m (29.8%); to both: GBP 0.79m (6.8%). These shares
--   are close to the borrowers' share of green exposure (9.5%, 31.0%), so discounts are not concentrated
--   on flagged borrowers. These are modelled pricing concessions, not losses.
--
-- LIMITATIONS
--   Hypothetical discounts on a synthetic book; annual figures ignore amortisation; flags are
--   screening signals. Nothing here implies a loss or a rule breach.
-- =============================================================================

-- @result: 09a_discount_value_by_bank
WITH company_flags AS (
    SELECT c.company_id,
           (NTILE(10) OVER (ORDER BY g.gds) = 10)    AS top_decile,
           (s.transition_risk = 'High')              AS high_risk
    FROM companies c
    JOIN gds_scores g              ON g.company_id = c.company_id AND g.fiscal_year = 'FY2023-24'
    JOIN sector_transition_risk s  ON s.transition_sector = c.transition_sector
),
green AS (
    SELECT l.bank_id, l.loan_amount_gbp * l.green_discount_bps / 10000.0 AS discount_value,
           f.top_decile, f.high_risk
    FROM loans l JOIN company_flags f ON f.company_id = l.company_id
    WHERE l.is_green_label
)
SELECT COALESCE(b.bank_name, 'All banks')                                                   AS bank_name,
       ROUND(SUM(g.discount_value), 2)                                                      AS total_green_discount_gbp,
       ROUND(SUM(CASE WHEN g.top_decile THEN g.discount_value ELSE 0 END), 2)               AS top_decile_gds_discount_gbp,
       ROUND(SUM(CASE WHEN g.high_risk  THEN g.discount_value ELSE 0 END), 2)               AS high_risk_discount_gbp,
       ROUND(SUM(CASE WHEN g.top_decile AND g.high_risk THEN g.discount_value ELSE 0 END), 2) AS both_flags_discount_gbp,
       ROUND(100.0 * SUM(CASE WHEN g.top_decile THEN g.discount_value ELSE 0 END) / SUM(g.discount_value), 2)               AS top_decile_pct_of_total,
       ROUND(100.0 * SUM(CASE WHEN g.high_risk  THEN g.discount_value ELSE 0 END) / SUM(g.discount_value), 2)               AS high_risk_pct_of_total,
       ROUND(100.0 * SUM(CASE WHEN g.top_decile AND g.high_risk THEN g.discount_value ELSE 0 END) / SUM(g.discount_value), 2) AS both_flags_pct_of_total
FROM green g
JOIN banks b ON b.bank_id = g.bank_id
GROUP BY ROLLUP ((b.bank_name))
ORDER BY GROUPING(b.bank_name), b.bank_name;

-- @result: 09b_discount_value_flagged_borrowers
WITH company_flags AS (
    SELECT c.company_id, c.company_name, c.sector, g.gds, s.transition_risk,
           (NTILE(10) OVER (ORDER BY g.gds) = 10)    AS top_decile,
           (s.transition_risk = 'High')              AS high_risk
    FROM companies c
    JOIN gds_scores g              ON g.company_id = c.company_id AND g.fiscal_year = 'FY2023-24'
    JOIN sector_transition_risk s  ON s.transition_sector = c.transition_sector
)
SELECT f.company_name,
       f.sector,
       ROUND(f.gds, 3)                                          AS gds,
       f.transition_risk,
       COUNT(*)                                                 AS num_green_loans,
       SUM(l.loan_amount_gbp)                                   AS green_exposure_gbp,
       ROUND(SUM(l.loan_amount_gbp * l.green_discount_bps / 10000.0), 2) AS annual_discount_value_gbp,
       CASE WHEN f.top_decile AND f.high_risk THEN 'Top-decile GDS and High transition risk'
            WHEN f.top_decile                 THEN 'Top-decile GDS'
            ELSE 'High transition risk' END                     AS flag
FROM loans l
JOIN company_flags f ON f.company_id = l.company_id
WHERE l.is_green_label AND (f.top_decile OR f.high_risk)
GROUP BY f.company_name, f.sector, f.gds, f.transition_risk, f.top_decile, f.high_risk
ORDER BY annual_discount_value_gbp DESC;
