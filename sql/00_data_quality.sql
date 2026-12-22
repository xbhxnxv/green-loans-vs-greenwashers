-- =============================================================================
-- 00_data_quality.sql   |   Green Loans vs Greenwashers   |   PostgreSQL 14+
-- =============================================================================
-- PURPOSE
--   Prove the database is trustworthy BEFORE any business analysis. If the data
--   is wrong, every dashboard number built on it is wrong too.
--
-- HOW TO USE
--   Run the whole file. The result is ONE table, one row per check:
--       check_no | check_name | issues_found | expected | status
--   status = PASS   issues_found equals expected (usually 0)
--            FAIL   something is wrong. See the "IF THIS FAILS" notes below.
--            INFO   a known, documented feature of the real data (not an error)
--
-- WHY CONSTRAINTS AND CHECKS BOTH EXIST
--   schema.sql constraints (PRIMARY KEY, FOREIGN KEY, NOT NULL, CHECK) REJECT bad
--   rows at load time. This file REPORTS on what is actually stored. On a clean load
--   most checks are trivially 0, but banks run them on every data refresh because
--   data can arrive through back doors (constraints switched off for a bulk load,
--   tables rebuilt by another team, a changed source file).
--
-- CHECK GUIDE: what each check detects, why it matters, how to investigate
-- -----------------------------------------------------------------------------
-- 1  ROW COUNTS      Detects: a file that loaded partly or twice.
--                    Matters: missing borrowers or loans silently shrink exposure.
--                    If it fails: compare with the source CSV line counts (header excluded).
--                    Expected: sector_transition_risk 16, companies 99, gds_scores 193, banks 3, loans 1500.
-- 2  NULL VALUES     Detects: blanks in columns that must be filled.
--                    Matters: a NULL amount or rate makes SUM/AVG silently skip the row.
--                    If it fails: find the rows with WHERE <column> IS NULL and fix the source.
--                    (companies.industry is empty on purpose: the dissertation has no such field.)
-- 3  DUPLICATE KEYS  Detects: the same company_id, loan_id, bank_id or company-year twice.
--                    Matters: duplicates double-count exposure.
--                    If it fails: GROUP BY the key HAVING COUNT(*) > 1 to see the repeats.
-- 4  ORPHAN LOANS    Detects: loans pointing at a company or bank that does not exist.
-- 5  MISSING COMPANY REFERENCES  (loans -> companies)
-- 6  MISSING BANK REFERENCES     (loans -> banks)
--                    Matters: an orphan loan drops out of every JOIN, so exposure is understated.
--                    If it fails: SELECT the loans with LEFT JOIN ... WHERE parent IS NULL (see queries below).
-- 7  MISSING GDS     Detects: companies or borrowers with no score for FY2023-24 (the snapshot year).
--                    Matters: no score = cannot be screened for greenwashing risk.
--                    NOTE (INFO): 5 companies have no FY2022-23 score by construction (see docs).
-- 8  DUPLICATE COMPANY-YEAR GDS  Detects: two scores for the same company and year.
--                    Matters: joining loans to such a table DOUBLES the loan exposure.
-- 9  INVALID INTEREST RATES  Detects: rate <= 0 or > 25%, or final rate not equal to base - discount/100.
--                    Matters: pricing-concession analysis (Q9) depends on this arithmetic.
-- 10 INVALID LOAN AMOUNTS    Detects: amounts <= 0, NULL, or above the 250m generator cap.
-- 11 INVALID GREEN DISCOUNTS Detects: green loans outside 10-40 bps; non-green loans not exactly 0.
-- 12 INVALID SECTOR-RISK MAPPINGS  Detects: companies with no or invalid transition sector,
--                    invalid risk levels, and risk-table rows that no company uses.
--                    Matters: exposure by High/Medium/Low (Q5) would silently lose borrowers.
-- 13 GDS FORMULA     Detects: any row where gds is not z_lps - z_ops (to 5 decimals).
-- 14 SYNTHETIC LABEL Detects: any bank or loan not marked SYNTHETIC, or company/GDS rows not REAL.
-- =============================================================================

