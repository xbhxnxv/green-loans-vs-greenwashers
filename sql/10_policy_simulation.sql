-- =============================================================================
-- 10_policy_simulation.sql   |   What if green discounts stopped above a GDS threshold?
-- =============================================================================
-- DATA: loans SYNTHETIC; GDS REAL. THE POLICY IS HYPOTHETICAL.
--
-- *** This is a "what-if" scenario. A GDS threshold is NOT an established regulatory ***
-- *** requirement, and no bank is known to use one. It illustrates the method.        ***
--
-- BUSINESS QUESTION
--   If a bank stopped giving the preferential green discount to borrowers whose GDS is
--   above a chosen threshold, how many borrowers and loans would be affected, how much
--   exposure, and how much discount value would be removed?
-- BUSINESS PURPOSE
--   Gives Sustainable Finance and Credit Risk a way to size the effect of tightening green
--   eligibility before changing any policy.
--
-- THRESHOLDS (chosen from the actual FY2023-24 GDS distribution, 99 companies)
--   GDS mean 0, SD about 1.46, 75th percentile 0.85, 90th percentile 1.82, maximum 4.62.
--   1.0 -> 23 companies above (about top 23%)   1.5 -> 16 companies (top 16%)
--   2.0 ->  9 companies (top 9%)                3.0 ->  4 companies (top 4%)
--   Rule: a loan is affected when GDS > threshold (strictly above) and it is green-labelled.
--
-- LOGIC
--   thresholds CTE (VALUES list)         the four scenarios
--   CROSS JOIN green loans x thresholds  each loan is tested against each threshold
--   Conditional aggregation              counts only loans where gds > threshold
--   Discount removed = discount value on affected loans; remaining = total - removed.
--   Affected exposure is the green loan amount that would LOSE the discount (the loans
--   themselves are not cancelled).
--
-- EXPECTED OUTPUT COLUMNS
--   bank_name, gds_threshold, num_affected_borrowers, num_affected_green_loans,
--   affected_green_exposure_gbp, pct_of_green_exposure_affected, existing_discount_value_gbp,
--   discount_value_removed_gbp, remaining_discount_value_gbp, pct_of_discount_removed
--
-- BUSINESS INTERPRETATION
--   The table shows the trade-off: a lower threshold affects more borrowers and removes more
--   discount; a higher one is narrower. Managers can pick the point where the exposure
--   addressed justifies the commercial impact.
--
-- RESULT (all banks, SEED = 42)
--   Threshold 1.0: 23 borrowers, 105 loans, GBP 1.19bn (25.2% of green exposure), discount removed
--   GBP 2.78m (23.9%). 1.5: 16 borrowers, GBP 0.88bn, 17.4% of discount. 2.0: 9 borrowers, 45 loans,
--   GBP 0.45bn, GBP 0.94m (8.1%). 3.0: 4 borrowers, 24 loans, GBP 0.19bn, GBP 0.51m (4.4%). Share of
--   discount removed tracks share of exposure affected, so the policy bites in proportion to size.
--
-- LIMITATIONS
--   Static: borrowers would not change behaviour; no repricing, refinancing or relationship
--   effects. GDS is relative and noisy, so a hard cut-off will misclassify borderline cases.
-- =============================================================================

-- @result: 10_policy_simulation
WITH thresholds (gds_threshold) AS (
    VALUES (1.0), (1.5), (2.0), (3.0)
),
green AS (
    SELECT l.bank_id, l.company_id, l.loan_amount_gbp,
           l.loan_amount_gbp * l.green_discount_bps / 10000.0 AS discount_value,
           g.gds
    FROM loans l
    JOIN gds_scores g ON g.company_id = l.company_id AND g.fiscal_year = 'FY2023-24'
    WHERE l.is_green_label
)
SELECT COALESCE(b.bank_name, 'All banks')                                                  AS bank_name,
       t.gds_threshold,
       COUNT(DISTINCT CASE WHEN g.gds > t.gds_threshold THEN g.company_id END)             AS num_affected_borrowers,
       SUM(CASE WHEN g.gds > t.gds_threshold THEN 1 ELSE 0 END)                            AS num_affected_green_loans,
       SUM(CASE WHEN g.gds > t.gds_threshold THEN g.loan_amount_gbp ELSE 0 END)            AS affected_green_exposure_gbp,
       ROUND(100.0 * SUM(CASE WHEN g.gds > t.gds_threshold THEN g.loan_amount_gbp ELSE 0 END)
             / SUM(g.loan_amount_gbp), 2)                                                  AS pct_of_green_exposure_affected,
       ROUND(SUM(g.discount_value), 2)                                                     AS existing_discount_value_gbp,
       ROUND(SUM(CASE WHEN g.gds > t.gds_threshold THEN g.discount_value ELSE 0 END), 2)   AS discount_value_removed_gbp,
       ROUND(SUM(CASE WHEN g.gds > t.gds_threshold THEN 0 ELSE g.discount_value END), 2)   AS remaining_discount_value_gbp,
       ROUND(100.0 * SUM(CASE WHEN g.gds > t.gds_threshold THEN g.discount_value ELSE 0 END)
             / SUM(g.discount_value), 2)                                                   AS pct_of_discount_removed
FROM green g
CROSS JOIN thresholds t
JOIN banks b ON b.bank_id = g.bank_id
GROUP BY ROLLUP ((b.bank_name)), t.gds_threshold
ORDER BY GROUPING(b.bank_name), b.bank_name, t.gds_threshold;
