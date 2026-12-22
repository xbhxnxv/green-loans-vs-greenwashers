-- =============================================================================
-- 06_priority_review.sql   |   Priority review list (screening, not proof)
-- =============================================================================
-- DATA: loans SYNTHETIC; GDS REAL; transition risk = researcher classification.
--
-- *** THIS IS A SCREENING LIST FOR FURTHER ESG REVIEW. IT IS NOT PROOF OF GREENWASHING, ***
-- *** INTENT, OR REGULATORY NON-COMPLIANCE. Nobody on this list is a "confirmed greenwasher". ***
--
-- BUSINESS QUESTION
--   Which green loans go to borrowers with BOTH a top-quartile GDS AND a High transition-risk
--   sector?
-- BUSINESS PURPOSE
--   Gives the ESG risk team a short, practical list of where extra due diligence is most
--   worthwhile: borrowers that screen high on disclosure-versus-performance gap AND operate
--   in sectors most exposed to the low-carbon transition.
--
-- LOGIC
--   gds_quartile = NTILE(4) over all 99 companies by FY2023-24 GDS (4 = highest GDS, 24 companies).
--   Condition 1: gds_quartile = 4.   Condition 2: transition_risk = 'High'.
--   06a is loan level (sorted by exposure, then GDS). 06b rolls up to borrower level.
--   06c shows how many borrowers pass each filter so the list size makes sense.
--
-- EXPECTED OUTPUT COLUMNS
--   06a: company_name, sector, gds, gds_quartile, transition_risk, bank_name, loan_id,
--        loan_amount_gbp, interest_rate_pct, green_discount_bps, annual_discount_value_gbp, review_flag
--   06b: company_name, sector, gds, num_green_loans, num_banks, green_exposure_gbp,
--        annual_discount_value_gbp, review_flag
--   06c: stage, num_borrowers
--
-- BUSINESS INTERPRETATION
--   Start due diligence at the top of 06b: the largest green exposures to borrowers that
--   screen high on both dimensions.
--
-- RESULT (SEED = 42)
--   Funnel: 99 companies -> 24 top-quartile GDS -> 30 High transition risk -> 13 meeting both, all 13
--   with green loans. That is 64 green loans and GBP 837.0m of green exposure carrying GBP 1.91m a year of
--   modelled discount. Largest: Reliance Industries (GBP 134.5m), Adani Enterprises (GBP 134.1m),
--   Coal India (GBP 122.3m), ONGC (GBP 105.9m). These are review candidates, not findings of greenwashing.
--
-- LIMITATIONS
--   The quartile cut-off is arbitrary. GDS is relative and partly mirrors industry carbon
--   intensity, so High-risk sectors tend to score high; the overlap between the two filters
--   is partly mechanical. Loans are synthetic.
-- =============================================================================

-- @result: 06a_priority_review_loans
WITH company_gds AS (
    SELECT g.company_id, g.gds, NTILE(4) OVER (ORDER BY g.gds) AS gds_quartile
    FROM gds_scores g WHERE g.fiscal_year = 'FY2023-24'
)
SELECT c.company_name,
       c.sector,
       ROUND(cg.gds, 3)                                         AS gds,
       cg.gds_quartile,
       s.transition_risk,
       b.bank_name,
       l.loan_id,
       l.loan_amount_gbp,
       l.interest_rate_pct,
       l.green_discount_bps,
       ROUND(l.loan_amount_gbp * l.green_discount_bps / 10000.0, 2) AS annual_discount_value_gbp,
       'Priority for ESG review (screening flag)'               AS review_flag
FROM loans l
JOIN banks b                   ON b.bank_id    = l.bank_id
JOIN companies c               ON c.company_id = l.company_id
JOIN company_gds cg            ON cg.company_id = l.company_id
JOIN sector_transition_risk s  ON s.transition_sector = c.transition_sector
WHERE l.is_green_label
  AND cg.gds_quartile = 4
  AND s.transition_risk = 'High'
ORDER BY l.loan_amount_gbp DESC, cg.gds DESC;

-- @result: 06b_priority_review_borrowers
WITH company_gds AS (
    SELECT g.company_id, g.gds, NTILE(4) OVER (ORDER BY g.gds) AS gds_quartile
    FROM gds_scores g WHERE g.fiscal_year = 'FY2023-24'
)
SELECT c.company_name,
       c.sector,
       ROUND(cg.gds, 3)                                              AS gds,
       COUNT(*)                                                      AS num_green_loans,
       COUNT(DISTINCT l.bank_id)                                     AS num_banks,
       SUM(l.loan_amount_gbp)                                        AS green_exposure_gbp,
       ROUND(SUM(l.loan_amount_gbp * l.green_discount_bps / 10000.0), 2) AS annual_discount_value_gbp,
       'Priority for ESG review (screening flag)'                    AS review_flag
FROM loans l
JOIN companies c               ON c.company_id = l.company_id
JOIN company_gds cg            ON cg.company_id = l.company_id
JOIN sector_transition_risk s  ON s.transition_sector = c.transition_sector
WHERE l.is_green_label AND cg.gds_quartile = 4 AND s.transition_risk = 'High'
GROUP BY c.company_name, c.sector, cg.gds
ORDER BY green_exposure_gbp DESC, cg.gds DESC;

-- @result: 06c_priority_funnel
WITH company_gds AS (
    SELECT g.company_id, g.gds, NTILE(4) OVER (ORDER BY g.gds) AS gds_quartile
    FROM gds_scores g WHERE g.fiscal_year = 'FY2023-24'
),
flags AS (
    SELECT c.company_id,
           (cg.gds_quartile = 4)          AS top_quartile,
           (s.transition_risk = 'High')   AS high_risk,
           EXISTS (SELECT 1 FROM loans l WHERE l.company_id = c.company_id AND l.is_green_label) AS has_green_loan
    FROM companies c
    JOIN company_gds cg ON cg.company_id = c.company_id
    JOIN sector_transition_risk s ON s.transition_sector = c.transition_sector
)
SELECT '1. All companies'                                    AS stage, COUNT(*) AS num_borrowers FROM flags
UNION ALL SELECT '2. Top-quartile GDS',                         COUNT(*) FROM flags WHERE top_quartile
UNION ALL SELECT '3. High transition risk',                     COUNT(*) FROM flags WHERE high_risk
UNION ALL SELECT '4. Both (top-quartile GDS AND High risk)',    COUNT(*) FROM flags WHERE top_quartile AND high_risk
UNION ALL SELECT '5. Both, with at least one green loan',       COUNT(*) FROM flags WHERE top_quartile AND high_risk AND has_green_loan
ORDER BY stage;