WITH checks AS (

    -- 1. ROW COUNTS ----------------------------------------------------------
    SELECT 1  AS check_no, 'Row count: sector_transition_risk (expect 16)' AS check_name,
           (SELECT COUNT(*) FROM sector_transition_risk) AS issues_found, 16 AS expected, 'count' AS kind
    UNION ALL SELECT 1, 'Row count: companies (expect 99)',   (SELECT COUNT(*) FROM companies),  99,   'count'
    UNION ALL SELECT 1, 'Row count: gds_scores (expect 193)', (SELECT COUNT(*) FROM gds_scores), 193,  'count'
    UNION ALL SELECT 1, 'Row count: banks (expect 3)',        (SELECT COUNT(*) FROM banks),      3,    'count'
    UNION ALL SELECT 1, 'Row count: loans (expect 1500)',     (SELECT COUNT(*) FROM loans),      1500, 'count'

    -- 2. NULL VALUES in required columns ---------------------------------------
    UNION ALL SELECT 2, 'Nulls in companies required columns',
           (SELECT COUNT(*) FROM companies
             WHERE company_name IS NULL OR sector IS NULL OR transition_sector IS NULL
                OR market_cap_inr IS NULL OR company_size IS NULL), 0, 'zero'
    UNION ALL SELECT 2, 'Nulls in gds_scores',
           (SELECT COUNT(*) FROM gds_scores
             WHERE lps IS NULL OR ops IS NULL OR z_lps IS NULL OR z_ops IS NULL OR gds IS NULL), 0, 'zero'
    UNION ALL SELECT 2, 'Nulls in loans',
           (SELECT COUNT(*) FROM loans
             WHERE bank_id IS NULL OR company_id IS NULL OR loan_amount_gbp IS NULL OR start_date IS NULL
                OR maturity_date IS NULL OR is_green_label IS NULL OR base_rate_pct IS NULL
                OR green_discount_bps IS NULL OR interest_rate_pct IS NULL OR internal_rating IS NULL), 0, 'zero'
    UNION ALL SELECT 2, 'Nulls in banks',
           (SELECT COUNT(*) FROM banks
             WHERE bank_name IS NULL OR bank_type IS NULL OR headquarters IS NULL), 0, 'zero'
    UNION ALL SELECT 2, 'companies.industry empty (no source in the dissertation: documented)',
           (SELECT COUNT(*) FROM companies WHERE industry IS NULL), 99, 'info'

    -- 3. DUPLICATE PRIMARY KEYS --------------------------------------------------
    UNION ALL SELECT 3, 'Duplicate company_id',
           (SELECT COUNT(*) FROM (SELECT company_id FROM companies GROUP BY company_id HAVING COUNT(*) > 1) d), 0, 'zero'
    UNION ALL SELECT 3, 'Duplicate company_name',
           (SELECT COUNT(*) FROM (SELECT company_name FROM companies GROUP BY company_name HAVING COUNT(*) > 1) d), 0, 'zero'
    UNION ALL SELECT 3, 'Duplicate bank_id',
           (SELECT COUNT(*) FROM (SELECT bank_id FROM banks GROUP BY bank_id HAVING COUNT(*) > 1) d), 0, 'zero'
    UNION ALL SELECT 3, 'Duplicate loan_id',
           (SELECT COUNT(*) FROM (SELECT loan_id FROM loans GROUP BY loan_id HAVING COUNT(*) > 1) d), 0, 'zero'

    -- 4. ORPHAN LOANS (no company OR no bank) -------------------------------------
    UNION ALL SELECT 4, 'Orphan loans (missing company or bank)',
           (SELECT COUNT(*) FROM loans l
              LEFT JOIN companies c ON c.company_id = l.company_id
              LEFT JOIN banks     b ON b.bank_id    = l.bank_id
             WHERE c.company_id IS NULL OR b.bank_id IS NULL), 0, 'zero'

    -- 5. MISSING COMPANY REFERENCES ------------------------------------------------
    UNION ALL SELECT 5, 'Loans whose company_id is not in companies',
           (SELECT COUNT(*) FROM loans l WHERE NOT EXISTS (SELECT 1 FROM companies c WHERE c.company_id = l.company_id)), 0, 'zero'
    UNION ALL SELECT 5, 'GDS rows whose company_id is not in companies',
           (SELECT COUNT(*) FROM gds_scores g WHERE NOT EXISTS (SELECT 1 FROM companies c WHERE c.company_id = g.company_id)), 0, 'zero'
    UNION ALL SELECT 5, 'Companies with no loans (every borrower should have at least one)',
           (SELECT COUNT(*) FROM companies c WHERE NOT EXISTS (SELECT 1 FROM loans l WHERE l.company_id = c.company_id)), 0, 'zero'

    -- 6. MISSING BANK REFERENCES ----------------------------------------------------
    UNION ALL SELECT 6, 'Loans whose bank_id is not in banks',
           (SELECT COUNT(*) FROM loans l WHERE NOT EXISTS (SELECT 1 FROM banks b WHERE b.bank_id = l.bank_id)), 0, 'zero'
    UNION ALL SELECT 6, 'Banks with no loans',
           (SELECT COUNT(*) FROM banks b WHERE NOT EXISTS (SELECT 1 FROM loans l WHERE l.bank_id = b.bank_id)), 0, 'zero'

    -- 7. MISSING GDS RECORDS --------------------------------------------------------
    UNION ALL SELECT 7, 'Companies with no FY2023-24 GDS (snapshot year)',
           (SELECT COUNT(*) FROM companies c
             WHERE NOT EXISTS (SELECT 1 FROM gds_scores g WHERE g.company_id = c.company_id AND g.fiscal_year = 'FY2023-24')), 0, 'zero'
    UNION ALL SELECT 7, 'Loans whose borrower has no FY2023-24 GDS',
           (SELECT COUNT(*) FROM loans l
             WHERE NOT EXISTS (SELECT 1 FROM gds_scores g WHERE g.company_id = l.company_id AND g.fiscal_year = 'FY2023-24')), 0, 'zero'
    UNION ALL SELECT 7, 'Companies with no FY2022-23 GDS (known: Godrej Consumer, ICICI Lombard, Nestle India, Oracle Financial, SBI)',
           (SELECT COUNT(*) FROM companies c
             WHERE NOT EXISTS (SELECT 1 FROM gds_scores g WHERE g.company_id = c.company_id AND g.fiscal_year = 'FY2022-23')), 5, 'info'

    -- 8. DUPLICATE COMPANY-YEAR GDS RECORDS -------------------------------------------
    UNION ALL SELECT 8, 'Duplicate (company_id, fiscal_year) in gds_scores',
           (SELECT COUNT(*) FROM (SELECT company_id, fiscal_year FROM gds_scores
                                   GROUP BY company_id, fiscal_year HAVING COUNT(*) > 1) d), 0, 'zero'

    -- 9. INVALID INTEREST RATES ----------------------------------------------------------
    UNION ALL SELECT 9, 'Interest rates <= 0% or > 25%',
           (SELECT COUNT(*) FROM loans WHERE interest_rate_pct <= 0 OR interest_rate_pct > 25 OR base_rate_pct > 25), 0, 'zero'
    UNION ALL SELECT 9, 'interest_rate_pct <> base_rate_pct - discount_bps/100',
           (SELECT COUNT(*) FROM loans
             WHERE ABS(interest_rate_pct - (base_rate_pct - green_discount_bps / 100.0)) > 0.0001), 0, 'zero'

    -- 10. INVALID LOAN AMOUNTS ----------------------------------------------------------------
    UNION ALL SELECT 10, 'Loan amounts <= 0, NULL or above GBP 250m cap',
           (SELECT COUNT(*) FROM loans
             WHERE loan_amount_gbp IS NULL OR loan_amount_gbp <= 0 OR loan_amount_gbp > 250000000), 0, 'zero'

    -- 11. INVALID GREEN DISCOUNTS ----------------------------------------------------------------
    UNION ALL SELECT 11, 'Green loans with discount outside 10-40 bps',
           (SELECT COUNT(*) FROM loans WHERE is_green_label AND green_discount_bps NOT BETWEEN 10 AND 40), 0, 'zero'
    UNION ALL SELECT 11, 'Non-green loans with a discount (must be 0)',
           (SELECT COUNT(*) FROM loans WHERE NOT is_green_label AND green_discount_bps <> 0), 0, 'zero'

    -- 12. INVALID SECTOR-RISK MAPPINGS ----------------------------------------------------------------
    UNION ALL SELECT 12, 'Companies whose transition_sector has no risk rating',
           (SELECT COUNT(*) FROM companies c
              LEFT JOIN sector_transition_risk s ON s.transition_sector = c.transition_sector
             WHERE s.transition_sector IS NULL), 0, 'zero'
    UNION ALL SELECT 12, 'Risk levels other than High / Medium / Low',
           (SELECT COUNT(*) FROM sector_transition_risk WHERE transition_risk NOT IN ('High', 'Medium', 'Low')), 0, 'zero'
    UNION ALL SELECT 12, 'Risk-table sectors that no company uses',
           (SELECT COUNT(*) FROM sector_transition_risk s
             WHERE NOT EXISTS (SELECT 1 FROM companies c WHERE c.transition_sector = s.transition_sector)), 0, 'zero'
    UNION ALL SELECT 12, 'Dissertation sectors mapped to more than one risk level (informational: Energy is split by company)',
           (SELECT COUNT(*) FROM (SELECT c.sector FROM companies c
                                    JOIN sector_transition_risk s USING (transition_sector)
                                   GROUP BY c.sector HAVING COUNT(DISTINCT s.transition_risk) > 1) d), 1, 'info'

    -- 13. GDS FORMULA ---------------------------------------------------------------------------------
    UNION ALL SELECT 13, 'Rows where gds <> z_lps - z_ops (tolerance 0.00001)',
           (SELECT COUNT(*) FROM gds_scores WHERE ABS(gds - (z_lps - z_ops)) >= 0.00001), 0, 'zero'

    -- 14. REAL / SYNTHETIC LABELS -------------------------------------------------------------------------
    UNION ALL SELECT 14, 'Banks or loans not labelled SYNTHETIC',
           (SELECT (SELECT COUNT(*) FROM banks WHERE data_status <> 'SYNTHETIC')
                 + (SELECT COUNT(*) FROM loans WHERE data_status <> 'SYNTHETIC')), 0, 'zero'
    UNION ALL SELECT 14, 'Companies not labelled REAL',
           (SELECT COUNT(*) FROM companies WHERE data_status <> 'REAL'), 0, 'zero'
)
SELECT check_no,
       check_name,
       issues_found,
       expected,
       CASE
           WHEN issues_found = expected AND kind = 'info' THEN 'INFO'
           WHEN issues_found = expected THEN 'PASS'
           ELSE 'FAIL'
       END AS status
