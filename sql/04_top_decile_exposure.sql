-- =============================================================================
-- 04_top_decile_exposure.sql   |   Green exposure to top-decile GDS borrowers
-- =============================================================================
-- DATA: loans SYNTHETIC; GDS and companies REAL. GDS year: FY2023-24 (one row per company).
--
-- BUSINESS QUESTION
--   How much green lending goes to the 10% of borrowers with the highest GDS?
-- BUSINESS PURPOSE
--   Sizes the part of each bank's green book that sits with the borrowers whose disclosures
--   most outrun their operations. This is the headline exposure metric for ESG risk review.
--
-- DEFINITIONS
--   Top-decile borrower  = company in GDS decile 10 (NTILE(10), highest GDS), 9 of the 99 companies.
--   Top-decile green exposure = SUM(loan amount) on GREEN-labelled loans to those companies.
--   % of green portfolio = top-decile green exposure / the bank's total green exposure.
--
-- LOGIC
--   CTE company_gds    each company's FY2023-24 GDS and decile
--   CTE green_loans    green loans joined to that, one row per loan (no double counting)
--   Three result sets slice the same data by bank, by bank and company, and by sector.
--   The "chance" benchmark is 10% of companies; exposure share can differ because loans
--   are not spread evenly over companies.
--
-- EXPECTED OUTPUT COLUMNS
--   04a: bank_name, green_exposure_gbp, top_decile_green_exposure_gbp, pct_of_green_portfolio,
--        num_top_decile_green_loans, num_top_decile_borrowers
--   04b: bank_name, company_name, sector, gds, green_exposure_gbp, pct_of_bank_green_portfolio
--   04c: sector, transition_risk, top_decile_green_exposure_gbp, pct_of_total_green_portfolio
--
-- BUSINESS INTERPRETATION
--   A larger share than about 10% means the bank's green lending leans toward high-GDS
--   borrowers. A share near or below 10% means no such tilt. Either is a valid finding.
--
-- RESULT (SEED = 42)
--   Green exposure to the 9 top-decile borrowers is GBP 447.5m = 9.5% of the green portfolio (those
--   borrowers are 9.1% of the companies). By bank: Bank A 11.1%, Bank C 10.9%, Bank B 5.3%. The largest
--   single exposure is Coal India (GBP 122.3m), then Tata Steel, Vedanta, Indian Oil and Tata Consumer.
--   By sector, Metals & Mining is the biggest (GBP 157.4m, 3.3% of the green book). Overall there is no
--   strong over-weighting of high-GDS borrowers; Bank B is clearly below the benchmark.
--
-- LIMITATIONS
--   GDS is relative and a screening signal. The loans are synthetic and were NOT steered
--   toward or away from high-GDS firms, so results show the analytical method, not real behaviour.
-- =============================================================================

-- @result: 04a_top_decile_by_bank
WITH company_gds AS (
    SELECT g.company_id, g.gds, NTILE(10) OVER (ORDER BY g.gds) AS gds_decile
    FROM gds_scores g WHERE g.fiscal_year = 'FY2023-24'
),
green_loans AS (
    SELECT l.*, cg.gds, cg.gds_decile
    FROM loans l JOIN company_gds cg ON cg.company_id = l.company_id
    WHERE l.is_green_label
)
SELECT COALESCE(b.bank_name, 'All banks')                                                   AS bank_name,
       SUM(gl.loan_amount_gbp)                                                              AS green_exposure_gbp,
       SUM(CASE WHEN gl.gds_decile = 10 THEN gl.loan_amount_gbp ELSE 0 END)                 AS top_decile_green_exposure_gbp,
       ROUND(100.0 * SUM(CASE WHEN gl.gds_decile = 10 THEN gl.loan_amount_gbp ELSE 0 END)
             / SUM(gl.loan_amount_gbp), 2)                                                  AS pct_of_green_portfolio,
       SUM(CASE WHEN gl.gds_decile = 10 THEN 1 ELSE 0 END)                                  AS num_top_decile_green_loans,
       COUNT(DISTINCT CASE WHEN gl.gds_decile = 10 THEN gl.company_id END)                  AS num_top_decile_borrowers
FROM green_loans gl
JOIN banks b ON b.bank_id = gl.bank_id
GROUP BY ROLLUP ((b.bank_name))
ORDER BY GROUPING(b.bank_name), b.bank_name;

-- @result: 04b_top_decile_by_bank_and_company
WITH company_gds AS (
    SELECT g.company_id, g.gds, NTILE(10) OVER (ORDER BY g.gds) AS gds_decile
    FROM gds_scores g WHERE g.fiscal_year = 'FY2023-24'
),
bank_green AS (
    SELECT bank_id, SUM(loan_amount_gbp) AS bank_green_exposure
    FROM loans WHERE is_green_label GROUP BY bank_id
)
SELECT b.bank_name,
       c.company_name,
       c.sector,
       ROUND(cg.gds, 3)                                              AS gds,
       COUNT(*)                                                      AS num_green_loans,
       SUM(l.loan_amount_gbp)                                        AS green_exposure_gbp,
       ROUND(100.0 * SUM(l.loan_amount_gbp) / bg.bank_green_exposure, 2) AS pct_of_bank_green_portfolio
FROM loans l
JOIN banks b         ON b.bank_id    = l.bank_id
JOIN companies c     ON c.company_id = l.company_id
JOIN company_gds cg  ON cg.company_id = l.company_id AND cg.gds_decile = 10
JOIN bank_green bg   ON bg.bank_id   = l.bank_id
WHERE l.is_green_label
GROUP BY b.bank_name, c.company_name, c.sector, cg.gds, bg.bank_green_exposure
ORDER BY b.bank_name, green_exposure_gbp DESC;

-- @result: 04c_top_decile_by_sector
WITH company_gds AS (
    SELECT g.company_id, g.gds, NTILE(10) OVER (ORDER BY g.gds) AS gds_decile
    FROM gds_scores g WHERE g.fiscal_year = 'FY2023-24'
),
total_green AS (SELECT SUM(loan_amount_gbp) AS amt FROM loans WHERE is_green_label)
SELECT c.sector,
       s.transition_risk,
       COUNT(DISTINCT c.company_id)                                  AS num_top_decile_borrowers,
       SUM(l.loan_amount_gbp)                                        AS top_decile_green_exposure_gbp,
       ROUND(100.0 * SUM(l.loan_amount_gbp) / (SELECT amt FROM total_green), 2) AS pct_of_total_green_portfolio
FROM loans l
JOIN companies c               ON c.company_id = l.company_id
JOIN sector_transition_risk s  ON s.transition_sector = c.transition_sector
JOIN company_gds cg            ON cg.company_id = l.company_id AND cg.gds_decile = 10
WHERE l.is_green_label
GROUP BY c.sector, s.transition_risk
ORDER BY top_decile_green_exposure_gbp DESC;
