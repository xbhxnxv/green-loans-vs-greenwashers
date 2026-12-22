-- =============================================================================
-- 01_bank_exposure.sql   |   Total and green exposure by bank
-- =============================================================================
-- DATA: banks and loans are SYNTHETIC (fictional). Amounts are GBP.
--
-- BUSINESS QUESTION
--   How much does each bank lend in total, how much of it is green-labelled,
--   and how many loans is that?
-- BUSINESS PURPOSE
--   Understand each bank's green financing portfolio before asking whether any of
--   it is exposed to risky borrowers. Every later query is a slice of these numbers.
--
-- LOGIC (clause by clause)
--   FROM banks LEFT JOIN loans     LEFT JOIN keeps a bank even if it had no loans
--                                  (it would show 0 instead of vanishing).
--   SUM(CASE WHEN is_green_label THEN amount ELSE 0 END)
--                                  "conditional aggregation": add up only the rows that
--                                  meet a condition. Green and non-green come from ONE pass.
--   GROUP BY ROLLUP (...)          groups per bank AND adds a grand-total row (bank is NULL there).
--   COALESCE(bank_name,'All banks') labels that total row.
--   NULLIF(x, 0)                   avoids divide-by-zero for a bank with no loans.
--
-- EXPECTED OUTPUT COLUMNS
--   bank_name, num_loans, num_green_loans, total_exposure_gbp, green_exposure_gbp,
--   non_green_exposure_gbp, green_pct_of_exposure, green_pct_of_loan_count
--
-- BUSINESS INTERPRETATION
--   Exposure = the amount lent (credit exposure). "Green %" shows how much of each
--   bank's book carries a green label. It says nothing yet about the quality of the
--   green claims; that comes from joining GDS in queries 02 to 10.
--
-- RESULT (loan book generated with SEED = 42, validated)
--   Total exposure GBP 14.35bn across 1,500 loans. Green exposure GBP 4.72bn = 32.9% of exposure
--   (506 loans = 33.7% of loan count). Green share of exposure: Bank A 35.1%, Bank B 29.3%, Bank C 32.4%.
--
-- LIMITATIONS
--   Synthetic loans: the percentages describe the generator (about 35% green by design),
--   not real banks. Exposure here is the original loan amount, with no repayment profile.
-- =============================================================================

-- @result: 01_bank_exposure
SELECT COALESCE(b.bank_name, 'All banks')                                            AS bank_name,
       COUNT(l.loan_id)                                                              AS num_loans,
       SUM(CASE WHEN l.is_green_label THEN 1 ELSE 0 END)                             AS num_green_loans,
       COALESCE(SUM(l.loan_amount_gbp), 0)                                           AS total_exposure_gbp,
       COALESCE(SUM(CASE WHEN l.is_green_label THEN l.loan_amount_gbp ELSE 0 END), 0)     AS green_exposure_gbp,
       COALESCE(SUM(CASE WHEN NOT l.is_green_label THEN l.loan_amount_gbp ELSE 0 END), 0) AS non_green_exposure_gbp,
       ROUND(100.0 * SUM(CASE WHEN l.is_green_label THEN l.loan_amount_gbp ELSE 0 END)
             / NULLIF(SUM(l.loan_amount_gbp), 0), 2)                                 AS green_pct_of_exposure,
       ROUND(100.0 * SUM(CASE WHEN l.is_green_label THEN 1 ELSE 0 END)
             / NULLIF(COUNT(l.loan_id), 0), 2)                                       AS green_pct_of_loan_count
FROM banks b
LEFT JOIN loans l ON l.bank_id = b.bank_id
GROUP BY ROLLUP ((b.bank_id, b.bank_name))
ORDER BY GROUPING(b.bank_id), b.bank_name;