FROM checks
ORDER BY check_no, check_name;

-- =============================================================================
-- OVERALL VERDICT (run this second). Should show: 0 failed checks.
-- =============================================================================
-- Re-run the query above wrapped in a count if you want a single number, e.g. in
-- psql:  \i sql/00_data_quality.sql   then scan the status column for FAIL.

-- =============================================================================
-- INVESTIGATION QUERIES (run only if a check above shows FAIL)
-- Each lists the offending rows so you can decide: fix the source CSV and reload.
-- =============================================================================
-- Orphan loans / missing company or bank (checks 4-6):
--   SELECT l.* FROM loans l
--   LEFT JOIN companies c ON c.company_id = l.company_id
--   LEFT JOIN banks b     ON b.bank_id    = l.bank_id
--   WHERE c.company_id IS NULL OR b.bank_id IS NULL;
--
-- Duplicate loan IDs (check 3):
--   SELECT loan_id, COUNT(*) FROM loans GROUP BY loan_id HAVING COUNT(*) > 1;
--
-- Duplicate company-years (check 8):
--   SELECT company_id, fiscal_year, COUNT(*) FROM gds_scores
--   GROUP BY company_id, fiscal_year HAVING COUNT(*) > 1;
--
-- Bad discounts or rate arithmetic (checks 9 and 11):
--   SELECT loan_id, is_green_label, base_rate_pct, green_discount_bps, interest_rate_pct
--   FROM loans
--   WHERE (is_green_label AND green_discount_bps NOT BETWEEN 10 AND 40)
--      OR (NOT is_green_label AND green_discount_bps <> 0)
--      OR ABS(interest_rate_pct - (base_rate_pct - green_discount_bps / 100.0)) > 0.0001;
--
-- Companies without a risk rating (check 12):
--   SELECT c.company_id, c.company_name, c.transition_sector FROM companies c
--   LEFT JOIN sector_transition_risk s USING (transition_sector) WHERE s.transition_sector IS NULL;
