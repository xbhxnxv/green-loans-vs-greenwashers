-- =============================================================================
-- 05_transition_risk_exposure.sql   |   Green exposure by climate transition risk
-- =============================================================================
-- DATA: loans SYNTHETIC; sector classification = RESEARCHER's simplified categories
--       (NOT an official regulatory taxonomy). No GDS is needed here.
--
-- BUSINESS QUESTION
--   How much green lending sits in High, Medium and Low transition-risk sectors?
-- BUSINESS PURPOSE
--   Climate transition risk is the risk that a borrower's earnings suffer as the economy
--   moves away from carbon (carbon prices, new rules, falling demand). A "green" loan to a
--   High-risk sector is not wrong, but it deserves more scrutiny.
--
-- LOGIC
--   loans -> companies (borrower's transition_sector) -> sector_transition_risk (High/Medium/Low).
--   COUNT(DISTINCT company_id) counts borrowers (a company can have many loans).
--   Window function SUM(...) OVER () in 05b gives each bank's green total without a second query.
--   CASE orders the risk levels High, Medium, Low instead of alphabetically.
--
-- EXPECTED OUTPUT COLUMNS
--   05a: transition_risk, green_exposure_gbp, num_borrowers, num_green_loans, pct_of_green_portfolio
--   05b: bank_name, transition_risk, green_exposure_gbp, num_borrowers, num_green_loans,
--        pct_of_bank_green_portfolio
--
-- BUSINESS INTERPRETATION
--   The mix shows where green financing is concentrated. A large High-risk share means the
--   bank's green label depends heavily on companies in carbon-intensive activities.
--
-- RESULT (SEED = 42)
--   Green exposure: High GBP 1.46bn (31.0%, 30 borrowers, 139 loans), Medium GBP 0.97bn (20.5%),
--   Low GBP 2.29bn (48.5%). For context 30 of 99 companies (30.3%) are classed High. High-risk share of
--   each bank's green book: Bank A 34.9%, Bank B 22.3%, Bank C 32.5%.
--
-- LIMITATIONS
--   Simplified researcher classification: not every company in a sector has the same real
--   transition risk. Synthetic loans were not allocated by risk, so this shows the method.
-- =============================================================================

-- @result: 05a_green_exposure_by_transition_risk
WITH green AS (
    SELECT l.*, s.transition_risk
    FROM loans l
    JOIN companies c               ON c.company_id = l.company_id
    JOIN sector_transition_risk s  ON s.transition_sector = c.transition_sector
    WHERE l.is_green_label
)
SELECT transition_risk,
       SUM(loan_amount_gbp)                                           AS green_exposure_gbp,
       COUNT(DISTINCT company_id)                                     AS num_borrowers,
       COUNT(*)                                                       AS num_green_loans,
       ROUND(100.0 * SUM(loan_amount_gbp) / SUM(SUM(loan_amount_gbp)) OVER (), 2) AS pct_of_green_portfolio
FROM green
GROUP BY transition_risk
ORDER BY CASE transition_risk WHEN 'High' THEN 1 WHEN 'Medium' THEN 2 ELSE 3 END;

-- @result: 05b_green_exposure_by_bank_and_transition_risk
WITH green AS (
    SELECT l.*, s.transition_risk
    FROM loans l
    JOIN companies c               ON c.company_id = l.company_id
    JOIN sector_transition_risk s  ON s.transition_sector = c.transition_sector
    WHERE l.is_green_label
)
SELECT b.bank_name,
       g.transition_risk,
       SUM(g.loan_amount_gbp)                                         AS green_exposure_gbp,
       COUNT(DISTINCT g.company_id)                                   AS num_borrowers,
       COUNT(*)                                                       AS num_green_loans,
       ROUND(100.0 * SUM(g.loan_amount_gbp)
             / SUM(SUM(g.loan_amount_gbp)) OVER (PARTITION BY b.bank_name), 2) AS pct_of_bank_green_portfolio
FROM green g
JOIN banks b ON b.bank_id = g.bank_id
GROUP BY b.bank_name, g.transition_risk
ORDER BY b.bank_name, CASE g.transition_risk WHEN 'High' THEN 1 WHEN 'Medium' THEN 2 ELSE 3 END;

-- @result: 05c_green_exposure_by_transition_sector
SELECT s.transition_risk,
       c.transition_sector,
       COUNT(DISTINCT c.company_id)       AS num_borrowers,
       SUM(l.loan_amount_gbp)             AS green_exposure_gbp
FROM loans l
JOIN companies c               ON c.company_id = l.company_id
JOIN sector_transition_risk s  ON s.transition_sector = c.transition_sector
WHERE l.is_green_label
GROUP BY s.transition_risk, c.transition_sector
ORDER BY CASE s.transition_risk WHEN 'High' THEN 1 WHEN 'Medium' THEN 2 ELSE 3 END, green_exposure_gbp DESC;
