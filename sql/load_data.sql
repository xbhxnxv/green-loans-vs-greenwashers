-- =============================================================================
-- load_data.sql   |   loads the five CSV files into the tables from schema.sql
-- =============================================================================
-- RUN THIS WITH psql FROM THE PROJECT ROOT FOLDER (the folder that contains data\).
-- \copy is a psql command, so it does NOT work inside the pgAdmin Query Tool.
-- (The guide docs/phase3_database_guide.md shows the pgAdmin Import wizard as an alternative.)
--
-- Order matters: tables that are pointed TO must be loaded before tables that
-- point at them (foreign keys).
--   1 sector_transition_risk -> 2 companies -> 3 gds_scores -> 4 banks -> 5 loans
-- =============================================================================

\copy sector_transition_risk (transition_sector, transition_risk, risk_rationale, data_status) FROM 'data/sector_transition_risk.csv' WITH (FORMAT csv, HEADER true)

\copy companies (company_id, company_name, sector, transition_sector, industry, market_cap_inr, company_size, data_status) FROM 'data/companies.csv' WITH (FORMAT csv, HEADER true)

\copy gds_scores (company_id, fiscal_year, lps, ops, z_lps, z_ops, gds) FROM 'data/gds_scores.csv' WITH (FORMAT csv, HEADER true)

\copy banks (bank_id, bank_name, bank_type, headquarters, data_status) FROM 'data/banks.csv' WITH (FORMAT csv, HEADER true)

\copy loans (loan_id, bank_id, company_id, loan_amount_gbp, currency, start_date, maturity_date, loan_purpose, repayment_type, is_green_label, base_rate_pct, green_discount_bps, interest_rate_pct, internal_rating, data_status) FROM 'data/loans.csv' WITH (FORMAT csv, HEADER true)

-- Quick sanity print after loading (expect 16, 99, 193, 3, 1500)
SELECT 'sector_transition_risk' AS table_name, COUNT(*) AS rows FROM sector_transition_risk
UNION ALL SELECT 'companies',  COUNT(*) FROM companies
UNION ALL SELECT 'gds_scores', COUNT(*) FROM gds_scores
UNION ALL SELECT 'banks',      COUNT(*) FROM banks
UNION ALL SELECT 'loans',      COUNT(*) FROM loans;
