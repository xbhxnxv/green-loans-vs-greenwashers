-- =============================================================================
-- 02_weighted_gds.sql   |   Exposure-weighted GDS for green vs non-green loans
-- =============================================================================
-- DATA: loans/banks SYNTHETIC. GDS REAL (dissertation, higher = disclosure tone
--       better than operational performance).
--
-- BUSINESS QUESTION
--   For each bank, what is the average GDS of the borrowers behind its GREEN loans,
--   compared with the borrowers behind its NON-GREEN loans?
-- BUSINESS PURPOSE
--   If green loans sit with borrowers whose disclosures run ahead of their operations
--   (higher GDS), the bank's "green" label may be less reliable than it looks.
--
-- FORMULA
--   Exposure-weighted GDS = SUM(loan_amount x GDS) / SUM(loan_amount)
--   WHY WEIGHTED: a GBP 100m loan matters more to the bank than a GBP 1m loan. A simple
--   average treats them equally and can hide a large exposure to one high-GDS borrower.
--
-- FISCAL-YEAR TREATMENT (important)
--   Each company has up to TWO GDS rows (FY2022-23 and FY2023-24). If loans were joined
--   to gds_scores without choosing a year, every loan would match two rows and its amount
--   would be counted TWICE. We therefore join to ONE year only, the latest score
--   (FY2023-24, which every company has), giving exactly one score per loan.
--   Query 02c proves the double count. Query 02b is a sensitivity check using FY2022-23.
--
-- LOGIC
--   CTE gds_snapshot             one GDS row per company (the snapshot year)
--   JOIN loans -> snapshot       one match per loan, so SUM(amount) is unchanged
--   CASE WHEN is_green_label     splits the green and non-green portfolios
--   ROLLUP                       adds an 'All banks' row
--
-- EXPECTED OUTPUT COLUMNS (02a)
--   bank_name, portfolio, num_loans, exposure_gbp, exposure_weighted_gds,
--   simple_avg_gds_over_loans, difference_weighted_minus_simple
--
-- BUSINESS INTERPRETATION
--   Compare green vs non-green weighted GDS within each bank. If green is clearly
--   higher, green lending leans toward high-GDS borrowers. If similar, green labelling
--   shows no tilt in either direction. Both are legitimate findings.
--
-- RESULT (SEED = 42)
--   All banks: green portfolio weighted GDS -0.05 vs non-green -0.01, i.e. no tilt. By bank, green vs
--   non-green: Bank A +0.11 vs 0.00, Bank B -0.41 vs +0.14, Bank C 0.00 vs -0.32. The differences point
--   both ways and are small next to a GDS standard deviation of about 1.46, so the data show NO
--   consistent link between green labelling and GDS. The FY2022-23 sensitivity shows the same mixed
--   picture. The naive join (02c) would report GBP 28.03bn instead of the true GBP 14.35bn.
--
-- LIMITATIONS
--   GDS is relative within a year (mean 0 across companies), not an absolute amount of
--   greenwashing. It is a screening signal. Synthetic loans cannot show real bank behaviour.
-- =============================================================================

-- @result: 02a_weighted_gds
WITH gds_snapshot AS (
    SELECT company_id, gds
    FROM gds_scores
    WHERE fiscal_year = 'FY2023-24'            -- exactly one row per company
)
SELECT COALESCE(b.bank_name, 'All banks')                                      AS bank_name,
       CASE WHEN l.is_green_label THEN 'Green' ELSE 'Non-green' END            AS portfolio,
       COUNT(*)                                                                AS num_loans,
       SUM(l.loan_amount_gbp)                                                  AS exposure_gbp,
       ROUND(SUM(l.loan_amount_gbp * g.gds) / SUM(l.loan_amount_gbp), 4)       AS exposure_weighted_gds,
       ROUND(AVG(g.gds), 4)                                                    AS simple_avg_gds_over_loans,
       ROUND(SUM(l.loan_amount_gbp * g.gds) / SUM(l.loan_amount_gbp) - AVG(g.gds), 4)
                                                                               AS difference_weighted_minus_simple
FROM loans l
JOIN banks b         ON b.bank_id    = l.bank_id
JOIN gds_snapshot g  ON g.company_id = l.company_id
GROUP BY ROLLUP ((b.bank_name)), CASE WHEN l.is_green_label THEN 'Green' ELSE 'Non-green' END
ORDER BY GROUPING(b.bank_name), b.bank_name, portfolio;

-- @result: 02b_weighted_gds_fy2022_23_sensitivity
-- Sensitivity: same calculation with FY2022-23 scores. Only 94 companies have that year,
-- so loans to the other 5 companies drop out (see covered_pct_of_exposure).
WITH gds_prev AS (
    SELECT company_id, gds FROM gds_scores WHERE fiscal_year = 'FY2022-23'
)
SELECT b.bank_name,
       CASE WHEN l.is_green_label THEN 'Green' ELSE 'Non-green' END            AS portfolio,
       COUNT(*)                                                                AS num_loans_with_score,
       ROUND(SUM(l.loan_amount_gbp * g.gds) / SUM(l.loan_amount_gbp), 4)       AS exposure_weighted_gds_fy2022_23,
       ROUND(100.0 * SUM(l.loan_amount_gbp)
             / (SELECT SUM(l2.loan_amount_gbp) FROM loans l2
                 WHERE l2.bank_id = b.bank_id AND l2.is_green_label = l.is_green_label), 2)
                                                                               AS covered_pct_of_exposure
FROM loans l
JOIN banks b      ON b.bank_id    = l.bank_id
JOIN gds_prev g   ON g.company_id = l.company_id
GROUP BY b.bank_id, b.bank_name, l.is_green_label
ORDER BY b.bank_name, portfolio;

-- @result: 02c_double_count_demonstration
-- Why the year filter matters: the NAIVE join (no year chosen) inflates exposure.
SELECT 'Correct: loans only'                                   AS method,
       SUM(l.loan_amount_gbp)                                  AS total_exposure_gbp
FROM loans l
UNION ALL
SELECT 'Correct: loans joined to FY2023-24 GDS only',
       SUM(l.loan_amount_gbp)
FROM loans l JOIN gds_scores g ON g.company_id = l.company_id AND g.fiscal_year = 'FY2023-24'
UNION ALL
SELECT 'WRONG: loans joined to ALL GDS rows (double counting)',
       SUM(l.loan_amount_gbp)
FROM loans l JOIN gds_scores g ON g.company_id = l.company_id;
