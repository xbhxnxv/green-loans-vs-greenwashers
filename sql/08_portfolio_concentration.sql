-- =============================================================================
-- 08_portfolio_concentration.sql   |   Top-five green borrower concentration
-- =============================================================================
-- DATA: loans SYNTHETIC; company names REAL. No GDS needed.
--
-- BUSINESS QUESTION
--   Does each bank rely on a small number of borrowers for its green loan book?
-- BUSINESS PURPOSE
--   Concentration risk: if one or two borrowers are a big share of the green book and
--   their green claims are questioned, the bank's whole green portfolio is exposed.
--
-- FORMULA
--   Top-5 concentration = (green exposure to the bank's 5 largest green borrowers)
--                         / (bank's total green exposure) x 100
--   Exposure is summed PER COMPANY inside each bank first (a borrower can have several loans).
--
-- LOGIC
--   CTE borrower_totals   SUM of green loans per bank and company
--   ROW_NUMBER() OVER (PARTITION BY bank ORDER BY exposure DESC, company)
--        numbers the borrowers 1, 2, 3 ... inside each bank. (ROW_NUMBER, not RANK, so that
--        ties cannot produce more than five rows.)
--   Window SUM(...) OVER (PARTITION BY bank) gives the bank's total green exposure.
--
-- EXPECTED OUTPUT COLUMNS
--   08a: bank_name, borrower_rank, company_name, sector, borrower_green_exposure_gbp,
--        bank_total_green_exposure_gbp, pct_of_bank_green_book
--   08b: bank_name, num_green_borrowers, top5_green_exposure_gbp, bank_total_green_exposure_gbp,
--        top5_concentration_pct, largest_borrower_pct
--
-- BUSINESS INTERPRETATION
--   Compare banks: a higher percentage means a more concentrated green book. A benchmark
--   would be the concentration if exposure were spread evenly: 5 of N borrowers = 500/N %.
--   08b shows the number of borrowers so this can be judged.
--
-- RESULT (SEED = 42)
--   Top-5 concentration: Bank A 19.0% (85 green borrowers), Bank B 24.4% (79), Bank C 23.8% (69).
--   Largest single borrower: 4.4%, 5.8%, 6.4% of the green book. Even spreading would put the top 5 at
--   about 5.9%, 6.3% and 7.2%, so books are more concentrated than even, but no borrower dominates.
--
-- LIMITATIONS
--   Synthetic loans. No official concentration limit is applied here; this is a screening metric.
-- =============================================================================

-- @result: 08a_top5_green_borrowers_by_bank
WITH borrower_totals AS (
    SELECT l.bank_id, l.company_id, SUM(l.loan_amount_gbp) AS borrower_green_exposure_gbp
    FROM loans l
    WHERE l.is_green_label
    GROUP BY l.bank_id, l.company_id
),
ranked AS (
    SELECT bt.*,
           ROW_NUMBER() OVER (PARTITION BY bt.bank_id ORDER BY bt.borrower_green_exposure_gbp DESC, bt.company_id) AS borrower_rank,
           SUM(bt.borrower_green_exposure_gbp) OVER (PARTITION BY bt.bank_id)                                       AS bank_total_green_exposure_gbp
    FROM borrower_totals bt
)
SELECT b.bank_name,
       r.borrower_rank,
       c.company_name,
       c.sector,
       r.borrower_green_exposure_gbp,
       r.bank_total_green_exposure_gbp,
       ROUND(100.0 * r.borrower_green_exposure_gbp / r.bank_total_green_exposure_gbp, 2) AS pct_of_bank_green_book
FROM ranked r
JOIN banks b     ON b.bank_id    = r.bank_id
JOIN companies c ON c.company_id = r.company_id
WHERE r.borrower_rank <= 5
ORDER BY b.bank_name, r.borrower_rank;

-- @result: 08b_concentration_summary
WITH borrower_totals AS (
    SELECT l.bank_id, l.company_id, SUM(l.loan_amount_gbp) AS exposure
    FROM loans l WHERE l.is_green_label
    GROUP BY l.bank_id, l.company_id
),
ranked AS (
    SELECT bt.*,
           ROW_NUMBER() OVER (PARTITION BY bank_id ORDER BY exposure DESC, company_id) AS rn
    FROM borrower_totals bt
)
SELECT b.bank_name,
       COUNT(*)                                                           AS num_green_borrowers,
       SUM(CASE WHEN rn <= 5 THEN exposure ELSE 0 END)                    AS top5_green_exposure_gbp,
       SUM(exposure)                                                      AS bank_total_green_exposure_gbp,
       ROUND(100.0 * SUM(CASE WHEN rn <= 5 THEN exposure ELSE 0 END) / SUM(exposure), 2) AS top5_concentration_pct,
       ROUND(100.0 * MAX(CASE WHEN rn = 1 THEN exposure END) / SUM(exposure), 2)         AS largest_borrower_pct
FROM ranked r
JOIN banks b ON b.bank_id = r.bank_id
GROUP BY b.bank_name
ORDER BY b.bank_name;
